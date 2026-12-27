class Passkey < ApplicationRecord
  NAME_LIMIT = 50
  DEFAULT_NAME = "Passkey"

  belongs_to :user

  has_paper_trail on: %i[ create destroy ],
    skip: %i[ aaguid backed_up backup_eligible created_at external_id last_used_at public_key sign_count transports updated_at ]

  enum :added_via, %w[ settings recovery ].index_by(&:itself)

  normalizes :name, with: -> { it.squish }

  validates :name, presence: true, length: { maximum: NAME_LIMIT }

  after_create -> { user.void_passkey_ceremonies }
  after_destroy -> { user.void_passkey_ceremonies }

  class << self
    def assertion_options
      WebAuthn::Credential.options_for_get user_verification: "required"
    end

    # The gem hands over the id as the browser sent it and checks it only in verify, which comes
    # after the passkey is looked up by that id. Decoding it here rejects one that is no string.
    def read_assertion(credential)
      reading_credential do
        WebAuthn::Credential.from_get(JSON.parse(credential)).tap { WebAuthn.standard_encoder.decode it.id }
      end
    end

    def verified_attributes(credential, challenge)
      reading_credential do
        attestation = WebAuthn::Credential.from_create(JSON.parse(credential))
        attestation.verify challenge.value, user_verification: true

        {
          aaguid: attestation.response.aaguid,
          backed_up: attestation.backed_up?,
          backup_eligible: attestation.backup_eligible?,
          external_id: attestation.id,
          public_key: attestation.public_key,
          sign_count: attestation.sign_count,
          transports: attestation.response.transports&.join(",")
        }
      end
    end

    # The authenticator has already saved the credential by the time a name arrives, so a
    # registration never fails on it.
    def name_from(text)
      text.to_s.squish.first(NAME_LIMIT).presence || DEFAULT_NAME
    end

    # Credentials arrive from signed-out strangers, so one that cannot be read or verified is a
    # rejection, not an error report. Malformed bytes surface from the gem and its decoders as
    # many classes besides WebAuthn::Error (IOError, NoMethodError, CBOR::MalformedFormatError),
    # so the block holds nothing but the parse, the gem's calls and reads of the fields the gem
    # passes on unchecked. The log line is how a failing sign-in gets diagnosed.
    def reading_credential
      yield
    rescue StandardError => error
      logger.info "Passkey credential rejected: #{error.class}"
      nil
    end
  end

  # A synced passkey never counts its uses, so the sign count cannot stop a replay. Accepting a
  # challenge only when it was issued after the last use does, and the row lock makes two
  # requests carrying the same assertion take turns. The block runs inside that lock, so what it
  # writes commits with the use: a removal of this passkey either comes first and refuses the
  # use, or comes after and finds what the block wrote.
  def accept(assertion, challenge)
    with_lock do
      next false unless challenge.issued_after?(last_used_at) && verified?(assertion, challenge)

      update! backed_up: assertion.backed_up?, last_used_at: Time.current, sign_count: assertion.sign_count
      yield if block_given?
      true
    end
  end

  def synced?
    backed_up?
  end

  private
    def verified?(assertion, challenge)
      self.class.reading_credential do
        assertion.verify challenge.value, public_key:, sign_count:, user_verification: true
      end
    end
end
