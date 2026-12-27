require "application_system_test_case"

class AuthenticationSystemTest < ApplicationSystemTestCase
  test "login page renders" do
    visit new_session_path
    assert_button "Sign in with passkey"
    assert_no_field "Password"
    assert_link "Email me a link to add a passkey"
  end

  test "unauthenticated user is redirected to login" do
    visit invoices_path
    assert_current_path new_session_path
  end
end
