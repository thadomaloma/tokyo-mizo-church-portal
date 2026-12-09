# Where receipt files are kept: the R2 bucket when it is set up (as on
# Railway), otherwise a folder on this computer: storage/ in development,
# and in tests a folder under tmp/ that is emptied after every run.
module ReceiptStorage
  TEST_ROOT = Rails.root.join("tmp", "storage", "receipts-test")

  def self.current
    return R2Bucket.new if R2Bucket.configured?

    Disk.new(Rails.env.test? ? TEST_ROOT : Rails.root.join("storage", Rails.env))
  end

  # Same put/get/delete as R2Bucket, on the local disk.
  class Disk
    def initialize(root)
      @root = Pathname(root)
    end

    def put(key, body, content_type: nil)
      path = path_for(key)
      path.dirname.mkpath
      path.binwrite(body)
      key
    end

    def get(key)
      path_for(key).binread
    end

    def delete(key)
      path_for(key).delete if path_for(key).exist?
      key
    end

    private

    def path_for(key)
      raise ArgumentError, "Bad key" if key.include?("..")

      @root.join(key)
    end
  end
end
