class MailDeliveryJob < ActionMailer::MailDeliveryJob
  # The server has not accepted the message when one of these is raised, so a retry does not send
  # it twice. That relies on SmtpDelivery, which raises nothing once the message is accepted.
  # Authentication is here because Gmail's temporary 454 refusal raises the same class as a wrong
  # password, and SMTPUnknownError because a 4xx reply to DATA raises it.
  UNSENT_ERRORS = [
    Errno::ECONNREFUSED, Errno::EHOSTUNREACH, Errno::ENETUNREACH, Net::OpenTimeout, SocketError,
    Net::SMTPAuthenticationError, Net::SMTPServerBusy, Net::SMTPUnknownError, SmtpDelivery::NotConnectedError
  ].freeze

  # Five attempts take about six minutes. The last error is raised, not swallowed, so it is
  # reported and the job stays among the failed ones, where it can be run again.
  retry_on(*UNSENT_ERRORS, wait: :polynomially_longer, attempts: 5)
end
