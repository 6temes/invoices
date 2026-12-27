require "test_helper"

class SessionsControllerTest < ActionDispatch::IntegrationTest
  setup { @user = User.take }

  test "new" do
    get new_session_path
    assert_response :success
  end

  test "destroy" do
    sign_in_as(User.take)

    delete session_path

    assert_redirected_to new_session_path
    assert_empty cookies[:session_id]
  end

  test "the sign-in page offers the passkey button and starts no ceremony" do
    get new_session_path

    assert_select "form[data-controller=passkey][data-passkey-challenge-url-value=?]", session_challenge_path do
      assert_select "button[data-passkey-target=button]", text: "Sign in with passkey"
      assert_select "input[type=hidden][name=credential]:not([value])"
    end
    assert_select "noscript", text: /JavaScript/
  end

  test "a passkey signs in and returns to the page asked for" do
    register_passkey_for @user
    get clients_path
    assert_redirected_to new_session_path

    assert_difference "Session.count", 1 do
      sign_in_with_passkey @user
    end

    assert_redirected_to clients_path
    assert cookies[:session_id]
    get clients_path
    assert_response :success
  end

  test "a rejected passkey shows one neutral alert and starts no session" do
    register_passkey_for @user

    assert_no_difference "Session.count" do
      sign_in_with_passkey @user, user_verified: false
    end

    assert_redirected_to new_session_path
    assert_nil cookies[:session_id]
    follow_redirect!
    assert_select ".flash-alert", count: 1, text: /Try again, pick another passkey, or ask for a link/
  end

  test "a passkey that was removed is the same neutral failure" do
    register_passkey_for(@user).destroy!

    assert_no_difference "Session.count" do
      sign_in_with_passkey @user
    end

    assert_redirected_to new_session_path
    assert_match(/pick another passkey/, flash[:alert])
  end

  test "a passkey answer without a challenge from this browser is rejected" do
    register_passkey_for @user
    credential, _challenge = passkey_assertion_for(@user)

    assert_no_difference "Session.count" do
      post session_path, params: { credential: }
    end

    assert_redirected_to new_session_path
  end

  test "a challenge is used up by its first answer, whatever the outcome" do
    register_passkey_for @user
    post session_challenge_path
    challenge = response.parsed_body["challenge"]
    post session_path, params: { credential: passkey_assertion_answering(challenge, @user, user_verified: false) }

    assert_no_difference "Session.count" do
      post session_path, params: { credential: passkey_assertion_answering(challenge, @user) }
    end

    assert_redirected_to new_session_path
  end

  test "the passkey form posted with an empty credential is the same neutral failure" do
    assert_no_difference "Session.count" do
      post session_path, params: { credential: "" }
    end

    assert_redirected_to new_session_path
    assert_match(/pick another passkey/, flash[:alert])
  end

  test "an empty credential after a challenge was issued is the same neutral failure" do
    post session_challenge_path

    assert_no_difference "Session.count" do
      post session_path, params: { credential: "" }
    end

    assert_redirected_to new_session_path
    assert_match(/pick another passkey/, flash[:alert])
  end

  test "an email address and a password sign nobody in" do
    assert_no_difference "Session.count" do
      post session_path, params: { email_address: @user.email_address, password: "password" }
    end

    assert_redirected_to new_session_path
    assert_nil cookies[:session_id]
    assert_match(/pick another passkey/, flash[:alert])
  end

  test "a session cookie that is signed but not encrypted signs nobody in" do
    ActionDispatch::TestRequest.create.cookie_jar.tap do |cookie_jar|
      cookie_jar.signed[:session_id] = @user.sessions.create!.id
      cookies["session_id"] = cookie_jar[:session_id]
    end

    get root_path

    assert_redirected_to new_session_path
  end

  test "the sign-in page offers no password form and no password reset" do
    get new_session_path

    assert_select "form", count: 1
    assert_select "input[type=password]", count: 0
    assert_select "input[name=email_address]", count: 0
    assert_select "a", text: "Forgot password?", count: 0
    assert_select "a[href=?]", new_passkey_recovery_path
  end

  test "the password reset pages are gone" do
    %w[ /passwords/new /passwords/abc--def/edit ].each do
      get it

      assert_response :not_found
    end
  end

  test "signing in after a signed-out form post lands on the root page" do
    register_passkey_for @user
    post business_api_tokens_path, params: { api_token: { name: "Agent" } }
    assert_redirected_to new_session_path

    sign_in_with_passkey @user

    assert_redirected_to root_url
  end
end
