# One holding (by security) the account's owner leaves out of zakat. Its
# value today is taken off the account's; balance history is unchanged, so
# the zakat year itself is still tracked on the whole account.
class ZakatHoldingExclusion < ApplicationRecord
  belongs_to :account
  belongs_to :security

  validates :security_id, uniqueness: { scope: :account_id }
end
