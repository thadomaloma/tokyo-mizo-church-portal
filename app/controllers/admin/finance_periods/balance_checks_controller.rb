module Admin
  module FinancePeriods
    # Recording the month-end bank statement balance or cash count for one
    # account (create, which also corrects an earlier one) and clearing it
    # (destroy). The monthly report compares it with the app's balance.
    class BalanceChecksController < BaseController
      include FinancePeriodScoped

      before_action :require_finance_unit_manager!

      def create
        location = params[:location].presence_in(FinanceTransaction::LOCATIONS)
        amount = YenAmounts.parse(0 => params[:actual_balance])[0]
        unless location && amount.is_a?(Integer)
          return redirect_to(period_path, alert: "Enter the balance as a whole number of yen.")
        end

        check = BalanceCheck.find_or_initialize_by(finance_unit: @finance_unit, year: @finance_period.year,
                                                   month: @finance_period.month, location: location)
        check.assign_attributes(actual_balance: amount, note: params[:note], recorded_by: current_user)
        if check.save
          redirect_to period_path, notice: "#{@finance_unit.account_label(location)} checked."
        else
          redirect_to period_path, alert: check.errors.full_messages.to_sentence
        end
      end

      def destroy
        check = BalanceCheck.find_by(finance_unit: @finance_unit, year: @finance_period.year,
                                     month: @finance_period.month, location: params[:location])
        if check.nil? || check.destroy
          redirect_to period_path, notice: "Check cleared."
        else
          redirect_to period_path, alert: check.errors.full_messages.to_sentence
        end
      end

      private

      def period_path
        finance_period_path_for(@finance_period)
      end
    end
  end
end
