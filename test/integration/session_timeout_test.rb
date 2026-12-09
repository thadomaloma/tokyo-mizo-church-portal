require "test_helper"

class SessionTimeoutTest < ActionDispatch::IntegrationTest
  test "an hour without use signs a person out" do
    sign_in(remember: false)

    travel 59.minutes do
      get admin_root_path
      assert_response :success
    end

    travel 59.minutes + 61.minutes do
      get admin_root_path
      follow_redirect! while response.redirect? && !response.location.include?(new_user_session_path)
      assert_redirected_to new_user_session_path
      follow_redirect!
      assert_includes page_text, "Your session expired"
    end
  end

  test "Remember me keeps a person signed in on their own device" do
    sign_in(remember: true)

    travel 3.hours do
      get admin_root_path
      assert_response :success
    end
  end

  private

  def sign_in(remember:)
    post user_session_path, params: { user: { email: users(:one).email, password: "password", remember_me: remember ? "1" : "0" } }
  end
end
