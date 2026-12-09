require "test_helper"

class YearEndChecklistTest < ActionDispatch::IntegrationTest
  setup do
    @unit = finance_units(:main)
  end

  test "Home lists the months still open, next year's budget and the report in December" do
    travel_to Date.new(2026, 12, 9) do
      (1..10).each { |month| FinancePeriod.create!(finance_unit: @unit, year: 2026, month: month, status: :closed) }
      sign_in(users(:one))

      get admin_root_path
      assert_select "[data-year-end]", text: /Finishing 2026.*10 of 12 closed/m
      assert_select "[data-year-end] a[href='#{admin_finance_period_path(2026, 11, finance_unit_id: @unit.id)}']", text: "Nov"
      assert_select "[data-year-end] a[href='#{admin_finance_period_path(2026, 12, finance_unit_id: @unit.id)}']", text: "Dec"
      assert_select "[data-year-end] a[href*='#{edit_admin_budget_path(2027)}']", text: /Start from the 2026/
      assert_select "[data-year-end] a[href*='/admin/annual_reports/2026.pdf']"
    end
  end

  test "in January it is about last year, and it is gone by June" do
    travel_to Date.new(2027, 1, 10) do
      sign_in(users(:one))
      get admin_root_path
      assert_select "[data-year-end]", text: /Finishing 2026.*0 of 12 closed/m
    end

    travel_to Date.new(2027, 6, 1) do
      sign_in(users(:one))
      get admin_root_path
      assert_select "[data-year-end]", count: 0
    end
  end

  test "a read-only viewer does not see it" do
    viewer = users(:three)
    FinanceUnitMembership.create!(finance_unit: @unit, user: viewer, role: "viewer") unless viewer.finance_access?

    travel_to Date.new(2026, 12, 9) do
      sign_in(viewer)
      get admin_root_path
      assert_select "[data-balance-card]"
      assert_select "[data-year-end]", count: 0
    end
  end

  private

  def sign_in(user)
    post user_session_path, params: { user: { email: user.email, password: "password" } }
  end
end
