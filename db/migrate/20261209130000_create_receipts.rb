# Photos or PDFs of receipts kept with an entry. The files live in the R2
# bucket (under receipts/), off the server; this table knows where.
class CreateReceipts < ActiveRecord::Migration[8.1]
  def change
    create_table :receipts do |t|
      t.references :finance_transaction, null: false, foreign_key: true
      t.references :uploaded_by, null: false, foreign_key: { to_table: :users }
      t.string :key, null: false
      t.string :filename, null: false
      t.string :content_type, null: false
      t.integer :byte_size, null: false
      t.timestamps
    end
    add_index :receipts, :key, unique: true
    add_column :finance_transactions, :receipts_count, :integer, null: false, default: 0
  end
end
