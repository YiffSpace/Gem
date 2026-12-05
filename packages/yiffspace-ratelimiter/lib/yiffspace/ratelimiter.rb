# frozen_string_literal: true

require("json")
require("net/http")
require("openssl")
require("uri")
require("zeitwerk")

module YiffSpace
  # Asks envoyproxy/ratelimit whether a request can go out yet, it doesn't send anything itself
  class RateLimiter
    # windows line up with the unix epoch, so these can say exactly when the next one starts. the service only gives whole seconds
    UNITS = { "SECOND" => 1, "MINUTE" => 60, "HOUR" => 3600, "DAY" => 86_400 }.freeze
    # a little past the edge, so a slightly slow clock here doesn't land in the old window
    MARGIN = 0.005
    NETWORK_ERRORS = [SystemCallError, IOError, SocketError, Timeout::Error, OpenSSL::SSL::SSLError].freeze

    attr_reader(:url, :domain, :timeout, :fail_open)

    # url is the service's http port, like http://ratelimit.local. timeout is in seconds.
    # fail_open lets requests go when the service can't be reached, instead of raising
    def initialize(url:, domain: "outbound", timeout: 5, fail_open: false)
      @url = URI.join(url, "/json")
      @domain = domain
      @timeout = timeout
      @fail_open = fail_open
    end

    # Whether a request can go now. An allowed check counts as the request.
    # A url or hostname is checked as { host: <hostname> }, anything else as descriptors, one hash each
    def check(target)
      response = post(descriptors(target))
      return open_check if response.nil?

      statuses = JSON.parse(response.body).fetch("statuses", [])
      limited = statuses.select { |status| status["currentLimit"] }
      remaining = limited.empty? ? nil : limited.map { |status| status.fetch("limitRemaining", 0) }.min
      return Check.new(allowed: true, remaining: remaining, retry_after: 0) if response.code == "200"

      now = Time.now.to_f
      over = statuses.select { |status| status["code"] == "OVER_LIMIT" }
      Check.new(allowed: false, remaining: remaining, retry_after: over.map { |status| wait_for(status, now) }.max || 1)
    end

    # Check until it's allowed. That last check counts as the request, so make it straight after
    def wait(target)
      loop do
        result = check(target)
        return result if result.allowed?

        sleep(result.retry_after)
      end
    end

    # Wait until it's allowed, then run the block
    def run(target)
      wait(target)
      yield
    end

    private

    def descriptors(target)
      case target
      when Array then target
      when Hash then [target]
      when URI::Generic then [{ host: target.host }]
      else [{ host: host_of(target.to_s) }]
      end
    end

    def host_of(target)
      URI.parse(target).host || target
    rescue URI::InvalidURIError
      target
    end

    def post(descriptors)
      body = { domain: domain, descriptors: descriptors.map { |descriptor| { entries: descriptor.map { |key, value| { key: key.to_s, value: value.to_s } } } } }
      response = Net::HTTP.start(url.host, url.port, use_ssl: url.scheme == "https", open_timeout: timeout, read_timeout: timeout, write_timeout: timeout) do |http|
        http.post(url.path, JSON.generate(body), "Content-Type" => "application/json")
      end
      return response if %w[200 429].include?(response.code)
      return nil if fail_open

      raise(Error, "#{url} returned #{response.code}: #{response.body}")
    rescue *NETWORK_ERRORS => e
      return nil if fail_open

      raise(Error, "couldn't reach #{url}: #{e.message}")
    end

    def open_check
      Check.new(allowed: true, remaining: nil, retry_after: 0)
    end

    def wait_for(status, now)
      unit = UNITS[status.dig("currentLimit", "unit")]
      return unit - (now % unit) + MARGIN if unit

      Float(status["durationUntilReset"].to_s.delete_suffix("s"), exception: false) || 1
    end
  end
end

loader = Zeitwerk::Loader.for_gem_extension(YiffSpace)
loader.inflector.inflect({ "ratelimiter" => "RateLimiter" })
loader.setup
