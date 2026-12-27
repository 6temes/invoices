require "test_helper"

class WebauthnTest < ActiveSupport::TestCase
  test "the one allowed origin and the relying party ID come from the mailer URL options" do
    mailer_root_url = Rails.application.routes.url_helpers.root_url(**ActionMailer::Base.default_url_options)

    assert_equal [ mailer_root_url.chomp("/") ], WebAuthn.configuration.allowed_origins
    assert_equal URI(mailer_root_url).host, WebAuthn.configuration.rp_id
  end
end
