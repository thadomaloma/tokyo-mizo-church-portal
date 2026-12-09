require "application_system_test_case"

class ThemeToggleTest < ApplicationSystemTestCase
  test "the theme switch turns the dark theme on, remembers it, and turns it off" do
    user = users(:one)

    visit root_path
    fill_in "Email", with: user.email
    fill_in "Password", with: "password"
    click_button "Sign in"
    assert_text "Hello"

    # The desktop and phone headers each have one; only one shows at a time.
    toggle = "[data-controller=theme]"
    page.execute_script("document.documentElement.classList.remove('dark')")
    find(toggle).click
    assert_selector "html.dark"
    assert_selector "#{toggle}[aria-pressed=true]"

    visit admin_finance_transactions_path
    assert_selector "html.dark"

    find(toggle).click
    assert_no_selector "html.dark"
    assert_selector "#{toggle}[aria-pressed=false]"
  end
end
