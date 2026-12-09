require "test_helper"

class FinanceCategoriesManagementTest < ActionDispatch::IntegrationTest
  setup do
    @unit = finance_units(:main)
    FinanceCategory.install_system_catalog_for!(@unit)
    @rent = @unit.finance_categories.find_by!(code: "rent")
  end

  test "the Chairman adds a category that the forms and budget offer at once" do
    sign_in(users(:one))

    post admin_finance_categories_path(finance_unit_id: @unit.id),
         params: { finance_category: { name: "  Christmas Programme  ", category_type: "expense", group_name: "Worship & Ministry" } }
    category = @unit.finance_categories.find_by!(name: "Christmas Programme")
    assert_redirected_to admin_finance_categories_path(finance_unit_id: @unit.id)
    assert_not category.system_defined?
    assert_equal "Worship & Ministry", category.group

    get new_admin_finance_transaction_path(finance_unit_id: @unit.id, transaction_type: "expense")
    assert_select "option[value='#{category.id}']", text: "Christmas Programme"
    get edit_admin_budget_path(Date.current.year + 1, finance_unit_id: @unit.id)
    assert_select "input[name='amounts[#{category.id}]']"

    get admin_finance_categories_path(finance_unit_id: @unit.id)
    assert_select "[data-category-type=expense]", text: /Worship & Ministry.*Christmas Programme/m
  end

  test "a group must belong to the category's type" do
    sign_in(users(:one))

    assert_no_difference -> { FinanceCategory.count } do
      post admin_finance_categories_path(finance_unit_id: @unit.id),
           params: { finance_category: { name: "Odd", category_type: "income", group_name: "Facilities" } }
    end
    assert_response :unprocessable_entity
  end

  test "a fixed category keeps its name but can change group, and is hidden and shown again" do
    sign_in(users(:one))

    patch admin_finance_category_path(@rent), params: { finance_category: { name: "Renamed", group_name: "Administration" } }
    assert_equal [ "Church Rent (Biak In Rent)", "Administration" ], [ @rent.reload.name, @rent.group_name ]

    post admin_finance_category_archive_path(@rent)
    assert @rent.reload.archived?
    get new_admin_finance_transaction_path(finance_unit_id: @unit.id, transaction_type: "expense")
    assert_select "option[value='#{@rent.id}']", count: 0
    get admin_finance_categories_path(finance_unit_id: @unit.id)
    assert_select "[data-hidden-categories]", text: /Church Rent/

    delete admin_finance_category_archive_path(@rent)
    assert_not @rent.reload.archived?
  end

  test "an entry keeps its hidden category when edited" do
    sign_in(users(:one))
    entry = @unit.finance_transactions.create!(transaction_type: "expense", finance_category: @rent, amount: 5_000,
                                               transaction_date: Date.current, payment_location: "cash", recorded_by: users(:one))
    @rent.archive!

    get edit_admin_finance_transaction_path(entry)
    assert_select "option[value='#{@rent.id}'][selected]"
    patch admin_finance_transaction_path(entry), params: { finance_transaction: { amount: 6_000, finance_category_id: @rent.id } }
    assert_equal [ 6_000, @rent ], [ entry.reload.amount, entry.finance_category ]
  end

  test "opening balance can't be hidden, fixed categories can't be deleted, unused added ones can" do
    sign_in(users(:one))
    opening = @unit.finance_categories.find_by!(code: "opening_balance")

    post admin_finance_category_archive_path(opening)
    assert_not opening.reload.archived?

    assert_no_difference -> { FinanceCategory.count } do
      delete admin_finance_category_path(@rent)
    end

    added = @unit.finance_categories.create!(name: "Retreat", category_type: "expense")
    assert_difference -> { FinanceCategory.count }, -1 do
      delete admin_finance_category_path(added)
    end
  end

  test "treasurers and viewers can read the categories but not change them" do
    member = users(:three)
    FinanceUnitMembership.create!(finance_unit: @unit, user: member, role: "finance_secretary") unless member.finance_access?
    sign_in(member)

    get admin_finance_categories_path(finance_unit_id: @unit.id)
    assert_response :success
    assert_select "a", text: "Add category", count: 0

    assert_no_difference -> { FinanceCategory.count } do
      post admin_finance_categories_path(finance_unit_id: @unit.id), params: { finance_category: { name: "X", category_type: "expense" } }
    end
    post admin_finance_category_archive_path(@rent)
    assert_not @rent.reload.archived?
  end

  private

  def sign_in(user)
    post user_session_path, params: { user: { email: user.email, password: "password" } }
  end
end
