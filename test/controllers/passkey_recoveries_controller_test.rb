require "test_helper"

class PasskeyRecoveriesControllerTest < ActionDispatch::IntegrationTest
  NOTICE = /a link to add a passkey is on its way\. A link sent in the last few minutes is still good/

  setup { @user = users(:daniel) }

  test "the request page asks for an email address" do
    get new_passkey_recovery_path

    assert_response :success
    assert_select "form[action=?] input[type=email][name=email_address]", passkey_recoveries_path
  end

  test "the sign-in page links to the request page" do
    get new_session_path

    assert_select "a[href=?]", new_passkey_recovery_path
  end

  test "a request for the owner's address mails the link" do
    assert_enqueued_email_with PasskeysMailer, :recovery, args: [ @user, { generation: @user.passkey_generation } ] do
      post passkey_recoveries_path, params: { email_address: " #{@user.email_address.upcase} " }
    end

    assert_redirected_to new_session_path
    assert_match NOTICE, flash[:notice]
  end

  test "a request for another address answers the same and mails nobody" do
    assert_no_enqueued_emails do
      post passkey_recoveries_path, params: { email_address: "someone-else@example.com" }
    end

    assert_redirected_to new_session_path
    assert_match NOTICE, flash[:notice]
  end

  test "a second request within 5 minutes answers the same and mails nothing more" do
    post passkey_recoveries_path, params: { email_address: @user.email_address }

    assert_no_enqueued_emails do
      post passkey_recoveries_path, params: { email_address: @user.email_address }
    end

    assert_redirected_to new_session_path
    assert_match NOTICE, flash[:notice]
  end

  test "a signed-in request goes back to Business Settings with the same notice" do
    sign_in_as @user

    post passkey_recoveries_path, params: { email_address: "someone-else@example.com" }

    assert_redirected_to edit_business_path
    assert_match NOTICE, flash[:notice]
  end

  test "opening a valid link changes nothing, however often" do
    token = @user.generate_token_for(:passkey_recovery)

    assert_no_changes -> { [ Passkey.count, Session.count, @user.reload.passkey_generation ] } do
      2.times do
        get passkey_recovery_path(token)

        assert_response :success
        assert_select "form[data-controller=passkey][data-passkey-challenge-url-value=?]", passkey_recovery_challenge_path(token) do
          assert_select "input[name=name]"
          assert_select "button[data-passkey-target=button]", text: "Add a passkey"
          assert_select "[data-passkey-target=duplicate] a[href=?]", new_session_path
        end
      end
    end
  end

  test "an expired or malformed link shows the invalid-link page" do
    expired = @user.generate_token_for(:passkey_recovery)
    travel 15.minutes + 1.second

    [ expired, "not-a-token" ].each do |token|
      get passkey_recovery_path(token)

      assert_response :not_found
      assert_select "h1", "This link is no longer valid"
      assert_select "a[href=?]", new_passkey_recovery_path
    end
  end

  test "a completed ceremony adds the passkey, ends every session and leaves the browser signed out" do
    sign_in_as @user
    other_session = @user.sessions.create!
    token = @user.generate_token_for(:passkey_recovery)

    assert_enqueued_email_with PasskeysMailer, :added, args: ->(args) { args.first == @user && args.last[:through_recovery] } do
      redeem token, name: "Phone"
    end

    assert_redirected_to new_session_path
    assert_equal "Passkey added. Sign in with it.", flash[:notice]
    passkey = @user.passkeys.sole
    assert_equal "Phone", passkey.name
    assert_predicate passkey, :recovery?
    assert_not Session.exists?(other_session.id)
    assert_not @user.sessions.exists?
    assert_empty cookies[:session_id]

    get edit_business_path
    assert_redirected_to new_session_path
  end

  test "a link works once" do
    first = @user.generate_token_for(:passkey_recovery)
    second = @user.generate_token_for(:passkey_recovery)
    redeem first
    assert_equal 1, @user.passkeys.count

    assert_no_difference "Passkey.count" do
      [ first, second ].each do |token|
        patch passkey_recovery_path(token), params: { credential: passkey_registration_for(@user.reload).first }

        assert_response :not_found
        assert_select "h1", "This link is no longer valid"
      end
    end
  end

  test "a rejected ceremony on a valid link goes back to it and keeps the link good" do
    token = @user.generate_token_for(:passkey_recovery)

    assert_no_difference "Passkey.count" do
      redeem token, user_verified: false
    end

    assert_redirected_to passkey_recovery_path(token)
    follow_redirect!
    assert_response :success
    assert_select ".flash-alert", count: 1, text: /The passkey was not saved/
  end

  test "a registration answer without a challenge from this browser is rejected" do
    token = @user.generate_token_for(:passkey_recovery)
    credential, _challenge = passkey_registration_for(@user)

    assert_no_difference "Passkey.count" do
      patch passkey_recovery_path(token), params: { credential: }
    end

    assert_redirected_to passkey_recovery_path(token)
  end

  private
    def redeem(token, name: nil, **)
      post passkey_recovery_challenge_path(token)
      credential = passkey_registration_answering(response.parsed_body["challenge"], **)

      patch passkey_recovery_path(token), params: { credential:, name: }
    end
end
