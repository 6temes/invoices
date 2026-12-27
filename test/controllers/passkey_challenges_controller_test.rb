require "test_helper"

class PasskeyChallengesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:daniel)
    register_passkey_for @user
  end

  test "signed out, the request goes to the sign-in page and issues nothing" do
    post business_passkey_challenge_path

    assert_redirected_to new_session_path
    assert_nil session[:passkey_registration_challenge]
  end

  test "a password sign-in is no fresh check" do
    post session_path, params: { email_address: @user.email_address, password: "password" }

    post business_passkey_challenge_path

    assert_response :forbidden
    assert_nil session[:passkey_registration_challenge]
  end

  test "a passkey sign-in is a fresh check for 5 minutes" do
    sign_in_with_passkey @user

    travel 5.minutes - 1.second
    post business_passkey_challenge_path
    assert_response :success
    assert_equal @user.sessions.maximum(:id), session[:passkey_registration_challenge]["session_id"]

    travel 2.seconds
    post business_passkey_challenge_path
    assert_response :forbidden
  end

  test "a fresh check from an earlier session does not carry into the next one" do
    sign_in_with_passkey @user
    delete session_path
    post session_path, params: { email_address: @user.email_address, password: "password" }

    post business_passkey_challenge_path

    assert_response :forbidden
  end
end
