## Unreleased

- Added `where.contains`/`where.does_not_contain` for postgres array columns
  (`@>`), e.g. `where.contains(post_ids: id)`. Takes one value or an array.

## 0.0.1

- Initial release, extracted from the `yiffspace` gem's generic
  `YiffSpace::Extensions::{Object,Hash,Enumerable,String}` and
  `YiffSpace::Extensions::ActiveRecord::WhereChain`, plus their `core_ext`
  global aliases.
