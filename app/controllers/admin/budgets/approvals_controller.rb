module Admin
  module Budgets
    # Recording the committee's approval of a year's budget (create), which
    # locks it, and unlocking it for changes (destroy), which makes it a
    # draft again.
    class ApprovalsController < BaseController
      before_action :require_finance_access!
      before_action :set_finance_unit
      before_action :require_finance_unit_manager!
      before_action :set_budget

      def create
        approved_on = parse_date(params[:approved_on]) || Date.current
        if approved_on > Date.current
          redirect_to budget_path, alert: "The approval date can't be in the future."
        else
          @budget.approve!(current_user, on: approved_on)
          redirect_to budget_path, notice: "The #{@year} budget is approved and locked."
        end
      end

      def destroy
        @budget.unlock!
        redirect_to budget_path, notice: "The #{@year} budget is unlocked. It is a draft until it is approved again."
      end

      private

      def set_budget
        @year = params[:budget_year].to_i
        @budget = FinanceBudget.for(@finance_unit, @year)
        redirect_to budget_path, alert: "There is no #{@year} budget to approve yet." unless @budget&.lines&.any?
      end

      def budget_path
        admin_budget_path(@year, finance_unit_id: @finance_unit.id)
      end

      def parse_date(value)
        Date.iso8601(value.to_s)
      rescue Date::Error
        nil
      end
    end
  end
end
