require "application_system_test_case"

class TransactionTypeSwitchTest < ApplicationSystemTestCase
  test "switching between income, expense and transfer keeps what was typed" do
    visit root_path
    fill_in "Email", with: users(:one).email
    fill_in "Password", with: "password"
    click_button "Sign in"
    assert_text "Hello"

    visit new_admin_finance_transaction_path(transaction_type: "expense")
    fill_in "Amount (¥)", with: "12500"
    fill_in "Note", with: "Christmas lights"
    fill_in "Date", with: Date.new(2026, 12, 6)

    click_link "Income"
    assert_selector "nav[aria-label='Transaction type'] a[aria-current=page]", text: "Income"
    assert_field "Amount (¥)", with: "12500"
    assert_field "Note", with: "Christmas lights"
    assert_field "Date", with: "2026-12-06"

    click_link "Transfer"
    assert_field "Amount (¥)", with: "12500"
  end
end
