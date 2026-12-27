# Preview all emails at http://localhost:3000/rails/mailers/passkeys_mailer
class PasskeysMailerPreview < ActionMailer::Preview
  def added
    PasskeysMailer.added(User.take, name: "Laptop", at: Time.current, through_recovery: false)
  end

  def added_through_recovery
    PasskeysMailer.added(User.take, name: "Phone", at: Time.current, through_recovery: true)
  end

  def recovery
    PasskeysMailer.recovery(User.take)
  end

  def removed
    PasskeysMailer.removed(User.take, name: "Laptop", at: Time.current)
  end
end
