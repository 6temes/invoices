require "test_helper"

class RailsSemanticLoggerTest < ActionDispatch::IntegrationTest
  test "logs unpermitted parameters without the request" do
    RailsInformant.stubs(:initialized?).returns(true)
    RailsInformant.stubs(:api_token).returns("test-token")
    RailsInformant::ErrorRecorder.record RuntimeError.new("server failure")
    logger = SemanticLogger::Test::CaptureLogEvents.new
    RailsInformant::Api::ErrorsController.stubs(:logger).returns(logger)

    patch "/informant/api/v1/errors/#{RailsInformant::ErrorGroup.sole.id}", params: { notes: "Seen" }, headers: { "Authorization" => "Bearer test-token" }

    assert_response :success
    log = logger.events.find { it.message.start_with?("Unpermitted parameter") }
    assert_equal %w[id], log.payload[:unpermitted_keys]
    assert_equal "RailsInformant::Api::ErrorsController", log.payload[:context][:controller]
    assert_not log.payload[:context].key?(:request)
    assert_nothing_raised { log.payload.to_json }
  end
end
