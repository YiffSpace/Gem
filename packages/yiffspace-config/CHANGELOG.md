## 0.1.1

- Added `unused_env`, which lists `<prefix>_` variables in ENV that don't map
  to any option (typos, removed options, or options with `env: false`).
- Added `on_unused_env { |name, value| ... }`, a handler called for each of
  those by `check_unused_env!` and `ensure_required_set!`.

## 0.1.0

- Added `Builder["PREFIX"]`, which returns one builder instance per env prefix,
  so several configs can live side by side.
- **Breaking:** builder state is now per class instead of shared by every
  subclass, so two `Builder` subclasses no longer see each other's options or
  `env_name`. Subclasses still inherit options defined on their parent.
- Added `<prefix>_<NAME>_FILE` support: when `<prefix>_<NAME>` is unset, the
  file at that path is read (trailing newline removed) and revived as usual.
  Disable per option with `file: false`; `env: false` disables it too.
- `env: false` is now actually honored - the option is never read from ENV.
- Fixed `subconfig` crashing when ActiveSupport's core extensions weren't
  already loaded (e.g. outside Rails).
- Fixed `ensure_required_set!` raising `NotImplementedError` instead of
  listing the missing options when a required option had no default.

## 0.0.1

- Initial release, extracted from the `yiffspace` gem's `YiffSpace::Config::Builder`.
