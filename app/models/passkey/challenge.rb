# One issued challenge, as the browser's session cookie holds it between the options request and
# the form that answers it.
class Passkey::Challenge < Data.define(:value, :issued_at, :passkey_generation, :session_id)
  # One minute past the timeout the browser is given, so a prompt answered at the last moment still counts.
  LIFETIME = WebAuthn.configuration.credential_options_timeout.to_f.seconds / 1000 + 1.minute

  class << self
    def for_assertion(options)
      issue options
    end

    # Names the passkey generation, so adding or removing any passkey voids the challenge, and the
    # session it was issued to when there is one.
    def for_registration(options, user:, session: nil)
      issue options, passkey_generation: user.passkey_generation, session_id: session&.id
    end

    def from_session(entry)
      new(**entry.symbolize_keys, issued_at: Time.iso8601(entry["issued_at"])) if entry
    end

    private
      # Cut to the precision of a datetime column, which issued_after? compares against.
      def issue(options, **)
        new(value: options.challenge, issued_at: Time.current.floor(6), **)
      end
  end

  def initialize(value:, issued_at:, passkey_generation: nil, session_id: nil)
    super
  end

  def to_session
    to_h.merge(issued_at: issued_at.iso8601(6)).compact.stringify_keys
  end

  def live?
    issued_at.after? LIFETIME.ago
  end

  def issued_after?(time)
    time.nil? || issued_at.after?(time)
  end

  def issued_to?(session)
    session_id == session.id
  end
end
