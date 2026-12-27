class PasskeyRecoveries::ChallengesController < ApplicationController
  include PasskeyCeremony

  allow_unauthenticated_access
  # The caller is a fetch, which would follow the usual redirect and read the page it leads to.
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { head :too_many_requests }

  def create
    if user = User.find_by_token_for(:passkey_recovery, params[:token])
      options = user.passkey_registration_options
      issue_passkey_challenge :registration, Passkey::Challenge.for_registration(options, user:)

      render json: options
    else
      head :not_found
    end
  end
end
