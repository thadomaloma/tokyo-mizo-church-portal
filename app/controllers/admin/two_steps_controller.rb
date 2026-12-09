module Admin
  # Turning two-step sign-in on and off for your own account (Settings).
  # Setting up shows a QR code for the authenticator app, and turns it on
  # only once a code from the app proves the phone has it. Turning it off,
  # or getting new recovery codes, needs your password.
  class TwoStepsController < BaseController
    rate_limit to: 10, within: 15.minutes, only: %i[create destroy recovery_codes],
               with: -> { redirect_to admin_two_step_path, alert: "Too many tries. Please wait a few minutes and try again." }

    def show
      redirect_to new_admin_two_step_path unless current_user.otp_enabled?
    end

    def new
      return redirect_to(admin_two_step_path) if current_user.otp_enabled?

      @secret = session[:two_step_setup] ||= User.new_otp_secret
      @qr_code = RQRCode::QRCode.new(current_user.otp_provisioning_uri(@secret)).as_png(size: 240, border_modules: 2).to_data_url
    end

    def create
      secret = session[:two_step_setup]
      return redirect_to(new_admin_two_step_path) unless secret

      if TwoStepSignIn.code_matches?(secret, params[:code])
        session.delete(:two_step_setup)
        @codes = current_user.enable_otp!(secret)
        render :recovery_codes
      else
        redirect_to new_admin_two_step_path, alert: "That code didn't match. Check the time on your phone and try the newest code."
      end
    end

    def recovery_codes
      return redirect_to(admin_two_step_path, alert: "Your password was not right.") unless current_user.valid_password?(params[:current_password].to_s)

      @codes = current_user.regenerate_recovery_codes!
      render :recovery_codes
    end

    def destroy
      return redirect_to(admin_two_step_path, alert: "Your password was not right.") unless current_user.valid_password?(params[:current_password].to_s)

      current_user.disable_otp!
      redirect_to admin_settings_path, notice: "Two-step sign-in is off."
    end
  end
end
