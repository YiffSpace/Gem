# frozen_string_literal: true

require("json")
require("net/http")
require("openssl")
require("uri")
require("zeitwerk")

module YiffSpace
  # Asks a shared rate limit service whether a request to a host can go out yet, it doesn't send anything itself
  class RateLimiter
    NETWORK_ERRORS = [SystemCallError, IOError, SocketError, Timeout::Error, OpenSSL::SSL::SSLError].freeze

    attr_reader(:url, :source, :timeout, :fail_open)

    # url is the service's url, like http://ratelimit.local. source is who's asking, shown on the service's status.
    # timeout is in seconds. fail_open lets requests go when the service can't be reached, instead of raising
    def initialize(url:, source: nil, timeout: 5, fail_open: false)
      @url = URI.join(url, "/check")
      @source = source
      @timeout = timeout
      @fail_open = fail_open
    end

    # Whether a request can go now. An allowed check counts as the request. A url is checked as its hostname
    def check(target)
      response = post(host_of(target))
      return Check.new(allowed: true, limit: nil, retry_after: 0) if response.nil?

      body = parse(response.body)
      limit = body["limit"] && Limit.new(rate: body["limit"]["rate"], burst: body["limit"]["burst"])
      return Check.new(allowed: true, limit: limit, retry_after: 0) if response.code == "200"

      # a second if it didn't say, so a bad reply can't make wait spin
      retry_after = body["retryAfter"].is_a?(Numeric) && body["retryAfter"].positive? ? body["retryAfter"] / 1000.0 : 1
      Check.new(allowed: false, limit: limit, retry_after: retry_after)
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

    def host_of(target)
      return target.host if target.is_a?(URI::Generic)

      URI.parse(target.to_s).host || target.to_s
    rescue URI::InvalidURIError
      target.to_s
    end

    def parse(text)
      parsed = JSON.parse(text)
      parsed.is_a?(Hash) ? parsed : {}
    rescue JSON::ParserError
      {}
    end

    def post(host)
      body = JSON.generate({ host: host, source: source }.compact)
      response = Net::HTTP.start(url.host, url.port, use_ssl: url.scheme == "https", open_timeout: timeout, read_timeout: timeout, write_timeout: timeout) do |http|
        http.post(url.path, body, "Content-Type" => "application/json")
      end
      return response if %w[200 429].include?(response.code)
      return nil if fail_open

      raise(Error, "#{url} returned #{response.code}: #{response.body}")
    rescue *NETWORK_ERRORS => e
      return nil if fail_open

      raise(Error, "couldn't reach #{url}: #{e.message}")
    end
  end
end

loader = Zeitwerk::Loader.for_gem_extension(YiffSpace)
loader.inflector.inflect({ "ratelimiter" => "RateLimiter" })
loader.setup
