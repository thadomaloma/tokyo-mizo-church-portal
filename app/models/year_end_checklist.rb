# What is left to finish a finance unit's year before the year-end meeting:
# months still open, next year's budget and the yearly report. Home shows it
# from December to February (see .season_year).
class YearEndChecklist
  attr_reader :finance_unit, :year, :today

  # The year being finished: this year in December, last year in January and
  # February, otherwise nil (no checklist).
  def self.season_year(today = Date.current)
    return today.year if today.month == 12

    today.year - 1 if today.month <= 2
  end

  def initialize(finance_unit, year, today: Date.current)
    @finance_unit = finance_unit
    @year = year
    @today = today
  end

  # Months of the year that have begun, as first-of-month dates.
  def months
    (1..12).map { |month| Date.new(year, month, 1) }.select { |month| month <= today }
  end

  def open_months
    closed = finance_unit.finance_periods.closed.where(year: year).pluck(:month)
    months.reject { |month| closed.include?(month.month) }
  end

  def closed_count
    months.size - open_months.size
  end

  def all_closed?
    months.size == 12 && open_months.empty?
  end

  def next_budget_planned?
    BudgetProgress.new(finance_unit, year + 1).planned?
  end

  def this_year_budgeted?
    FinanceBudget.for(finance_unit, year).present?
  end
end
