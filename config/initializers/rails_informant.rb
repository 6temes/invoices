RailsInformant.configure do |config|
  # Error capture — disable in development/test by default
  config.capture_errors = !Rails.env.local?

  # The operator running `rails runner` reads its exception on their own terminal. The gem
  # captures runner errors by default because elsewhere runner backs cron; here it does not,
  # as the recurring work in config/recurring.yml goes through Solid Queue.
  config.capture_runner_errors = false

  # User Context
  # RailsInformant captures user context set via RailsInformant::Current.user_context.
  # It also auto-detects Current.user or Warden user and captures their ID and email.
  # Be mindful of PII (email, name, IP) in user context — this data is stored
  # in the error monitoring database. For GDPR compliance, only include
  # identifiers needed for debugging (e.g., user ID) rather than personal data.
  #
  # To filter sensitive fields, add them to filter_parameters:
  #   config.filter_parameters += [:email, :ip]
  #
  # Or override what is captured by setting user context explicitly:
  #   RailsInformant::Current.user_context = { id: current_user.id }

  # Authentication token (required for MCP server access)
  config.api_token = Rails.application.credentials.dig(:rails_informant, :api_token)

  # Slack webhook URL for error notifications
  config.slack_webhook_url = Rails.application.credentials.dig(:rails_informant, :slack_webhook_url)

  # Webhook URL for generic HTTP notifications
  # config.webhook_url = "https://example.com/webhooks/errors"

  # Devin AI — autonomous error fixing (requires MCP server + playbook)
  # config.devin_api_key = Rails.application.credentials.dig(:rails_informant, :devin_api_key)
  # config.devin_playbook_id = "your-playbook-id"

  # Auto-purge resolved errors after N days (nil = keep forever)
  # config.retention_days = 30
  config.capture_browser_errors = true
  # The sign-in, password-reset and passkey-recovery pages share the application layout, so
  # without this anyone who loads one of them could post reports
  config.browser_require_user = true
  # No inline scripts of our own, so a frame on the page URL is an injected script
  config.browser_inline_scripts = false
end

# Error capture records the request URL, the request headers and each request
# path in its breadcrumbs. A form posted from a link page sends that link as its Referer.
# A browser report's stack frames name the page URL when a script runs inline on it,
# and its message can quote that URL anywhere in its text, so each word is filtered on its own.
module RailsInformantUrlWithoutToken
  def filtered_url(url) = RequestPathFilter.filter(super)

  private
    def extract_headers(request)
      super.tap { it["Referer"] &&= RequestPathFilter.filter(it["Referer"]) }
    end
end

module RailsInformantBreadcrumbWithoutToken
  def record(metadata: {}, **)
    super(metadata: metadata.merge(metadata.slice(:path, :location).transform_values { RequestPathFilter.filter(it) }), **)
  end
end

module RailsInformantBrowserReportWithoutToken
  def message = filter_words(super)

  private
    def backtrace = super.map { filter_words(it) }

    def filter_words(text) = text.gsub(/\S+/) { RequestPathFilter.filter(it) }

    def first_backtrace_line = super&.then { filter_words(it) }
end

RailsInformant::ContextBuilder.singleton_class.prepend RailsInformantUrlWithoutToken
RailsInformant::BreadcrumbBuffer.prepend RailsInformantBreadcrumbWithoutToken
RailsInformant::BrowserReport.prepend RailsInformantBrowserReportWithoutToken
