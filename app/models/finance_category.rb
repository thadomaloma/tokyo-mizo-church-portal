class FinanceCategory < ApplicationRecord
  SYSTEM_CATALOG = [
    { code: "tithe", name: "Tithe (Sawm a Pakhat)", category_type: "income", unit_types: %w[church] },
    { code: "offering", name: "Offering (Thawhlawm)", category_type: "income", unit_types: %w[church department] },
    { code: "special_offering", name: "Special Offering (Thawhlawm Bik)", category_type: "income", unit_types: %w[church department] },
    { code: "thanksgiving_offering", name: "Thanksgiving Offering (Lawmthu Thawhlawm)", category_type: "income", unit_types: %w[church department] },
    { code: "mission_fund", name: "Mission Fund (Mission Sum)", category_type: "income", unit_types: %w[church fund] },
    { code: "building_fund", name: "Building Fund (Building Sum)", category_type: "income", unit_types: %w[church fund] },
    { code: "member_contribution", name: "Member Contribution (Member Sum)", category_type: "income", unit_types: %w[church department] },
    { code: "donation", name: "Donation (Thilpek)", category_type: "income", unit_types: %w[church department fund] },
    { code: "fundraising", name: "Fundraising (Sum Tuakna)", category_type: "income", unit_types: %w[church department] },
    { code: "opening_balance", name: "Opening Balance", category_type: "income", unit_types: %w[church department fund] },
    { code: "other_income", name: "Other Income (Sum Lut Dang)", category_type: "income", unit_types: %w[church department fund] },
    { code: "rent", name: "Church Rent (Biak In Rent)", category_type: "expense", unit_types: %w[church department] },
    { code: "utilities", name: "Utilities (Electric, Gas, Water & Wifi)", category_type: "expense", unit_types: %w[church department] },
    { code: "food_refreshments", name: "Food & Refreshments (Ei leh In)", category_type: "expense", unit_types: %w[church department] },
    { code: "transport", name: "Transportation (Kalna)", category_type: "expense", unit_types: %w[church department] },
    { code: "ministry_program", name: "Worship & Ministry (Inkhawm Senso)", category_type: "expense", unit_types: %w[church department] },
    { code: "mission_evangelism", name: "Mission & Evangelism (Mission Senso)", category_type: "expense", unit_types: %w[church department fund] },
    { code: "children_ministry", name: "Children's Ministry (Naupang)", category_type: "expense", unit_types: %w[church department] },
    { code: "youth_ministry", name: "Youth Ministry (Thalai)", category_type: "expense", unit_types: %w[church department] },
    { code: "women_ministry", name: "Women's Ministry (Hmeichhe)", category_type: "expense", unit_types: %w[church department] },
    { code: "pastoral_support", name: "Pastoral Support (Pastor Tanpuina)", category_type: "expense", unit_types: %w[church] },
    { code: "guest_speaker", name: "Guest Speaker Gift (Speaker Thilpek)", category_type: "expense", unit_types: %w[church department] },
    { code: "equipment_supplies", name: "Equipment & Supplies (Thil Mamawh)", category_type: "expense", unit_types: %w[church department fund] },
    { code: "printing_stationery", name: "Printing & Stationery (Print & Office)", category_type: "expense", unit_types: %w[church department] },
    { code: "maintenance_repair", name: "Maintenance & Repair (Siamthatna)", category_type: "expense", unit_types: %w[church department fund] },
    { code: "fellowship_events", name: "Fellowship & Events (Inpumkhatna)", category_type: "expense", unit_types: %w[church department] },
    { code: "charity_relief", name: "Charity & Relief (Tanpuina)", category_type: "expense", unit_types: %w[church department fund] },
    { code: "fund_project", name: "Project Expense (Project Senso)", category_type: "expense", unit_types: %w[church fund] },
    { code: "bank_fees", name: "Bank Fees (Bank Charge)", category_type: "expense", unit_types: %w[church department fund] },
    { code: "other_expense", name: "Other Expense (Sum Chhuak Dang)", category_type: "expense", unit_types: %w[church department fund] }
  ].freeze

  SYSTEM_DESCRIPTION = "System-defined finance category.".freeze

  # Groups, in the order budgets and reports list them. A category without
  # a group is listed last, under "Other".
  GROUPS = {
    "income" => [ "Giving", "Funds", "Other income" ],
    "expense" => [ "Facilities", "Worship & Ministry", "Mission & Outreach", "Pastoral support", "Administration", "Projects" ]
  }.freeze
  UNGROUPED = "Other".freeze

  # The group each fixed category starts in (the Chairman or Secretary can
  # move it).
  SYSTEM_GROUPS = {
    "Giving" => %w[tithe offering special_offering thanksgiving_offering],
    "Funds" => %w[mission_fund building_fund],
    "Other income" => %w[member_contribution donation fundraising other_income opening_balance],
    "Facilities" => %w[rent utilities maintenance_repair equipment_supplies],
    "Worship & Ministry" => %w[ministry_program children_ministry youth_ministry women_ministry guest_speaker fellowship_events food_refreshments],
    "Mission & Outreach" => %w[mission_evangelism charity_relief],
    "Pastoral support" => %w[pastoral_support],
    "Administration" => %w[transport printing_stationery bank_fees other_expense],
    "Projects" => %w[fund_project]
  }.flat_map { |group, codes| codes.map { |code| [ code, group ] } }.to_h.freeze

  audited

  enum :category_type, { income: "income", expense: "expense" }, validate: true

  has_many :finance_transactions, dependent: :restrict_with_error
  has_many :finance_budget_lines, dependent: :restrict_with_error
  belongs_to :finance_unit

  validates :name, presence: true
  validates :name, uniqueness: { scope: %i[finance_unit_id category_type], case_sensitive: false }
  validates :code, :description, presence: true, if: :system_defined?
  validates :code, uniqueness: { scope: %i[finance_unit_id category_type] }, allow_nil: true
  validates :name, length: { maximum: 60 }
  validate :group_matches_type
  validate :opening_balance_stays_visible
  validate :category_type_cannot_change_when_used, on: :update
  validate :finance_unit_cannot_change_when_used, on: :update
  validate :system_definition_cannot_change, on: :update

  before_validation :assign_default_finance_unit, on: :create
  before_destroy :prevent_system_category_removal

  scope :system_defined, -> { where(system_defined: true) }
  # Categories offered for new entries: everything not hidden (archived).
  scope :active, -> { where(archived_at: nil) }
  scope :archived, -> { where.not(archived_at: nil) }
  scope :for_transaction_type, ->(transaction_type) {
    normalized_type = transaction_type.to_s

    normalized_type.in?(%w[income expense]) ? where(category_type: normalized_type) : none
  }

  def self.system_catalog_for(finance_unit)
    SYSTEM_CATALOG.select { |entry| entry.fetch(:unit_types).include?(finance_unit.unit_type) }
  end

  def self.install_system_catalog_for!(finance_unit)
    system_catalog_for(finance_unit).each_with_index do |entry, position|
      category = find_or_initialize_by(
        finance_unit: finance_unit,
        category_type: entry.fetch(:category_type),
        code: entry.fetch(:code)
      )
      category.assign_attributes(
        name: entry.fetch(:name),
        description: SYSTEM_DESCRIPTION,
        system_defined: true,
        position: position
      )
      category.group_name ||= SYSTEM_GROUPS[entry.fetch(:code)]
      if category.persisted? && category.system_defined?
        category.update_columns(
          name: entry.fetch(:name),
          description: SYSTEM_DESCRIPTION,
          position: position,
          group_name: category.group_name,
          updated_at: Time.current
        )
      else
        category.save!
      end
    end
  end

  def option_label
    name
  end

  def group
    group_name.presence || UNGROUPED
  end

  def archived?
    archived_at.present?
  end

  # Hidden from new entries; its history stays in every report.
  def archive!
    update!(archived_at: Time.current)
  end

  def restore!
    update!(archived_at: nil)
  end

  # Sorts categories by their group's place in GROUPS, then their own.
  def sort_key
    groups = GROUPS.fetch(category_type, [])
    [ groups.index(group) || groups.size, position, name.to_s.downcase ]
  end

  # [[group, [categories]], ...] in GROUPS order, "Other" last.
  def self.grouped(categories)
    categories.sort_by(&:sort_key).chunk_while { |a, b| a.group == b.group }.map { |list| [ list.first.group, list ] }
  end

  private

  def assign_default_finance_unit
    self.finance_unit ||= FinanceUnit.main
  end

  def category_type_cannot_change_when_used
    return unless will_save_change_to_category_type?
    return unless finance_transactions.exists?

    errors.add(:category_type, "cannot be changed after finance entries use this category")
  end

  def finance_unit_cannot_change_when_used
    return unless will_save_change_to_finance_unit_id?
    return unless finance_transactions.exists?

    errors.add(:finance_unit, "cannot be changed after finance entries use this category")
  end

  def system_definition_cannot_change
    return unless system_defined_was
    return unless will_save_change_to_code? || will_save_change_to_name? ||
                  will_save_change_to_description? || will_save_change_to_category_type? ||
                  will_save_change_to_finance_unit_id?

    errors.add(:base, "System finance categories cannot be edited")
  end

  def group_matches_type
    return if group_name.blank? || category_type.blank?
    return if group_name.in?(GROUPS.fetch(category_type, []))

    errors.add(:group_name, "is not a group for #{category_type} categories")
  end

  def opening_balance_stays_visible
    errors.add(:base, "Opening Balance can't be hidden") if code == "opening_balance" && archived?
  end

  def prevent_system_category_removal
    return unless system_defined?

    errors.add(:base, "System finance categories cannot be deleted")
    throw :abort
  end
end
