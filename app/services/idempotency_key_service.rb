# Service for managing idempotency keys to prevent duplicate requests
#
# This service generates unique idempotency keys and stores them in Redis
# to ensure that duplicate payment requests (e.g., from double-clicks or
# network retries) are handled safely.
#
# Usage:
#   # Generate a key
#   key = IdempotencyKeyService.generate(user_id: 123, prefix: "payment")
#   # => "payment:123:550e8400-e29b-41d4-a716-446655440000"
#
#   # Store associated data
#   IdempotencyKeyService.store(
#     key: "payment:123:fingerprint",
#     payload: { idempotency_key: key },
#     ttl: 3600
#   )
#
#   # Retrieve stored data
#   data = IdempotencyKeyService.fetch("payment:123:fingerprint")
#   # => { "idempotency_key" => "payment:123:550e8400..." }
class IdempotencyKeyService
  # Default time-to-live for stored keys (24 hours)
  DEFAULT_TTL = 24.hours.to_i

  # Generates a unique idempotency key
  #
  # The key format is: "prefix:user_id:uuid"
  # This ensures uniqueness per user and operation type.
  #
  # @param user_id [Integer, String] User identifier (or "guest" for anonymous)
  # @param prefix [String] Key prefix to namespace by operation type
  # @return [String] A unique idempotency key
  #
  # @example
  #   IdempotencyKeyService.generate(user_id: 42, prefix: "payment_intent")
  #   # => "payment_intent:42:550e8400-e29b-41d4-a716-446655440000"
  def self.generate(user_id:, prefix: "charge")
    "#{prefix}:#{user_id}:#{SecureRandom.uuid}"
  end

  # Stores a payload in Redis associated with a lookup key
  #
  # Uses the NX flag to ensure atomic "set if not exists" behavior.
  # This prevents race conditions when multiple requests arrive simultaneously.
  #
  # @param key [String] Redis key for storage
  # @param payload [Hash] Data to store (will be JSON-encoded)
  # @param ttl [Integer] Time-to-live in seconds
  # @return [String, false] Redis response or false if Redis unavailable
  #
  # @example
  #   IdempotencyKeyService.store(
  #     key: "payment:123:abc",
  #     payload: { idempotency_key: "payment:123:uuid" },
  #     ttl: 3600
  #   )
  def self.store(key:, payload:, ttl: DEFAULT_TTL)
    client = redis_client
    return false unless client

    client.set(key, JSON.dump(payload), ex: ttl, nx: true)
  end

  # Fetches a stored payload from Redis
  #
  # @param key [String] Redis key to retrieve
  # @return [Hash, nil] Parsed JSON payload or nil if not found/Redis unavailable
  #
  # @example
  #   data = IdempotencyKeyService.fetch("payment:123:abc")
  #   # => { "idempotency_key" => "payment:123:uuid" }
  def self.fetch(key)
    client = redis_client
    return nil unless client

    value = client.get(key)
    value ? JSON.parse(value) : nil
  end

  # Returns the Redis client instance
  #
  # Checks for REDIS constant first (preferred), then falls back to
  # $redis global variable. Returns nil if neither is available.
  #
  # @return [Redis, nil] Redis client or nil
  # @api private
  def self.redis_client
    return REDIS if defined?(REDIS)
    return $redis if defined?($redis)
    nil
  end
end
