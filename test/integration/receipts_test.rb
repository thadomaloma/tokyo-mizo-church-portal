require "test_helper"

class ReceiptsTest < ActionDispatch::IntegrationTest
  include EnvHelper

  JPEG = "\xFF\xD8\xFF\xE0\x00\x10JFIF\x00 a small photo".b
  PDF = "%PDF-1.7\n a small receipt".b

  setup do
    @unit = finance_units(:main)
    @category = finance_categories(:two)
    post user_session_path, params: { user: { email: users(:one).email, password: "password" } }
  end

  teardown { Receipt.find_each { |receipt| Receipt.storage.delete(receipt.key) } }

  test "a receipt photo saved with a new expense can be viewed and is marked in the list" do
    post admin_finance_transactions_path, params: {
      finance_unit_id: @unit.id, receipts: [ upload(JPEG, "IMG_2041.JPG", "image/jpeg") ],
      finance_transaction: { transaction_type: "expense", finance_category_id: @category.id, amount: 3_300,
                             transaction_date: Date.current, payment_location: "cash", description: "Light bulbs" }
    }
    entry = @unit.finance_transactions.find_by!(description: "Light bulbs")
    receipt = entry.receipts.sole
    assert_equal [ 1, "image/jpeg", "IMG_2041.JPG" ], [ entry.receipts_count, receipt.content_type, receipt.filename ]

    get admin_finance_transaction_receipt_path(entry, receipt)
    assert_equal "image/jpeg", response.media_type
    assert_equal JPEG, response.body.b

    get admin_finance_transactions_path(finance_unit_id: @unit.id)
    assert_select "[aria-label='1 receipt']"
    get edit_admin_finance_transaction_path(entry)
    assert_select "[data-receipts]", text: /IMG_2041\.JPG/
  end

  test "a file that is not a photo or PDF is refused and nothing is saved" do
    assert_no_difference -> { FinanceTransaction.count } do
      post admin_finance_transactions_path, params: {
        finance_unit_id: @unit.id, receipts: [ upload("<script>alert(1)</script>", "receipt.jpg", "image/jpeg") ],
        finance_transaction: { transaction_type: "expense", finance_category_id: @category.id, amount: 100,
                               transaction_date: Date.current, payment_location: "cash" }
      }
    end
    assert_response :unprocessable_entity
    assert_includes page_text, "receipt.jpg is not a photo or PDF."
    assert_equal 0, Receipt.count
  end

  test "receipts are added and removed on the entry, but not once its month is closed" do
    entry = expense
    post admin_finance_transaction_receipts_path(entry), params: { receipts: [ upload(PDF, "bill.pdf", "application/pdf") ] }
    receipt = entry.receipts.sole
    assert_equal "application/pdf", receipt.content_type

    FinancePeriod.create!(finance_unit: @unit, year: entry.transaction_date.year, month: entry.transaction_date.month, status: :closed)
    delete admin_finance_transaction_receipt_path(entry, receipt)
    assert Receipt.exists?(receipt.id)
    assert_raises(ActiveRecord::RecordInvalid) { Receipt.attach!(entry.reload, upload(PDF, "late.pdf", "application/pdf"), uploaded_by: users(:one)) }

    FinancePeriod.last.update!(status: :open)
    delete admin_finance_transaction_receipt_path(entry, receipt)
    assert_not Receipt.exists?(receipt.id)
    assert_raises(Errno::ENOENT) { Receipt.storage.get(receipt.key) }
  end

  test "adding a receipt to a closed month says so, and stores nothing" do
    entry = expense
    FinancePeriod.create!(finance_unit: @unit, year: entry.transaction_date.year, month: entry.transaction_date.month, status: :closed)
    stored = []
    spy = Object.new
    spy.define_singleton_method(:put) { |key, *| stored << key }
    original = Receipt.method(:storage)
    Receipt.define_singleton_method(:storage) { spy }

    post admin_finance_transaction_receipts_path(entry), params: { receipts: [ upload(PDF, "late.pdf", "application/pdf") ] }
    assert_raises(ActiveRecord::RecordInvalid) { Receipt.attach!(entry, upload(PDF, "late.pdf", "application/pdf"), uploaded_by: users(:one)) }

    assert_redirected_to edit_admin_finance_transaction_path(entry)
    assert_match(/is closed, so receipts can't be added/, flash[:alert])
    assert_equal 0, Receipt.count
    assert_empty stored, "nothing is sent to the store for a closed month"
  ensure
    Receipt.define_singleton_method(:storage, original) if original
  end

  test "a receipt is sent so the browser can't run anything inside it" do
    receipt = Receipt.attach!(expense, upload(PDF, "bill.pdf", "application/pdf"), uploaded_by: users(:one))

    get admin_finance_transaction_receipt_path(receipt.finance_transaction, receipt)
    assert_equal "sandbox", response.headers["Content-Security-Policy"]
  end

  test "if the receipt store is down, the entry is still saved and the problem is said" do
    failing = Object.new
    def failing.put(*) = raise(R2Bucket::UploadError, "R2 is down")
    original = Receipt.method(:storage)
    Receipt.define_singleton_method(:storage) { failing }

    post admin_finance_transactions_path, params: {
      finance_unit_id: @unit.id, receipts: [ upload(JPEG, "a.jpg", "image/jpeg") ],
      finance_transaction: { transaction_type: "expense", finance_category_id: @category.id, amount: 900,
                             transaction_date: Date.current, payment_location: "cash", description: "Saved anyway" }
    }

    assert @unit.finance_transactions.exists?(description: "Saved anyway")
    assert_match(/receipt could not be uploaded/, flash[:alert])
    assert_equal "receipt upload", AppError.sole.source
  ensure
    Receipt.define_singleton_method(:storage, original)
  end

  test "someone without access to the unit can't see its receipts" do
    other_unit = FinanceUnit.create!(name: "Youth Fund", unit_type: "fund")
    category = FinanceCategory.create!(name: "Youth Expense", category_type: "expense", finance_unit: other_unit)
    entry = other_unit.finance_transactions.create!(transaction_type: "expense", finance_category: category, amount: 500,
                                                    transaction_date: Date.current, payment_location: "cash", recorded_by: users(:one))
    receipt = Receipt.attach!(entry, upload(JPEG, "a.jpg", "image/jpeg"), uploaded_by: users(:one))
    member = users(:three)
    FinanceUnitMembership.create!(finance_unit: @unit, user: member, role: "viewer") unless member.finance_access?
    delete destroy_user_session_path
    post user_session_path, params: { user: { email: member.email, password: "password" } }

    get admin_finance_transaction_receipt_path(entry, receipt)
    assert_equal 404, response.status
  end

  test "on Railway the files go to the R2 bucket" do
    r2 = FakeR2.new
    with_env(r2.env) do
      receipt = Receipt.attach!(expense, upload(JPEG, "a.jpg", "image/jpeg"), uploaded_by: users(:one))
      assert_match %r{\A/tmc-backups/receipts/#{@unit.id}/[0-9a-f-]+\.jpg\z}, r2.uploads.sole[:path]
      assert_equal JPEG, receipt.data
    end
  ensure
    r2&.stop
  end

  private

  def expense
    @unit.finance_transactions.create!(transaction_type: "expense", finance_category: @category, amount: 2_000,
                                       transaction_date: Date.current, payment_location: "cash", recorded_by: users(:one))
  end

  def upload(body, filename, content_type)
    file = Tempfile.new([ "receipt", File.extname(filename) ], binmode: true)
    file.write(body)
    file.rewind
    Rack::Test::UploadedFile.new(file.path, content_type, true, original_filename: filename)
  end
end
