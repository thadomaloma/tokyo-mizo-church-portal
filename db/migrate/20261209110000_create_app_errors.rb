# Errors the app hit in production, grouped so the same problem is one row
# with a count, for the Chairman and Secretary to see (outbound email is
# blocked on Railway's Hobby plan, so there is no email alert).
class CreateAppErrors < ActiveRecord::Migration[8.1]
  def change
    create_table :app_errors do |t|
      t.string :fingerprint, null: false
      t.string :error_class, null: false
      t.text :message
      t.string :location
      t.string :source
      t.integer :occurrences, null: false, default: 0
      t.datetime :first_seen_at, null: false
      t.datetime :last_seen_at, null: false
      t.datetime :acknowledged_at
      t.timestamps
    end
    add_index :app_errors, :fingerprint, unique: true
    add_index :app_errors, :last_seen_at
  end
end
