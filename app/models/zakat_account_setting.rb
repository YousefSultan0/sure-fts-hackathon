# The user's answer to "what is this account for?", which decides how it
# counts toward zakat. Without a row, Zakat::Classifier uses a default
# derived from the account type and subtype.
class ZakatAccountSetting < ApplicationRecord
  belongs_to :account

  validates :purpose, inclusion: { in: Zakat::Classifier::PURPOSES }
  validates :metal_grams, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true
  validates :metal_purity, numericality: { greater_than: 0, less_than_or_equal_to: 1 }, allow_nil: true
  validate :purpose_allowed_for_account

  private
    def purpose_allowed_for_account
      return if account.nil? || purpose.blank?
      return if Zakat::Classifier.purposes_for(account).include?(purpose)

      errors.add(:purpose, :inclusion)
    end
end
