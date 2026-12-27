require "test_helper"

class MailDeliveryJobTest < ActionMailer::TestCase
  setup do
    @invoice = invoices(:sakura_january)
  end

  test "a mail the server could not take is sent once by a later attempt and leaves the invoice as it was" do
    server.raises(Net::OpenTimeout).then.raises(Net::SMTPServerBusy.new("421 try again later")).then.returns(true)

    assert_no_changes -> { @invoice.reload.attributes } do
      perform_enqueued_jobs { InvoiceMailer.send_reminder(@invoice).deliver_later }
    end

    assert_performed_jobs 3
    assert_no_enqueued_jobs
  end

  [
    Errno::ECONNREFUSED, Errno::EHOSTUNREACH, Errno::ENETUNREACH, Net::OpenTimeout, Net::SMTPAuthenticationError,
    Net::SMTPServerBusy, Net::SMTPUnknownError, Socket::ResolutionError
  ].each do |error|
    test "#{error} is retried" do
      server.raises(error.new("not sent"))
      InvoiceMailer.send_reminder(@invoice).deliver_later

      perform_enqueued_jobs

      assert_enqueued_with job: MailDeliveryJob
    end
  end

  [ EOFError, Errno::ECONNRESET, Net::ReadTimeout, OpenSSL::SSL::SSLError ].each do |error|
    test "#{error} fails a client's mail at once, because the server may have accepted it" do
      server.raises(error.new("connection lost"))
      InvoiceMailer.send_reminder(@invoice).deliver_later

      assert_raises(error) { perform_enqueued_jobs }

      assert_performed_jobs 1
      assert_no_enqueued_jobs
    end
  end

  test "the last attempt raises, within minutes of the first" do
    server.raises(Net::OpenTimeout)

    freeze_time do
      InvoiceMailer.send_reminder(@invoice).deliver_later

      assert_raises(Net::OpenTimeout) { perform_enqueued_jobs while enqueued_jobs.any? }

      assert_performed_jobs 5
      assert_operator performed_jobs.filter_map { it[:at] }.sum { it - Time.current.to_f }, :<, 10.minutes
    end
  end

  private
    def server = Mail::TestMailer.any_instance.stubs(:deliver!)
end
