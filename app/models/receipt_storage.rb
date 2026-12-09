# Where receipt files are kept: the R2 bucket when it is set up (as on
# Railway), otherwise a folder on this computer (development and tests).
module ReceiptStorage
  def self.current
    R2Bucket.configured? ? R2Bucket.new : Disk.new(Rails.root.join("storage", Rails.env))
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
