# frozen_string_literal: true

module YiffSpace
  class RateLimiter
    # limit is the host's limit, nil when it isn't limited. retry_after is how long until it can go in seconds, 0 when allowed
    Check = Data.define(:allowed, :limit, :retry_after) do
      alias_method(:allowed?, :allowed)
    end
  end
end
