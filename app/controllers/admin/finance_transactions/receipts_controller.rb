module Admin
  module FinanceTransactions
    # A receipt kept with an entry: shown to anyone who can see the entry,
    # added or removed by people who manage its unit.
    class ReceiptsController < BaseController
      before_action :require_finance_access!
      before_action :set_finance_transaction
      before_action :require_finance_unit_manager!, only: %i[create destroy]

      def show
        receipt = @finance_transaction.receipts.find(params[:id])
        expires_in 1.hour, public: false
        # Whatever is inside (a PDF's scripts, say) can't run as this site.
        response.headers["Content-Security-Policy"] = "sandbox"
        send_data receipt.data, type: receipt.content_type, disposition: "inline", filename: receipt.filename
      end

      def create
        uploads = Array(params[:receipts]).select { |upload| upload.respond_to?(:original_filename) }
        problems = uploads.filter_map { |upload| Receipt.problem_with(upload) }
        problems << Receipt.problem_for_entry(@finance_transaction, adding: uploads.size)
        problems << "Choose a photo or PDF first." if uploads.empty?
        problems.compact!

        if problems.any?
          redirect_to back_path, alert: problems.to_sentence
        else
          uploads.each { |upload| Receipt.attach!(@finance_transaction, upload, uploaded_by: current_user) }
          redirect_to back_path, notice: "#{helpers.pluralize(uploads.size, "receipt")} added."
        end
      end

      def destroy
        receipt = @finance_transaction.receipts.find(params[:id])
        if receipt.destroy
          redirect_to back_path, notice: "Receipt removed."
        else
          redirect_to back_path, alert: receipt.errors.full_messages.to_sentence
        end
      end

      private

      def set_finance_transaction
        @finance_transaction = FinanceTransaction.where(finance_unit: available_finance_units).find(params[:finance_transaction_id])
        @finance_unit = @current_finance_unit = @finance_transaction.finance_unit
      end

      def back_path
        edit_admin_finance_transaction_path(@finance_transaction)
      end
    end
  end
end
