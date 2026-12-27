require "test_helper"

class Sessions::ConfirmationsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:daniel)
    register_passkey_for @user
  end

  test "an assertion by the signed-in owner makes the check fresh" do
    sign_in_as @user
    post business_passkey_challenge_path
    assert_response :forbidden

    confirm

    assert_redirected_to edit_business_path
    assert_equal "Confirmed. You can add or remove passkeys for the next 5 minutes.", flash[:notice]
    post business_passkey_challenge_path
    assert_response :success
  end

  test "a rejected assertion leaves no fresh check" do
    sign_in_as @user

    confirm user_verified: false

    assert_redirected_to edit_business_path
    assert_match(/That did not work/, flash[:alert])
    post business_passkey_challenge_path
    assert_response :forbidden
  end

  test "an assertion by another user's passkey leaves no fresh check" do
    stranger = User.create!(email_address: "stranger@example.com", password: "a long passphrase")
    stranger.sessions.create!
    device = WebAuthn::FakeClient.new(WebAuthn.configuration.allowed_origins.first, authenticator: WebAuthn::FakeAuthenticator.new)
    register_passkey_for stranger, client: device
    sign_in_as @user

    post session_challenge_path
    post session_confirmation_path, params: { credential: passkey_assertion_answering(response.parsed_body["challenge"], stranger, client: device) }

    assert_match(/That did not work/, flash[:alert])
    post business_passkey_challenge_path
    assert_response :forbidden
  end

  test "signed out, a confirmation goes to the sign-in page" do
    post session_confirmation_path, params: { credential: "{}" }

    assert_redirected_to new_session_path
  end

  private
    def confirm(**)
      post session_challenge_path
      post session_confirmation_path, params: { credential: passkey_assertion_answering(response.parsed_body["challenge"], @user, **) }
    end
end
