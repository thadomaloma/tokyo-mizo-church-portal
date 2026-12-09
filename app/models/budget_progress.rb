# Planned vs. actual for one finance unit and year. The plan has two sides:
# expected income (giving) and planned expenses, per category. Actual figures
# are year-to-date: income received (opening balances left out, as they bring
# money forward) and expenses spent. Categories with spending but no plan are
# reported separately so nothing silently disappears.
#
# `lines`, `planned_total`, `spent_total`, `percent_used` and `status` are
# about expenses, as Home and the monthly report show them; the income_*
# methods and the net figures cover the other side.
class BudgetProgress
  Line = Struct.new(:category, :planned, :spent, :note, keyword_init: true) do
    def remaining
      planned - spent
    end

    def percent_used
      return 0 if planned.zero?

      ((spent * 100.0) / planned).round
    end

    def over?
      spent > planned
    end
  end

  attr_reader :finance_unit, :year, :budget

  def initialize(finance_unit, year)
    @finance_unit = finance_unit
    @year = year
    @budget = FinanceBudget.includes(lines: :finance_category).for(finance_unit, year)
  end

  # Anything planned, on either side.
  def planned?
    budget.present? && budget.lines.any?
  end

  def expenses_planned?
    lines.any?
  end

  def income_planned?
    income_lines.any?
  end

  # [[group, [lines]], ...] in the categories' group order.
  def self.grouped(lines)
    lines.chunk_while { |a, b| a.category.group == b.category.group }.map { |list| [ list.first.category.group, list ] }
  end

  def lines
    @lines ||= lines_for("expense", spent_by_category)
  end

  # Expected income per category; `spent` is what has been received.
  def income_lines
    @income_lines ||= lines_for("income", received_by_category)
  end

  def unplanned_spending
    planned_ids = lines.map { |line| line.category.id }
    spent_by_category.except(*planned_ids).sum { |_, amount| amount }
  end

  def planned_total
    lines.sum(&:planned)
  end

  def spent_total
    spent_by_category.values.sum
  end

  def remaining_total
    planned_total - spent_total
  end

  def income_planned_total
    income_lines.sum(&:planned)
  end

  def income_received_total
    received_by_category.values.sum
  end

  # Expected income − planned expenses: positive is a planned surplus.
  def planned_net
    income_planned_total - planned_total
  end

  # Income received − spent so far this year.
  def actual_net
    income_received_total - spent_total
  end

  def percent_used
    return 0 if planned_total.zero?

    ((spent_total * 100.0) / planned_total).round
  end

  def percent_received
    return 0 if income_planned_total.zero?

    ((income_received_total * 100.0) / income_planned_total).round
  end

  # Share of the year that has passed, to judge whether spending is on pace.
  def year_elapsed_percent(today = Date.current)
    return 100 if year < today.year
    return 0 if year > today.year

    ((today.yday * 100.0) / Date.new(year, 12, 31).yday).round
  end

  def status(today = Date.current)
    return :over if spent_total > planned_total
    return :watch if percent_used > year_elapsed_percent(today) + 10

    :on_track
  end

  private

  def lines_for(type, actual)
    (budget&.lines || [])
      .select { |line| line.finance_category.category_type == type }
      .sort_by { |line| line.finance_category.sort_key }
      .map { |line| Line.new(category: line.finance_category, planned: line.amount, spent: actual.fetch(line.finance_category_id, 0), note: line.note) }
  end

  def year_range
    Date.new(year, 1, 1)..Date.new(year, 12, 31)
  end

  def spent_by_category
    @spent_by_category ||= finance_unit.finance_transactions.expense.where(transaction_date: year_range)
                                       .group(:finance_category_id).sum(:amount)
  end

  def received_by_category
    @received_by_category ||= finance_unit.finance_transactions.without_opening_balances.income
                                          .where(transaction_date: year_range)
                                          .group(:finance_category_id).sum(:amount)
  end
end
