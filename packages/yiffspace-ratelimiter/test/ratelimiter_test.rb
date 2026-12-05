# frozen_string_literal: true

require("minitest/autorun")
require("socket")
require("yiffspace/ratelimiter")

# Answers each request with the next reply, and keeps what was sent
class FakeService
  attr_reader(:bodies, :replies, :url)

  def initialize
    @server = TCPServer.new("127.0.0.1", 0)
    @url = "http://127.0.0.1:#{@server.addr[1]}"
    @bodies = []
    @replies = []
    @thread = Thread.new { loop { answer(@server.accept) } }
  end

  def close
    @thread.kill
    @server.close
  end

  private

  def answer(client)
    length = 0
    while (line = client.gets) && line != "\r\n"
      length = line.split(":", 2)[1].to_i if line.downcase.start_with?("content-length:")
    end
    @bodies << JSON.parse(client.read(length))
    status, body = @replies.shift || [200, {}]
    body = JSON.generate(body)
    client.write("HTTP/1.1 #{status} X\r\nContent-Type: application/json\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}")
  ensure
    client.close
  end
end

class RateLimiterTest < Minitest::Test
  def setup
    @service = FakeService.new
  end

  def teardown
    @service.close
  end

  def limiter(**)
    YiffSpace::RateLimiter.new(url: @service.url, **)
  end

  def over(unit, reset = "1s")
    [429, { overallCode: "OVER_LIMIT", statuses: [{ code: "OVER_LIMIT", currentLimit: { requestsPerUnit: 1, unit: unit }, durationUntilReset: reset }] }]
  end

  def test_checks_a_url_as_its_host
    limiter.check("https://e621.net/posts.json?limit=1")
    assert_equal([{ "domain" => "outbound", "descriptors" => [{ "entries" => [{ "key" => "host", "value" => "e621.net" }] }] }], @service.bodies)
  end

  def test_checks_a_hostname_a_descriptor_or_several
    rate_limiter = limiter(domain: "other")
    rate_limiter.check("e621.net")
    rate_limiter.check([{ host: "e621.net" }, { host: "e621.net", window: "second" }])
    host = { "key" => "host", "value" => "e621.net" }
    assert_equal([{ "domain" => "other", "descriptors" => [{ "entries" => [host] }] },
                  { "domain" => "other", "descriptors" => [{ "entries" => [host] }, { "entries" => [host, { "key" => "window", "value" => "second" }] }] },],
                 @service.bodies)
  end

  def test_says_whats_left_when_allowed
    @service.replies << [200, { overallCode: "OK", statuses: [{ code: "OK", currentLimit: { requestsPerUnit: 2, unit: "SECOND" }, limitRemaining: 1 }] }]
    assert_equal(YiffSpace::RateLimiter::Check.new(allowed: true, remaining: 1, retry_after: 0), limiter.check("e621.net"))
  end

  def test_says_nothings_left_for_hosts_without_a_limit
    @service.replies << [200, { overallCode: "OK", statuses: [{ code: "OK" }] }]
    assert_equal(YiffSpace::RateLimiter::Check.new(allowed: true, remaining: nil, retry_after: 0), limiter.check("example.com"))
  end

  def test_waits_until_the_next_window_when_over
    @service.replies << over("SECOND")
    result = limiter.check("e621.net")
    refute_predicate(result, :allowed?)
    assert_equal(0, result.remaining)
    assert_operator(result.retry_after, :>, 0)
    assert_operator(result.retry_after, :<=, 1.005)
  end

  def test_uses_duration_until_reset_for_units_it_cant_line_up
    @service.replies << over("WEEK", "3600.5s")
    assert_in_delta(3600.5, limiter.check("e621.net").retry_after)
  end

  def test_checks_again_until_its_allowed
    @service.replies.push(over("SECOND"), over("SECOND"))
    start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    assert_equal("ran", limiter.run("e621.net") { "ran" })
    assert_equal(3, @service.bodies.size)
    assert_operator(Process.clock_gettime(Process::CLOCK_MONOTONIC) - start, :>=, 1)
  end

  def test_raises_when_the_service_fails
    @service.replies << [500, "oops"]
    assert_raises(YiffSpace::RateLimiter::Error) { limiter.check("e621.net") }
    assert_raises(YiffSpace::RateLimiter::Error) { YiffSpace::RateLimiter.new(url: "http://127.0.0.1:1").check("e621.net") }
  end

  def test_allows_everything_when_the_service_fails_with_fail_open
    @service.replies << [500, "oops"]
    allowed = YiffSpace::RateLimiter::Check.new(allowed: true, remaining: nil, retry_after: 0)
    assert_equal(allowed, limiter(fail_open: true).check("e621.net"))
    assert_equal(allowed, YiffSpace::RateLimiter.new(url: "http://127.0.0.1:1", fail_open: true).check("e621.net"))
  end
end
