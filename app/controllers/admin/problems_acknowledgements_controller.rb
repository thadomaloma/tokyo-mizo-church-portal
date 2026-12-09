module Admin
  # "Mark all as seen" for the Problems list in Settings: the Home notice
  # goes away until a problem happens again.
  class ProblemsAcknowledgementsController < BaseController
    before_action :require_super_admin!

    def create
      AppError.acknowledge_all!
      redirect_to admin_settings_path(anchor: "problems"), notice: "Problems marked as seen."
    end
  end
end
