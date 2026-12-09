module Users
  # The second step of signing in: the 6-digit code from the authenticator
  # app, or a recovery code. The password step (SessionsController) leaves
  # who is signing in in the session for 5 minutes; five wrong codes, or
  # running out of time, means starting again from the password.
  class TwoStepsController < ApplicationController
    EXPIRES_IN = 5.minutes
    MAX_FAILURES = 5

    skip_before_action :authenticate_user!
    before_action :load_pending_user
    layout "devise"

    rate_limit to: 10, within: 5.minutes, only: :create,
               with: -> { redirect_to new_user_session_path, alert: "Too many tries. Please wait a few minutes and sign in again." }

    def new; end

    def create
      if @user.verify_otp(params[:code])
        finish("Signed in.")
      elsif @user.use_recovery_code!(params[:code])
        left = @user.recovery_codes_left
        finish("Signed in with a recovery code. #{helpers.pluralize(left, "recovery code")} left: get new ones in Settings if you need them.")
      else
        reject
      end
    end

    private

    def load_pending_user
      pending = session[:two_step]
      fresh = pending && Time.current.to_i - pending["started_at"].to_i < EXPIRES_IN
      @user = User.find_by(id: pending["user_id"]) if fresh
      return if @user&.otp_enabled? && @user.active_for_authentication?

      session.delete(:two_step)
      redirect_to new_user_session_path, alert: "Please sign in again."
    end

    def finish(notice)
      pending = session.delete(:two_step)
      @user.remember_me = pending["remember"]
      sign_in(:user, @user)
      redirect_to after_sign_in_path_for(@user), notice: notice
    end

    def reject
      session[:two_step]["failures"] += 1
      if session[:two_step]["failures"] >= MAX_FAILURES
        session.delete(:two_step)
        redirect_to new_user_session_path, alert: "Too many wrong codes. Please sign in again."
      else
        flash.now[:alert] = "That code didn't work. Check the app shows the right account and try the newest code."
        render :new, status: :unprocessable_entity
      end
    end
  end
end
