# A finance unit's yearly spending plan: one planned amount per expense
# category. Spending is always read live from FinanceTransaction.
class FinanceBudget < ApplicationRecord
  # Approving and unlocking show on the Activity page.
  audited only: :approved_on, on: %i[update]

  belongs_to :finance_unit
  belongs_to :approved_by, class_name: "User", optional: true
  has_many :lines, class_name: "FinanceBudgetLine", dependent: :destroy, inverse_of: :finance_budget

  validates :year, presence: true,
                   numericality: { only_integer: true, greater_than_or_equal_to: 2000, less_than_or_equal_to: 2200 },
                   uniqueness: { scope: :finance_unit_id }

  def self.for(finance_unit, year)
    find_by(finance_unit: finance_unit, year: year)
  end

  def planned_total
    lines.sum(&:amount)
  end

  # Approved by the committee on `approved_on`: the plan is locked until it
  # is unlocked again (back to a draft).
  def approved?
    approved_on.present?
  end

  def approve!(user, on: Date.current)
    update!(approved_on: on, approved_by: user)
  end

  def unlock!
    update!(approved_on: nil, approved_by: nil)
  end

  # Replaces the plan with `amounts` ({ category_id => yen }) and their
  # `notes` ({ category_id => "¥30,000 × 12" }). Categories left blank drop
  # out of the budget. Returns false (with errors) when an amount is not a
  # whole number or a line fails validation.
  def update_amounts(amounts, categories, notes: {})
    if approved?
      errors.add(:base, "The #{year} budget is approved, so it is locked. Unlock it to make changes.")
      return false
    end

    if YenAmounts.invalid?(amounts)
      errors.add(:base, "Amounts must be whole numbers (yen).")
      return false
    end

    transaction do
      save!
      categories.each do |category|
        line = lines.find_or_initialize_by(finance_category: category)
        amount = amounts[category.id].to_i

        if amount.positive?
          line.update!(amount: amount, note: notes[category.id])
        elsif line.persisted?
          line.destroy!
        end
      end
    end
    true
  rescue ActiveRecord::RecordInvalid => error
    errors.add(:base, error.record.errors.full_messages.to_sentence)
    false
  end
end
