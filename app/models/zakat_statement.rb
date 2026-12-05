# A finalized yearly zakat calculation. It stores everything it was computed
# from (prices, rates, line items) so the figure can be audited later.
#
# Paying early (ta'jil) is valid, but the obligation is settled on the day the
# hawl completes. So a statement finalized *before* that day is provisional:
# until then its amount follows the live calculation (wealth and gold/silver
# prices can still change), and on the due date it is re-calculated with that
# day's balances and prices and locked (`settle!`). Payments count toward the
# zakat year (`hawl_due_on`), wherever they were entered, so an early payment
# is credited against the final amount and any difference shows as remaining.
#
# A year that falls due without being finalized is recorded by the system
# (`auto_recorded`, see Zakat::UnpaidYears) so its zakat stays owed. The user
# can still finalize that year themselves, which replaces the system record.
class ZakatStatement < ApplicationRecord
  belongs_to :user
  has_many :payments, class_name: "ZakatPayment", dependent: :nullify

  validates :zakat_date, :hijri_year, :currency, :madhhab, :finalized_at, :hawl_due_on, presence: true
  # One statement per zakat year, identified by the day its hawl completes.
  validates :hawl_due_on, uniqueness: { scope: :user_id }

  scope :recent, -> { order(zakat_date: :desc) }
  scope :finalized_by_user, -> { where(auto_recorded: false) }

  # The "due now" figure the calculator proposes when finalizing.
  def self.calculated_due(result)
    result.hawl.complete? ? result.total_due : result.year_total
  end

  # Freezes a Zakat::Calculator::Result into a statement. `due_amount`, when
  # given, is the user's own figure for "due now" (edited inline on the review
  # step). It replaces the calculated one, which stays in the snapshot, and
  # locks the statement: a chosen amount is not recalculated later.
  #
  # `auto_recorded` records a year that fell due unpaid: only what was due on
  # that day is owed, not the recommended advance on newer money. A user
  # finalizing a year the system recorded replaces that record.
  def self.record!(user:, result:, due_amount: nil, auto_recorded: false)
    complete = result.hawl.complete?
    calculated = calculated_due(result)
    overridden = due_amount.present? && due_amount.round(2) != calculated.round(2)
    hawl_due_on = result.hawl.completes_on || result.as_of
    transaction do
      user.zakat_statements.where(hawl_due_on: hawl_due_on, auto_recorded: true).destroy_all unless auto_recorded
      create!(
        user: user,
        madhhab: result.madhhab,
        zakat_date: result.as_of,
        hawl_due_on: hawl_due_on,
        # The Hijri year the zakat falls due in, used to label the statement.
        hijri_year: Zakat::Hijri.from_date(hawl_due_on).year,
        currency: result.currency,
        zakatable_amount: result.zakatable_amount,
        # Before the due date there is no "due now" yet: the whole estimate is
        # recorded as the amount, to be confirmed on the due date.
        due_amount: due_amount || calculated,
        advance_amount: complete && !auto_recorded ? result.total_advance : 0,
        purification_amount: result.purification[:total],
        details: result.to_details.merge(
          "calculated_due_amount" => calculated.round(4).to_s,
          "due_amount_overridden" => overridden
        ),
        auto_recorded: auto_recorded,
        finalized_at: Time.current,
        settled_at: complete || overridden ? Time.current : nil
      )
    end
  end

  # Finalized before the hawl completed and not yet re-calculated.
  def provisional?
    settled_at.nil?
  end

  def due_date_reached?(today = Date.current)
    today >= hawl_due_on
  end

  # On or after the due date, re-calculates with that day's balances and
  # prices, under the settings it was finalized with, and locks the
  # statement. Safe to call repeatedly.
  def settle!(today: Date.current)
    return false unless provisional? && due_date_reached?(today)

    result = Zakat::Calculator.new(user: user, profile: profile_at_finalize, as_of: hawl_due_on, for_due_on: hawl_due_on).call
    update!(
      zakatable_amount: result.zakatable_amount,
      due_amount: result.hawl.complete? ? result.total_due : 0,
      advance_amount: result.hawl.complete? ? result.total_advance : 0,
      details: result.to_details.merge("settled_on" => hawl_due_on.iso8601, "hawl_complete_on_due_date" => result.hawl.complete?),
      settled_at: Time.current
    )
  end

  # The amount this year's zakat comes to *now*: the locked figure once
  # settled, otherwise today's live calculation (it moves with wealth and
  # gold/silver prices until the due date).
  def total_to_pay(live_result: nil)
    return due_amount + advance_amount unless provisional?

    result = live_result || Zakat::Calculator.new(user: user, for_due_on: hawl_due_on).call
    result.year_total
  end

  # Every payment toward this zakat year, early or not, wherever entered.
  def year_payments
    user.zakat_payments.for_hawl(hawl_due_on)
  end

  def paid_amount
    year_payments.sum(:amount)
  end

  # Rounded to cents, the unit payments are entered in.
  def remaining_amount(total = total_to_pay)
    [ (total - paid_amount).round(2), 0 ].max
  end

  # Paid more than the final amount: the extra is voluntary charity.
  def overpaid_amount(total = total_to_pay)
    [ (paid_amount - total).round(2), 0 ].max
  end

  def paid_in_full?(total = total_to_pay)
    remaining_amount(total).zero?
  end

  def money(amount)
    Money.new(amount, currency)
  end

  private
    # The profile as it was when this statement was finalized, so changing
    # the currency, nisab or a manual price later does not change this year.
    # Not attached to the user, so their real profile is untouched.
    def profile_at_finalize
      current = user.zakat_profile
      prices = details.fetch("prices", {})
      ZakatProfile.new(
        madhhab: madhhab,
        currency: currency,
        nisab_basis: details["nisab_basis"] || current&.nisab_basis,
        nisab_standard: details["nisab_standard"] || current&.nisab_standard || "standard",
        gold_price_per_gram: (prices["gold_per_gram"] if prices["gold_source"] == "manual"),
        silver_price_per_gram: (prices["silver_per_gram"] if prices["silver_source"] == "manual"),
        hawl_start_override: current&.hawl_start_override
      )
    end
end
