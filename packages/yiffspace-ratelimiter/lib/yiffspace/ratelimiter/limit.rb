# frozen_string_literal: true

module YiffSpace
  class RateLimiter
    # rate is requests a second, burst is how many can go at once after a quiet spell
    Limit = Data.define(:rate, :burst)
  end
end
