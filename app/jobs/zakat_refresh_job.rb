# Re-checks one user's zakat as soon as something it depends on changes: an
# account of theirs finished syncing (a transaction moved their wealth), or
# new gold and silver prices moved the nisab. Refreshes the cached summary
# and runs the notifier, so "nisab reached" / "nisab lost" alerts appear
# without waiting for the nightly job. Locked per user, so a family sync
# that touches many accounts queues one check, not one per account.
class ZakatRefreshJob < ApplicationJob
  queue_as :default
  sidekiq_options lock: :until_executed, on_conflict: :log

  def perform(user_id)
    user = User.find_by(id: user_id)
    return unless user&.active? && user.zakat_profile

    Zakat::Summary.refresh(user)
  end
end
