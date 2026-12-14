# frozen_string_literal: true

require("test_helper")

class QueryDSLTest < ActiveSupport::TestCase
  def options(...)
    YiffSpace::Search::QueryDSL.new(nil).custom(...).fields.first.last
  end

  test("custom keeps the type in the options") do
    assert_equal(:integer, options(:min_level, ->(q, _v) { q }, type: :integer)[:type])
  end

  test("custom doesn't need a type") do
    assert_equal({ type: nil, not: false, multi: true }, options(:min_level, ->(q, _v) { q }, multi: true))
  end
end
