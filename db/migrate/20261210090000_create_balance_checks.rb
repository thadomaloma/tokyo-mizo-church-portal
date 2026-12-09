# Month-end checks of the app's balances against the real world: the bank
# statement's closing balance, and the cash counted in the box.
class CreateBalanceChecks < ActiveRecord::Migration[8.1]
  def change
    create_table :balance_checks do |t|
      t.references :finance_unit, null: false, foreign_key: true
      t.integer :year, null: false
      t.integer :month, null: false
      t.string :location, null: false
      t.integer :actual_balance, null: false
      t.string :note
      t.references :recorded_by, null: false, foreign_key: { to_table: :users }
      t.timestamps
    end
    add_index :balance_checks, %i[finance_unit_id year month location], unique: true, name: "index_balance_checks_on_unit_month_location"
  end
end
