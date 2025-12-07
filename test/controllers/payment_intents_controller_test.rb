require "test_helper"
require "minitest/mock"
require "ostruct"

class PaymentIntentsControllerTest < ActionDispatch::IntegrationTest
  test "creates and returns payment intent details" do
    mock_intent = OpenStruct.new(id: "pi_123", client_secret: "secret_123")

    StripePaymentService.stub :create_payment_intent, ->(args) do
      assert_equal 500, args[:amount]
      assert_equal "usd", args[:currency]
      assert_equal "pm_123", args[:payment_method_id]
      assert_equal "cus_123", args[:customer_id]
      mock_intent
    end do
      post "/payment_intents",
           params: { amount: 500, currency: "usd", payment_method_id: "pm_123", customer_id: "cus_123" }

      assert_response :ok
      body = JSON.parse(@response.body)
      assert_equal "pi_123", body["payment_intent_id"]
      assert_equal "secret_123", body["client_secret"]
    end
  end

  test "returns error when missing params" do
    post "/payment_intents", params: { currency: "usd" }
    assert_response :bad_request
  end
end
