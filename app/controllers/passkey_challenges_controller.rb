class PasskeyChallengesController < ApplicationController
  include PasskeyCeremony

  # Freshness is judged here and not again when the form arrives: by then the authenticator
  # has saved the credential, and a refusal would leave it without a passkey on the server.
  def create
    if fresh_passkey_check?
      options = Current.user.passkey_registration_options
      issue_passkey_challenge :registration, Passkey::Challenge.for_registration(options, user: Current.user, session: Current.session)

      render json: options
    else
      head :forbidden
    end
  end
end
