require "test_helper"

class SessionsControllerTest < ActionDispatch::IntegrationTest
  setup { @user = User.take }

  test "new" do
    get new_session_path
    assert_response :success
  end

  test "create with valid credentials" do
    post session_path, params: { email_address: @user.email_address, password: "password" }

    assert_redirected_to root_path
    assert cookies[:session_id]
  end

  test "create with invalid credentials" do
    post session_path, params: { email_address: @user.email_address, password: "wrong" }

    assert_redirected_to new_session_path
    assert_nil cookies[:session_id]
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

  test "a failed password shows its alert once" do
    post session_path, params: { email_address: @user.email_address, password: "wrong" }
    follow_redirect!

    assert_select ".flash-alert", count: 1, text: "Try another email address or password."
  end

  test "signing in after a signed-out form post lands on the root page" do
    post business_api_tokens_path, params: { api_token: { name: "Agent" } }
    assert_redirected_to new_session_path

    post session_path, params: { email_address: @user.email_address, password: "password" }

    assert_redirected_to root_url
  end

  test "signing in after a signed-out page request lands on that page" do
    get clients_path

    post session_path, params: { email_address: @user.email_address, password: "password" }

    assert_redirected_to clients_path
  end
end
