# Passkey state that belongs to one browser, kept in the encrypted Rails session cookie: the
# challenge of a ceremony in progress, and the mark a passkey check leaves behind. The signed
# session_id cookie cannot carry either, because a copy of it in another browser would then
# inherit the check.
module PasskeyCeremony
  extend ActiveSupport::Concern

  FRESH_CHECK_LIFETIME = 5.minutes
  NOT_SAVED_ALERT = "The passkey was not saved. If this device kept one, adding it again replaces it."

  included do
    helper_method :fresh_passkey_check?
  end

  private
    def issue_passkey_challenge(kind, challenge)
      session[passkey_challenge_key(kind)] = challenge.to_session
    end

    def take_passkey_challenge(kind)
      Passkey::Challenge.from_session session.delete(passkey_challenge_key(kind))
    end

    def passkey_challenge_key(kind)
      "passkey_#{kind}_challenge"
    end

    # Names the session, so the mark ends with it and is never carried into the next one.
    def record_passkey_check
      session[:passkey_check] = { "session_id" => Current.session.id, "at" => Time.current.iso8601 }
    end

    # The check ends with the owner's last passkey: the next one is added through the emailed
    # link, as the warning before that removal says. The mark cannot be deleted instead, because
    # an earlier copy of the cookie still carries it.
    def fresh_passkey_check?
      mark = session[:passkey_check]

      mark.present? && mark["session_id"] == Current.session.id &&
        Time.iso8601(mark["at"]).after?(FRESH_CHECK_LIFETIME.ago) && Current.user.passkeys.exists?
    end
end
