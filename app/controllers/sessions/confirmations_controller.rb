class Sessions::ConfirmationsController < ApplicationController
  include PasskeyCeremony

  def create
    if Current.user.confirmed_by_passkey?(credential: params[:credential], challenge: take_passkey_challenge(:assertion))
      record_passkey_check
      redirect_to edit_business_path, notice: "Confirmed. You can add or remove passkeys for the next #{helpers.distance_of_time_in_words 0, FRESH_CHECK_LIFETIME}."
    else
      redirect_to edit_business_path, alert: "That did not work. Try again, or pick another passkey."
    end
  end
end
