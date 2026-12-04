# Nightly: checks every zakat profile for new alerts (nisab reached or lost,
# zakat date near or due). One user's failure never stops the rest.
class ZakatNotificationsJob < ApplicationJob
  queue_as :scheduled

  def perform
    ZakatProfile.includes(:user).find_each do |profile|
      next unless profile.user&.active?

      Zakat::Summary.refresh(profile.user)
    rescue => e
      Rails.logger.error("[ZakatNotificationsJob] user #{profile.user_id}: #{e.class}: #{e.message}")
    end
  end
end
