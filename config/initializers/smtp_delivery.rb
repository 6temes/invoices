ActiveSupport.on_load :action_mailer do
  # Not add_delivery_method, which would reset smtp_settings.
  self.delivery_methods = delivery_methods.merge(smtp: SmtpDelivery).freeze
end
