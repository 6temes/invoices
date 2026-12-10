class LlmsTxtsController < ActionController::Base
  def show
    expires_in 1.hour, public: true
    @tools = McpController.tools
    # Public and cacheable, so the link must not come from the request: Host authorization lets a
    # forwarded port through, and a cached copy would point every agent at that port.
    @mcp_url = Rails.application.routes.url_helpers.mcp_url(**ActionMailer::Base.default_url_options)
  end
end
