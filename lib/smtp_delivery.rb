# Net::SMTP says QUIT after every message, and raises when that goodbye fails, in place of any
# earlier error. The answer to the message itself is what tells whether to send it again, so an
# accepted message counts as sent and a refused one raises its refusal.
class SmtpDelivery < Mail::SMTP
  def deliver!(mail)
    accepted = false
    refusal = nil

    start_smtp_session do |smtp|
      Mail::SMTPConnection.new(connection: smtp).deliver! mail
      accepted = true
    rescue StandardError => refusal
      raise
    end
  rescue StandardError => error
    raise refusal || error unless accepted
  end
end
