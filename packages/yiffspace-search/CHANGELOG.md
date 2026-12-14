## 0.0.2

- Added `type:` to `QueryDSL#custom`, e.g. `custom(:min_level, ->(q, v) { ... }, type: :integer)`.
  It's kept in the field's options for things like API documentation, and
  doesn't change how the param is searched.

## 0.0.1

- Initial release, extracted from the `yiffspace` gem's `YiffSpace::Search::QueryBuilder`/`QueryDSL`/`QueryHelper`.
