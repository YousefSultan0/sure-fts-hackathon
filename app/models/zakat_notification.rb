# A personal zakat alert: the nisab was reached or lost, the zakat date is
# near, zakat is due, or a past year's zakat is still unpaid. Text is
# rendered from `kind` + `data` at display time so it follows the reader's
# locale.
class ZakatNotification < ApplicationRecord
  KINDS = %w[nisab_reached nisab_lost due_soon due_now overdue].freeze

  belongs_to :user

  validates :kind, inclusion: { in: KINDS }
  validates :dedup_key, presence: true, uniqueness: { scope: :user_id }

  scope :unread, -> { where(read_at: nil) }
  scope :recent, -> { order(created_at: :desc) }

  def read?
    read_at.present?
  end

  def mark_read!
    update!(read_at: Time.current) unless read?
  end

  def date(key)
    value = data[key.to_s]
    value && Date.iso8601(value)
  end

  # How pressing the alert is, which drives its colour and label:
  #   critical — zakat is due now, or a past year is still unpaid
  #   high     — due within a week, or wealth fell below the nisab
  #   medium   — due within a month
  #   positive — good news (the nisab was reached)
  PRIORITIES = %i[critical high medium positive].freeze

  def priority
    case kind
    when "due_now", "overdue" then :critical
    when "nisab_lost" then :high
    when "due_soon" then data["days_left"].to_i <= 7 ? :high : :medium
    else :positive
    end
  end

  def urgent?
    priority.in?(%i[critical high])
  end

  # The most pressing priority among unread alerts, for the bell badge.
  def self.top_priority(notifications)
    notifications.reject(&:read?).map(&:priority).min_by { |p| PRIORITIES.index(p) }
  end

  def title
    I18n.t("zakat.notifications.kinds.#{kind}.title", **interpolations)
  end

  def body
    I18n.t("zakat.notifications.kinds.#{kind}.body", **interpolations)
  end

  private
    def interpolations
      {
        date: (d = date(:date)) ? Zakat::Hijri.from_date(d).to_s : "",
        days: data["days_left"].to_i,
        count: data["days_left"].to_i,
        amount: data["amount"].present? ? Money.new(data["amount"].to_d, data["currency"] || "USD").format : "",
        nisab: data["nisab"].present? ? Money.new(data["nisab"].to_d, data["currency"] || "USD").format : ""
      }
    end
end
