require "digest"

# A problem the app hit: an error a page or a background job could not
# handle. The same error from the same place is one row with a count, so a
# problem that repeats shows once. The Chairman and Secretary see new ones on
# Home and the list in Settings, and mark them as seen there.
class AppError < ApplicationRecord
  MESSAGE_LIMIT = 500
  KEEP_FOR = 90.days

  scope :recent, -> { where(last_seen_at: KEEP_FOR.ago..).order(last_seen_at: :desc) }
  # Not seen yet, or happened again since it was seen.
  scope :unacknowledged, -> { where(acknowledged_at: nil).or(where("last_seen_at > acknowledged_at")) }

  # Records one occurrence. Never raises: logging a problem must not cause
  # another one.
  def self.record(error, source: nil, at: Time.current)
    # An error in a page template arrives wrapped; keep the real one.
    error = error.cause if error.is_a?(ActionView::Template::Error) && error.cause
    location = app_location(error)
    fingerprint = Digest::SHA1.hexdigest([ error.class.name, location, error.message.to_s.gsub(/\d+/, "#") ].join("|"))

    row = find_or_initialize_by(fingerprint: fingerprint)
    row.assign_attributes(error_class: error.class.name, message: error.message.to_s.first(MESSAGE_LIMIT),
                          location: location, source: source, last_seen_at: at)
    row.first_seen_at ||= at
    row.occurrences += 1
    row.save!
    row
  rescue StandardError => logging_error
    Rails.logger.error("Could not record #{error.class}: #{logging_error.class} #{logging_error.message}")
    nil
  end

  def self.acknowledge_all!(at: Time.current)
    unacknowledged.update_all(acknowledged_at: at)
  end

  # The first line of the backtrace inside the app, e.g. "app/models/x.rb:12".
  def self.app_location(error)
    root = "#{Rails.root}/"
    line = Array(error.backtrace).find { |frame| frame.start_with?(root) && !frame.include?("/vendor/") }
    line&.delete_prefix(root)&.sub(/:in .*/, "")&.first(255)
  end
end
