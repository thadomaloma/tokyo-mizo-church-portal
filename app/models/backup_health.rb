# Whether backups need attention, for the notice on Home: nil when all is
# well, otherwise [:off | :stale | :unreadable, message].
class BackupHealth
  def self.problem(now: Time.current, configured: DatabaseBackup.configured?, production: Rails.env.production?)
    return [ :off, "Backups are off. Set BACKUP_PASSPHRASE and the R2_ variables on Railway." ] if !configured && production
    return unless configured

    last = BackupRun.latest
    return [ :stale, "No backup has been sent yet." ] unless last
    if last.uploaded_at < now - BackupRun::STALE_AFTER
      return [ :stale, "No backup since #{last.uploaded_at.in_time_zone.strftime('%-d %b %Y')}. Backups should run at least every Sunday." ]
    end
    return if last.verified?

    [ :unreadable, "The last backup (#{last.uploaded_at.in_time_zone.strftime('%-d %b')}) could not be opened again: #{last.verification_error}" ]
  end
end
