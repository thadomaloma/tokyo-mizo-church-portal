require "test_helper"

class AppErrorsTest < ActionDispatch::IntegrationTest
  test "an error a page could not handle is recorded, and repeats count on one row" do
    sign_in(users(:one))
    broken = ->(*) { raise "Settings broke" }

    with_broken_settings(broken) do
      2.times { assert_raises(ActionView::Template::Error) { get admin_settings_path } }
    end

    problem = AppError.sole
    assert_equal [ "RuntimeError", "Settings broke", 2 ], [ problem.error_class, problem.message, problem.occurrences ]
  end

  test "not found and handled errors are not problems" do
    Rails.error.report(ActiveRecord::RecordNotFound.new("missing"), handled: false)
    Rails.error.report(ActionController::RoutingError.new("no route"), handled: false)
    Rails.error.report(RuntimeError.new("rescued"), handled: true)

    assert_equal 0, AppError.count
  end

  test "the Chairman sees new problems on Home and in Settings until marking them seen" do
    report_job_failure
    sign_in(users(:one))

    get admin_root_path
    assert_select "[data-system-alert=problems]", text: /ran into 1 problem/
    get admin_settings_path
    assert_select "[data-settings-problems]", text: /New.*RuntimeError.*Backup job failed.*application\.active_job/m

    post admin_problems_acknowledgement_path
    get admin_root_path
    assert_select "[data-system-alert=problems]", count: 0

    report_job_failure
    get admin_root_path
    assert_select "[data-system-alert=problems]", text: /ran into 2 problems/
  end

  test "people who are not admins don't see problems and can't mark them" do
    Rails.error.report(RuntimeError.new("Something"), handled: false)
    member = users(:three)
    FinanceUnitMembership.create!(finance_unit: finance_units(:main), user: member, role: "viewer") unless member.finance_access?
    sign_in(member)

    get admin_root_path
    assert_select "[data-system-alert]", count: 0
    post admin_problems_acknowledgement_path
    assert_nil AppError.sole.acknowledged_at
  end

  private

  def report_job_failure
    Rails.error.report(RuntimeError.new("Backup job failed"), handled: false, source: "application.active_job")
  end

  def sign_in(user)
    post user_session_path, params: { user: { email: user.email, password: "password" } }
  end

  # Makes the Settings page fail, as a bug would.
  def with_broken_settings(broken)
    original = AppBuild.method(:current)
    AppBuild.define_singleton_method(:current, &broken)
    yield
  ensure
    AppBuild.define_singleton_method(:current, original)
  end
end
