# A year's budget beside last year's, for the budget meeting: per category,
# last year's budget, what last year actually brought in or cost, and the
# plan for this year. Income leaves out opening balances, which only bring
# money forward. Categories with nothing in any column are left out.
class BudgetComparison
  Row = Struct.new(:name, :group, :note, :previous_budget, :previous_actual, :planned, keyword_init: true)

  attr_reader :finance_unit, :year

  def initialize(finance_unit, year)
    @finance_unit = finance_unit
    @year = year
  end

  def budget
    @budget ||= FinanceBudget.includes(:approved_by, lines: :finance_category).for(finance_unit, year)
  end

  def approved?
    budget&.approved? || false
  end

  def income_rows = rows("income")
  def expense_rows = rows("expense")

  # [last year's budget, last year's actual, this year's plan] for one side.
  def totals(type)
    list = rows(type)
    [ list.sum(&:previous_budget), list.sum(&:previous_actual), list.sum(&:planned) ]
  end

  # [[group, [rows], [three subtotals]], ...] in the categories' group order.
  def grouped_rows(type)
    rows(type).chunk_while { |a, b| a.group == b.group }.map do |list|
      [ list.first.group, list, [ list.sum(&:previous_budget), list.sum(&:previous_actual), list.sum(&:planned) ] ]
    end
  end

  # Income − expenses in each of the three columns.
  def net
    totals("income").zip(totals("expense")).map { |income, expense| income - expense }
  end

  private

  def rows(type)
    @rows ||= {}
    @rows[type] ||= begin
      categories = finance_unit.finance_categories.where(category_type: type).sort_by(&:sort_key)
                               .select { |category| FinanceBudgetLine.budgetable?(category) }
      planned = amounts(budget)
      notes = (budget&.lines || []).to_h { |line| [ line.finance_category_id, line.note ] }
      previous = amounts(FinanceBudget.includes(:lines).for(finance_unit, year - 1))

      categories.map do |category|
        Row.new(name: category.name, group: category.group, note: notes[category.id], previous_budget: previous.fetch(category.id, 0),
                previous_actual: previous_actuals.fetch(category.id, 0), planned: planned.fetch(category.id, 0))
      end.reject { |row| [ row.previous_budget, row.previous_actual, row.planned ].all?(&:zero?) }
    end
  end

  def amounts(budget)
    (budget&.lines || []).to_h { |line| [ line.finance_category_id, line.amount ] }
  end

  def previous_actuals
    @previous_actuals ||= finance_unit.finance_transactions.without_opening_balances
                                      .where(transaction_date: Date.new(year - 1).all_year)
                                      .group(:finance_category_id).sum(:amount)
  end
end
