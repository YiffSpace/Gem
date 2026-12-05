## Unreleased

- **Breaking:** talks to the new rate limit service in ServerConfig instead of envoyproxy/ratelimit. Checks take a
  host or url only, descriptors and `domain:` are gone.
- Added `source:`, so the service can show who's using a limit.
- `retry_after` is exactly how long until the host is free, from the service, instead of worked out from the window.
- `Check#remaining` is replaced by `Check#limit`.

## 0.0.1

- Initial release.
