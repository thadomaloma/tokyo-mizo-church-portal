module Admin
  class BudgetsController < BaseController
    before_action :require_finance_access!
    before_action :set_finance_unit
    before_action :set_year
    before_action :require_budget_manager!, only: %i[edit update]

    def index
      redirect_to admin_budget_path(@year, finance_unit_id: params[:finance_unit_id].presence)
    end

    def show
      @progress = BudgetProgress.new(@finance_unit, @year)
    end

    # ?from=budget or ?from=spending fills the boxes from last year's plan or
    # what was actually spent (rounded up to the next ¥1,000). Nothing is
    # saved until the form is submitted.
    def edit
      @budget = FinanceBudget.includes(:lines).find_or_initialize_by(finance_unit: @finance_unit, year: @year)
      load_form
      @filled_from = params[:from].presence_in(%w[budget spending])
      @amounts = case @filled_from
      when "budget" then @last_year_budget
      when "spending" then @last_year_spent.transform_values { |amount| (amount / 1_000.0).ceil * 1_000 }
      else @budget.lines.to_h { |line| [ line.finance_category_id, line.amount ] }
      end
    end

    def update
      @budget = FinanceBudget.find_or_initialize_by(finance_unit: @finance_unit, year: @year)
      @amounts = YenAmounts.parse(params.fetch(:amounts, {}).permit(*expense_categories.map { |category| category.id.to_s }))

      if @budget.update_amounts(@amounts, expense_categories)
        redirect_to admin_budget_path(@year, finance_unit_id: @finance_unit.id), notice: "#{@year} budget saved."
      else
        load_form
        render :edit, status: :unprocessable_entity
      end
    end

    private

    # A year outside the range is refused rather than read as this year, so
    # a mistyped address can never change this year's budget.
    def set_year
      @year = params[:year].present? ? params[:year].to_i : Date.current.year
      return if @year.between?(2000, 2200)

      redirect_to admin_budget_path(Date.current.year, finance_unit_id: @finance_unit&.id), alert: "There is no budget for #{@year}."
    end

    def expense_categories
      @expense_categories ||= @finance_unit.finance_categories.system_defined.expense.order(:position, :name)
    end

    def load_form
      @categories = expense_categories
      @last_year_spent = @finance_unit.finance_transactions.expense
                                             .where(transaction_date: Date.new(@year - 1).all_year)
                                             .group(:finance_category_id).sum(:amount)
      @last_year_budget = FinanceBudget.for(@finance_unit, @year - 1)&.lines.to_a
                                       .to_h { |line| [ line.finance_category_id, line.amount ] }
    end

    def require_budget_manager!
      return if can_manage_current_finance_unit?

      redirect_to admin_budget_path(@year, finance_unit_id: @finance_unit&.id),
                  alert: "You need permission to manage this finance unit to edit its budget."
    end
  end
end
