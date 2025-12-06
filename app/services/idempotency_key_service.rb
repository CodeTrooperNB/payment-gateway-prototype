class IdempotencyKeyService
  DEFAULT_TTL = 24.hours

  def self.generate(user_id:, prefix: "charge")
    "#{prefix}:#{user_id}:#{SecureRandom.uuid}"
  end

  def self.store(key:, payload:, ttl: DEFAULT_TTL)
    client = redis_client
    return false unless client

    client.set(key, JSON.dump(payload), ex: ttl, nx: true)
  end

  def self.fetch(key)
    client = redis_client
    return nil unless client

    value = client.get(key)
    value ? JSON.parse(value) : nil
  end

  def self.redis_client
    return REDIS if defined?(REDIS)
    return $redis if defined?($redis)
    nil
  end
end
