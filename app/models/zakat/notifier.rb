# Turns a zakat calculation into personal alerts. Stateless and idempotent:
# each alert has a dedup key derived from the facts (the date the nisab was
# crossed, the date the year completes, how many months a year is overdue),
# so running it nightly, or on every page view, never repeats an alert.
#
#   Zakat::Notifier.new(user).run  # => newly created ZakatNotifications
class Zakat::Notifier
  # A nisab crossing is news for this long after it happens.
  RECENT = 30
  # Reminders before the zakat date, in days.
  REMINDERS = [ 30, 7 ].freeze
  # An unpaid year is brought up again every this many days after its due date.
  OVERDUE_EVERY = 30

  def initialize(user, result: nil)
    @user = user
    @result = result
  end

  def run
    return [] unless @user.zakat_profile

    created = candidates.filter_map { |attrs| create(attrs) }
    deliver_email(created)
    created
  end

  def result
    @result ||= Zakat::Calculator.new(user: @user).call
  end

  private
    def candidates
      hawl = result.hawl
      today = result.as_of
      list = []

      # Reached the nisab: the observed start of the current year.
      if hawl.nisab_reached_on && (today - hawl.nisab_reached_on).to_i <= RECENT
        list << { kind: "nisab_reached", key: "nisab_reached:#{hawl.nisab_reached_on}",
                  data: { date: hawl.nisab_reached_on, nisab: result.nisab_amount } }
      end

      # Fell below the nisab: the last day it was still above.
      if hawl.below_nisab?
        last_above = hawl.series.reverse.find { |p| p.nisab && p.value >= p.nisab }
        if last_above && (today - last_above.date).to_i <= RECENT
          list << { kind: "nisab_lost", key: "nisab_lost:#{last_above.date}",
                    data: { date: last_above.date + 1, nisab: result.nisab_amount } }
        end
      end

      if hawl.running?
        days_left = (hawl.completes_on - today).to_i
        reminder = REMINDERS.select { |d| days_left <= d }.min
        if reminder
          list << { kind: "due_soon", key: "due_soon:#{reminder}:#{hawl.completes_on}",
                    data: { date: hawl.completes_on, days_left: days_left, amount: result.remaining } }
        end
      end

      # Due, and not yet fully paid (early payments count).
      if hawl.complete? && result.remaining.positive? && !finalized?(hawl.completes_on)
        list << { kind: "due_now", key: "due_now:#{hawl.completes_on}",
                  data: { date: hawl.completes_on, amount: result.remaining } }
      end

      # Still unpaid after the due date: one reminder per OVERDUE_EVERY days.
      Zakat::UnpaidYears.new(@user).all(today).each do |statement|
        round = (today - statement.hawl_due_on).to_i / OVERDUE_EVERY
        next unless round.positive?

        list << { kind: "overdue", key: "overdue:#{statement.hawl_due_on}:#{round}", currency: statement.currency,
                  data: { date: statement.hawl_due_on, amount: statement.remaining_amount } }
      end

      list
    end

    def finalized?(due_on)
      @user.zakat_statements.finalized_by_user.exists?(hawl_due_on: due_on)
    end

    def create(attrs)
      data = attrs[:data].transform_values { |v| v.is_a?(Date) ? v.iso8601 : v&.to_s }
                         .merge("currency" => attrs[:currency] || result.currency)
      return nil if @user.zakat_notifications.exists?(dedup_key: attrs[:key])

      @user.zakat_notifications.create!(dedup_key: attrs[:key], kind: attrs[:kind], data: data)
    rescue ActiveRecord::RecordNotUnique
      nil # created by a concurrent run
    end

    def deliver_email(created)
      return if created.empty? || !@user.zakat_profile.email_notifications?

      ZakatMailer.with(user: @user, notification_ids: created.map(&:id)).alerts.deliver_later
    end
end
