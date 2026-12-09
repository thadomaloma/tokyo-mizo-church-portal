require "application_system_test_case"

class TwoStepSignInSystemTest < ApplicationSystemTestCase
  test "turning two-step sign-in on in Settings, then signing in with a code" do
    visit root_path
    fill_in "Email", with: users(:one).email
    fill_in "Password", with: "password"
    click_button "Sign in"
    assert_text "Hello"

    visit new_admin_two_step_path
    secret = find("[data-otp-key]", visible: :all).text(:all).delete(" ")
    fill_in "Code", with: ROTP::TOTP.new(secret).now
    click_button "Turn on"
    assert_selector "[data-recovery-codes] li", count: 10

    Capybara.reset_sessions!
    visit root_path
    fill_in "Email", with: users(:one).email
    fill_in "Password", with: "password"
    click_button "Sign in"
    assert_text "Enter your code"
    fill_in "Code", with: ROTP::TOTP.new(secret).at(Time.current + 30)
    click_button "Continue"
    assert_text "Hello"
  end
end
