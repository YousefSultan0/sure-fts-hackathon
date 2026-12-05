# A change the user makes by hand to what an account counts for zakat, with
# a note on why: negative takes off money that is not theirs (held for
# someone else), positive adds money the balance does not show. The amount
# is in the account's currency and changes the value zakat is worked out
# on; balance history and the hawl are unchanged.
class ZakatAmountAdjustment < ApplicationRecord
  belongs_to :account

  normalizes :note, with: ->(note) { note.strip.presence }

  validates :amount, numericality: { other_than: 0 }
  validates :note, length: { maximum: 500 }
  validates :account_id, uniqueness: true
end
