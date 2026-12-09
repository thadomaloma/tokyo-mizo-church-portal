require "test_helper"

class OfferingsWorkflowTest < ActionDispatch::IntegrationTest
  setup do
    @unit = finance_units(:main)
    @tithe = FinanceCategory.create!(finance_unit: @unit, name: "Tithe (Sawm a Pakhat)", code: "tithe", category_type: "income",
                                     system_defined: true, description: FinanceCategory::SYSTEM_DESCRIPTION)
    @offering = finance_categories(:one)
    post user_session_path, params: { user: { email: users(:one).email, password: "password" } }
  end

  test "counters record a whole Sunday collection in one form" do
    get new_admin_offering_path(finance_unit_id: @unit.id)
    assert_response :success
    assert_select "input[name='sunday_offering[amounts][#{@tithe.id}]']"

    assert_difference -> { @unit.finance_transactions.income.count }, 2 do
      post admin_offerings_path(finance_unit_id: @unit.id), params: { sunday_offering: {
        transaction_date: "2026-10-11", payment_location: "cash",
        counted_by: "Mawia, Zuali", amounts: { @tithe.id => "45,000", @offering.id => "12000" }
      } }
    end

    assert_redirected_to admin_finance_transactions_path(finance_unit_id: @unit.id)
    assert_equal "Offering of ¥57,000 for 11 October saved.", flash[:notice]
    record = @unit.finance_transactions.find_by!(finance_category: @tithe)
    assert_equal 45_000, record.amount
    assert_equal "Sunday offering · Counted by: Mawia, Zuali", record.description
  end

  test "an empty or invalid count saves nothing" do
    assert_no_difference -> { FinanceTransaction.count } do
      post admin_offerings_path(finance_unit_id: @unit.id), params: { sunday_offering: { transaction_date: "2026-10-11", amounts: { @tithe.id => "" } } }
    end
    assert_response :unprocessable_entity

    assert_no_difference -> { FinanceTransaction.count } do
      post admin_offerings_path(finance_unit_id: @unit.id), params: { sunday_offering: { transaction_date: "2026-10-11", amounts: { @tithe.id => "12a" } } }
    end
    assert_response :unprocessable_entity
  end

  test "a Sunday already recorded is flagged and needs Add anyway to save again" do
    params = { transaction_date: "2026-10-11", payment_location: "cash", amounts: { @tithe.id => "45,000" } }
    post admin_offerings_path(finance_unit_id: @unit.id), params: { sunday_offering: params }

    get new_admin_offering_path(finance_unit_id: @unit.id, sunday_offering: { transaction_date: "2026-10-11" })
    assert_select "[data-already-recorded]", text: /11 October.*¥45,000/m

    assert_no_difference -> { FinanceTransaction.count } do
      post admin_offerings_path(finance_unit_id: @unit.id), params: { sunday_offering: params }
    end
    assert_response :unprocessable_entity
    assert_includes page_text, "already recorded"
    assert_select "input[type=checkbox][name='sunday_offering[add_anyway]']"

    assert_difference -> { FinanceTransaction.count }, 1 do
      post admin_offerings_path(finance_unit_id: @unit.id), params: { sunday_offering: params.merge(add_anyway: "1") }
    end
  end

  test "a closed month rejects the collection" do
    FinancePeriod.create!(finance_unit: @unit, year: 2026, month: 10, status: :closed)

    assert_no_difference -> { FinanceTransaction.count } do
      post admin_offerings_path(finance_unit_id: @unit.id), params: { sunday_offering: { transaction_date: "2026-10-11", amounts: { @tithe.id => "100" } } }
    end
    assert_response :unprocessable_entity
  end

  test "the monthly report reads like a treasurer statement" do
    @unit.finance_transactions.create!(transaction_type: "income", finance_category: @tithe, amount: 9_000,
                                       transaction_date: Date.new(2026, 10, 4), payment_location: "cash", recorded_by: users(:one))

    get admin_finance_period_path(2026, 10, finance_unit_id: @unit.id)
    assert_response :success
    assert_select "[data-statement]", text: /Opening balance.*Income.*Tithe.*¥9,000.*Expenses.*Closing balance/m
    assert_select "a[data-turbo='false'][href*='.pdf'][href*='start_month=10'][href*='end_month=10']", text: /Download PDF/
    assert_select "button", text: /Print/, count: 0
  end
end
