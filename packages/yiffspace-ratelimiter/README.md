# YiffSpace::RateLimiter

A client for a shared rate limit service. It asks the service whether a request to a host can go out yet, and
doesn't send anything itself. The limits live in the service's config, so every app sharing one doesn't need to know
what they are, and each says who it is so the service can show who's using a limit. No dependency on the rest of
`yiffspace`.

The service is in [DonovanDMC/ServerConfig](https://github.com/DonovanDMC/ServerConfig) under `stacks/ratelimit`.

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
limiter = YiffSpace::RateLimiter.new(url: "http://ratelimit.local", source: "my-app")

# waits until it's allowed, then runs the block
limiter.run("https://e621.net/posts.json") { Net::HTTP.get(URI("https://e621.net/posts.json")) }

# or on its own
limiter.wait("e621.net")

# or just ask, an allowed check counts as the request
check = limiter.check("e621.net")
check.allowed?    # => false
check.retry_after # => 0.42, in seconds
check.limit       # => #<data YiffSpace::RateLimiter::Limit rate=2, burst=1>, nil when the host isn't limited
```

A url is checked as its hostname. Hosts the service has no limit for are always allowed.

### Options

| Option      | Default    |                                                                                                       |
|-------------|------------|-------------------------------------------------------------------------------------------------------|
| `url`       |            | The service's url                                                                                     |
| `source`    | *(none)*   | Who's asking, shown on the service's status. Shows as `unknown` without it                            |
| `timeout`   | `5`        | How long to wait for the service, in seconds                                                          |
| `fail_open` | `false`    | Let requests go when the service can't be reached, instead of raising `YiffSpace::RateLimiter::Error` |

## Contributing

Go away

## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).
