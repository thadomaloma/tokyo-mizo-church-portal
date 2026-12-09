# Two-step sign-in for a User: after the password, a 6-digit code from an
# authenticator app (Google Authenticator, Microsoft Authenticator,
# 1Password, …), or one of ten one-time recovery codes for when the phone is
# lost. The secret is stored encrypted with a key derived from the app's
# secret_key_base; each code works only once; recovery codes are kept only
# as BCrypt digests.
module TwoStepSignIn
  extend ActiveSupport::Concern

  ISSUER = "Tokyo Mizo Church Finance".freeze
  DRIFT = 30 # seconds either side, for a phone clock a little off
  RECOVERY_CODE_COUNT = 10
  # Recovery codes are random and rate limited, so a moderate cost keeps
  # checking ten of them quick at sign-in.
  RECOVERY_COST = Rails.env.test? ? BCrypt::Engine::MIN_COST : 10

  class_methods do
    def otp_encryptor
      key = Rails.application.key_generator.generate_key("two-step sign-in secret", 32)
      ActiveSupport::MessageEncryptor.new(key)
    end

    def new_otp_secret
      ROTP::Base32.random
    end

    # Accepts "123 456" or "123-456" as well as "123456".
    def normalize_code(code)
      code.to_s.downcase.gsub(/[^0-9a-z]/, "")
    end
  end

  def otp_enabled?
    otp_enabled_at.present? && otp_secret_ciphertext.present?
  end

  def otp_secret
    self.class.otp_encryptor.decrypt_and_verify(otp_secret_ciphertext) if otp_secret_ciphertext.present?
  end

  # The address the authenticator app reads from the QR code.
  def otp_provisioning_uri(secret)
    ROTP::TOTP.new(secret, issuer: ISSUER).provisioning_uri(email)
  end

  # Turns two-step sign-in on with a secret the person has just proved they
  # have (a code from their app), and returns their new recovery codes.
  def enable_otp!(secret)
    self.otp_secret_ciphertext = self.class.otp_encryptor.encrypt_and_sign(secret)
    self.otp_enabled_at = Time.current
    self.otp_last_used_step = nil
    regenerate_recovery_codes!
  end

  def disable_otp!
    update!(otp_secret_ciphertext: nil, otp_enabled_at: nil, otp_last_used_step: nil, otp_recovery_digests: nil)
  end

  # Whether `code` is right for `secret` now; used while setting up.
  def self.code_matches?(secret, code)
    ROTP::TOTP.new(secret).verify(TwoStepSignIn.digits(code), drift_behind: DRIFT, drift_ahead: DRIFT).present?
  end

  def self.digits(code)
    code.to_s.gsub(/\D/, "")
  end

  # Checks a code from the app; a code that has been used once is refused.
  def verify_otp(code)
    return false unless otp_enabled?

    after = otp_last_used_step && (otp_last_used_step * 30)
    timestamp = ROTP::TOTP.new(otp_secret).verify(TwoStepSignIn.digits(code), drift_behind: DRIFT, drift_ahead: DRIFT, after: after)
    return false unless timestamp

    update_column(:otp_last_used_step, timestamp / 30)
    true
  end

  # Uses up one recovery code; true when it matched.
  def use_recovery_code!(code)
    code = self.class.normalize_code(code)
    return false if code.length < 8

    digests = recovery_digests
    match = digests.find { |digest| BCrypt::Password.new(digest) == code }
    return false unless match

    update_column(:otp_recovery_digests, (digests - [ match ]).to_json)
    true
  end

  def recovery_codes_left
    recovery_digests.size
  end

  # Ten new codes like "k7f2-9qxm" (shown once); the old ones stop working.
  def regenerate_recovery_codes!
    codes = Array.new(RECOVERY_CODE_COUNT) { SecureRandom.alphanumeric(8).downcase.insert(4, "-") }
    self.otp_recovery_digests = codes.map { |code| BCrypt::Password.create(self.class.normalize_code(code), cost: RECOVERY_COST).to_s }.to_json
    save!
    codes
  end

  private

  def recovery_digests
    JSON.parse(otp_recovery_digests.presence || "[]")
  end
end
