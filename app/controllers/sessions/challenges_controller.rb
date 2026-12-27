class Sessions::ChallengesController < ApplicationController
  include PasskeyCeremony

  allow_unauthenticated_access
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { head :too_many_requests }

  def create
    options = Passkey.assertion_options
    issue_passkey_challenge :assertion, Passkey::Challenge.for_assertion(options)

    render json: options
  end
end
