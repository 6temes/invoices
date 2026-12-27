# Net::SMTP says QUIT after the server has accepted the message, and raises when that goodbye
# fails. A retry would then send the message again, so an accepted message counts as sent.
class SmtpDelivery < Mail::SMTP
  def deliver!(mail)
    accepted = false

    start_smtp_session do |smtp|
      Mail::SMTPConnection.new(connection: smtp).deliver! mail
      accepted = true
    end
  rescue StandardError
    raise unless accepted
  end
end
