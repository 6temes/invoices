# For mail that does no harm when it arrives twice.
class RepeatableMailDeliveryJob < MailDeliveryJob
  # The connection may have been lost after the server accepted the message. Active Job counts
  # attempts per retry_on, so one list keeps the total at five.
  retry_on(*UNSENT_ERRORS, *SmtpDelivery::LOST_CONNECTION_ERRORS, wait: :polynomially_longer, attempts: 5)
end
