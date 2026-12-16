# Be sure to restart your server when you modify this file.

# Define an application-wide content security policy.
# See the Securing Rails Applications Guide for more information:
# https://guides.rubyonrails.org/security.html#content-security-policy-header

Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src :self
    policy.base_uri    :self
    policy.connect_src :self
    policy.font_src    :self, :data
    # The pay form posts here and is redirected to Stripe Checkout, and Chrome
    # checks form-action against that redirect too.
    policy.form_action :self, "https://checkout.stripe.com"
    policy.img_src     :self, :data
    policy.object_src  :none
    # Rails adds the nonce only to a declared directive, so script-src stays
    # declared even though it matches default-src.
    policy.script_src  :self
    # Turbo injects inline styles for cache placeholders and morphing.
    # unsafe_inline for style-src is low risk (no script execution) and
    # avoids breaking Turbo Drive's rendering pipeline.
    policy.style_src   :self, :unsafe_inline
  end

  # Generate nonces for permitted importmap and inline scripts.
  config.content_security_policy_nonce_generator = ->(_request) { SecureRandom.base64(16) }
  config.content_security_policy_nonce_directives = %w[script-src]
end
