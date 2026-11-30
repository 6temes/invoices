class CheckoutSessionReconciliationJob < ApplicationJob
  queue_as :default

  # Stripe stopped retrying once the endpoint answered 202, so this budget (about
  # four hours) is the only retry a payment gets before it needs the owner.
  retry_on Stripe::APIConnectionError, Stripe::APIError, Stripe::RateLimitError,
    wait: :polynomially_longer, attempts: 10 do |job, error|
    job.send :report, error
  end

  discard_on Stripe::AuthenticationError, Stripe::InvalidRequestError do |job, error|
    job.send :report, error
  end

  def perform(session_id)
    Invoice.reconcile_checkout_session Stripe::Checkout::Session.retrieve(session_id)
  end

  private

  def report(error)
    Rails.error.report error, context: { invoice_id: Invoice.find_by(stripe_checkout_session_id: arguments.first)&.id }
  end
end
