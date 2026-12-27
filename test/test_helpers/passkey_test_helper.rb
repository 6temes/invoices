require "webauthn/fake_client"

# A fixture cannot hold a working passkey: the private key lives in the fake authenticator. Tests
# register one through the model instead and keep the authenticator for later assertions.
module PasskeyTestHelper
  def passkey_authenticator
    @_passkey_authenticator ||= WebAuthn::FakeAuthenticator.new
  end

  def passkey_client(origin = WebAuthn.configuration.allowed_origins.first)
    WebAuthn::FakeClient.new origin, authenticator: passkey_authenticator
  end

  def passkey_registration_for(user, session: user.sessions.take, **)
    options = user.passkey_registration_options

    [ passkey_registration_answering(options.challenge, **), Passkey::Challenge.for_registration(options, user:, session:) ]
  end

  def passkey_registration_answering(challenge, client: passkey_client, **client_options)
    client.create(challenge:, user_verified: true, **client_options).to_json
  end

  def register_passkey_for(user, name: "Test key", session: user.sessions.take!, **)
    credential, challenge = passkey_registration_for(user, session:, **)

    user.register_passkey(credential:, challenge:, name:, session:)
  end

  def passkey_assertion_for(user, **)
    options = Passkey.assertion_options

    [ passkey_assertion_answering(options.challenge, user, **), Passkey::Challenge.for_assertion(options) ]
  end

  def passkey_assertion_answering(challenge, user, client: passkey_client, user_handle: user.webauthn_id, **client_options)
    user_handle &&= WebAuthn.standard_encoder.decode(user_handle)

    client.get(challenge:, user_verified: true, user_handle:, **client_options).to_json
  end
end

ActiveSupport.on_load(:active_support_test_case) do
  include PasskeyTestHelper
end
