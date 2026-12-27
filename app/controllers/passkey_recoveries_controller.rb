class PasskeyRecoveriesController < ApplicationController
  include PasskeyCeremony

  allow_unauthenticated_access
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_passkey_recovery_path, alert: "Try again later." }
  before_action :set_user_by_token, only: %i[ show update ]

  def new
  end

  # Answers the same for any address, so the response never says whose address is the owner's.
  def create
    User.find_by(email_address: params[:email_address])&.send_passkey_recovery

    redirect_to authenticated? ? edit_business_path : new_session_path,
      notice: "If that address belongs to the owner, a link to add a passkey is on its way. A link sent in the last few minutes is still good."
  end

  def show
  end

  def update
    if @user.redeem_passkey_recovery(params[:token], credential: params[:credential], challenge: take_passkey_challenge(:registration), name: params[:name])
      cookies.delete :session_id
      redirect_to new_session_path, notice: "Passkey added. Sign in with it."
    else
      redirect_to passkey_recovery_path(params[:token]),
        alert: "The passkey was not saved. If this device kept one, adding it again replaces it."
    end
  end

  private
    def set_user_by_token
      @user = User.find_by_token_for(:passkey_recovery, params[:token]) or render :invalid, status: :not_found
    end
end
