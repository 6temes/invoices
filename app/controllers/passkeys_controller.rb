class PasskeysController < ApplicationController
  include PasskeyCeremony

  before_action :set_passkey, only: %i[ update destroy ]

  def create
    if Current.user.register_passkey(credential: params[:credential], challenge: take_passkey_challenge(:registration), name: params[:name], session: Current.session)
      redirect_to edit_business_path, notice: "Passkey added."
    else
      redirect_to edit_business_path, alert: "The passkey was not saved. If this device kept one, adding it again replaces it."
    end
  end

  def update
    if @passkey.update params.expect(passkey: [ :name ])
      redirect_to edit_business_path, notice: "Passkey renamed."
    else
      redirect_to edit_business_path, alert: @passkey.errors.full_messages.to_sentence
    end
  end

  def destroy
    if fresh_passkey_check?
      Current.user.remove_passkey @passkey, keep_session: Current.session
      redirect_to edit_business_path, notice: "Passkey removed. Every other browser was signed out."
    else
      redirect_to edit_business_path, alert: "Confirm with your passkey, then remove it again."
    end
  end

  private
    def set_passkey
      @passkey = Current.user.passkeys.find params[:id]
    end
end
