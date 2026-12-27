require "test_helper"

class PasskeysControllerTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    @user = users(:daniel)
    @passkey = register_passkey_for(@user, name: "Laptop")
    @user.reload
  end

  test "signed in with the password and no passkey, the section offers only the emailed link" do
    @passkey.destroy!
    post session_path, params: { email_address: @user.email_address, password: "password" }

    get edit_business_path

    assert_response :success
    assert_select "form[action=?] input[name=email_address][value=?]", passkey_recoveries_path, @user.email_address
    assert_select "form[action=?]", business_passkeys_path, count: 0
    assert_select "form[action=?]", session_confirmation_path, count: 0

    assert_no_difference "Passkey.count" do
      post business_passkey_challenge_path
      assert_response :forbidden

      credential, _challenge = passkey_registration_for(@user.reload, client: second_device)
      post business_passkeys_path, params: { credential:, name: "Phone" }
      assert_redirected_to edit_business_path
      assert_match(/was not saved/, flash[:alert])
    end
  end

  test "a passkey sign-in shows the add form, which gives way to the confirmation after 5 minutes" do
    sign_in_with_passkey @user

    get edit_business_path
    assert_select "form[action=?][data-controller=passkey]", business_passkeys_path do
      assert_select "button[data-passkey-target=button]", text: "Add a passkey"
    end
    assert_select "form[action=?]", business_passkey_path(@passkey), text: /Remove/
    assert_select "form[action=?]", session_confirmation_path, count: 0

    travel 5.minutes + 1.second
    get edit_business_path
    assert_select "form[action=?]", business_passkeys_path, count: 0
    assert_select "form[action=?]", business_passkey_path(@passkey), text: /Remove/, count: 0
    assert_select "form[action=?][data-controller=passkey]", session_confirmation_path do
      assert_select "button[data-passkey-target=button]", text: "Confirm with passkey"
    end
    assert_select "form[action=?]", passkey_recoveries_path

    confirm_with_passkey
    assert_redirected_to edit_business_path
    follow_redirect!
    assert_select "form[action=?]", business_passkeys_path
  end

  test "a copy of the session cookie in another browser carries no fresh check" do
    sign_in_with_passkey @user
    copy = open_session
    copy.cookies["session_id"] = cookies["session_id"]

    copy.get edit_business_path
    assert_equal 200, copy.response.status
    copy.post business_passkey_challenge_path
    assert_equal 403, copy.response.status

    assert_no_difference "Passkey.count" do
      copy.delete business_passkey_path(@passkey)
    end
    assert_equal "Confirm with your passkey, then remove it again.", copy.flash[:alert]

    post business_passkey_challenge_path
    assert_response :success
  end

  test "the registration options exclude the passkeys the owner already has" do
    sign_in_with_passkey @user

    post business_passkey_challenge_path

    assert_response :success
    assert_equal [ @passkey.external_id ], response.parsed_body["excludeCredentials"].pluck("id")
    assert_equal @user.webauthn_id, response.parsed_body.dig("user", "id")
  end

  test "adding stores the passkey under its name, mails the owner and records who did it" do
    sign_in_with_passkey @user

    assert_enqueued_email_with PasskeysMailer, :added, args: ->(args) { args.first == @user && args.last in { name: "Phone", through_recovery: false } } do
      add_passkey name: "Phone"
    end

    assert_redirected_to edit_business_path
    assert_equal "Passkey added.", flash[:notice]
    added = @user.passkeys.find_by!(name: "Phone")
    assert_predicate added, :settings?
    assert_equal @user.id.to_s, added.versions.sole.whodunnit
  end

  test "a challenge issued while the check was fresh still adds the passkey once the check has aged" do
    sign_in_with_passkey @user
    travel 4.minutes
    post business_passkey_challenge_path
    challenge = response.parsed_body["challenge"]
    travel 2.minutes

    assert_difference "Passkey.count", 1 do
      post business_passkeys_path, params: { credential: passkey_registration_answering(challenge, client: second_device), name: "Phone" }
    end
  end

  test "a registration answer without a challenge from this browser is rejected" do
    sign_in_with_passkey @user
    credential, _challenge = passkey_registration_for(@user.reload, session: Session.find_by!(id: @user.sessions.maximum(:id)), client: second_device)

    assert_no_difference "Passkey.count" do
      post business_passkeys_path, params: { credential:, name: "Phone" }
    end

    assert_match(/was not saved/, flash[:alert])
  end

  test "renaming needs no fresh check, and a blank name is refused" do
    sign_in_as @user

    patch business_passkey_path(@passkey), params: { passkey: { name: "  Work   laptop " } }
    assert_redirected_to edit_business_path
    assert_equal "Work laptop", @passkey.reload.name

    patch business_passkey_path(@passkey), params: { passkey: { name: " " } }
    assert_equal "Name can't be blank", flash[:alert]
    assert_equal "Work laptop", @passkey.reload.name
  end

  test "removing with a fresh check deletes the passkey, mails the owner and ends the other sessions" do
    other_session = @user.sessions.create!
    sign_in_with_passkey @user

    assert_enqueued_email_with PasskeysMailer, :removed, args: ->(args) { args.first == @user && args.last[:name] == "Laptop" } do
      delete business_passkey_path(@passkey)
    end

    assert_redirected_to edit_business_path
    assert_not Passkey.exists?(@passkey.id)
    assert_not Session.exists?(other_session.id)
    get edit_business_path
    assert_response :success
  end

  test "removing without a fresh check is refused" do
    sign_in_as @user

    assert_no_difference "Passkey.count" do
      delete business_passkey_path(@passkey)
    end

    assert_redirected_to edit_business_path
    assert_equal "Confirm with your passkey, then remove it again.", flash[:alert]
  end

  test "another user's passkey is not found" do
    stranger = User.create!(email_address: "stranger@example.com", password: "a long passphrase")
    stranger.sessions.create!
    theirs = register_passkey_for(stranger, client: second_device)
    sign_in_with_passkey @user

    delete business_passkey_path(theirs)

    assert_response :not_found
    assert Passkey.exists?(theirs.id)
  end

  test "the list says how each passkey was added and where it is kept" do
    register_passkey_for @user, name: "Phone", client: second_device, backup_eligibility: true, backup_state: true
    credential, challenge = passkey_registration_for(@user.reload, client: third_device)
    token = @user.generate_token_for(:passkey_recovery)
    recovered = @user.redeem_passkey_recovery(token, credential:, challenge:, name: "Tablet")
    sign_in_as @user

    get edit_business_path

    assert_select "tr##{dom_id @passkey}", text: /This device only/
    assert_select "tr##{dom_id @passkey} input[name='passkey[name]'][value=Laptop]"
    assert_select "tr##{dom_id @user.passkeys.find_by!(name: "Phone")}", text: /Synced/
    assert_select "tr##{dom_id recovered}", text: /through a recovery link/
    assert_select "tr##{dom_id @passkey}", text: /through a recovery link/, count: 0
  end

  test "the section shows the last change, which outlives the passkey" do
    sign_in_with_passkey @user
    travel_to Time.zone.local(2026, 12, 27, 21, 47)
    confirm_with_passkey

    delete business_passkey_path(@passkey)
    follow_redirect!
    assert_select "p", text: "Last change. Removed: Laptop, December 27, 2026 21:47"

    credential, challenge = passkey_registration_for(@user.reload, client: second_device)
    @user.redeem_passkey_recovery(@user.generate_token_for(:passkey_recovery), credential:, challenge:, name: "Phone")
    sign_in_as @user
    get edit_business_path
    assert_select "p", text: "Last change. Added through a recovery link: Phone, December 27, 2026 21:47"
  end

  test "the last change shown is the signed-in user's own" do
    sign_in_with_passkey @user
    add_passkey name: "Phone"
    stranger = User.create!(email_address: "stranger@example.com", password: "a long passphrase")
    stranger.sessions.create!
    travel 1.minute
    stranger.remove_passkey register_passkey_for(stranger, name: "Theirs", client: third_device), keep_session: nil

    get edit_business_path

    assert_select "p", text: /\ALast change\. Added: Phone,/
  end

  test "removing the last passkey ends the fresh check, so the next one needs the emailed link" do
    sign_in_with_passkey @user

    delete business_passkey_path(@passkey)
    follow_redirect!

    assert_select "form[action='#{business_passkeys_path}']", count: 0
    assert_select "form[action='#{passkey_recoveries_path}']"
    post business_passkey_challenge_path
    assert_response :forbidden
  end

  test "the cookies from before the last passkey was removed start no registration afterwards" do
    sign_in_with_passkey @user
    earlier = open_session
    cookies.to_hash.each { |name, value| earlier.cookies[name] = value }

    delete business_passkey_path(@passkey)

    earlier.get edit_business_path
    assert_equal 200, earlier.response.status
    earlier.post business_passkey_challenge_path
    assert_equal 403, earlier.response.status
  end

  test "removing one of two passkeys keeps the fresh check" do
    sign_in_with_passkey @user
    add_passkey name: "Phone"

    delete business_passkey_path(@passkey)
    follow_redirect!

    assert_select "form[action='#{business_passkeys_path}']"
  end

  test "the warning before removing the last passkey says a new one then needs the emailed link" do
    sign_in_with_passkey @user

    get edit_business_path
    assert_select "button[data-turbo-confirm*='Every other browser will be signed out'][data-turbo-confirm*='a new one can only be added through the emailed link']"

    add_passkey name: "Phone"
    get edit_business_path
    assert_select "button[data-turbo-confirm*='Every other browser will be signed out']", count: 2
    assert_select "button[data-turbo-confirm*='last passkey']", count: 0
  end

  private
    def second_device
      @_second_device ||= WebAuthn::FakeClient.new(WebAuthn.configuration.allowed_origins.first, authenticator: WebAuthn::FakeAuthenticator.new)
    end

    def third_device
      @_third_device ||= WebAuthn::FakeClient.new(WebAuthn.configuration.allowed_origins.first, authenticator: WebAuthn::FakeAuthenticator.new)
    end

    def add_passkey(name:)
      post business_passkey_challenge_path
      post business_passkeys_path, params: { credential: passkey_registration_answering(response.parsed_body["challenge"], client: second_device), name: }
    end

    def confirm_with_passkey
      post session_challenge_path
      post session_confirmation_path, params: { credential: passkey_assertion_answering(response.parsed_body["challenge"], @user) }
    end
end
