require "test_helper"

class BalanceChecksTest < ActionDispatch::IntegrationTest
  setup do
    @unit = finance_units(:main)
    @year, @month = 2030, 3
    @unit.finance_transactions.create!(transaction_type: "income", finance_category: finance_categories(:one), amount: 50_000,
                                       transaction_date: Date.new(@year, @month, 5), payment_location: "bank", recorded_by: users(:one))
    @bank = FinanceSummary.new(@unit).account_balance("bank", on: Date.new(@year, @month, -1))
    sign_in(users(:one))
  end

  test "the bank statement balance is compared with the app's bank balance" do
    get period_path
    assert_select "[data-balance-check=bank]", text: /Not checked/
    assert_select "[data-closing-warnings]", text: /Bank has not been checked against the bank statement/

    post checks_path, params: { location: "bank", actual_balance: @bank.to_fs(:delimited) }
    follow_redirect!
    assert_select "[data-balance-check=bank]", text: /Matches/
    assert_select "[data-closing-warnings]", text: /Bank/, count: 0

    post checks_path, params: { location: "bank", actual_balance: (@bank - 330).to_s, note: "Bank fee in March" }
    follow_redirect!
    assert_select "[data-balance-check=bank]", text: /Differs by ¥330.*less than the app shows.*Bank fee in March/m
    assert_select "[data-closing-warnings]", text: /Bank differs from the statement by ¥330/
    assert_equal 1, BalanceCheck.where(location: "bank").count
  end

  test "a warning never stops the month from closing" do
    post admin_finance_period_closure_path(@year, @month, finance_unit_id: @unit.id)
    assert FinancePeriod.closed_on?(@unit, Date.new(@year, @month, 1))
  end

  test "a closed month's checks can't be changed or cleared" do
    post checks_path, params: { location: "bank", actual_balance: @bank.to_s }
    FinancePeriod.create!(finance_unit: @unit, year: @year, month: @month, status: :closed)

    post checks_path, params: { location: "bank", actual_balance: "1" }
    assert_match(/is closed/, flash[:alert])
    delete admin_finance_period_balance_check_path(@year, @month, "bank", finance_unit_id: @unit.id)
    assert_equal @bank, BalanceCheck.sole.actual_balance

    get period_path
    assert_select "[data-balance-check=bank] form", count: 0
  end

  test "an amount that isn't whole yen is refused" do
    post checks_path, params: { location: "bank", actual_balance: "12.5" }
    assert_equal "Enter the balance as a whole number of yen.", flash[:alert]
    assert_equal 0, BalanceCheck.count
  end

  test "a viewer sees the checks but can't record one" do
    viewer = users(:three)
    viewer.finance_unit_memberships.destroy_all
    FinanceUnitMembership.create!(finance_unit: @unit, user: viewer, role: "viewer")
    delete destroy_user_session_path
    sign_in(viewer)

    get period_path
    assert_select "[data-balance-checks]"
    assert_select "[data-balance-check=bank] form", count: 0
    post checks_path, params: { location: "bank", actual_balance: "1" }
    assert_equal 0, BalanceCheck.count
  end

  private

  def period_path = admin_finance_period_path(@year, @month, finance_unit_id: @unit.id)
  def checks_path = admin_finance_period_balance_checks_path(@year, @month, finance_unit_id: @unit.id)

  def sign_in(user)
    post user_session_path, params: { user: { email: user.email, password: "password" } }
  end
end
