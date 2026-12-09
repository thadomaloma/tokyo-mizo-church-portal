require "test_helper"

class TwoStepSignInTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @secret = User.new_otp_secret
  end

  test "setting it up needs a code from the app, then shows recovery codes" do
    sign_in_with_password
    get admin_root_path
    assert_select "[data-two-step-suggestion]"

    get new_admin_two_step_path
    assert_select "[data-qr-code] img[src^='data:image/png;base64,']"
    secret = session[:two_step_setup]

    post admin_two_step_path, params: { code: "000000" }
    assert_not @user.reload.otp_enabled?

    post admin_two_step_path, params: { code: ROTP::TOTP.new(secret).now }
    assert @user.reload.otp_enabled?
    assert_select "[data-recovery-codes] li", count: 10

    get admin_root_path
    assert_select "[data-two-step-suggestion]", count: 0
  end

  test "with it on, the password alone does not sign in; the code from the app does, once" do
    @user.enable_otp!(@secret)

    sign_in_with_password
    assert_redirected_to new_user_two_step_path
    get admin_root_path
    assert_redirected_to new_user_session_path

    sign_in_with_password
    post user_two_step_path, params: { code: "123456" }
    assert_response :unprocessable_entity

    code = ROTP::TOTP.new(@secret).now
    post user_two_step_path, params: { code: code }
    assert_redirected_to admin_root_path, "back to the page asked for before signing in"
    get admin_root_path
    assert_response :success

    delete destroy_user_session_path
    sign_in_with_password
    post user_two_step_path, params: { code: code }
    assert_response :unprocessable_entity, "a code works only once"
  end

  test "a recovery code works once instead of the app" do
    codes = @user.enable_otp!(@secret)

    sign_in_with_password
    post user_two_step_path, params: { code: codes.first.upcase }
    assert_redirected_to authenticated_root_path
    assert_match(/9 recovery codes left/, flash[:notice])

    delete destroy_user_session_path
    sign_in_with_password
    post user_two_step_path, params: { code: codes.first }
    assert_response :unprocessable_entity
  end

  test "five wrong codes, or five minutes, mean starting again from the password" do
    @user.enable_otp!(@secret)

    sign_in_with_password
    4.times { post user_two_step_path, params: { code: "000000" } }
    post user_two_step_path, params: { code: "000000" }
    assert_redirected_to new_user_session_path
    post user_two_step_path, params: { code: ROTP::TOTP.new(@secret).now }
    assert_redirected_to new_user_session_path

    sign_in_with_password
    travel 6.minutes do
      post user_two_step_path, params: { code: ROTP::TOTP.new(@secret).now }
      assert_redirected_to new_user_session_path
    end
  end

  test "a wrong password is handled as before and never reaches the code step" do
    @user.enable_otp!(@secret)

    post user_session_path, params: { user: { email: @user.email, password: "wrong-password" } }
    assert_response :unprocessable_entity
    assert_nil session[:two_step]
  end

  test "resetting a forgotten password does not skip the code" do
    @user.enable_otp!(@secret)
    token = @user.send(:set_reset_password_token)

    put user_password_path, params: { user: { reset_password_token: token, password: "a-new-password-1", password_confirmation: "a-new-password-1" } }
    assert_redirected_to new_user_session_path
    get admin_root_path
    assert_redirected_to new_user_session_path

    post user_session_path, params: { user: { email: @user.email, password: "a-new-password-1" } }
    assert_redirected_to new_user_two_step_path
  end

  test "Remember me is kept through the code step" do
    @user.enable_otp!(@secret)

    post user_session_path, params: { user: { email: @user.email, password: "password", remember_me: "1" } }
    post user_two_step_path, params: { code: ROTP::TOTP.new(@secret).now }
    assert cookies["remember_user_token"].present?
  end

  test "turning it off needs the password" do
    @user.enable_otp!(@secret)
    sign_in_fully

    delete admin_two_step_path, params: { current_password: "nope" }
    assert @user.reload.otp_enabled?
    delete admin_two_step_path, params: { current_password: "password" }
    assert_not @user.reload.otp_enabled?
  end

  test "the Chairman can turn it off for a member who lost their phone" do
    member = users(:two)
    member.enable_otp!(User.new_otp_secret)
    sign_in_with_password

    get edit_admin_user_path(member)
    assert_select "[data-two-step-reset]"
    post admin_user_two_step_reset_path(member)
    assert_not member.reload.otp_enabled?
  end

  test "people who only view the books are not pressed to turn it on" do
    viewer = users(:three)
    viewer.finance_unit_memberships.destroy_all
    FinanceUnitMembership.create!(finance_unit: finance_units(:main), user: viewer, role: "viewer")
    post user_session_path, params: { user: { email: viewer.email, password: "password" } }

    get admin_root_path
    assert_select "[data-two-step-suggestion]", count: 0
  end

  private

  def sign_in_with_password
    post user_session_path, params: { user: { email: @user.email, password: "password" } }
  end

  def sign_in_fully
    sign_in_with_password
    post user_two_step_path, params: { code: ROTP::TOTP.new(@secret).now }
  end
end
