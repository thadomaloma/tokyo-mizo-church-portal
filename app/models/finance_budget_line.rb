class FinanceBudgetLine < ApplicationRecord
  # Budget changes show on the Activity page, one event per save.
  audited associated_with: :finance_budget, only: %i[amount finance_category_id]

  belongs_to :finance_budget, inverse_of: :lines, touch: true
  belongs_to :finance_category

  validates :amount, numericality: { only_integer: true, greater_than: 0 }
  validates :note, length: { maximum: 120 }
  normalizes :note, with: ->(note) { note.squish.presence }
  validates :finance_category_id, uniqueness: { scope: :finance_budget_id }
  validate :category_is_budgetable_in_the_same_unit

  # Income is budgeted as expected giving; opening balances only bring money
  # forward, so they are never budgeted.
  def self.budgetable?(category)
    category.expense? || (category.income? && category.code != "opening_balance")
  end

  private

  def category_is_budgetable_in_the_same_unit
    return if finance_category.blank? || finance_budget.blank?
    return if self.class.budgetable?(finance_category) &&
              finance_category.finance_unit_id == finance_budget.finance_unit_id

    errors.add(:finance_category, "must be an income or expense category of this finance unit")
  end
end
