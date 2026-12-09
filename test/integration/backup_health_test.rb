require "test_helper"

class BackupHealthTest < ActionDispatch::IntegrationTest
  include EnvHelper

  CONFIGURED = { "BACKUP_PASSPHRASE" => "a long passphrase", "R2_ACCOUNT_ID" => "a", "R2_ACCESS_KEY_ID" => "b",
                 "R2_SECRET_ACCESS_KEY" => "c", "R2_BUCKET" => "d" }.freeze

  setup { post user_session_path, params: { user: { email: users(:one).email, password: "password" } } }

  test "Home warns when no backup has been sent for over a week" do
    BackupRun.create!(filename: "old", bytes: 1, uploaded_at: 9.days.ago, verified_at: 9.days.ago)

    with_env(CONFIGURED) { get admin_root_path }
    assert_select "[data-system-alert=backup-stale]", text: /No backup since/
  end

  test "Home warns when the last backup could not be opened again, and Settings says why" do
    BackupRun.create!(filename: "bad", bytes: 1, uploaded_at: 1.hour.ago, verification_error: "The copy is damaged (integrity check failed).")

    with_env(CONFIGURED) { get admin_root_path }
    assert_select "[data-system-alert=backup-unreadable]", text: /could not be opened again: The copy is damaged/

    with_env(CONFIGURED) { get admin_settings_path }
    assert_select "[data-backup-check]", text: /Could not be opened again/
  end

  test "a recent, checked backup needs no notice" do
    BackupRun.create!(filename: "good", bytes: 1, uploaded_at: 1.day.ago, verified_at: 1.day.ago)

    with_env(CONFIGURED) { get admin_root_path }
    assert_select "[data-system-alert^=backup]", count: 0

    with_env(CONFIGURED) { get admin_settings_path }
    assert_select "[data-backup-check]", text: /Checked: downloaded again and opened/
  end

  test "backups that are off are flagged in production only" do
    assert_equal :off, BackupHealth.problem(configured: false, production: true).first
    assert_nil BackupHealth.problem(configured: false, production: false)
  end
end
