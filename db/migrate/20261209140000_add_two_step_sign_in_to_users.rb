# Two-step sign-in: the authenticator secret (encrypted), when it was turned
# on, the last code used (so a code works once), and digests of the one-time
# recovery codes.
class AddTwoStepSignInToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :otp_secret_ciphertext, :string
    add_column :users, :otp_enabled_at, :datetime
    add_column :users, :otp_last_used_step, :integer
    add_column :users, :otp_recovery_digests, :text
  end
end
