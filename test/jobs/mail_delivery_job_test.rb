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
    Net::SMTPServerBusy, Net::SMTPUnknownError, SmtpDelivery::NotConnectedError, Socket::ResolutionError
  ].each do |error|
    test "#{error} is retried" do
      server.raises(error.new("not sent"))
      InvoiceMailer.send_reminder(@invoice).deliver_later

      perform_enqueued_jobs

      assert_enqueued_with job: MailDeliveryJob
    end
  end

  SmtpDelivery::LOST_CONNECTION_ERRORS.each do |error|
    test "#{error} fails a client's mail at once, because the server may have accepted it" do
      server.raises(error.new("connection lost"))
      InvoiceMailer.send_reminder(@invoice).deliver_later

      assert_raises(error) { perform_enqueued_jobs }

      assert_performed_jobs 1
      assert_no_enqueued_jobs
    end
  end

  test "a reminder waiting for its retry is dropped once the invoice is paid" do
    server.raises(Net::OpenTimeout)
    InvoiceMailer.send_reminder(@invoice).deliver_later
    perform_enqueued_jobs
    assert_enqueued_jobs 1, only: MailDeliveryJob

    pay @invoice
    Mail::TestMailer.any_instance.expects(:deliver!).never
    perform_enqueued_jobs

    assert_no_enqueued_jobs
  end

  test "a partial payment notice waiting for its retry is dropped once the invoice is paid" do
    attach_deliverables @invoice
    server.raises(Net::OpenTimeout)
    @invoice.notice_partial_payment transfer(received: 100_000)
    perform_enqueued_jobs
    assert_enqueued_jobs 1, only: MailDeliveryJob

    pay @invoice
    Mail::TestMailer.any_instance.expects(:deliver!).never
    perform_enqueued_jobs

    assert_no_enqueued_jobs
  end

  test "a transfer notice waiting for its retry gives way to the notice of a later transfer" do
    attach_deliverables @invoice
    server.raises(Net::OpenTimeout)
    @invoice.notice_partial_payment transfer(received: 100_000)
    perform_enqueued_jobs
    @invoice.notice_partial_payment transfer(received: 200_000)
    assert_enqueued_jobs 2, only: MailDeliveryJob

    assert_includes only_delivered_text, "200,000"
  end

  test "a credit notice waiting for its retry gives way to the notice of a later draw" do
    server.raises(Net::OpenTimeout)
    draw 20_000
    perform_enqueued_jobs
    draw 30_000
    assert_enqueued_jobs 2, only: MailDeliveryJob

    assert_includes only_delivered_text, "30,000"
  end

  test "a spare credit notice waiting for its retry gives way to the notice of a later amount" do
    server.raises(Net::OpenTimeout)
    notify_credit 20_000
    perform_enqueued_jobs
    notify_credit 30_000
    assert_enqueued_jobs 2

    assert_includes only_delivered_text, "30,000"
  end

  test "the last attempt raises, within minutes of the first" do
    server.raises(Net::OpenTimeout)

    freeze_time do
      InvoiceMailer.send_reminder(@invoice).deliver_later

      assert_raises(Net::OpenTimeout) { perform_enqueued_jobs while enqueued_jobs.any? }

      assert_performed_jobs 5
      assert_includes 6.minutes..8.minutes, performed_jobs.filter_map { it[:at] }.sum { it - Time.current.to_f }
    end
  end

  private
    def server = Mail::TestMailer.any_instance.stubs(:deliver!)

    def transfer(received:)
      Invoice::PendingPayment.new(amount_received: received, amount_remaining: @invoice.total - received,
        instructions_url: "https://payments.stripe.com/bank_transfers/instructions/test_example",
        bank_details: { bank_name: "Example Bank", branch_name: "Sample Branch", account_type: "futsu",
                        account_number: "1234567", account_holder_name: "Example Consulting" })
    end

    def draw(amount)
      @invoice.update_columns paid_amount: @invoice.paid_amount + amount
      InvoiceMailer.send_partial_payment(@invoice, { amount_received: amount, amount_remaining: @invoice.amount_due }).deliver_later
    end

    def notify_credit(amount)
      @invoice.client.update_columns credit_notified_amount: amount
      InvoiceMailer.send_credit_notice(@invoice.client, amount).deliver_later
    end

    def only_delivered_text
      Mail::TestMailer.any_instance.unstub(:deliver!)
      perform_enqueued_jobs
      ActionMailer::Base.deliveries.sole.text_part.decoded
    end

    def pay(invoice) = invoice.update_columns(status: "paid", paid_on: Date.current)
end
