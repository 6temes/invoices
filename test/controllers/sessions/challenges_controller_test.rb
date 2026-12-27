require "test_helper"

class Sessions::ChallengesControllerTest < ActionDispatch::IntegrationTest
  test "answers assertion options for a discoverable passkey and starts no session" do
    assert_no_difference "Session.count" do
      post session_challenge_path
    end

    assert_response :success
    options = response.parsed_body
    assert_equal 43, options["challenge"].length
    assert_equal "example.com", options["rpId"]
    assert_equal "required", options["userVerification"]
    assert_equal [], options["allowCredentials"]
    assert_nil cookies[:session_id]
  end

  test "keeps the challenge it answered for the form that follows" do
    get new_session_path
    assert_nil session[:passkey_assertion_challenge]

    post session_challenge_path

    assert_equal response.parsed_body["challenge"], session[:passkey_assertion_challenge]["value"]
  end

  test "with forgery protection on, the request needs the page's token" do
    ActionController::Base.allow_forgery_protection = true
    get new_session_path
    token = css_select("meta[name=csrf-token]").first["content"]

    post session_challenge_path
    assert_response :unprocessable_entity

    post session_challenge_path, headers: { "X-CSRF-Token" => token }
    assert_response :success
  ensure
    ActionController::Base.allow_forgery_protection = false
  end
end
