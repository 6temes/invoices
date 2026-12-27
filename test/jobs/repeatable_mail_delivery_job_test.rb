require "test_helper"

class RepeatableMailDeliveryJobTest < ActionMailer::TestCase
  setup do
    @user = users(:daniel)
  end

  [
    EOFError, Errno::ECONNABORTED, Errno::ECONNRESET, Errno::EPIPE, Errno::ETIMEDOUT, Net::OpenTimeout,
    Net::ReadTimeout, Net::SMTPServerBusy, Net::WriteTimeout, OpenSSL::SSL::SSLError
  ].each do |error|
    test "#{error} is retried for the passkey recovery mail" do
      server.raises(error.new("connection lost")).then.returns(true)

      perform_enqueued_jobs { PasskeysMailer.recovery(@user).deliver_later }

      assert_performed_jobs 2, only: RepeatableMailDeliveryJob
    end
  end

  test "a refused recipient fails at once" do
    server.raises(Net::SMTPFatalError.new("550 no such user"))

    PasskeysMailer.recovery(@user).deliver_later

    assert_raises(Net::SMTPFatalError) { perform_enqueued_jobs }

    assert_performed_jobs 1
  end

  test "different errors share one budget of attempts" do
    server.raises(Net::OpenTimeout).then.raises(Net::ReadTimeout).then.raises(Net::OpenTimeout)
      .then.raises(Net::ReadTimeout).then.raises(Net::OpenTimeout).then.returns(true)

    PasskeysMailer.recovery(@user).deliver_later

    assert_raises(Net::OpenTimeout) { perform_enqueued_jobs while enqueued_jobs.any? }

    assert_performed_jobs 5
  end

  private
    def server = Mail::TestMailer.any_instance.stubs(:deliver!)
end
