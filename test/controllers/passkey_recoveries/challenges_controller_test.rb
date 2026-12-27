require "test_helper"

class PasskeyRecoveries::ChallengesControllerTest < ActionDispatch::IntegrationTest
  setup { @user = users(:daniel) }

  test "answers registration options for a valid link" do
    existing = register_passkey_for(@user)

    post passkey_recovery_challenge_path(@user.reload.generate_token_for(:passkey_recovery))

    assert_response :success
    options = response.parsed_body
    assert_equal @user.webauthn_id, options.dig("user", "id")
    assert_equal "required", options.dig("authenticatorSelection", "residentKey")
    assert_equal "required", options.dig("authenticatorSelection", "userVerification")
    assert_equal [ existing.external_id ], options["excludeCredentials"].pluck("id")
  end

  test "answers 404 for a link that is not valid" do
    post passkey_recovery_challenge_path("not-a-token")

    assert_response :not_found
    assert_nil session[:passkey_registration_challenge]
  end
end
