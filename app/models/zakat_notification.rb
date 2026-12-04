# A personal zakat alert: the nisab was reached or lost, the zakat date is
# near, or zakat is due. Text is rendered from `kind` + `data` at display
# time so it follows the reader's locale.
class ZakatNotification < ApplicationRecord
  KINDS = %w[nisab_reached nisab_lost due_soon due_now].freeze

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

  def urgent?
    kind.in?(%w[due_now nisab_lost]) || (kind == "due_soon" && data["days_left"].to_i <= 7)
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
