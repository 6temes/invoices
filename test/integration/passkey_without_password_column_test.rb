require "test_helper"

# Removing passwords later drops users.password_digest while this code may still be running: the
# new container migrates before the old one stops, and a revert would start this code on the
# migrated database. The passkey paths therefore never run a validated save of the user, and
# after finding the user they read nothing from the row but its id.
class PasskeyWithoutPasswordColumnTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    @user = users(:daniel)
    @passkey = register_passkey_for(@user, name: "Laptop")
  end

  teardown do
    forget_users_table
  end

  test "a process started before the column was dropped still signs in with a passkey" do
    sign_in_with_passkey @user
    assert_redirected_to root_url
    delete session_path

    drop_password_column

    assert_difference "Session.count", 1 do
      sign_in_with_passkey @user
    end
    assert_redirected_to root_url
    get clients_path
    assert_response :success
  end

  test "a process started after the column was dropped signs in, recovers and removes a passkey" do
    drop_password_column
    forget_users_table
    assert_not_includes User.column_names, "password_digest"

    sign_in_with_passkey @user
    assert_redirected_to root_url

    assert_enqueued_email_with PasskeysMailer, :recovery, args: [ @user ] do
      post passkey_recoveries_path, params: { email_address: @user.email_address }
    end

    token = User.find(@user.id).generate_token_for(:passkey_recovery)
    post passkey_recovery_challenge_path(token)
    patch passkey_recovery_path(token), params: { credential: passkey_registration_answering(response.parsed_body["challenge"], client: second_device), name: "Phone" }
    assert_redirected_to new_session_path
    assert_equal %w[ Laptop Phone ], @user.passkeys.order(:name).pluck(:name)

    sign_in_with_passkey @user
    assert_redirected_to root_url
    delete business_passkey_path(@passkey)
    assert_equal %w[ Phone ], @user.passkeys.pluck(:name)
  end

  private
    # Rolled back with the test's transaction.
    def drop_password_column
      ActiveRecord::Base.connection.execute "ALTER TABLE users DROP COLUMN password_digest"
    end

    # What a newly started process knows about the table: nothing cached from before.
    def forget_users_table
      User.reset_column_information
      ActiveRecord::Base.connection.clear_cache!
    end

    def second_device
      @_second_device ||= WebAuthn::FakeClient.new(WebAuthn.configuration.allowed_origins.first, authenticator: WebAuthn::FakeAuthenticator.new)
    end
end
