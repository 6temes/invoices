require "application_system_test_case"

class SessionResetTest < ApplicationSystemTestCase
  test "resetting the session clears cookies and local storage" do
    page.visit new_session_path
    page.execute_script "document.cookie = 'leftover=1; path=/'; localStorage.setItem('leftover', '1')"

    Capybara.reset_sessions!

    page.visit new_session_path
    assert_equal [ "", nil ], page.evaluate_script("[document.cookie.match(/leftover=1/)?.[0] ?? '', localStorage.getItem('leftover')]")
  end
end
