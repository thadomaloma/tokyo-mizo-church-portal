module Admin
  # The categories of a finance unit, by group. Everyone with finance access
  # can read them; the Chairman and Secretary add categories, rename the
  # ones they added, move any category to another group, and delete one that
  # was never used (hiding is in FinanceCategories::ArchivesController). The
  # fixed categories keep their names and can't be deleted.
  class FinanceCategoriesController < BaseController
    before_action :require_finance_access!
    before_action :require_super_admin!, except: :index
    before_action :set_finance_unit, only: %i[index new create]
    before_action :set_category, only: %i[edit update destroy]

    def index
      categories = @finance_unit.finance_categories.to_a
      @active, @archived = categories.partition { |category| !category.archived? }
    end

    def new
      @category = @finance_unit.finance_categories.new(category_type: params[:category_type].presence_in(%w[income expense]) || "expense")
    end

    def create
      @category = @finance_unit.finance_categories.new(category_params.slice(:name, :category_type, :group_name))
      @category.position = @finance_unit.finance_categories.maximum(:position).to_i + 1

      if @category.save
        redirect_to categories_path, notice: "#{@category.name} added."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit; end

    def update
      attributes = @category.system_defined? ? category_params.slice(:group_name) : category_params.slice(:name, :group_name)

      if @category.update(attributes)
        redirect_to categories_path, notice: "#{@category.name} saved."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      if @category.destroy
        redirect_to categories_path, notice: "#{@category.name} deleted."
      else
        redirect_to edit_admin_finance_category_path(@category),
                    alert: "#{@category.name} can't be deleted: it is fixed or already used. Hide it instead."
      end
    end

    private

    def set_category
      @category = FinanceCategory.where(finance_unit: available_finance_units).find(params[:id])
      @finance_unit = @current_finance_unit = @category.finance_unit
    end

    def category_params
      params.expect(finance_category: %i[name category_type group_name]).tap do |attributes|
        attributes[:name] = attributes[:name].to_s.squish if attributes.key?(:name)
        attributes[:group_name] = attributes[:group_name].presence if attributes.key?(:group_name)
      end
    end

    def categories_path
      admin_finance_categories_path(finance_unit_id: @finance_unit.id)
    end
  end
end
