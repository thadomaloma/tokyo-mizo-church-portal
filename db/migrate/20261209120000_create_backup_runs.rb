# Each backup sent to R2: when, how big, and whether downloading it again
# and opening it worked (a restore test). Kept in the database rather than
# the cache, so Home can warn when backups stop or a copy can't be opened.
class CreateBackupRuns < ActiveRecord::Migration[8.1]
  def change
    create_table :backup_runs do |t|
      t.string :filename, null: false
      t.integer :bytes, null: false
      t.datetime :uploaded_at, null: false
      t.datetime :verified_at
      t.string :verification_error
      t.timestamps
    end
    add_index :backup_runs, :uploaded_at
  end
end
