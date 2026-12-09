# A photo or PDF of a receipt, kept with an entry as evidence. The file is
# stored by ReceiptStorage (the R2 bucket on Railway); its type is read from
# the file itself, never taken from the browser, and only pictures and PDFs
# are accepted. Like the entry itself, its receipts can be added or removed
# only while its month is open.
class Receipt < ApplicationRecord
  MAX_BYTES = 10.megabytes
  MAX_PER_ENTRY = 5
  # [content type, file extension, how the file starts]
  KINDS = [
    [ "image/jpeg", ".jpg", ->(head) { head.start_with?("\xFF\xD8\xFF".b) } ],
    [ "image/png", ".png", ->(head) { head.start_with?("\x89PNG\r\n\x1A\n".b) } ],
    [ "image/webp", ".webp", ->(head) { head.start_with?("RIFF".b) && head[8, 4] == "WEBP".b } ],
    [ "image/heic", ".heic", ->(head) { head[4, 4] == "ftyp".b && head[8, 4].in?(%w[heic heix mif1 msf1].map(&:b)) } ],
    [ "application/pdf", ".pdf", ->(head) { head.start_with?("%PDF-".b) } ]
  ].freeze

  belongs_to :finance_transaction, counter_cache: true
  belongs_to :uploaded_by, class_name: "User"

  validates :key, :filename, :content_type, presence: true
  validates :byte_size, numericality: { greater_than: 0, less_than_or_equal_to: MAX_BYTES }

  validate :month_is_open, on: :create
  before_destroy :ensure_month_is_open
  after_destroy_commit :delete_file

  def self.storage
    ReceiptStorage.current
  end

  # Why this upload can't be a receipt, or nil when it can.
  def self.problem_with(upload)
    return "#{upload.original_filename} is larger than 10 MB." if upload.size > MAX_BYTES
    return "#{upload.original_filename} is empty." if upload.size.zero?

    "#{upload.original_filename} is not a photo or PDF." unless kind_of(head_of(upload))
  end

  # Stores the file and records it for the entry.
  def self.attach!(finance_transaction, upload, uploaded_by:)
    problem = problem_with(upload)
    raise ArgumentError, problem if problem

    body = upload.read.b
    content_type, extension = kind_of(body)
    key = "receipts/#{finance_transaction.finance_unit_id}/#{SecureRandom.uuid}#{extension}"
    storage.put(key, body, content_type: content_type)
    create!(finance_transaction: finance_transaction, uploaded_by: uploaded_by, key: key, content_type: content_type,
            byte_size: body.bytesize, filename: File.basename(upload.original_filename.to_s).first(200).presence || "receipt#{extension}")
  end

  def self.kind_of(head)
    KINDS.find { |_, _, matches| matches.call(head.b) }&.first(2)
  end

  def self.head_of(upload)
    upload.rewind
    upload.read(16).to_s.b.tap { upload.rewind }
  end
  private_class_method :head_of

  def image?
    content_type.start_with?("image/")
  end

  def data
    self.class.storage.get(key)
  end

  private

  def month_is_open
    return unless finance_transaction && FinancePeriod.closed_on?(finance_transaction.finance_unit, finance_transaction.transaction_date)

    errors.add(:base, "#{finance_transaction.transaction_date.strftime("%B %Y")} is closed, so receipts can't be added.")
  end

  def ensure_month_is_open
    return unless FinancePeriod.closed_on?(finance_transaction.finance_unit, finance_transaction.transaction_date)

    errors.add(:base, "#{finance_transaction.transaction_date.strftime("%B %Y")} is closed, so its receipts can't be removed.")
    throw :abort
  end

  def delete_file
    self.class.storage.delete(key)
  rescue StandardError => error
    Rails.logger.error("Could not delete receipt file #{key}: #{error.message}")
  end
end
