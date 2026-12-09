module Users
  # Sign-in with a cap on attempts per IP address, so passwords cannot be
  # guessed at speed. Devise's lockable also locks an account after
  # repeated failures, whatever IP they come from.
  #
  # When the person has two-step sign-in on, a right password is not enough:
  # they are not signed in yet, but sent to Users::TwoStepsController for
  # the code from their app. Wrong passwords, locked or inactive accounts
  # go through Devise as before.
  class SessionsController < Devise::SessionsController
    rate_limit to: 10, within: 3.minutes, only: :create,
               with: -> { redirect_to new_user_session_path, alert: "Too many sign-in attempts. Please wait a few minutes and try again." }

    def create
      user = two_step_user
      return super unless user

      session[:two_step] = { "user_id" => user.id, "remember" => params.dig(:user, :remember_me) == "1",
                             "started_at" => Time.current.to_i, "failures" => 0 }
      redirect_to new_user_two_step_path
    end

    private

    def two_step_user
      email = params.dig(:user, :email).to_s.strip.downcase
      user = User.find_for_authentication(email: email) if email.present?
      return unless user&.otp_enabled? && user.active_for_authentication?

      user if user.valid_password?(params.dig(:user, :password).to_s)
    end
  end
end
