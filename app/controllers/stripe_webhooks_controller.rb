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
    when "invoice.payment_failed"
      handle_invoice_payment_failed(event.data.object)
    end
  end

  def handle_payment_intent_succeeded(_payment_intent)
    # Implement app-specific success handling (e.g., mark invoice paid, notify user)
  end

  def handle_invoice_payment_failed(_invoice)
    # Implement app-specific failure handling (e.g., flag account, notify user)
  end
end
