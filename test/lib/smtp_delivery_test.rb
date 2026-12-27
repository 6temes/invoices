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

  test "a connection lost before the login ends says that nothing was sent" do
    error = assert_raises(SmtpDelivery::NotConnectedError) { deliver_to_server greeting: nil }

    assert_kind_of EOFError, error.cause
  end

  test "a connection lost while the server takes the message raises the loss itself" do
    assert_raises(EOFError) { deliver_to_server message: nil }
  end

  test "a refused connection raises as it is" do
    port = TCPServer.open("127.0.0.1", 0) { it.addr[1] }

    assert_raises(Errno::ECONNREFUSED) { deliver port }
  end

  private
    # Delivers one mail as the app's :smtp method and returns how many messages arrived.
    def deliver_to_server(greeting: "220 ready", message: "250 accepted", quit: "221 bye")
      arrived = 0
      server = TCPServer.new("127.0.0.1", 0)
      thread = Thread.new do
        client = server.accept
        next unless greeting
        client.write "#{greeting}\r\n"
        while line = client.gets
          case line
          when /\ADATA/
            client.write "354 go ahead\r\n"
            nil until client.gets == ".\r\n"
            arrived += 1
            break unless message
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

      deliver server.addr[1]
      thread.join
      arrived
    ensure
      server.close
    end

    def deliver(port)
      mail = Mail.new(from: "from@example.com", to: "to@example.com", subject: "Hello", body: "Hello")
      ActionMailer::Base.wrap_delivery_behavior mail, :smtp, address: "127.0.0.1", port: port
      mail.deliver
    end
end
