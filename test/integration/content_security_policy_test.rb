require "test_helper"

class ContentSecurityPolicyTest < ActionDispatch::IntegrationTest
  test "the public payment page limits base URLs and form targets and loads nothing from Cloudflare" do
    invoice = invoices(:sakura_january)
    attach_deliverables invoice

    get public_payment_path(token: invoice.signed_id(purpose: :payment, expires_in: 60.days))

    assert_response :success
    assert_equal %w[ 'self' ], directive("base-uri")
    assert_equal %w[ 'self' https://checkout.stripe.com ], directive("form-action")
    assert_equal %w[ 'self' ], directive("connect-src")
    assert_equal "'self'", directive("script-src").first
    assert_empty directive("script-src").grep(/cloudflareinsights/)
  end

  test "the policy applies to every page" do
    get new_session_path

    assert_equal %w[ 'self' ], directive("base-uri")
    assert_equal %w[ 'self' https://checkout.stripe.com ], directive("form-action")
    assert directive("script-src").any? { it.start_with?("'nonce-") }
  end

  private
    def directive(name)
      response.headers["Content-Security-Policy"].split(";").map(&:split).to_h { [ it.first, it.drop(1) ] }.fetch(name)
    end
end
