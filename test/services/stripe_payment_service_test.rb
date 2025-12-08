require "test_helper"
require "minitest/mock"

class StripePaymentServiceTest < ActiveSupport::TestCase
  test "creates a charge with idempotency key" do
    mock_charge = Object.new

    Stripe::Charge.stub :create, ->(opts, req_opts) do
      assert_equal 1_000, opts[:amount]
      assert_equal "usd", opts[:currency]
      assert_equal "pm_123", opts[:source]
      assert_equal({ idempotency_key: "idem-key" }, req_opts)
      mock_charge
    end do
      assert_equal mock_charge, StripePaymentService.create_charge(1_000, "usd", "pm_123", "idem-key")
    end
  end

  test "wraps stripe errors in service error" do
    stripe_error = Stripe::StripeError.new("bad request")
    stripe_error.instance_variable_set(:@code, "card_declined")
    stripe_error.instance_variable_set(:@http_status, 402)

    Stripe::Charge.stub :create, ->(_opts, _req_opts = {}) { raise stripe_error } do
      error = assert_raises(StripePaymentService::Error) do
        StripePaymentService.create_charge(1_000, "usd", "pm_123")
      end
      assert_equal "bad request", error.message
      assert_equal "card_declined", error.code
      assert_equal 402, error.http_status
    end
  end

  test "creates a subscription with options" do
    mock_subscription = Object.new
    Stripe::Subscription.stub :create, ->(opts) do
      assert_equal "cus_123", opts[:customer]
      assert_equal [{ price: "price_123" }], opts[:items]
      assert_equal true, opts[:cancel_at_period_end]
      assert_equal({ plan: "gold" }, opts[:metadata])
      assert_equal 1_700_000_000, opts[:trial_end]
      mock_subscription
    end do
      result = StripePaymentService.create_subscription(
        customer_id: "cus_123",
        price_id: "price_123",
        trial_end: 1_700_000_000,
        cancel_at_period_end: true,
        metadata: { plan: "gold" }
      )
      assert_equal mock_subscription, result
    end
  end

  test "updates a subscription" do
    mock_subscription = Object.new
    Stripe::Subscription.stub :update, ->(id, params) do
      assert_equal "sub_123", id
      assert_equal false, params[:cancel_at_period_end]
      assert_equal [{ price: "price_456" }], params[:items]
      assert_equal({ plan: "platinum" }, params[:metadata])
      mock_subscription
    end do
      result = StripePaymentService.update_subscription(
        subscription_id: "sub_123",
        price_id: "price_456",
        cancel_at_period_end: false,
        metadata: { plan: "platinum" }
      )
      assert_equal mock_subscription, result
    end
  end

  test "cancels a subscription" do
    mock_subscription = Object.new
    Stripe::Subscription.stub :cancel, ->(id, params) do
      assert_equal "sub_123", id
      assert_equal true, params[:invoice_now]
      assert_equal false, params[:prorate]
      mock_subscription
    end do
      result = StripePaymentService.cancel_subscription(
        subscription_id: "sub_123",
        invoice_now: true,
        prorate: false
      )
      assert_equal mock_subscription, result
    end
  end
end
