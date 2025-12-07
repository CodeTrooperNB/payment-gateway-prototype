class StripeWebhooksController < ApplicationController
  skip_before_action :verify_authenticity_token

  def create
    payload = request.body.read
    sig_header = request.headers["Stripe-Signature"]
    endpoint_secret = ENV["STRIPE_WEBHOOK_SECRET"]

    event = Stripe::Webhook.construct_event(payload, sig_header, endpoint_secret)
    handle_event(event)

    render json: { message: "Success" }, status: :ok
  rescue JSON::ParserError
    render json: { message: "Invalid payload" }, status: :bad_request
  rescue Stripe::SignatureVerificationError
    render json: { message: "Invalid signature" }, status: :bad_request
  end

  private

  def handle_event(event)
    case event.type
    when "payment_intent.succeeded"
      handle_payment_intent_succeeded(event.data.object)
    when "invoice.payment_succeeded"
      handle_invoice_payment_succeeded(event.data.object)
    when "invoice.payment_failed"
      handle_invoice_payment_failed(event.data.object)
    else
      # type code here
    end
  end

  def handle_payment_intent_succeeded(payment_intent)
    intent_id = payment_intent.id
    amount = payment_intent.amount
    currency = payment_intent.currency
    status = payment_intent.status
    customer = payment_intent.customer
    metadata = payment_intent.metadata

    h = {
      intent_id: intent_id,
      amount: amount,
      currency: currency,
      status: status,
      customer: customer,
      metadata: metadata
    }

    Rails.logger.info(
      "Payment Intent succeeded #{h.inspect}"
    )

    # TODO: persist success in your system (e.g., mark order/checkout as paid)
    # Example:
    # Order.find_by(payment_intent_id: intent_id)&.update!(status: :paid, paid_at: Time.current)
  end

  def handle_invoice_payment_succeeded(_invoice)
    # Implement app-specific success handling (e.g., flag account, notify user)
    Rails.logger.info("Invoice payment succeeded: #{_invoice.inspect}")
  end

  def handle_invoice_payment_failed(_invoice)
    # Implement app-specific failure handling (e.g., flag account, notify user)
    Rails.logger.info("Invoice payment failed: #{_invoice.inspect}")
  end
end
