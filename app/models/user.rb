class User < ApplicationRecord
  PASSWORD_MINIMUM_LENGTH = 12
  PASSKEY_RECOVERY_LINK_LIFETIME = 15.minutes
  PASSKEY_RECOVERY_MAIL_INTERVAL = 5.minutes

  has_secure_password
  has_many :sessions, dependent: :destroy
  has_many :api_tokens, dependent: :destroy
  has_many :passkeys, dependent: :destroy

  attribute :webauthn_id, default: -> { WebAuthn.generate_user_handle }

  validates :password, length: { minimum: PASSWORD_MINIMUM_LENGTH }, allow_nil: true

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  generates_token_for :passkey_recovery, expires_in: PASSKEY_RECOVERY_LINK_LIFETIME do
    passkey_generation
  end

  # The passkey is looked up among the passkeys of the user its handle names, never among all
  # of them: the gem does not tie the handle in a response to an account. A session is started
  # in the block, which Passkey#accept runs before the use commits.
  def self.authenticate_by_passkey(credential:, challenge:)
    return unless challenge&.live?

    assertion = Passkey.read_assertion(credential)
    user = find_by(webauthn_id: assertion.user_handle) if assertion&.user_handle
    passkey = Passkey.find_by(user_id: user.id, external_id: assertion.id) if user

    user if passkey&.accept(assertion, challenge) { yield user if block_given? }
  end

  def confirm_with_passkey(credential:, challenge:)
    self.class.authenticate_by_passkey(credential:, challenge:)&.id == id
  end

  def passkey_registration_options
    WebAuthn::Credential.options_for_create(
      user: { id: webauthn_id, name: email_address },
      exclude: passkeys.pluck(:external_id),
      authenticator_selection: { resident_key: "required", user_verification: "required" }
    )
  end

  # The challenge must have been issued to the session that answers it: only a session with a
  # fresh passkey check is given one. That session must still be there when the passkey is
  # saved, so a sign-out that came while this request waited refuses it.
  def register_passkey(credential:, challenge:, name:, session:)
    return unless challenge&.issued_to?(session)

    add_passkey(credential:, challenge:, name:, added_via: :settings) { sessions.exists? session.id }
  end

  # The link never signs anyone in: it adds one passkey and ends every session, so whoever
  # redeems it still has to sign in with the new passkey.
  def redeem_passkey_recovery(token, credential:, challenge:, name:)
    add_passkey credential:, challenge:, name:, added_via: :recovery do
      next false unless self.class.find_by_token_for(:passkey_recovery, token) == self

      sessions.destroy_all
    end
  end

  # The lock reloads the passkey, so a second request for one already removed raises instead
  # of recording and announcing the removal again. It reloads the session to keep as well: a
  # removal or a redeemed link that ended that session while this request waited refuses it.
  def remove_passkey(passkey, keep_session:)
    passkey.with_lock do
      keep_session&.lock!
      passkey.destroy!
      sessions.where.not(id: keep_session).destroy_all
    end

    PasskeysMailer.removed(self, name: passkey.name, at: Time.current).deliver_later
  end

  # One mail per interval whoever asks, because the request is open to strangers. A link sent
  # inside the interval is still good, and adding or removing a passkey restarts the interval.
  # The mail is queued inside the lock, so one that cannot be queued leaves the interval unused.
  def send_passkey_recovery
    with_lock do
      next if passkey_recovery_sent_at&.after?(PASSKEY_RECOVERY_MAIL_INTERVAL.ago)

      update_columns passkey_recovery_sent_at: Time.current
      PasskeysMailer.recovery(self).deliver_later
    end
  end

  # Voids the recovery links and registration challenges already issued, and lets the next
  # recovery mail go out at once.
  def void_passkey_ceremonies
    self.class.where(id:).update_all "passkey_generation = passkey_generation + 1, passkey_recovery_sent_at = NULL"
  end

  private
    def add_passkey(credential:, challenge:, name:, added_via:)
      return unless challenge&.live?

      attestation = Passkey.verified_attestation(credential, challenge) or return

      passkey = with_lock do
        next unless challenge.passkey_generation == passkey_generation
        next if block_given? && !yield

        passkeys.create! Passkey.attributes_from(attestation, name:).merge(added_via:)
      end

      passkey&.tap do
        PasskeysMailer.added(self, name: it.name, at: it.created_at, through_recovery: it.recovery?).deliver_later
      end
    end
end
