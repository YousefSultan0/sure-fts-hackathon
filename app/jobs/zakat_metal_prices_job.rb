# Daily: stores today's gold and silver prices (and fills missing history)
# for every currency a zakat profile uses. New prices move the nisab, so each
# profile in those currencies is re-checked right away (ZakatRefreshJob).
class ZakatMetalPricesJob < ApplicationJob
  queue_as :scheduled

  def perform(currencies: nil)
    currencies ||= Zakat::MetalPriceSync.currencies_in_use
    written = Zakat::MetalPriceSync.new(currencies: currencies).run
    return if written.zero?

    ZakatProfile.where(currency: currencies.map(&:upcase)).pluck(:user_id).each do |user_id|
      ZakatRefreshJob.perform_later(user_id)
    end
  end
end
