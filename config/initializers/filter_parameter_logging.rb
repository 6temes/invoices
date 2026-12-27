# Be sure to restart your server when you modify this file.

# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dissemination of sensitive information.
# See the ActiveSupport::ParameterFilter documentation for supported notations and behaviors.
Rails.application.config.filter_parameters += [
  :passw, :email, :secret, :token, :_key, :crypt, :salt, :certificate, :otp, :ssn, :cvv, :cvc,
  :credential
]

# Redirect locations carry signed payment, credit, password-reset and passkey-recovery
# tokens and Stripe Checkout URLs, and Rails logs each location unless it matches here.
Rails.application.config.filter_redirect += [ %r{/pay/}, %r{/credit/}, %r{/passwords/}, %r{/passkey_recoveries/}, "checkout.stripe.com" ]
