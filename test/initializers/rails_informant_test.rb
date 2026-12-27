require "test_helper"

class RailsInformantTest < ActiveSupport::TestCase
  test "a captured request URL leaves out the link token" do
    env = Rack::MockRequest.env_for("https://example.com/credit/abc%2D%2Ddef?locale=ja")

    url = RailsInformant::ContextBuilder.build_request_context(env)[:url]

    assert_equal "https://example.com/credit/[FILTERED]?locale=ja", url
  end

  test "a captured Referer leaves out the token of the page that posted the form" do
    env = Rack::MockRequest.env_for("https://example.com/pay/abc--def", method: "POST", "HTTP_REFERER" => "https://example.com/pay/abc--def")

    headers = RailsInformant::ContextBuilder.build_request_context(env)[:headers]

    assert_equal "https://example.com/pay/[FILTERED]", headers["Referer"]
  end

  test "an error raised under rails runner is not recorded" do
    RailsInformant.stubs(:initialized?).returns(true)
    RailsInformant.stubs(:runner_mode?).returns(true)

    assert_no_difference -> { RailsInformant::ErrorGroup.count } do
      RailsInformant::ErrorRecorder.record RuntimeError.new("runner failure")
    end
  end

  test "the same error outside rails runner is recorded" do
    RailsInformant.stubs(:initialized?).returns(true)

    assert_difference -> { RailsInformant::ErrorGroup.count } do
      RailsInformant::ErrorRecorder.record RuntimeError.new("server failure")
    end
  end

  test "breadcrumbs leave out the token in a request path and a redirect" do
    buffer = RailsInformant::BreadcrumbBuffer.new
    buffer.record category: "process_action.action_controller", message: "process_action", metadata: { path: "/passkey_recoveries/abc--def/challenge" }
    buffer.record category: "redirect_to.action_controller", message: "redirect_to", metadata: { location: "https://checkout.stripe.com/c/pay/cs_test_a1b2" }

    paths = buffer.flush.map { it[:metadata].values_at(:path, :location).compact.sole }
    assert_equal [ "/passkey_recoveries/[FILTERED]/challenge", "https://checkout.stripe.com/c/pay/[FILTERED]" ], paths
  end

  test "a browser error on a passkey recovery page is stored without the recovery token" do
    RailsInformant.stubs(:initialized?).returns(true)
    page = "https://example.com/passkey_recoveries/abc--def"
    app_frame = "    at https://example.com/assets/application-abc1234.js:2:3"
    page_frame = "    at #{page}:1:5"
    context = RailsInformant::BrowserReport::Context.new(rendered_at: Time.current, request_id: nil, revision: nil, user_context: nil)

    [ "#{app_frame}\n#{page_frame}", page_frame ].each do |stack|
      report = { "breadcrumbs" => [ { "category" => "turbo.visit", "message" => "/passkey_recoveries/abc--def" } ],
        "kind" => "error", "message" => "Cannot load? #{page}", "name" => "TypeError", "stack" => stack, "url" => page }
      RailsInformant::ErrorRecorder.record_browser report, context:, base_url: "https://example.com", remote_ip: "192.0.2.1", user_agent: "Test"
    end

    stored = RailsInformant::ErrorGroup.includes(:occurrences).map { [ it.attributes, *it.occurrences.map(&:attributes) ] }
    assert_equal 2, stored.size
    assert_no_match "abc--def", stored.to_json
  end
end
