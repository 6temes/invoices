module SessionTestHelper
  def sign_in_as(user)
    Current.session = user.sessions.create!

    ActionDispatch::TestRequest.create.cookie_jar.tap do |cookie_jar|
      cookie_jar.encrypted[:session_id] = Current.session.id
      cookies["session_id"] = cookie_jar[:session_id]
    end
  end

  # Runs the ceremony over HTTP, so this client's cookies carry what a passkey sign-in leaves.
  def sign_in_with_passkey(user, **)
    post session_challenge_path
    post session_path, params: { credential: passkey_assertion_answering(response.parsed_body["challenge"], user, **) }
  end

  def sign_out
    Current.session&.destroy!
    cookies.delete("session_id")
  end
end

ActiveSupport.on_load(:action_dispatch_integration_test) do
  include SessionTestHelper
end
