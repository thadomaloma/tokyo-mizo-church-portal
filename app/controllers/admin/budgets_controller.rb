module Admin
  class BudgetsController < BaseController
    before_action :require_finance_access!
    before_action :set_finance_unit
    before_action :set_year
    before_action :require_budget_manager!, only: %i[edit update]
    before_action :reject_approved_budget!, only: %i[edit update]

    def index
      redirect_to admin_budget_path(@year, finance_unit_id: params[:finance_unit_id].presence)
    end

    def show
      @progress = BudgetProgress.new(@finance_unit, @year)

      respond_to do |format|
        format.html
        format.pdf do
          send_data BudgetPdf.new(BudgetComparison.new(@finance_unit, @year)).render,
                    filename: "tokyo_mizo_church_#{@finance_unit.slug}_budget_#{@year}.pdf",
                    type: "application/pdf", disposition: "attachment"
        end
      end
    end

    # ?from=budget or ?from=actual fills the boxes from last year's plan or
    # what was actually received and spent (income rounded down, expenses
    # rounded up, to ¥1,000, so the plan stays on the careful side). Nothing
    # is saved until the form is submitted.
    def edit
      @budget = FinanceBudget.includes(:lines).find_or_initialize_by(finance_unit: @finance_unit, year: @year)
      load_form
      @filled_from = { "spending" => "actual" }.fetch(params[:from].to_s, params[:from].presence_in(%w[budget actual]))
      @amounts = case @filled_from
      when "budget" then @last_year_budget
      when "actual" then rounded_actuals
      else @budget.lines.to_h { |line| [ line.finance_category_id, line.amount ] }
      end
      @notes = (@filled_from == "budget" ? @last_year_notes : @budget.lines.to_h { |line| [ line.finance_category_id, line.note ] }).compact
    end

    def update
      @budget = FinanceBudget.find_or_initialize_by(finance_unit: @finance_unit, year: @year)
      ids = budget_categories.map { |category| category.id.to_s }
      @amounts = YenAmounts.parse(params.fetch(:amounts, {}).permit(*ids))
      @notes = params.fetch(:notes, {}).permit(*ids).to_h.transform_keys(&:to_i)

      if @budget.update_amounts(@amounts, budget_categories, notes: @notes)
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

    # Income (expected giving, without opening balances) and expenses, in
    # their groups: the categories not hidden, plus any hidden since that
    # this budget already plans for.
    def budget_categories
      @budget_categories ||= begin
        categories = @finance_unit.finance_categories
        planned_ids = FinanceBudget.for(@finance_unit, @year)&.lines&.pluck(:finance_category_id) || []
        FinanceCategory.grouped(categories.active.or(categories.where(id: planned_ids))
                                          .select { |category| FinanceBudgetLine.budgetable?(category) }).flat_map(&:last)
      end
    end

    def load_form
      @income_categories, @expense_categories = budget_categories.partition(&:income?)
      @last_year_actual = @finance_unit.finance_transactions.without_opening_balances
                                       .where(transaction_date: Date.new(@year - 1).all_year)
                                       .group(:finance_category_id).sum(:amount)
      last_year_lines = FinanceBudget.for(@finance_unit, @year - 1)&.lines.to_a
      @last_year_budget = last_year_lines.to_h { |line| [ line.finance_category_id, line.amount ] }
      @last_year_notes = last_year_lines.to_h { |line| [ line.finance_category_id, line.note ] }
    end

    def rounded_actuals
      income_ids = @income_categories.map(&:id)
      @last_year_actual.to_h do |id, amount|
        thousands = amount / 1_000.0
        [ id, (income_ids.include?(id) ? thousands.floor : thousands.ceil) * 1_000 ]
      end
    end

    def reject_approved_budget!
      return unless FinanceBudget.for(@finance_unit, @year)&.approved?

      redirect_to admin_budget_path(@year, finance_unit_id: @finance_unit.id),
                  alert: "The #{@year} budget is approved, so it is locked. Unlock it to make changes."
    end

    def require_budget_manager!
      return if can_manage_current_finance_unit?

      redirect_to admin_budget_path(@year, finance_unit_id: @finance_unit&.id),
                  alert: "You need permission to manage this finance unit to edit its budget."
    end
  end
end
