# Categories get a group (for budget subtotals) and can be hidden from new
# entries without losing their history; budget lines get a short note
# explaining the amount. Categories that are not part of the fixed catalog
# were never offered in the forms (leftovers from early versions), so they
# start hidden: nothing new appears until the Chairman or Secretary adds it.
class AddGroupsAndArchivingToFinanceCategories < ActiveRecord::Migration[8.1]
  # Groups for the fixed (system) categories, by code.
  GROUPS = {
    "Giving" => %w[tithe offering special_offering thanksgiving_offering],
    "Funds" => %w[mission_fund building_fund],
    "Other income" => %w[member_contribution donation fundraising other_income opening_balance],
    "Facilities" => %w[rent utilities maintenance_repair equipment_supplies],
    "Worship & Ministry" => %w[ministry_program children_ministry youth_ministry women_ministry guest_speaker fellowship_events food_refreshments],
    "Mission & Outreach" => %w[mission_evangelism charity_relief],
    "Pastoral support" => %w[pastoral_support],
    "Administration" => %w[transport printing_stationery bank_fees other_expense],
    "Projects" => %w[fund_project]
  }.freeze

  def up
    add_column :finance_categories, :group_name, :string
    add_column :finance_categories, :archived_at, :datetime
    add_column :finance_budget_lines, :note, :string

    execute "UPDATE finance_categories SET archived_at = CURRENT_TIMESTAMP WHERE system_defined = 0"

    GROUPS.each do |group, codes|
      execute <<~SQL
        UPDATE finance_categories SET group_name = #{quote(group)}
        WHERE system_defined = 1 AND code IN (#{codes.map { |code| quote(code) }.join(", ")})
      SQL
    end
  end

  def down
    remove_column :finance_budget_lines, :note
    remove_column :finance_categories, :archived_at
    remove_column :finance_categories, :group_name
  end

  private

  def quote(value) = connection.quote(value)
end
