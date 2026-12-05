# frozen_string_literal: true

module YiffSpace
  class RateLimiter
    # remaining is what's left in the current window, nil when nothing limits it.
    # retry_after is how long until it's worth checking again in seconds, 0 when allowed
    Check = Data.define(:allowed, :remaining, :retry_after) do
      alias_method(:allowed?, :allowed)
    end
  end
end
