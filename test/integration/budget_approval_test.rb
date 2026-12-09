require "test_helper"

class BudgetApprovalTest < ActionDispatch::IntegrationTest
  setup do
    @unit = finance_units(:main)
    @year = Date.current.year
    @expense = finance_categories(:two)
    @budget = FinanceBudget.create!(finance_unit: @unit, year: @year)
    @budget.lines.create!(finance_category: @expense, amount: 50_000)
    post user_session_path, params: { user: { email: users(:one).email, password: "password" } }
  end

  test "approving records the date and locks the budget; unlocking makes it a draft again" do
    get admin_budget_path(@year, finance_unit_id: @unit.id)
    assert_select "[data-budget-status]", text: "Draft"

    post admin_budget_approval_path(@year, finance_unit_id: @unit.id), params: { approved_on: (Date.current - 2).iso8601 }
    assert_redirected_to admin_budget_path(@year, finance_unit_id: @unit.id)
    assert_equal [ Date.current - 2, users(:one) ], [ @budget.reload.approved_on, @budget.approved_by ]

    follow_redirect!
    assert_select "[data-budget-status]", text: "Approved"
    assert_select "[data-budget-approval]", text: /Approved on #{(Date.current - 2).strftime("%-d %B %Y")}/
    assert_select "a", text: "Edit budget", count: 0

    get edit_admin_budget_path(@year, finance_unit_id: @unit.id)
    assert_redirected_to admin_budget_path(@year, finance_unit_id: @unit.id)
    patch admin_budget_path(@year), params: { finance_unit_id: @unit.id, amounts: { @expense.id => "1" } }
    assert_equal 50_000, @budget.lines.first.reload.amount

    get admin_activities_path(kind: "budgets")
    assert_select "[data-activity=budget_status]", text: /approved the #{@year} budget/

    delete admin_budget_approval_path(@year, finance_unit_id: @unit.id)
    assert_not @budget.reload.approved?
    get edit_admin_budget_path(@year, finance_unit_id: @unit.id)
    assert_response :success
    get admin_activities_path(kind: "budgets")
    assert_select "[data-activity=budget_status]", text: /unlocked the #{@year} budget for changes/
  end

  test "an approval date in the future is refused" do
    post admin_budget_approval_path(@year, finance_unit_id: @unit.id), params: { approved_on: (Date.current + 1).iso8601 }

    assert_not @budget.reload.approved?
    assert_equal "The approval date can't be in the future.", flash[:alert]
  end

  test "there is nothing to approve without a budget" do
    post admin_budget_approval_path(@year + 1, finance_unit_id: @unit.id)

    assert_nil FinanceBudget.for(@unit, @year + 1)
    assert_equal "There is no #{@year + 1} budget to approve yet.", flash[:alert]
  end

  test "the budget PDF downloads for the meeting" do
    get admin_budget_path(@year, finance_unit_id: @unit.id, format: :pdf)

    assert_response :success
    assert_equal "application/pdf", response.media_type
    assert response.body.start_with?("%PDF")
  end
end
