## Unreleased

- `tsquery` falls back to a substring match of the query's words when it's
  only stop words, and matches nothing when it's only punctuation or emoji, or
  more than 3 stop words.
- `tsquery` takes `vector:`, a stored tsvector column to match instead, and
  `fallback_index: false` to keep the fallback off trigram indexes.

## 0.0.2

- Added `where.contains`/`where.does_not_contain` for postgres array columns
  (`@>`), e.g. `where.contains(post_ids: id)`. Takes one value or an array.

## 0.0.1

- Initial release, extracted from the `yiffspace` gem's generic
  `YiffSpace::Extensions::{Object,Hash,Enumerable,String}` and
  `YiffSpace::Extensions::ActiveRecord::WhereChain`, plus their `core_ext`
  global aliases.
