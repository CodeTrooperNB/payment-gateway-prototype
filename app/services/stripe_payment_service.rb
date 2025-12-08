# Service for interacting with the Stripe API
#
# This service wraps all Stripe API calls and provides a consistent interface
# for payment operations. All methods use with_error_handling to convert
# Stripe exceptions into StripePaymentService::Error.
#
# Example:
#   intent = StripePaymentService.create_payment_intent(
#     amount: 1000,
#     currency: "usd",
#     payment_method_id: "pm_123",
#     idempotency_key: "unique-key"
#   )
class StripePaymentService
  # Custom error class that wraps Stripe API errors
  #
  # Attributes:
  #   code - Stripe error code (e.g., "card_declined")
  #   http_status - HTTP status code from Stripe API
  class Error < StandardError
    attr_reader :code, :http_status

    def initialize(message:, code: nil, http_status: nil)
      super(message)
      @code = code
      @http_status = http_status
    end
  end

  # Creates a direct charge (legacy API - prefer payment intents)
  #
  # @param amount [Integer] Amount in cents
  # @param currency [String] Three-letter ISO currency code
  # @param source [String] Payment source ID (token or payment method)
  # @param idempotency_key [String, nil] Optional key for request deduplication
  # @return [Stripe::Charge] The created charge object
  # @raise [StripePaymentService::Error] If the API call fails
  def self.create_charge(amount, currency, source, idempotency_key = nil)
    options = { amount: amount, currency: currency, source: source }
    request_options = idempotency_key ? { idempotency_key: idempotency_key } : {}

    with_error_handling { Stripe::Charge.create(options, request_options) }
  end

  # Creates a Stripe customer with a default payment method
  #
  # @param email [String] Customer email address
  # @param name [String] Customer name
  # @param payment_method [String] Payment method ID to attach
  # @return [Stripe::Customer] The created customer object
  # @raise [StripePaymentService::Error] If the API call fails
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

  # Creates a payment method from card details
  #
  # @param card [Hash] Card details (number, exp_month, exp_year, cvc)
  # @return [Stripe::PaymentMethod] The created payment method
  # @raise [StripePaymentService::Error] If the API call fails
  def self.create_payment_method(card:)
    with_error_handling do
      Stripe::PaymentMethod.create(
        type: "card",
        card: card
      )
    end
  end

  # Attaches a payment method to a customer and sets it as default
  #
  # @param payment_method_id [String] Payment method ID to attach
  # @param customer_id [String] Customer ID to attach to
  # @return [Stripe::PaymentMethod] The attached payment method
  # @raise [StripePaymentService::Error] If the API call fails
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

  # Creates a subscription for a customer
  #
  # @param customer_id [String] Customer ID to subscribe
  # @param price_id [String] Price ID for the subscription
  # @param trial_end [Integer, nil] Unix timestamp for trial end
  # @param cancel_at_period_end [Boolean] Whether to cancel at period end
  # @param metadata [Hash] Additional metadata
  # @return [Stripe::Subscription] The created subscription
  # @raise [StripePaymentService::Error] If the API call fails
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

  # Updates an existing subscription
  #
  # @param subscription_id [String] Subscription ID to update
  # @param price_id [String, nil] New price ID (optional)
  # @param cancel_at_period_end [Boolean, nil] Cancel setting (optional)
  # @param metadata [Hash, nil] Updated metadata (optional)
  # @return [Stripe::Subscription] The updated subscription
  # @raise [StripePaymentService::Error] If the API call fails
  def self.update_subscription(subscription_id:, price_id: nil, cancel_at_period_end: nil, metadata: nil)
    updates = {}
    updates[:cancel_at_period_end] = cancel_at_period_end unless cancel_at_period_end.nil?
    updates[:metadata] = metadata if metadata
    updates[:items] = [{ price: price_id }] if price_id

    with_error_handling { Stripe::Subscription.update(subscription_id, updates) }
  end

  # Cancels a subscription immediately
  #
  # @param subscription_id [String] Subscription ID to cancel
  # @param invoice_now [Boolean] Whether to invoice immediately
  # @param prorate [Boolean] Whether to prorate the cancellation
  # @return [Stripe::Subscription] The cancelled subscription
  # @raise [StripePaymentService::Error] If the API call fails
  def self.cancel_subscription(subscription_id:, invoice_now: false, prorate: true)
    params = { invoice_now: invoice_now, prorate: prorate }
    with_error_handling { Stripe::Subscription.cancel(subscription_id, params) }
  end

  # Creates and confirms a payment intent for card payments
  #
  # This method creates a payment intent with automatic confirmation,
  # suitable for direct card payments. Redirects are disabled.
  #
  # @param amount [Integer] Amount in cents
  # @param currency [String] Three-letter ISO currency code
  # @param payment_method_id [String] Payment method ID to charge
  # @param customer_id [String, nil] Optional customer ID
  # @param idempotency_key [String, nil] Optional key for request deduplication
  # @param metadata [Hash] Additional metadata
  # @param return_url [String, nil] Return URL (unused - kept for compatibility)
  # @return [Stripe::PaymentIntent] The created payment intent
  # @raise [StripePaymentService::Error] If the API call fails
  def self.create_payment_intent(amount:, currency:, payment_method_id:, customer_id: nil, idempotency_key: nil, metadata: {}, return_url: nil)
    params = {
      amount: amount,
      currency: currency,
      payment_method: payment_method_id,
      confirm: true,
      automatic_payment_methods: {
        enabled: true,
        allow_redirects: "never",
      },
      metadata: metadata
    }
    params[:customer] = customer_id if customer_id

    request_options = idempotency_key ? { idempotency_key: idempotency_key } : {}

    with_error_handling { Stripe::PaymentIntent.create(params, request_options) }
  end

  # Creates a payment intent for express checkout (Apple Pay, Google Pay, etc.)
  #
  # This method creates an unconfirmed payment intent suitable for
  # express checkout elements. The payment method will be attached and
  # confirmed client-side using Stripe.js.
  #
  # @param amount [Integer] Amount in cents
  # @param currency [String] Three-letter ISO currency code
  # @param payment_method_types [Array<String>] Allowed payment methods (default: ['card'])
  # @param customer_id [String, nil] Optional customer ID
  # @param idempotency_key [String, nil] Optional key for request deduplication
  # @param metadata [Hash] Additional metadata
  # @return [Stripe::PaymentIntent] The created payment intent
  # @raise [StripePaymentService::Error] If the API call fails
  def self.create_payment_intent_for_express(amount:, currency:, payment_method_types: ['card'], customer_id: nil, idempotency_key: nil, metadata: {})
    params = {
      amount: amount,
      currency: currency,
      automatic_payment_methods: { enabled: true },
      metadata: metadata,
    }
    params[:customer] = customer_id if customer_id

    request_options = idempotency_key ? { idempotency_key: idempotency_key } : {}

    with_error_handling { Stripe::PaymentIntent.create(params, request_options) }
  end

  # Wraps Stripe API calls to provide consistent error handling
  #
  # Converts all Stripe::StripeError exceptions into
  # StripePaymentService::Error for easier error handling in controllers.
  #
  # @yield The block containing the Stripe API call
  # @return The result of the block
  # @raise [StripePaymentService::Error] If a Stripe error occurs
  def self.with_error_handling
    yield
  rescue Stripe::StripeError => e
    Rails.logger.error("Stripe error: #{e.message}") if defined?(Rails)
    raise Error.new(message: e.message, code: e.code, http_status: e.http_status)
  end
end
