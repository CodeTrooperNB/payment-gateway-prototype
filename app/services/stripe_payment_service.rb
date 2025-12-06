class StripePaymentService
  class Error < StandardError
    attr_reader :code, :http_status

    def initialize(message:, code: nil, http_status: nil)
      super(message)
      @code = code
      @http_status = http_status
    end
  end

  def self.create_charge(amount, currency, source, idempotency_key = nil)
    options = { amount: amount, currency: currency, source: source }
    request_options = idempotency_key ? { idempotency_key: idempotency_key } : {}

    with_error_handling { Stripe::Charge.create(options, request_options) }
  end

  def self.create_customer(email:, name:, payment_method:)
    with_error_handling do
      Stripe::Customer.create(
        email: email,
        name: name,
        payment_method: payment_method,
        invoice_settings: {
          default_payment_method: payment_method
        }
      )
    end
  end

  def self.create_payment_method(card:)
    with_error_handling do
      Stripe::PaymentMethod.create(
        type: "card",
        card: card
      )
    end
  end

  def self.attach_payment_method(payment_method_id:, customer_id:)
    with_error_handling do
      payment_method = Stripe::PaymentMethod.attach(payment_method_id, { customer: customer_id })
      Stripe::Customer.update(
        customer_id,
        invoice_settings: { default_payment_method: payment_method_id }
      )
      payment_method
    end
  end

  def self.create_subscription(customer_id:, price_id:, trial_end: nil, cancel_at_period_end: false, metadata: {})
    params = {
      customer: customer_id,
      items: [{ price: price_id }],
      cancel_at_period_end: cancel_at_period_end,
      metadata: metadata
    }
    params[:trial_end] = trial_end if trial_end

    with_error_handling { Stripe::Subscription.create(params) }
  end

  def self.update_subscription(subscription_id:, price_id: nil, cancel_at_period_end: nil, metadata: nil)
    updates = {}
    updates[:cancel_at_period_end] = cancel_at_period_end unless cancel_at_period_end.nil?
    updates[:metadata] = metadata if metadata
    updates[:items] = [{ price: price_id }] if price_id

    with_error_handling { Stripe::Subscription.update(subscription_id, updates) }
  end

  def self.cancel_subscription(subscription_id:, invoice_now: false, prorate: true)
    params = { invoice_now: invoice_now, prorate: prorate }
    with_error_handling { Stripe::Subscription.cancel(subscription_id, params) }
  end

  def self.with_error_handling
    yield
  rescue Stripe::StripeError => e
    Rails.logger.error("Stripe error: #{e.message}") if defined?(Rails)
    raise Error.new(message: e.message, code: e.code, http_status: e.http_status)
  end
end
