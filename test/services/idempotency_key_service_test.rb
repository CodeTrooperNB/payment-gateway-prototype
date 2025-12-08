require "test_helper"
require "securerandom"
require "json"
require "minitest/mock"

class IdempotencyKeyServiceTest < ActiveSupport::TestCase
  test "generates key with prefix and user id" do
    SecureRandom.stub :uuid, "uuid-123" do
      key = IdempotencyKeyService.generate(user_id: 42, prefix: "payment")
      assert_equal "payment:42:uuid-123", key
    end
  end

  test "stores payload in redis when available" do
    fake_redis = Class.new do
      attr_reader :set_args
      def set(*args)
        @set_args = args
        "OK"
      end
      def get(key)
        '{"amount":1000}' if key == "payment:1:uuid"
      end
    end.new

    previous_redis = defined?($redis) ? $redis : nil
    previous_const = Object.const_defined?(:REDIS) ? Object.const_get(:REDIS) : :__undefined_const

    Object.send(:remove_const, :REDIS) if Object.const_defined?(:REDIS)

    $redis = fake_redis
    Object.const_set(:REDIS, fake_redis) unless Object.const_defined?(:REDIS)

    key = "payment:1:uuid"
    payload = { amount: 1000 }
    result = IdempotencyKeyService.store(key: key, payload: payload, ttl: 60)

    assert_equal "OK", result
    assert_equal [key, JSON.dump(payload), { ex: 60, nx: true }], fake_redis.set_args

    assert_equal({ "amount" => 1000 }, IdempotencyKeyService.fetch(key))
  ensure
    $redis = previous_redis if defined?(previous_redis)
    Object.send(:remove_const, :REDIS) if Object.const_defined?(:REDIS)
    if previous_const != :__undefined_const
      Object.const_set(:REDIS, previous_const) unless Object.const_defined?(:REDIS)
    end
  end

  test "returns false when redis is unavailable" do
    previous_redis = defined?($redis) ? $redis : nil
    previous_const = Object.const_defined?(:REDIS) ? Object.const_get(:REDIS) : :__undefined_const

    $redis = nil
    Object.send(:remove_const, :REDIS) if Object.const_defined?(:REDIS)

    result = IdempotencyKeyService.store(key: "k", payload: {}, ttl: 10)
    assert_equal false, result
  ensure
    $redis = previous_redis if defined?(previous_redis)
    Object.send(:remove_const, :REDIS) if Object.const_defined?(:REDIS)
    if previous_const != :__undefined_const
      Object.const_set(:REDIS, previous_const) unless Object.const_defined?(:REDIS)
    end
  end
end
