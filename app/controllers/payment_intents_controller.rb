class PaymentIntentsController < ApplicationController
  protect_from_forgery with: :null_session, except: :payment_result

  def create
    amount = params.require(:amount).to_i
    currency = params.require(:currency)
    payment_method_id = params.require(:payment_method_id)
    customer_id = params[:customer_id]
    metadata = params[:metadata] || {}

    idempotency_key = request.headers["Idempotency-Key"]
    idempotency_key ||= IdempotencyKeyService.generate(user_id: customer_id || "guest", prefix: "payment_intent")

    intent = StripePaymentService.create_payment_intent(
      amount: amount,
      currency: currency,
      payment_method_id: payment_method_id,
      customer_id: customer_id,
      idempotency_key: idempotency_key,
      metadata: metadata,
      return_url: payment_result_payment_intents_url
    )

    render json: {
      payment_intent_id: intent.id,
      client_secret: intent.client_secret
    }, status: :ok
  rescue StripePaymentService::Error => e
    render json: { error: e.message, code: e.code }, status: :unprocessable_entity
  rescue ActionController::ParameterMissing => e
    render json: { error: e.message }, status: :bad_request
  end

  def create_for_express
    amount = params.require(:amount).to_i
    currency = params.require(:currency)
    payment_method_types = params[:payment_method_types] || ['card']
    customer_id = params[:customer_id]
    metadata = params[:metadata] || {}

    idempotency_key = request.headers["Idempotency-Key"]
    idempotency_key ||= IdempotencyKeyService.generate(user_id: customer_id || "guest", prefix: "payment_intent")

    intent = StripePaymentService.create_payment_intent_for_express(
      amount: amount,
      currency: currency,
      payment_method_types: payment_method_types,
      customer_id: customer_id,
      idempotency_key: idempotency_key,
      metadata: metadata
    )

    render json: {
      payment_intent_id: intent.id,
      client_secret: intent.client_secret
    }, status: :ok
  rescue StripePaymentService::Error => e
    render json: { error: e.message, code: e.code }, status: :unprocessable_entity
  rescue ActionController::ParameterMissing => e
    render json: { error: e.message }, status: :bad_request
  end

  def payment_result
    @payment_intent_id = params[:id] || params[:payment_intent]
    @client_secret = params[:payment_intent_client_secret]
    @redirect_status = params[:redirect_status]

    if @payment_intent_id
      @payment_intent = Stripe::PaymentIntent.retrieve(@payment_intent_id)
      @charge = Stripe::Charge.retrieve(@payment_intent.latest_charge) if @payment_intent.latest_charge
    end
  rescue Stripe::StripeError => e
    Rails.logger.error("Error retrieving payment intent: #{e.message}")
    @error = e.message
  end

end
