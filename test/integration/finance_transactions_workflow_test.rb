require "test_helper"

class FinanceTransactionsWorkflowTest < ActionDispatch::IntegrationTest
  test "finance page excludes the retired monthly summary and keeps the full ledger" do
    sign_in(users(:one))
    category = finance_categories(:two)
    first = create_transaction(category: category, description: "monthly summary removal one")
    second = create_transaction(category: category, description: "monthly summary removal two")

    get admin_finance_transactions_path(finance_unit_id: finance_units(:main).id)

    assert_response :success
    assert_select "section", text: /Monthly Summary/, count: 0
    assert_match first.description, response.body
    assert_match second.description, response.body
  end

  test "new entry form shows concise fixed categories without an add option" do
    sign_in(users(:one))

    get new_admin_finance_transaction_path(
      finance_unit_id: finance_units(:main).id,
      transaction_type: "expense"
    )

    assert_response :success
    assert_select "select[name='finance_transaction[finance_category_id]'] option", text: /Fixture Expense/
    assert_no_match(/Fixed expense category for tests/, response.body)
    assert_no_match(/Add New Category/, response.body)
    assert_select "label", text: "Note"
  end

  test "the categories page lists categories without their descriptions" do
    sign_in(users(:one))

    get admin_finance_categories_path(finance_unit_id: finance_units(:main).id)

    assert_response :success
    assert_select "h1", text: "Categories"
    assert_match(/Fixture Income/, response.body)
    assert_match(/Fixture Expense/, response.body)
    assert_no_match(/Fixed income category for tests/, response.body)
    assert_no_match(/Fixed expense category for tests/, response.body)
  end

  test "creates an entry with an assigned fixed category" do
    sign_in(users(:one))
    category = finance_categories(:two)

    assert_no_difference "FinanceCategory.count" do
      assert_difference "FinanceTransaction.count", 1 do
        post admin_finance_transactions_path, params: {
          finance_unit_id: finance_units(:main).id,
          finance_transaction: {
            transaction_type: "expense",
            finance_category_id: category.id,
            amount: 1_200,
            transaction_date: Date.current,
            payment_location: "cash"
          }
        }
      end
    end

    transaction = FinanceTransaction.order(:created_at).last
    assert_equal category, transaction.finance_category
    assert_redirected_to admin_finance_transactions_path(finance_unit_id: finance_units(:main).id)
  end

  test "rejects a hidden category or one from another unit" do
    sign_in(users(:one))
    hidden_category = FinanceCategory.create!(
      name: "Freestyle Description",
      category_type: "expense",
      finance_unit: finance_units(:main),
      archived_at: Time.current
    )
    other_unit = FinanceUnit.create!(name: "Youth Fund", unit_type: "fund")
    other_category = FinanceCategory.create!(name: "Youth Expense", category_type: "expense", finance_unit: other_unit)

    [ hidden_category, other_category ].each do |category|
      assert_no_difference "FinanceTransaction.count" do
        post admin_finance_transactions_path, params: {
          finance_unit_id: finance_units(:main).id,
          finance_transaction: {
            transaction_type: "expense",
            finance_category_id: category.id,
            amount: 1_200,
            transaction_date: Date.current,
            payment_location: "cash"
          }
        }
      end
      assert_response :unprocessable_entity
    end
  end

  test "rejects an arbitrary category id" do
    sign_in(users(:one))
    legacy_category = FinanceCategory.create!(
      name: "Another Hidden",
      category_type: "expense",
      finance_unit: finance_units(:main),
      archived_at: Time.current
    )

    assert_no_difference "FinanceTransaction.count" do
      post admin_finance_transactions_path, params: {
        finance_unit_id: finance_units(:main).id,
        finance_transaction: {
          transaction_type: "expense",
          finance_category_id: legacy_category.id,
          amount: 1_200,
          transaction_date: Date.current,
          payment_location: "cash"
        }
      }
    end

    assert_response :unprocessable_entity
  end

  test "ledger search matches description and category name" do
    sign_in(users(:one))
    category = FinanceCategory.create!(name: "Distinctive Category", category_type: "expense", finance_unit: finance_units(:main))
    matching = create_transaction(category: category, description: "Distinctive keyword ZEBRA")
    other_category = FinanceCategory.create!(name: "Other", category_type: "expense", finance_unit: finance_units(:main))
    non_matching = create_transaction(category: other_category, description: "unrelated entry")

    get admin_finance_transactions_path(finance_unit_id: finance_units(:main).id, q: "ZEBRA")

    assert_response :success
    assert_match matching.description, response.body
    assert_no_match(/unrelated entry/, response.body)
  end

  test "the new entry form keeps values carried over from another type" do
    sign_in(users(:one))

    get new_admin_finance_transaction_path(finance_unit_id: finance_units(:main).id, transaction_type: "income",
                                           amount: "12500", description: "Christmas lights", transaction_date: "2026-12-06",
                                           payment_location: "bank")
    assert_select "input[name='finance_transaction[amount]'][value='12500']"
    assert_select "input[name='finance_transaction[description]'][value='Christmas lights']"
    assert_select "input[name='finance_transaction[transaction_date]'][value='2026-12-06']"
    assert_select "select[name='finance_transaction[payment_location]'] option[selected][value=bank]"

    get new_admin_finance_transaction_path(finance_unit_id: finance_units(:main).id, amount: "abc", transaction_date: "nope", payment_location: "safe")
    assert_select "input[name='finance_transaction[amount]']:not([value])"
    assert_select "input[name='finance_transaction[transaction_date]'][value='#{Date.current.iso8601}']"
  end

  test "ledger search finds an amount, typed with or without commas and yen" do
    sign_in(users(:one))
    category = FinanceCategory.create!(name: "Amount Search", category_type: "expense", finance_unit: finance_units(:main))
    create_transaction(category: category, description: "the one to find").update!(amount: 12_345)
    create_transaction(category: category, description: "a different amount")

    [ "12,345", "¥12345", "12345" ].each do |query|
      get admin_finance_transactions_path(finance_unit_id: finance_units(:main).id, q: query)
      assert_match(/the one to find/, response.body)
      assert_no_match(/a different amount/, response.body)
    end
  end

  test "ledger date filter keeps entries between the two dates and totals them" do
    sign_in(users(:one))
    category = FinanceCategory.create!(name: "Date Filter", category_type: "expense", finance_unit: finance_units(:main))
    create_transaction(category: category, description: "early entry").update!(transaction_date: Date.new(2026, 3, 1))
    create_transaction(category: category, description: "inside entry").update!(transaction_date: Date.new(2026, 3, 15), amount: 7_000)
    create_transaction(category: category, description: "late entry").update!(transaction_date: Date.new(2026, 4, 1))

    get admin_finance_transactions_path(finance_unit_id: finance_units(:main).id, from: "2026-03-10", to: "2026-03-31")

    assert_match(/inside entry/, response.body)
    assert_no_match(/early entry|late entry/, response.body)
    assert_select "[data-filter-totals]", text: /1 record matching.*expenses ¥7,000/m

    get admin_finance_transactions_path(finance_unit_id: finance_units(:main).id, from: "2026-03-31", to: "2026-03-10")
    assert_match(/inside entry/, response.body)
  end

  test "the category filter leaves out hidden categories nothing was ever entered in" do
    sign_in(users(:one))
    unused = FinanceCategory.create!(name: "Leftover Unused", category_type: "expense", finance_unit: finance_units(:main), archived_at: Time.current)
    used = FinanceCategory.create!(name: "Hidden But Used", category_type: "expense", finance_unit: finance_units(:main))
    create_transaction(category: used, description: "old entry")
    used.archive!

    get admin_finance_transactions_path(finance_unit_id: finance_units(:main).id)
    assert_select "select[name=category_id] option", text: "Hidden But Used"
    assert_select "select[name=category_id] option", text: unused.name, count: 0
  end

  test "ledger category filter narrows results to the selected category" do
    sign_in(users(:one))
    category_a = FinanceCategory.create!(name: "Filter Category A", category_type: "expense", finance_unit: finance_units(:main))
    category_b = FinanceCategory.create!(name: "Filter Category B", category_type: "expense", finance_unit: finance_units(:main))
    in_category = create_transaction(category: category_a, description: "in category a")
    create_transaction(category: category_b, description: "in category b")

    get admin_finance_transactions_path(finance_unit_id: finance_units(:main).id, category_id: category_a.id)

    assert_response :success
    assert_match in_category.description, response.body
    assert_no_match(/in category b/, response.body)
  end

  test "invalid date on update returns validation errors instead of raising" do
    sign_in(users(:one))
    category = finance_categories(:two)
    transaction = create_transaction(category: category, description: "keep the original date")
    original_date = transaction.transaction_date

    patch admin_finance_transaction_path(transaction), params: {
      finance_transaction: {
        transaction_type: "expense",
        finance_category_id: category.id,
        amount: transaction.amount,
        transaction_date: "not-a-date",
        payment_location: "cash",
        description: transaction.description
      }
    }

    assert_response :unprocessable_entity
    assert_equal original_date, transaction.reload.transaction_date
  end


  test "the ledger paginates" do
    sign_in(users(:one))
    16.times { |index| create_transaction(category: finance_categories(:two), description: "page-test-#{index}") }

    get admin_finance_transactions_path(finance_unit_id: finance_units(:main).id, page: 2)

    assert_response :success
    assert_select "a[rel=prev]"
  end


  test "search treats % and _ as plain characters" do
    sign_in(users(:one))
    create_transaction(category: finance_categories(:two), description: "Paid 10% deposit")
    create_transaction(category: finance_categories(:two), description: "Plain note")

    get admin_finance_transactions_path(finance_unit_id: finance_units(:main).id, q: "%")

    assert_response :success
    assert_includes page_text, "Paid 10% deposit"
    assert_not_includes page_text, "Plain note"
    assert_includes page_text, "1 record matching"
  end

  test "a page past the end goes to the last page" do
    sign_in(users(:one))
    3.times { |index| create_transaction(category: finance_categories(:two), description: "overflow-#{index}") }

    get admin_finance_transactions_path(finance_unit_id: finance_units(:main).id, page: 9)

    assert_redirected_to admin_finance_transactions_path(finance_unit_id: finance_units(:main).id, page: 1)
  end

  test "deleting goes back to the page it was made from" do
    sign_in(users(:one))
    transaction = create_transaction(category: finance_categories(:two), description: "delete-from-report")
    report = admin_finance_period_path(Date.current.year, Date.current.month, finance_unit_id: finance_units(:main).id)

    delete admin_finance_transaction_path(transaction), headers: { "HTTP_REFERER" => "http://www.example.com#{report}" }

    assert_redirected_to "http://www.example.com#{report}"
  end

  test "the chosen finance unit stays selected on the other pages" do
    sign_in(users(:one))

    get admin_finance_transactions_path(finance_unit_id: finance_units(:naupang).id)
    get admin_accounts_path

    assert_response :success
    assert_select ".page-head-kicker", text: "Naupang Department"
  end

  test "filtering by account shows transfers as money in or out of it" do
    sign_in(users(:one))
    FinanceTransaction.create!(transaction_type: "transfer", finance_unit: finance_units(:main), recorded_by: users(:one),
                               amount: 700, transaction_date: Date.current, payment_location: "cash", transfer_to_location: "bank")

    get admin_finance_transactions_path(finance_unit_id: finance_units(:main).id, payment_location: "bank")

    assert_select "table.ledger td.num .money-in", text: /700/
  end


  test "a long note wraps and the category sits under it, so the action buttons stay in view" do
    sign_in(users(:one))
    create_transaction(category: finance_categories(:two), description: "https://example.com/a-very-long-link-without-any-spaces-0123456789")

    get admin_finance_transactions_path(finance_unit_id: finance_units(:main).id)

    assert_select "table.ledger thead th", text: "Category", count: 0
    assert_select "table.ledger td .wrap-anywhere", text: /a-very-long-link/
    assert_select "table.ledger td span.block", text: /Fixture Expense · EXP-/
    assert_select "table.ledger td a[title=Edit]"
  end

  private

  def create_transaction(category:, description:)
    FinanceTransaction.create!(
      transaction_type: "expense",
      finance_category: category,
      finance_unit: finance_units(:main),
      recorded_by: users(:one),
      amount: 500,
      transaction_date: Date.current,
      payment_location: "cash",
      description: description
    )
  end

  def sign_in(user)
    post user_session_path, params: { user: { email: user.email, password: "password" } }
  end
end
