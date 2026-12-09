module Admin
  class FinanceTransactionsController < BaseController
    before_action :require_finance_access!
    before_action :set_finance_transaction, only: %i[edit update destroy]
    before_action :set_finance_unit, only: %i[index new create]
    before_action :require_finance_unit_manager!, except: :index

    def index
      @query = params[:q].presence
      @type_filter = params[:transaction_type].presence_in(FinanceTransaction.transaction_types.keys)
      @category_filter = params[:category_id].presence
      @payment_location_filter = params[:payment_location].presence_in(FinanceTransaction::LOCATIONS)
      @from_date, @to_date = [ parse_date(params[:from]), parse_date(params[:to]) ].then do |from, to|
        from && to && from > to ? [ to, from ] : [ from, to ]
      end
      # Hidden categories stay in the filter while they have entries to find.
      categories = @finance_unit.finance_categories
      @filter_categories = categories.active.or(categories.where(id: @finance_unit.finance_transactions.select(:finance_category_id)))
                                     .order(:category_type, :position, :name)

      @pagy, @transactions = pagy(finance_ledger_transactions, limit: 15)
      return if redirect_past_last_page?(@pagy)

      @transactions_count = @pagy.count
      if @query || @type_filter || @category_filter || @payment_location_filter || @from_date || @to_date
        totals = finance_ledger_transactions.reorder(nil).group(:transaction_type).sum(:amount)
        @filtered_income, @filtered_expense = totals.fetch("income", 0), totals.fetch("expense", 0)
      end
      @closed_periods = @finance_unit.finance_periods.closed.pluck(:year, :month).to_set
    end


    # Switching between Income, Expense and Transfer carries the amount, date,
    # note and account typed so far (see transaction_type_controller.js).
    def new
      transaction_type = params[:transaction_type].presence_in(FinanceTransaction.transaction_types.keys) || "expense"
      payment_location = params[:payment_location].presence_in(FinanceTransaction::LOCATIONS) || "cash"
      @finance_transaction = FinanceTransaction.new(
        transaction_type: transaction_type,
        amount: params[:amount].to_s.delete(",").then { |amount| amount.to_i if amount.match?(/\A\d+\z/) },
        transaction_date: parse_date(params[:transaction_date]) || Date.current,
        description: params[:description].presence&.first(500),
        finance_unit: @finance_unit,
        payment_location: payment_location,
        transfer_to_location: (FinanceTransaction::LOCATIONS.find { |location| location != payment_location } if transaction_type == "transfer")
      )

      load_categories
    end

    def create
      @finance_transaction = @finance_unit.finance_transactions.new(finance_transaction_params)
      @finance_transaction.recorded_by = current_user

      if receipts_acceptable? && @finance_transaction.save
        redirect_to admin_finance_transactions_path(finance_unit_id: @finance_unit.id), notice: "Transaction saved.", alert: attach_receipts
      else
        load_categories
        render :new, status: :unprocessable_entity
      end
    end

    def edit
      load_categories
    end

    def update
      @finance_transaction.assign_attributes(finance_transaction_params)
      if receipts_acceptable? && @finance_transaction.save
        redirect_to admin_finance_transactions_path(finance_unit_id: @finance_unit.id), notice: "Transaction updated.", alert: attach_receipts
      else
        load_categories
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      # Back to the page the delete was made from (list, monthly report, ...).
      fallback = admin_finance_transactions_path(finance_unit_id: @finance_unit.id)
      if @finance_transaction.destroy
        redirect_back_or_to fallback, notice: "Transaction deleted."
      else
        redirect_back_or_to fallback, alert: @finance_transaction.errors.full_messages.to_sentence
      end
    end

    private

    # Receipt photos or PDFs chosen on the form, checked before anything is
    # saved so a bad file never leaves half an entry.
    def receipt_uploads
      @receipt_uploads ||= Array(params[:receipts]).select { |upload| upload.respond_to?(:original_filename) }
    end

    def receipts_acceptable?
      problems = receipt_uploads.filter_map { |upload| Receipt.problem_with(upload) }
      if @finance_transaction.receipts.size + receipt_uploads.size > Receipt::MAX_PER_ENTRY
        problems << "An entry can have up to #{Receipt::MAX_PER_ENTRY} receipts."
      end
      problems.each { |problem| @finance_transaction.errors.add(:base, problem) }
      problems.empty?
    end

    # Stores the receipts once the entry is saved; returns a message when the
    # receipt store could not take them (the entry itself is kept).
    def attach_receipts
      receipt_uploads.each { |upload| Receipt.attach!(@finance_transaction, upload, uploaded_by: current_user) }
      nil
    rescue StandardError => error
      AppError.record(error, source: "receipt upload")
      "The entry was saved, but a receipt could not be uploaded (#{error.message.first(80)}). Try adding it again from Edit."
    end

    def set_finance_transaction
      @finance_transaction = FinanceTransaction
                               .where(finance_unit: available_finance_units)
                               .find(params[:id])
      @finance_unit = @finance_transaction.finance_unit
      @current_finance_unit = @finance_unit
    end

    # The transaction form also sends the unit inside finance_transaction[...].
    def set_finance_unit
      form_unit_id = params.dig(:finance_transaction, :finance_unit_id).presence
      @finance_unit = form_unit_id && params[:finance_unit_id].blank? ? available_finance_units.find(form_unit_id) : current_finance_unit
      @current_finance_unit = @finance_unit
    end

    def load_categories
      @finance_categories = FinanceCategory.grouped(
        choosable_categories.for_transaction_type(selected_transaction_type)
      ).flat_map(&:last)
    end

    # This unit's categories that are not hidden, plus the one an entry being
    # edited already has (even if hidden since).
    def choosable_categories
      categories = @finance_unit.finance_categories
      current_id = @finance_transaction&.persisted? ? @finance_transaction.finance_category_id_in_database : nil
      categories.active.or(categories.where(id: current_id))
    end

    # Only a choosable category of this unit can be picked from the form;
    # anything else becomes nil and fails the model's category validation.
    def finance_transaction_params
      params.expect(finance_transaction: %i[transaction_type finance_category_id amount transaction_date
                                            payment_location transfer_to_location description]).tap do |attributes|
        next unless attributes.key?(:finance_category_id)

        attributes[:finance_category_id] = choosable_categories.find_by(id: attributes[:finance_category_id])&.id
      end
    end

    def finance_ledger_transactions
      transactions = finance_transactions
                       .includes(:finance_category, :finance_unit)
                       .latest

      transactions = transactions.where(transaction_type: @type_filter) if @type_filter
      transactions = transactions.where(finance_category_id: @category_filter) if @category_filter
      if @payment_location_filter
        transactions = transactions.where(payment_location: @payment_location_filter)
                                   .or(transactions.where(transfer_to_location: @payment_location_filter))
      end
      transactions = transactions.where(transaction_date: @from_date..) if @from_date
      transactions = transactions.where(transaction_date: ..@to_date) if @to_date
      transactions = search_transactions(transactions, @query) if @query

      transactions
    end

    # Matches the category name or note; a query that is just an amount
    # ("12,000", "¥12000") also finds entries of exactly that amount.
    def search_transactions(transactions, query)
      # Escape % and _ so they are searched as typed, not used as wildcards.
      pattern = "%#{FinanceTransaction.sanitize_sql_like(query)}%"
      amount = query.delete(",¥￥ ").then { |digits| digits.to_i if digits.match?(/\A\d+\z/) }

      transactions.left_joins(:finance_category).where(
        "finance_categories.name LIKE :q ESCAPE '\\' OR finance_transactions.description LIKE :q ESCAPE '\\' OR finance_transactions.amount = :amount",
        q: pattern, amount: amount
      )
    end

    def parse_date(value)
      Date.iso8601(value.to_s)
    rescue Date::Error
      nil
    end

    def selected_transaction_type
      @finance_transaction.transaction_type.presence ||
        params.dig(:finance_transaction, :transaction_type).presence ||
        params[:transaction_type].presence
    end

    def finance_transactions
      @finance_unit.finance_transactions
    end
  end
end
