require "application_system_test_case"

# The only tests that run the passkey controller and the browser's own WebAuthn calls, against
# Chrome's virtual authenticator. WebAuthn refuses an IP address as origin, so these visit the
# test server through localhost and point the relying party at it.
class PasskeysSystemTest < ApplicationSystemTestCase
  setup do
    @user = users(:daniel)
    @relying_party = WebAuthn.configuration.then { [ it.allowed_origins, it.rp_id ] }

    Capybara.app_host = "http://localhost:#{page.server.port}"
    WebAuthn.configuration.allowed_origins = [ Capybara.app_host ]
    WebAuthn.configuration.rp_id = "localhost"

    @authenticator = page.driver.browser.add_virtual_authenticator Selenium::WebDriver::VirtualAuthenticatorOptions.new(
      protocol: :ctap2, transport: :internal, resident_key: true, user_verification: true, user_verified: true)
  end

  teardown do
    @authenticator.remove!
    WebAuthn.configuration.allowed_origins, WebAuthn.configuration.rp_id = @relying_party
    Capybara.app_host = nil
  end

  test "a recovery link adds a passkey, which then signs in" do
    add_passkey_through_recovery_link

    click_on "Sign in with passkey"

    assert_css ".main-nav"
    assert_equal [ "Laptop" ], @user.passkeys.pluck(:name)
    assert_predicate @user.passkeys.sole.last_used_at, :present?
  end

  test "a passkey answer without user verification leaves the browser signed out" do
    add_passkey_through_recovery_link
    @authenticator.user_verified = false

    click_on "Sign in with passkey"

    assert_text "The passkey prompt was cancelled or timed out"
    assert_no_css ".main-nav"
    visit root_path
    assert_current_path new_session_path
  end

  test "a passkey attempt that is rate limited is told to wait" do
    visit new_session_path
    page.execute_script "window.fetch = () => Promise.resolve(new Response('', { status: 429 }))"

    click_on "Sign in with passkey"

    assert_text "Too many attempts. Wait a few minutes, then try again."
    assert_button "Sign in with passkey", disabled: false
  end

  test "Business Settings confirms with a passkey, then adds a second one" do
    add_passkey_through_recovery_link
    sign_in
    visit edit_business_path

    click_on "Confirm with passkey"
    assert_text "Confirmed. You can add or remove passkeys"

    within "form[action='#{business_passkeys_path}']" do
      fill_in "Passkey name", with: "Phone"
      click_on "Add a passkey"
      assert_text "This device already has a passkey for this account."

      @authenticator.remove_all_credentials
      click_on "Add a passkey"
    end

    assert_text "Passkey added."
    assert_equal %w[ Laptop Phone ], @user.passkeys.order(:name).pluck(:name)
  end

  private
    def add_passkey_through_recovery_link
      visit passkey_recovery_path(@user.generate_token_for(:passkey_recovery))
      fill_in "Name for this passkey", with: "Laptop"
      click_on "Add a passkey"

      assert_text "Passkey added. Sign in with it."
    end
end
