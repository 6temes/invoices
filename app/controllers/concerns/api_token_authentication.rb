module ApiTokenAuthentication
  extend ActiveSupport::Concern

  included do
    before_action :authenticate_token
  end

  private

  def authenticate_token
    token = request.headers["Authorization"]&.delete_prefix("Bearer ")
    @api_token = ApiToken.find_by_token(token)

    if @api_token
      @api_token.touch_last_used
    else
      response.headers["WWW-Authenticate"] = bearer_challenge(token)
      render json: { error: "Unauthorized" }, status: :unauthorized
    end
  end

  def bearer_challenge(token)
    token.present? ? 'Bearer error="invalid_token"' : "Bearer"
  end
end
