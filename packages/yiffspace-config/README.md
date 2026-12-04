# YiffSpace::Config

Standalone ENV-backed config DSL (`YiffSpace::Config::Builder`), for
https://yiff.space and related projects. Not a Rails engine - no dependency
on `yiffspace` itself, only ActiveSupport.

## Installation

Add this line to your application's Gemfile:

```ruby
gem "yiffspace-config"
```

And then execute:

```bash
$ bundle install
```

## Usage

```ruby
class Config < YiffSpace::Config::Builder
  config(:some_value, required: true)
  config(:some_flag, :boolean) { false }
end
```

Or, for a builder per env prefix (each prefix always gives back the same
instance, with its own options):

```ruby
FemboyFans = YiffSpace::Config::Builder["FEMBOYFANS"]
FemboyFans.config(:some_value, required: true)
FemboyFans.some_value # from FEMBOYFANS_SOME_VALUE
```

A subclass uses the `CONFIG` prefix unless it sets `self.env_name = "..."`.

Values come from `<PREFIX>_<NAME>`, or from the file at `<PREFIX>_<NAME>_FILE`
(e.g. `/run/secrets/some_value`) if that's unset. Pass `file: false` to only
allow the plain variable, or `env: false` to ignore ENV entirely.

See `YiffSpace::Config::Builder` for the full API.

## Contributing

Go away

## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).
