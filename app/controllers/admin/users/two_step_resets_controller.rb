module Admin
  module Users
    # For a member who lost their phone and their recovery codes: the
    # Chairman or Secretary turns their two-step sign-in off, so they can
    # sign in with their password and set it up again.
    class TwoStepResetsController < BaseController
      before_action :require_super_admin!

      def create
        user = User.find(params[:user_id])
        user.disable_otp!
        redirect_to edit_admin_user_path(user), notice: "Two-step sign-in is off for #{user.name}. Ask them to set it up again."
      end
    end
  end
end
