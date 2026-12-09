require "test_helper"

class BudgetsWorkflowTest < ActionDispatch::IntegrationTest
  setup do
    @unit = finance_units(:main)
    @expense_category = finance_categories(:two)
    @year = Date.current.year
  end

  test "a manager creates a yearly budget and sees spending against it" do
    sign_in(users(:one))
    spend(30_000)

    get admin_budget_path(@year, finance_unit_id: @unit.id)
    assert_response :success
    assert_includes page_text, "No budget for #{@year} yet"

    patch admin_budget_path(@year), params: { finance_unit_id: @unit.id, amounts: { @expense_category.id => "120,000" } }
    assert_redirected_to admin_budget_path(@year, finance_unit_id: @unit.id)

    budget = FinanceBudget.for(@unit, @year)
    assert_equal 120_000, budget.planned_total

    spent = BudgetProgress.new(@unit, @year).spent_total
    assert_operator spent, :>=, 30_000

    follow_redirect!
    assert_select "[data-budget-summary]", text: /¥#{spent.to_fs(:delimited)}.*¥120,000/m
    assert_select "li", text: /Fixture Expense/
  end

  test "next year's budget can start from this year's budget or actual figures without saving" do
    sign_in(users(:one))
    budget = FinanceBudget.create!(finance_unit: @unit, year: @year)
    budget.lines.create!(finance_category: @expense_category, amount: 50_000)
    spend(12_345)
    spent = @unit.finance_transactions.expense.where(transaction_date: Date.current.all_year, finance_category: @expense_category).sum(:amount)
    field = "input[name='amounts[#{@expense_category.id}]']"

    get edit_admin_budget_path(@year + 1, finance_unit_id: @unit.id)
    assert_select "a", text: "#{@year} budget"
    assert_select "a", text: "#{@year} actual"
    assert_select "#{field}:not([value])"

    get edit_admin_budget_path(@year + 1, finance_unit_id: @unit.id, from: "budget")
    assert_select "#{field}[value='50000']"
    assert_includes page_text, "nothing is saved until you press Save budget"

    get edit_admin_budget_path(@year + 1, finance_unit_id: @unit.id, from: "actual")
    assert_select "#{field}[value='#{(spent / 1_000.0).ceil * 1_000}']"

    assert_nil FinanceBudget.for(@unit, @year + 1)
  end

  test "a budget for a year outside the app's range is refused, not saved as this year's" do
    sign_in(users(:one))

    patch admin_budget_path(1999), params: { finance_unit_id: @unit.id, amounts: { @expense_category.id => "777" } }

    assert_redirected_to admin_budget_path(@year, finance_unit_id: @unit.id)
    assert_equal "There is no budget for 1999.", flash[:alert]
    assert_nil FinanceBudget.for(@unit, @year)
  end

  test "each line can carry a note, and the budget is laid out by group with subtotals" do
    sign_in(users(:one))
    FinanceCategory.install_system_catalog_for!(@unit)
    rent = @unit.finance_categories.find_by!(code: "rent")
    utilities = @unit.finance_categories.find_by!(code: "utilities")

    get edit_admin_budget_path(@year, finance_unit_id: @unit.id)
    assert_select "h3", text: "Facilities"
    assert_select "input[name='notes[#{rent.id}]']"

    patch admin_budget_path(@year), params: { finance_unit_id: @unit.id,
                                              amounts: { rent.id => "360,000", utilities.id => "72000" },
                                              notes: { rent.id => "  ¥30,000 × 12 months ", utilities.id => "" } }
    lines = FinanceBudget.for(@unit, @year).lines.index_by(&:finance_category_id)
    assert_equal [ "¥30,000 × 12 months", nil ], [ lines[rent.id].note, lines[utilities.id].note ]

    follow_redirect!
    assert_select "h3", text: "Facilities"
    assert_includes page_text, "¥0 / ¥432,000"
    assert_includes page_text, "¥30,000 × 12 months"

    get edit_admin_budget_path(@year + 1, finance_unit_id: @unit.id, from: "budget")
    assert_select "input[name='notes[#{rent.id}]'][value='¥30,000 × 12 months']"
  end

  test "clearing an amount removes that line" do
    sign_in(users(:one))
    budget = FinanceBudget.create!(finance_unit: @unit, year: @year)
    budget.lines.create!(finance_category: @expense_category, amount: 5_000)

    patch admin_budget_path(@year), params: { finance_unit_id: @unit.id, amounts: { @expense_category.id => "" } }

    assert_equal 0, budget.reload.lines.count
  end

  test "invalid amounts are rejected without changing the budget" do
    sign_in(users(:one))

    patch admin_budget_path(@year), params: { finance_unit_id: @unit.id, amounts: { @expense_category.id => "abc" } }

    assert_response :unprocessable_entity
    assert_nil FinanceBudget.for(@unit, @year)
  end

  test "income can be budgeted as expected giving, but opening balances cannot" do
    budget = FinanceBudget.create!(finance_unit: @unit, year: @year)
    assert budget.lines.new(finance_category: finance_categories(:one), amount: 1_000).valid?

    opening = FinanceCategory.create!(finance_unit: @unit, name: "Opening Balance", code: "opening_balance", category_type: "income")
    assert_not budget.lines.new(finance_category: opening, amount: 1_000).valid?
  end

  test "a budget with income shows whether it balances, planned and so far" do
    sign_in(users(:one))
    income_category = finance_categories(:one)
    income_category.update_columns(system_defined: true, code: "offering", description: FinanceCategory::SYSTEM_DESCRIPTION)
    @expense_category.update_columns(system_defined: true, code: "rent", description: FinanceCategory::SYSTEM_DESCRIPTION)

    get edit_admin_budget_path(@year, finance_unit_id: @unit.id)
    assert_select "h2", text: "Income (expected)"
    assert_select "h2", text: "Expenses (planned)"
    assert_select "input[name='amounts[#{income_category.id}]'][data-budget-totals-target=income]"

    patch admin_budget_path(@year), params: { finance_unit_id: @unit.id,
                                              amounts: { income_category.id => "100,000", @expense_category.id => "120,000" } }
    progress = BudgetProgress.new(@unit, @year)
    assert_equal 100_000, progress.income_planned_total
    assert_equal 120_000, progress.planned_total
    assert_equal(-20_000, progress.planned_net)

    follow_redirect!
    assert_select "[data-budget-balance]", text: /Planned for #{@year}.*¥100,000.*¥120,000.*Deficit ¥20,000.*So far/m
    assert_select "[data-budget-income]", text: /Income/
  end

  test "budget progress reports over-budget and unplanned spending" do
    budget = FinanceBudget.create!(finance_unit: @unit, year: @year)
    budget.lines.create!(finance_category: @expense_category, amount: 10_000)
    spend(12_000)

    progress = BudgetProgress.new(@unit, @year)

    assert progress.lines.first.over?
    assert_operator progress.percent_used, :>=, 120
    assert_equal :over, progress.status
    assert_equal 0, progress.unplanned_spending
  end

  test "viewers without manager rights cannot edit the budget" do
    viewer = User.create!(name: "Viewer", email: "viewer@example.com", password: "secure-password", role: :finance_secretary)
    FinanceUnitMembership.create!(finance_unit: @unit, user: viewer, role: "viewer")
    post user_session_path, params: { user: { email: viewer.email, password: "secure-password" } }

    get admin_budget_path(@year, finance_unit_id: @unit.id)
    assert_response :success

    get edit_admin_budget_path(@year, finance_unit_id: @unit.id)
    assert_redirected_to admin_budget_path(@year, finance_unit_id: @unit.id)
  end

  test "the dashboard shows the budget card" do
    sign_in(users(:one))
    budget = FinanceBudget.create!(finance_unit: @unit, year: @year)
    budget.lines.create!(finance_category: @expense_category, amount: 10_000)
    spend(5_000)

    get admin_root_path

    assert_select "[data-budget-card]", text: /#{BudgetProgress.new(@unit, @year).percent_used}%/
  end

  private

  def spend(amount)
    @unit.finance_transactions.create!(
      transaction_type: "expense", amount: amount, transaction_date: Date.current,
      payment_location: "cash", finance_category: @expense_category, recorded_by: users(:one)
    )
  end

  def sign_in(user)
    post user_session_path, params: { user: { email: user.email, password: "password" } }
  end
end
