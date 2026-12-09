module Admin
  module FinanceCategories
    # Hiding a category from new entries (create) and showing it again
    # (destroy). Its entries, budgets and reports are untouched either way.
    class ArchivesController < BaseController
      before_action :require_finance_access!
      before_action :require_super_admin!
      before_action :set_category

      def create
        if @category.update(archived_at: Time.current)
          redirect_to categories_path, notice: "#{@category.name} is hidden from new entries."
        else
          redirect_to categories_path, alert: @category.errors.full_messages.to_sentence
        end
      end

      def destroy
        @category.restore!
        redirect_to categories_path, notice: "#{@category.name} is back in the forms."
      end

      private

      def set_category
        @category = FinanceCategory.where(finance_unit: available_finance_units).find(params[:finance_category_id])
      end

      def categories_path
        admin_finance_categories_path(finance_unit_id: @category.finance_unit_id)
      end
    end
  end
end
