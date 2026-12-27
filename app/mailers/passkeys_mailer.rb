class PasskeysMailer < ApplicationMailer
  # A lost recovery mail locks the owner out; a second one is harmless.
  self.delivery_job = RepeatableMailDeliveryJob

  # Takes the passkey's details, not the record: the mail must still go out when the passkey is
  # removed before the delivery job runs.
  def added(user, name:, at:, through_recovery:)
    @name, @at, @through_recovery = name, at, through_recovery
    @preheader = "A passkey named #{name} was added to your account."

    mail subject: "A passkey was added to your account", to: user.email_address
  end

  def removed(user, name:, at:)
    @name, @at = name, at
    @preheader = "The passkey named #{name} was removed from your account."

    mail subject: "A passkey was removed from your account", to: user.email_address
  end

  def recovery(user)
    @user = user
    @preheader = "Use this link within #{view_context.distance_of_time_in_words 0, User::PASSKEY_RECOVERY_LINK_LIFETIME} to add a passkey."

    mail subject: "Add a passkey to your account", to: user.email_address
  end
end
