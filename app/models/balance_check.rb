# A month-end check of one account against the real world: the closing
# balance on the bank statement, or the cash counted in the box. The
# monthly report compares it with the app's balance for that account at the
# end of the month. Like the month's entries, it can change only while the
# month is open.
class BalanceCheck < ApplicationRecord
  audited

  belongs_to :finance_unit
  belongs_to :recorded_by, class_name: "User"

  validates :location, inclusion: { in: FinanceTransaction::LOCATIONS }
  validates :month, inclusion: { in: 1..12 }
  validates :year, numericality: { only_integer: true, greater_than_or_equal_to: 2000, less_than_or_equal_to: 2200 }
  validates :actual_balance, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :location, uniqueness: { scope: %i[finance_unit_id year month] }
  validates :note, length: { maximum: 200 }
  normalizes :note, with: ->(note) { note.squish.presence }
  validate :month_is_open
  before_destroy :ensure_month_is_open

  # { "cash" => check, "bank" => check } for one month.
  def self.for_month(finance_unit, year, month)
    where(finance_unit: finance_unit, year: year, month: month).index_by(&:location)
  end

  def end_date
    Date.new(year, month, -1)
  end

  # Real balance − the app's balance: positive means more money than the
  # app knows about (an entry missing), negative less (an entry too many,
  # or bank fees not entered).
  def difference(expected)
    actual_balance - expected
  end

  private

  def month_is_open
    return unless finance_unit && year && month.to_i.between?(1, 12)
    return unless FinancePeriod.closed_on?(finance_unit, end_date)

    errors.add(:base, "#{end_date.strftime("%B %Y")} is closed. Reopen it to change its checks.")
  end

  def ensure_month_is_open
    month_is_open
    throw :abort if errors.any?
  end
end
