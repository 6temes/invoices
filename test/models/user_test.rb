require "test_helper"

class UserTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  test "downcases and strips email_address" do
    user = User.new(email_address: " DOWNCASED@EXAMPLE.COM ")
    assert_equal("downcased@example.com", user.email_address)
  end

  test "requires a password of at least 12 characters" do
    user = users(:daniel)

    user.password = "x" * 11
    assert_not user.valid?
    assert user.errors.of_kind?(:password, :too_short)

    user.password = "x" * 12
    assert user.valid?
  end

  test "keeps an existing password valid when other attributes change" do
    user = users(:daniel)
    user.email_address = "owner@example.com"

    assert user.valid?
  end

  test "a new user gets a random handle for passkeys" do
    user = User.create!(email_address: "new@example.com", password: "a long password")

    assert_equal 64, WebAuthn.standard_encoder.decode(user.webauthn_id).bytesize
    assert_not_equal users(:daniel).webauthn_id, user.webauthn_id
  end

  test "a passkey recovery token is good for 15 minutes" do
    user = users(:daniel)
    token = user.generate_token_for(:passkey_recovery)

    travel 14.minutes + 59.seconds
    assert_equal user, User.find_by_token_for(:passkey_recovery, token)

    travel 2.seconds
    assert_nil User.find_by_token_for(:passkey_recovery, token)
  end

  test "a passkey recovery token dies when a passkey is added" do
    user = users(:daniel)
    token = user.generate_token_for(:passkey_recovery)

    register_passkey_for user

    assert_nil User.find_by_token_for(:passkey_recovery, token)
  end

  test "a passkey recovery token dies when a passkey is removed" do
    user = users(:daniel)
    passkey = register_passkey_for(user)
    token = user.reload.generate_token_for(:passkey_recovery)

    user.remove_passkey passkey, keep_session: nil

    assert_nil User.find_by_token_for(:passkey_recovery, token)
  end

  test "redeeming a recovery token adds a passkey and ends every session" do
    user = users(:daniel)
    user.sessions.create!
    token = user.generate_token_for(:passkey_recovery)
    credential, challenge = passkey_registration_for(user)

    passkey = assert_difference -> { user.passkeys.count } => 1 do
      user.redeem_passkey_recovery(token, credential:, challenge:, name: "Phone")
    end

    assert_not user.sessions.exists?
    assert_predicate passkey, :recovery?
    assert_equal "Phone", passkey.name
  end

  test "of two recovery tokens issued together, redeeming one voids the other" do
    user = users(:daniel)
    first, second = 2.times.map { user.generate_token_for(:passkey_recovery) }
    credential, challenge = passkey_registration_for(user)
    user.redeem_passkey_recovery(first, credential:, challenge:, name: "Phone")

    credential, challenge = passkey_registration_for(user.reload)

    assert_no_difference "Passkey.count" do
      assert_nil user.redeem_passkey_recovery(second, credential:, challenge:, name: "Tablet")
    end
  end

  test "a recovery token that expired during the ceremony adds nothing" do
    user = users(:daniel)
    session = user.sessions.create!
    token = user.generate_token_for(:passkey_recovery)

    travel 12.minutes
    credential, challenge = passkey_registration_for(user)
    travel 4.minutes

    assert_no_difference "Passkey.count" do
      assert_nil user.redeem_passkey_recovery(token, credential:, challenge:, name: "Phone")
    end
    assert Session.exists?(session.id)
  end

  test "a rejected ceremony leaves the recovery token and the sessions alone" do
    user = users(:daniel)
    session = user.sessions.create!
    token = user.generate_token_for(:passkey_recovery)
    credential, challenge = passkey_registration_for(user, user_verified: false)

    assert_nil user.redeem_passkey_recovery(token, credential:, challenge:, name: "Phone")

    assert_equal user, User.find_by_token_for(:passkey_recovery, token)
    assert Session.exists?(session.id)
  end

  test "removing a passkey ends every session except the one kept" do
    user = users(:daniel)
    passkey = register_passkey_for(user)
    kept, other = 2.times.map { user.sessions.create! }

    assert_difference -> { user.reload.passkey_generation } => 1 do
      user.remove_passkey passkey, keep_session: kept
    end

    assert_not Passkey.exists?(passkey.id)
    assert Session.exists?(kept.id)
    assert_not Session.exists?(other.id)
  end

  test "adding a passkey emails the owner" do
    user = users(:daniel)

    freeze_time
    assert_enqueued_email_with PasskeysMailer, :added, args: [ user, { name: "Laptop", at: Time.current, through_recovery: false } ] do
      register_passkey_for user, name: "Laptop"
    end
  end

  test "adding a passkey through a recovery link says so in the mail to the owner" do
    user = users(:daniel)
    token = user.generate_token_for(:passkey_recovery)
    credential, challenge = passkey_registration_for(user)

    freeze_time
    assert_enqueued_email_with PasskeysMailer, :added, args: [ user, { name: "Phone", at: Time.current, through_recovery: true } ] do
      user.redeem_passkey_recovery(token, credential:, challenge:, name: "Phone")
    end
  end

  test "a rejected registration emails nobody" do
    user = users(:daniel)
    credential, challenge = passkey_registration_for(user, user_verified: false)

    assert_no_enqueued_emails do
      user.register_passkey(credential:, challenge:, name: "Laptop", session: sessions(:daniel_session))
    end
  end

  test "removing a passkey emails the owner its name" do
    user = users(:daniel)
    passkey = register_passkey_for(user, name: "Laptop")

    freeze_time
    assert_enqueued_email_with PasskeysMailer, :removed, args: [ user, { name: "Laptop", at: Time.current } ] do
      user.remove_passkey passkey, keep_session: nil
    end
  end

  test "a passkey another request already removed is not removed again" do
    user = users(:daniel)
    passkey = register_passkey_for(user, name: "Laptop")
    Passkey.find(passkey.id).then { user.remove_passkey it, keep_session: nil }

    assert_no_enqueued_emails do
      assert_no_changes -> { [ user.reload.passkey_generation, PaperTrail::Version.count ] } do
        assert_raises(ActiveRecord::RecordNotFound) { user.remove_passkey passkey, keep_session: nil }
      end
    end
  end

  test "a removal whose session was ended meanwhile removes nothing" do
    user = users(:daniel)
    passkey = register_passkey_for(user, name: "Laptop")
    session = user.sessions.create!
    Session.where(id: session.id).delete_all

    assert_no_enqueued_emails do
      assert_no_difference -> { user.passkeys.count } do
        assert_raises(ActiveRecord::RecordNotFound) { user.remove_passkey passkey, keep_session: session }
      end
    end
  end

  test "the recovery mail is queued with the user and no token" do
    user = users(:daniel)

    assert_enqueued_email_with PasskeysMailer, :recovery, args: [ user ] do
      user.send_passkey_recovery
    end
  end

  test "a second recovery mail goes out only after 5 minutes" do
    user = users(:daniel)
    user.send_passkey_recovery

    travel 5.minutes - 1.second
    assert_no_enqueued_emails { user.send_passkey_recovery }

    travel 2.seconds
    assert_enqueued_emails(1) { user.send_passkey_recovery }
  end

  test "a recovery mail that could not be queued does not use up the 5 minutes" do
    user = users(:daniel)
    ActiveJob::Base.queue_adapter.stubs(:enqueue).raises(SolidQueue::Job::EnqueueError)
    assert_raises(SolidQueue::Job::EnqueueError) { user.send_passkey_recovery }
    ActiveJob::Base.queue_adapter.unstub(:enqueue)

    assert_enqueued_emails(1) { user.send_passkey_recovery }
  end

  test "a recovery mail goes out at once after a passkey was added" do
    user = users(:daniel)
    user.send_passkey_recovery
    travel 1.minute
    register_passkey_for user

    assert_enqueued_email_with PasskeysMailer, :recovery, args: [ user ] do
      user.send_passkey_recovery
    end
  end
end
