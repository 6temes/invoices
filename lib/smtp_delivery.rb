# Net::SMTP says QUIT after every message, and raises when that goodbye fails, in place of any
# earlier error. The answer to the message itself is what tells whether to send it again, so an
# accepted message counts as sent and a refused one raises its refusal.
class SmtpDelivery < Mail::SMTP
  LOST_CONNECTION_ERRORS = [
    EOFError, Errno::ECONNABORTED, Errno::ECONNRESET, Errno::EPIPE, Errno::ETIMEDOUT,
    Net::ReadTimeout, Net::WriteTimeout, OpenSSL::SSL::SSLError
  ].freeze

  # The connection was lost during the greeting or login, so the server never saw the message.
  class NotConnectedError < StandardError; end

  def deliver!(mail)
    connected = accepted = false
    refusal = nil

    start_smtp_session do |smtp|
      connected = true
      Mail::SMTPConnection.new(connection: smtp).deliver! mail
      accepted = true
    rescue StandardError => refusal
      raise
    end
  rescue *LOST_CONNECTION_ERRORS => error
    raise NotConnectedError, "#{error.class}: #{error.message}" unless connected
    raise refusal || error unless accepted
  rescue StandardError => error
    raise refusal || error unless accepted
  end
end
