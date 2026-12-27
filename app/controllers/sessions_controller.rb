class SessionsController < ApplicationController
  include PasskeyCeremony

  allow_unauthenticated_access only: %i[ new create ]
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_session_path, alert: "Try again later." }

  def new
  end

  # One message for every failure: a wrong passkey, a removed one and a stale page look the same.
  def create
    if User.authenticate_by_passkey(credential: params[:credential], challenge: take_passkey_challenge(:assertion)) { start_new_session_for it }
      record_passkey_check
      redirect_to after_authentication_url
    else
      redirect_to new_session_path, alert: "That did not work. Try again, pick another passkey, or ask for a link to add a new one."
    end
  end

  def destroy
    terminate_session
    redirect_to new_session_path
  end
end
