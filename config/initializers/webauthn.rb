# The origin and the relying party ID come from the mailer's URL options, never from the request:
# the app sits behind a proxy, where a request-derived origin would depend on forwarded headers.
url_options = Rails.application.config.action_mailer.default_url_options

WebAuthn.configure do |config|
  config.allowed_origins = [
    "#{url_options.fetch(:protocol, "http")}://#{[ url_options.fetch(:host), url_options[:port] ].compact.join(":")}"
  ]
  # Set explicitly: the gem derives the ID from the origin when it verifies a response, but puts
  # no derived value into the request options it builds.
  config.rp_id = url_options.fetch(:host)
  config.rp_name = "Invoices"
end
