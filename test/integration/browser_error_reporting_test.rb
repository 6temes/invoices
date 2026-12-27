require "test_helper"

class BrowserErrorReportingTest < ActionDispatch::IntegrationTest
  test "a signed-in page can report browser errors" do
    sign_in_as users(:daniel)

    get root_path

    assert_response :success
    assert_select "meta[name='informant-browser']", count: 1
  end

  test "the sign-in and password-reset pages cannot report browser errors" do
    [ new_session_path, new_password_path, edit_password_path(users(:daniel).password_reset_token) ].each do |path|
      get path

      assert_response :success
      assert_select "form"
      assert_select "meta[name='informant-browser']", count: 0
    end
  end

  test "the passkey recovery pages cannot report browser errors" do
    [ new_passkey_recovery_path, passkey_recovery_path(users(:daniel).generate_token_for(:passkey_recovery)) ].each do |path|
      get path

      assert_response :success
      assert_select "form"
      assert_select "meta[name='informant-browser']", count: 0
    end
  end
end
