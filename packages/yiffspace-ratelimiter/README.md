# YiffSpace::RateLimiter

A client for [envoyproxy/ratelimit](https://github.com/envoyproxy/ratelimit). It asks the service whether a request
can go out yet, and doesn't send anything itself. The limits live in the service's config, so every app sharing one
doesn't need to know what they are. No dependency on the rest of `yiffspace`.

## Installation

Add this line to your application's Gemfile:

```ruby
gem "yiffspace-ratelimiter"
```

And then execute:

```bash
$ bundle install
```

## Usage

```ruby
limiter = YiffSpace::RateLimiter.new(url: "http://ratelimit.local")

# waits until it's allowed, then runs the block
limiter.run("https://e621.net/posts.json") { Net::HTTP.get(URI("https://e621.net/posts.json")) }

# or on its own
limiter.wait("e621.net")

# or just ask, an allowed check counts as the request
check = limiter.check("e621.net")
check.allowed?    # => false
check.remaining   # => 0, nil when nothing limits it
check.retry_after # => 0.42, in seconds
```

A url or hostname is checked as `{ host: <hostname> }`. Anything else can be checked with descriptors, in the order
they're nested in the service's config:

```ruby
limiter.check({ host: "e621.net", user: "123" })
# several at once, allowed only if every one is
limiter.check([{ host: "e621.net" }, { host: "e621.net", window: "second" }])
```

### Options

| Option      | Default    |                                                                                                      |
|-------------|------------|------------------------------------------------------------------------------------------------------|
| `url`       |            | The service's http port                                                                              |
| `domain`    | `outbound` | The domain the limits are under in the service's config                                              |
| `timeout`   | `5`        | How long to wait for the service, in seconds                                                         |
| `fail_open` | `false`    | Let requests go when the service can't be reached, instead of raising `YiffSpace::RateLimiter::Error` |

### Waiting

The service only says how long is left in whole seconds, so for second, minute, hour and day limits the wait is worked
out from the window instead. Those line up with the unix epoch, a per second limit resets on every whole second.
Everything else waits for what the service says.

## Contributing

Go away

## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).
