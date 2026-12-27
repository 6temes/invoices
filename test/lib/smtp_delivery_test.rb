require "test_helper"

class SmtpDeliveryTest < ActiveSupport::TestCase
  test "a message the server accepted counts as sent when the goodbye is refused" do
    assert_equal 1, deliver_to_server(quit: "421 shutting down")
  end

  test "a message the server accepted counts as sent when the connection drops at the goodbye" do
    assert_equal 1, deliver_to_server(quit: nil)
  end

  test "a message the server refused raises" do
    assert_raises(Net::SMTPServerBusy) { deliver_to_server message: "451 try again later" }
  end

  test "a refusal is still raised when the server hangs up after it" do
    error = assert_raises(Net::SMTPServerBusy) { deliver_to_server message: "421 try again later", quit: nil }

    assert_match "421", error.message
  end

  private
    # Delivers one mail as the app's :smtp method and returns how many messages arrived.
    def deliver_to_server(message: "250 accepted", quit: "221 bye")
      arrived = 0
      server = TCPServer.new("127.0.0.1", 0)
      thread = Thread.new do
        client = server.accept
        client.write "220 ready\r\n"
        while line = client.gets
          case line
          when /\ADATA/
            client.write "354 go ahead\r\n"
            nil until client.gets == ".\r\n"
            arrived += 1
            client.write "#{message}\r\n"
          when /\AQUIT/
            client.write "#{quit}\r\n" if quit
            break
          else client.write "250 ok\r\n"
          end
        end
      ensure
        client&.close
      end

      mail = Mail.new(from: "from@example.com", to: "to@example.com", subject: "Hello", body: "Hello")
      ActionMailer::Base.wrap_delivery_behavior mail, :smtp, address: "127.0.0.1", port: server.addr[1]
      mail.deliver
      thread.join
      arrived
    ensure
      server.close
    end
end
