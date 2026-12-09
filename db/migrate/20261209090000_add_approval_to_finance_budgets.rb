# A budget is a draft until the committee approves it; the date of that
# decision and who recorded it are kept, and an approved budget is locked.
class AddApprovalToFinanceBudgets < ActiveRecord::Migration[8.1]
  def change
    add_column :finance_budgets, :approved_on, :date
    add_reference :finance_budgets, :approved_by, foreign_key: { to_table: :users }
  end
end
