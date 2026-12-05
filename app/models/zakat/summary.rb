# A small, cached snapshot of a user's zakat position for surfaces outside
# the zakat page (home dashboard tile, Plan card). Refreshing it also records
# a year that fell due unpaid and runs the notifier, so alerts appear as soon
# as the numbers change.
class Zakat::Summary
  CACHE_TTL = 1.hour

  Snapshot = Data.define(:state, :completes_on, :days_left, :amount, :currency, :money_value, :nisab_amount,
                         :unpaid_amount, :unpaid_years) do
    def due_soon?(within = 30)
      state == "running" && days_left && days_left <= within
    end

    # Earlier zakat years still owed, besides the one in `amount`.
    def unpaid?
      unpaid_years.positive?
    end
  end

  class << self
    def for(user)
      return nil unless user.zakat_profile

      Rails.cache.fetch(cache_key(user), expires_in: CACHE_TTL) { compute(user) }
    end

    def refresh(user)
      Rails.cache.delete(cache_key(user))
      self.for(user)
    end

    # The calculation behind the page the user is looking at can feed the
    # snapshot and the notifier, so the dashboard and /zakat agree.
    def record(user, result)
      Zakat::UnpaidYears.new(user).record_due_year!(result)
      Zakat::Notifier.new(user, result: result).run
      Rails.cache.write(cache_key(user), snapshot(user, result), expires_in: CACHE_TTL)
    end

    private
      def compute(user)
        notifier = Zakat::Notifier.new(user)
        Zakat::UnpaidYears.new(user).record_due_year!(notifier.result)
        notifier.run
        snapshot(user, notifier.result)
      end

      def snapshot(user, result)
        hawl = result.hawl
        unpaid = Zakat::UnpaidYears.new(user).besides(result)
        Snapshot.new(
          state: hawl.state.to_s,
          completes_on: hawl.completes_on,
          days_left: hawl.completes_on && (hawl.completes_on - result.as_of).to_i,
          # What is still to pay: early payments are already credited.
          amount: result.paid.positive? ? result.remaining : result.year_total,
          currency: result.currency,
          money_value: result.money_value,
          nisab_amount: result.nisab_amount,
          unpaid_amount: Zakat::UnpaidYears.total(unpaid, result.currency),
          unpaid_years: unpaid.size
        )
      end

      # Changes whenever the day, the profile, a zakat setting, a payment or a
      # statement changes (finalizing a year moves the summary to the next).
      def cache_key(user)
        settings_version = ZakatAccountSetting.joins(:account).where(accounts: { owner_id: user.id }).maximum(:updated_at)
        payments_version = user.zakat_payments.maximum(:updated_at)
        statements_version = user.zakat_statements.maximum(:updated_at)
        [ "zakat-summary-v2", user.id, Date.current, user.zakat_profile.updated_at.to_i, settings_version.to_i,
          payments_version.to_i, user.zakat_payments.count, statements_version.to_i ]
      end
  end
end
