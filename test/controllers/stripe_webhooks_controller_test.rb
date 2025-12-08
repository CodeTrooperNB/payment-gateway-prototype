require "test_helper"
require "ostruct"
require "minitest/mock"

class StripeWebhooksControllerTest < ActionDispatch::IntegrationTest
  setup do
    payment_intent = OpenStruct.new(
      id: "pi_123",
      amount: 1000,
      currency: "usd",
      status: "succeeded",
      customer: "cus_123",
      metadata: {}
    )
    @event_data = OpenStruct.new(object: payment_intent)
  end

  test "returns success for valid webhook" do
    event = OpenStruct.new(type: "payment_intent.succeeded", data: @event_data)
    Stripe::Webhook.stub :construct_event, event do
      post "/stripe/webhooks",
           params: { foo: "bar" }.to_json,
           headers: { "Stripe-Signature" => "sig" }
      assert_response :ok
      assert_equal({ "message" => "Success" }, JSON.parse(@response.body))
    end
  end

  test "returns bad_request for invalid signature" do
    Stripe::Webhook.stub :construct_event, ->(*_args) { raise Stripe::SignatureVerificationError.new("bad", "header") } do
      post "/stripe/webhooks", params: {}.to_json, headers: { "Stripe-Signature" => "sig" }
      assert_response :bad_request
      assert_equal({ "message" => "Invalid signature" }, JSON.parse(@response.body))
    end
  end

  test "returns bad_request for invalid payload" do
    Stripe::Webhook.stub :construct_event, ->(*_args) { raise JSON::ParserError } do
      post "/stripe/webhooks", params: "not json", headers: { "Stripe-Signature" => "sig" }
      assert_response :bad_request
      assert_equal({ "message" => "Invalid payload" }, JSON.parse(@response.body))
    end
  end
end
