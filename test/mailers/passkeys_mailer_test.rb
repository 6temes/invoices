require "test_helper"

class PasskeysMailerTest < ActionMailer::TestCase
  setup do
    @user = users(:daniel)
  end

  test "recovery goes to the owner with a link that finds them, in both parts" do
    email = PasskeysMailer.recovery(@user)

    assert_equal [ @user.email_address ], email.to
    assert_equal "Add a passkey to your account", email.subject

    [ email.html_part, email.text_part ].each do |part|
      token = part.body.to_s[%r{http://example\.com/passkey_recoveries/([\w-]+)}, 1]

      assert_equal @user, User.find_by_token_for(:passkey_recovery, token)
      assert_includes part.body.to_s, "15 minutes"
    end
  end

  test "added names the passkey and the time on a 24-hour clock" do
    email = PasskeysMailer.added(@user, name: "Laptop", at: Time.zone.local(2026, 12, 27, 21, 47), through_recovery: false)

    assert_equal [ @user.email_address ], email.to
    [ email.html_part, email.text_part ].each do |part|
      assert_includes part.body.to_s, "Laptop"
      assert_includes part.body.to_s, "December 27, 2026 21:47 JST"
      assert_includes part.body.to_s, "Removing it signs every other browser out"
      assert_includes part.body.to_s, "API tokens"
      assert_not_includes part.body.to_s, "recovery link"
    end
  end

  test "added says when the passkey came through a recovery link" do
    email = PasskeysMailer.added(@user, name: "Phone", at: Time.current, through_recovery: true)

    [ email.html_part, email.text_part ].each do |part|
      assert_includes part.body.to_s, "through a recovery link sent to this address"
    end
  end

  test "removed names the passkey and what to check" do
    email = PasskeysMailer.removed(@user, name: "Laptop", at: Time.zone.local(2026, 12, 27, 9, 5))

    assert_equal [ @user.email_address ], email.to
    [ email.html_part, email.text_part ].each do |part|
      assert_includes part.body.to_s, "Laptop"
      assert_includes part.body.to_s, "December 27, 2026 09:05 JST"
      assert_includes part.body.to_s, "API tokens"
    end
  end

  test "a passkey name is escaped in the HTML part" do
    email = PasskeysMailer.added(@user, name: "<b>Key</b>", at: Time.current, through_recovery: false)

    assert_includes email.html_part.body.to_s, "&lt;b&gt;Key&lt;/b&gt;"
  end
end
