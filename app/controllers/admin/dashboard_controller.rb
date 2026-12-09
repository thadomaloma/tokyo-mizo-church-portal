module Admin
  class DashboardController < BaseController
    def index
      if current_user.super_admin?
        @problems = AppError.recent.unacknowledged.to_a
        @backup_problem = BackupHealth.problem
      end
      # People who can change the books are asked to use two-step sign-in.
      @suggest_two_step = !current_user.otp_enabled? &&
                          (current_user.super_admin? || current_user.finance_unit_memberships.managers.exists?)
      @finance_unit = current_finance_unit
      return unless @finance_unit

      @finance_summary = FinanceSummary.new(@finance_unit)
      @monthly_overview = @finance_summary.monthly_overview(6)
      @spending_pace = @finance_summary.spending_pace
      @year_comparison = @finance_summary.year_comparison
      @budget_progress = BudgetProgress.new(@finance_unit, Date.current.year)
      @recent_transactions = @finance_unit.finance_transactions.includes(:finance_category, :finance_unit).latest.limit(6)
      if (year = YearEndChecklist.season_year) && current_user.can_manage_finance_unit?(@finance_unit)
        @year_end = YearEndChecklist.new(@finance_unit, year)
      end
      load_monthly_giving_totals
    end

    private

    def load_monthly_giving_totals
      transactions = @finance_unit.finance_transactions
                       .includes(:finance_category, :finance_unit)
                       .this_month
                       .to_a

      month_row = FinanceReportData.new(
        transactions: transactions,
        income: 0,
        expense: 0,
        balance: 0,
        period_year: Date.current.year,
        start_month: Date.current.month,
        end_month: Date.current.month
      ).monthly_tithe_offering_rows.first

      @sawmapakhat_total = month_row[1]
      @weekly_offering_total = month_row[2]
    end
  end
end
