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
    status, body = @replies.shift || [200, { allowed: true, retryAfter: 0, limit: nil }]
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

  LIMIT = { rate: 2, burst: 1 }.freeze

  def over(retry_after)
    [429, { allowed: false, retryAfter: retry_after, limit: LIMIT }]
  end

  def check(**)
    YiffSpace::RateLimiter::Check.new(**)
  end

  def test_checks_a_url_as_its_host_saying_whos_asking
    limiter(source: "tests").check("https://e621.net/posts.json?limit=1")
    limiter.check(URI("https://e926.net/"))
    assert_equal([{ "host" => "e621.net", "source" => "tests" }, { "host" => "e926.net" }], @service.bodies)
  end

  def test_checks_a_hostname
    limiter.check("e621.net")
    assert_equal([{ "host" => "e621.net" }], @service.bodies)
  end

  def test_passes_on_the_limit_when_allowed
    @service.replies << [200, { allowed: true, retryAfter: 0, limit: LIMIT }]
    assert_equal(check(allowed: true, limit: YiffSpace::RateLimiter::Limit.new(rate: 2, burst: 1), retry_after: 0), limiter.check("e621.net"))
  end

  def test_hosts_without_a_limit_have_none
    assert_equal(check(allowed: true, limit: nil, retry_after: 0), limiter.check("example.com"))
  end

  def test_says_how_long_to_wait_in_seconds_when_it_cant_go
    @service.replies << over(420)
    result = limiter.check("e621.net")
    refute_predicate(result, :allowed?)
    assert_in_delta(0.42, result.retry_after)
  end

  def test_waits_a_second_when_a_refusal_doesnt_say_how_long
    @service.replies << [429, "nope"]
    assert_equal(1, limiter.check("e621.net").retry_after)
  end

  def test_checks_again_after_waiting_until_its_allowed
    @service.replies.push(over(150), over(150))
    start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    assert_equal("ran", limiter.run("e621.net") { "ran" })
    assert_equal(3, @service.bodies.size)
    assert_operator(Process.clock_gettime(Process::CLOCK_MONOTONIC) - start, :>=, 0.3)
  end

  def test_raises_when_the_service_fails
    @service.replies << [503, { error: "redis is unavailable" }]
    assert_raises(YiffSpace::RateLimiter::Error) { limiter.check("e621.net") }
    assert_raises(YiffSpace::RateLimiter::Error) { YiffSpace::RateLimiter.new(url: "http://127.0.0.1:1").check("e621.net") }
  end

  def test_allows_everything_when_the_service_fails_with_fail_open
    @service.replies << [503, {}]
    allowed = check(allowed: true, limit: nil, retry_after: 0)
    assert_equal(allowed, limiter(fail_open: true).check("e621.net"))
    assert_equal(allowed, YiffSpace::RateLimiter.new(url: "http://127.0.0.1:1", fail_open: true).check("e621.net"))
  end
end
