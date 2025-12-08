require "digest"

class PaymentIntentsController < ApplicationController
  protect_from_forgery with: :null_session, except: :payment_result

  def create
    amount = params.require(:amount).to_i
    currency = params.require(:currency)
    payment_method_id = params.require(:payment_method_id)
    customer_id = params[:customer_id]
    metadata = params[:metadata] || {}

    idempotency_key = request.headers["Idempotency-Key"]
    idempotency_key ||= fetch_or_generate_idempotency_key(
      user_id: customer_id || "guest",
      prefix: "payment_intent",
      attrs: {
        amount: amount,
        currency: currency,
        payment_method_id: payment_method_id,
        metadata: metadata,
        return_url: payment_result_payment_intents_url
      }
    )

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
    idempotency_key ||= fetch_or_generate_idempotency_key(
      user_id: customer_id || "guest",
      prefix: "payment_intent",
      attrs: {
        amount: amount,
        currency: currency,
        payment_method_types: payment_method_types,
        metadata: metadata
      }
    )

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

  private

  def fetch_or_generate_idempotency_key(user_id:, prefix:, attrs:)
    redis_key = redis_lookup_key(user_id: user_id, prefix: prefix, attrs: attrs)
    stored = IdempotencyKeyService.fetch(redis_key)
    return stored["idempotency_key"] if stored && stored["idempotency_key"].present?

    # Use the redis_key itself as the idempotency key to ensure deterministic behavior
    IdempotencyKeyService.store(
      key: redis_key,
      payload: { idempotency_key: redis_key },
      ttl: IdempotencyKeyService::DEFAULT_TTL
    )
    redis_key
  end

  def redis_lookup_key(user_id:, prefix:, attrs:)
    normalized = normalize_attrs(attrs)
    fingerprint = Digest::SHA256.hexdigest(normalized.to_json)
    "#{prefix}:#{user_id}:#{fingerprint}"
  end

  def normalize_attrs(attrs)
    attrs.keys.sort.each_with_object({}) do |key, memo|
      value = attrs[key]
      memo[key] = value.is_a?(Hash) ? normalize_attrs(value) : value
    end
  end

end
