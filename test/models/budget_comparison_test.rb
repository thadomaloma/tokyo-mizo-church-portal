require "test_helper"

class BudgetComparisonTest < ActiveSupport::TestCase
  setup do
    @unit = finance_units(:main)
    FinanceCategory.install_system_catalog_for!(@unit)
    @tithe = category("income", "tithe")
    @rent = category("expense", "rent")
    @opening = category("income", "opening_balance")
    record("income", @opening, 9_000, Date.new(2030, 1, 1))
    record("income", @tithe, 450_000, Date.new(2030, 5, 3))
    record("expense", @rent, 330_000, Date.new(2030, 6, 1))
    FinanceBudget.create!(finance_unit: @unit, year: 2030).update_amounts({ @tithe.id => 400_000, @rent.id => 360_000 }, [ @tithe, @rent ])
    FinanceBudget.create!(finance_unit: @unit, year: 2031).update_amounts({ @tithe.id => 480_000, @rent.id => 360_000 }, [ @tithe, @rent ])
  end

  test "each category shows last year's budget and actual beside this year's plan" do
    comparison = BudgetComparison.new(@unit, 2031)

    tithe = comparison.income_rows.find { |row| row.name.start_with?("Tithe") }
    assert_equal [ 400_000, 450_000, 480_000 ], [ tithe.previous_budget, tithe.previous_actual, tithe.planned ]
    assert_equal [ 400_000, 450_000, 480_000 ], comparison.totals("income")
    assert_equal [ 360_000, 330_000, 360_000 ], comparison.totals("expense")
    assert_equal [ 40_000, 120_000, 120_000 ], comparison.net
  end

  test "opening balances and empty categories are left out" do
    names = BudgetComparison.new(@unit, 2031).income_rows.map(&:name)

    assert_equal [ @tithe.name ], names
  end

  test "rows come by group with subtotals, and carry this year's note" do
    FinanceBudget.for(@unit, 2031).lines.find_by!(finance_category: @rent).update!(note: "Children's room & hall: ¥30,000 × 12")
    comparison = BudgetComparison.new(@unit, 2031)

    group, rows, subtotals = comparison.grouped_rows("expense").first
    assert_equal [ "Facilities", [ 360_000, 330_000, 360_000 ] ], [ group, subtotals ]
    assert_equal "Children's room & hall: ¥30,000 × 12", rows.first.note
    assert BudgetPdf.new(comparison).render.start_with?("%PDF")
  end

  test "renders a PDF, approved or draft" do
    comparison = BudgetComparison.new(@unit, 2031)
    assert BudgetPdf.new(comparison).render.start_with?("%PDF")

    comparison.budget.approve!(users(:one), on: Date.new(2030, 12, 13))
    assert BudgetPdf.new(BudgetComparison.new(@unit, 2031)).render.start_with?("%PDF")
  end

  private

  def category(type, code)
    @unit.finance_categories.find_by!(code: code, category_type: type)
  end

  def record(type, category, amount, date)
    @unit.finance_transactions.create!(transaction_type: type, finance_category: category, amount: amount,
                                       transaction_date: date, payment_location: "cash", recorded_by: users(:one))
  end
end
