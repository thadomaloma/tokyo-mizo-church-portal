# One backup sent to R2 (see DatabaseBackup#upload!). `verified_at` is set
# when the copy was downloaded again, decrypted and opened as a complete
# database; otherwise `verification_error` says what went wrong.
class BackupRun < ApplicationRecord
  STALE_AFTER = 8.days

  scope :latest_first, -> { order(uploaded_at: :desc) }

  def self.latest
    latest_first.first
  end

  def verified?
    verified_at.present?
  end
end
