require "test_helper"

module Enrichment
  class FanoutBudgetTest < ActiveSupport::TestCase
    test "reserves unique urls within the configured limit" do
      budget = FanoutBudget.new(limit: 2)

      assert budget.reserve(["fixture://actors/octocat", "fixture://actors/octocat"])
      assert_equal 1, budget.remaining

      assert budget.reserve(["fixture://repos/octo/example"])
      assert_equal 0, budget.remaining
    end

    test "rejects reservations that would exceed the limit" do
      budget = FanoutBudget.new(limit: 1)

      assert budget.reserve(["fixture://actors/octocat"])
      assert_not budget.reserve(["fixture://repos/octo/example"])
      assert_equal 0, budget.remaining
    end

    test "does not spend budget on nil or previously reserved urls" do
      budget = FanoutBudget.new(limit: 1)

      assert budget.reserve([nil, "fixture://actors/octocat"])
      assert budget.reserve([nil, "fixture://actors/octocat"])
      assert_equal 0, budget.remaining
    end
  end
end
