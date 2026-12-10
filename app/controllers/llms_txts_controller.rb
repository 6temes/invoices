class LlmsTxtsController < ActionController::Base
  def show
    expires_in 1.hour, public: true
    @tools = McpController.tools
  end
end
