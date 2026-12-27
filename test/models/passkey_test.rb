require "test_helper"

class PasskeyTest < ActiveSupport::TestCase
  setup do
    @user = users(:daniel)
    @session = sessions(:daniel_session)
  end

  test "registering stores the credential and voids outstanding links" do
    credential, challenge = passkey_registration_for(@user, backup_eligibility: true, backup_state: true)

    passkey = assert_difference -> { @user.reload.passkey_generation } => 1 do
      @user.register_passkey(credential:, challenge:, name: "Laptop", session: @session)
    end

    assert_equal JSON.parse(credential)["id"], passkey.external_id
    assert_predicate passkey.public_key, :present?
    assert_equal 0, passkey.sign_count
    assert_equal "internal", passkey.transports
    assert_predicate passkey.aaguid, :present?
    assert_predicate passkey, :backup_eligible?
    assert_predicate passkey, :backed_up?
    assert_predicate passkey, :settings?
    assert_equal "Laptop", passkey.name
    assert_nil passkey.last_used_at
  end

  test "registering without user verification is rejected" do
    credential, challenge = passkey_registration_for(@user, user_verified: false)

    assert_no_difference "Passkey.count" do
      assert_nil @user.register_passkey(credential:, challenge:, name: "Laptop", session: @session)
    end
  end

  test "registering against another challenge than the one issued is rejected" do
    credential, _challenge = passkey_registration_for(@user)
    _credential, other_challenge = passkey_registration_for(@user)

    assert_no_difference "Passkey.count" do
      assert_nil @user.register_passkey(credential:, challenge: other_challenge, name: "Laptop", session: @session)
    end
  end

  test "a registration replayed with its own challenge is rejected" do
    credential, challenge = passkey_registration_for(@user)
    @user.register_passkey(credential:, challenge:, name: "Laptop", session: @session)

    assert_no_difference "Passkey.count" do
      assert_nil @user.register_passkey(credential:, challenge:, name: "Laptop", session: @session)
    end
  end

  test "a registration challenge issued before a passkey was removed is rejected afterwards" do
    passkey = register_passkey_for(@user, session: @session)
    credential, challenge = passkey_registration_for(@user.reload, session: @session)
    @user.remove_passkey passkey, keep_session: @session

    assert_no_difference "Passkey.count" do
      assert_nil @user.register_passkey(credential:, challenge:, name: "Laptop", session: @session)
    end
  end

  test "registering with a challenge issued to another session, or to none, is rejected" do
    credential, challenge = passkey_registration_for(@user)

    assert_no_difference "Passkey.count" do
      assert_nil @user.register_passkey(credential:, challenge:, name: "Laptop", session: @user.sessions.create!)
      assert_nil @user.register_passkey(credential:, challenge: challenge.with(session_id: nil), name: "Laptop", session: @session)
    end
    assert_predicate @user.register_passkey(credential:, challenge:, name: "Laptop", session: @session), :persisted?
  end

  test "registering from a session that was ended meanwhile is rejected" do
    credential, challenge = passkey_registration_for(@user)
    Session.where(id: @session.id).delete_all

    assert_no_difference "Passkey.count" do
      assert_nil @user.register_passkey(credential:, challenge:, name: "Laptop", session: @session)
    end
  end

  test "registering with a challenge issued 6 minutes ago is rejected" do
    credential, challenge = passkey_registration_for(@user)

    travel 6.minutes + 1.second

    assert_nil @user.register_passkey(credential:, challenge:, name: "Laptop", session: @session)
  end

  test "registering without a name stores the passkey as Passkey" do
    assert_equal "Passkey", register_passkey_for(@user, name: " ").name
  end

  test "registering with a long name cuts it to the limit" do
    assert_equal "x" * Passkey::NAME_LIMIT, register_passkey_for(@user, name: "x" * (Passkey::NAME_LIMIT + 1)).name
  end

  test "an assertion carrying the user's handle returns the user and records the use" do
    passkey = register_passkey_for(@user)
    credential, challenge = passkey_assertion_for(@user)

    freeze_time
    assert_equal @user, User.authenticate_by_passkey(credential:, challenge:)

    assert_equal Time.current, passkey.reload.last_used_at
    assert_equal 1, passkey.sign_count
  end

  test "what the block writes commits with the use, or not at all" do
    passkey = register_passkey_for(@user)
    credential, challenge = passkey_assertion_for(@user)

    assert_no_difference -> { @user.sessions.count } do
      assert_raises RuntimeError do
        User.authenticate_by_passkey(credential:, challenge:) do |user|
          user.sessions.create!
          raise "the request died"
        end
      end
    end
    assert_nil passkey.reload.last_used_at

    assert_difference -> { @user.sessions.count }, 1 do
      assert_equal @user, User.authenticate_by_passkey(credential:, challenge:) { it.sessions.create! }
    end
  end

  test "a rejected assertion never runs the block" do
    register_passkey_for(@user)
    credential, challenge = passkey_assertion_for(@user, user_verified: false)

    assert_nil User.authenticate_by_passkey(credential:, challenge:) { flunk "ran the block" }
  end

  test "an assertion without user verification returns nothing" do
    passkey = register_passkey_for(@user)
    credential, challenge = passkey_assertion_for(@user, user_verified: false)

    assert_nil User.authenticate_by_passkey(credential:, challenge:)
    assert_nil passkey.reload.last_used_at
  end

  test "an assertion with no user handle returns nothing" do
    register_passkey_for @user
    credential, challenge = passkey_assertion_for(@user, user_handle: nil)

    assert_nil User.authenticate_by_passkey(credential:, challenge:)
  end

  test "an assertion with an unknown user handle returns nothing" do
    register_passkey_for @user
    credential, challenge = passkey_assertion_for(@user, user_handle: WebAuthn.generate_user_handle)

    assert_nil User.authenticate_by_passkey(credential:, challenge:)
  end

  test "an assertion carrying another user's handle returns nothing" do
    register_passkey_for @user
    other = User.create!(email_address: "other@example.com")
    credential, challenge = passkey_assertion_for(@user, user_handle: other.webauthn_id)

    assert_nil User.authenticate_by_passkey(credential:, challenge:)
  end

  test "an assertion from a passkey that was removed returns nothing" do
    @user.remove_passkey register_passkey_for(@user), keep_session: nil
    credential, challenge = passkey_assertion_for(@user)

    assert_nil User.authenticate_by_passkey(credential:, challenge:)
  end

  test "the same assertion presented twice succeeds once" do
    register_passkey_for @user
    credential, challenge = passkey_assertion_for(@user, sign_count: 0)

    assert_equal @user, User.authenticate_by_passkey(credential:, challenge:)
    assert_nil User.authenticate_by_passkey(credential:, challenge:)
  end

  test "an assertion is refused once its challenge is older than 6 minutes" do
    register_passkey_for @user
    credential, challenge = passkey_assertion_for(@user)

    travel 6.minutes + 1.second

    assert_nil User.authenticate_by_passkey(credential:, challenge:)
  end

  test "an assertion is accepted just before its challenge turns 6 minutes old" do
    register_passkey_for @user
    credential, challenge = passkey_assertion_for(@user)

    travel 5.minutes + 59.seconds

    assert_equal @user, User.authenticate_by_passkey(credential:, challenge:)
  end

  test "an assertion with no challenge returns nothing" do
    register_passkey_for @user
    credential, _challenge = passkey_assertion_for(@user)

    assert_nil User.authenticate_by_passkey(credential:, challenge: nil)
  end

  test "an assertion made for another origin returns nothing" do
    register_passkey_for @user
    phishing_client = passkey_client("https://invoices.example.net")
    credential, challenge = passkey_assertion_for(@user, client: phishing_client, rp_id: WebAuthn.configuration.rp_id)

    assert_nil User.authenticate_by_passkey(credential:, challenge:)
  end

  test "an assertion whose sign count went backwards returns nothing" do
    register_passkey_for(@user).update_columns sign_count: 5
    credential, challenge = passkey_assertion_for(@user, sign_count: 3)

    assert_nil User.authenticate_by_passkey(credential:, challenge:)
  end

  test "a synced passkey that never counts keeps signing in" do
    register_passkey_for @user
    credential, challenge = passkey_assertion_for(@user, sign_count: 0)

    assert_equal @user, User.authenticate_by_passkey(credential:, challenge:)
  end

  test "an unreadable credential returns nothing and raises nothing" do
    register_passkey_for @user
    credential, challenge = passkey_assertion_for(@user)
    parsed = JSON.parse(credential)

    unreadable = [
      "not json",
      "[]",
      parsed.except("response").to_json,
      parsed.merge("id" => { "nested" => "value" }).to_json,
      parsed.merge("response" => parsed["response"].merge("clientDataJSON" => "*not base64*")).to_json,
      parsed.merge("response" => parsed["response"].merge("authenticatorData" => "AAAA")).to_json,
      parsed.merge("response" => parsed["response"].merge("signature" => "AAAA")).to_json
    ]

    unreadable.each do |text|
      assert_nil User.authenticate_by_passkey(credential: text, challenge:), text.truncate(60)
    end
  end

  test "an unreadable attestation is rejected and raises nothing" do
    credential, challenge = passkey_registration_for(@user)
    parsed = JSON.parse(credential)

    unreadable = [
      "not json",
      parsed.except("response").to_json,
      parsed.merge("response" => parsed["response"].merge("attestationObject" => "AAAA")).to_json,
      parsed.merge("response" => parsed["response"].merge("transports" => "internal")).to_json,
      parsed.merge("response" => parsed["response"].merge("transports" => { "nested" => "value" })).to_json
    ]

    unreadable.each do |text|
      assert_nil @user.register_passkey(credential: text, challenge:, name: "Laptop", session: @session), text.truncate(60)
    end
  end

  test "the signed-in user is confirmed by their own passkey only" do
    register_passkey_for @user
    other = User.create!(email_address: "other@example.com")
    credential, challenge = passkey_assertion_for(@user)

    assert_not other.confirm_with_passkey(credential:, challenge:)

    travel 1.second
    credential, challenge = passkey_assertion_for(@user)

    assert @user.confirm_with_passkey(credential:, challenge:)
  end

  test "adding and removing a passkey each leave an audit record without key material" do
    passkey = assert_difference -> { PaperTrail::Version.where(item_type: "Passkey", event: "create").count } => 1 do
      register_passkey_for @user, name: "Laptop"
    end

    assert_difference -> { PaperTrail::Version.where(item_type: "Passkey", event: "destroy").count } => 1 do
      @user.remove_passkey passkey, keep_session: nil
    end

    removed = PaperTrail::Version.where(item_type: "Passkey", event: "destroy").last
    assert_equal "Laptop", removed.reify.name
    assert_predicate removed.reify, :settings?
    assert_no_match(/external_id|public_key|#{Regexp.escape(passkey.external_id)}|#{Regexp.escape(passkey.public_key)}/, removed.object)
  end

  test "signing in leaves no audit record" do
    register_passkey_for @user
    credential, challenge = passkey_assertion_for(@user)

    assert_no_difference "PaperTrail::Version.count" do
      assert User.authenticate_by_passkey(credential:, challenge:)
    end
  end

  test "renaming leaves no audit record" do
    passkey = register_passkey_for(@user, name: "Laptop")

    assert_no_difference "PaperTrail::Version.count" do
      passkey.update! name: "Work laptop"
    end
  end

  test "renaming needs a name" do
    passkey = register_passkey_for(@user, name: "Laptop")

    assert_not passkey.update(name: " ")
    assert_equal "Laptop", passkey.reload.name
  end
end
