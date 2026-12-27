# For mail that does no harm when it arrives twice.
class RepeatableMailDeliveryJob < MailDeliveryJob
  # A connection lost here may have been lost after the server accepted the message.
  UNCONFIRMED_ERRORS = [
    EOFError, Errno::ECONNABORTED, Errno::ECONNRESET, Errno::EPIPE, Errno::ETIMEDOUT,
    Net::ReadTimeout, Net::WriteTimeout, OpenSSL::SSL::SSLError
  ].freeze

  # Active Job counts attempts per retry_on, so one list keeps the total at five.
  retry_on(*UNSENT_ERRORS, *UNCONFIRMED_ERRORS, wait: :polynomially_longer, attempts: 5)
end
