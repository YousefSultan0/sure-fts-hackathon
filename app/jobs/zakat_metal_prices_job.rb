# Daily: stores today's gold and silver prices (and fills missing history)
# for every currency a zakat profile uses. Runs before ZakatNotificationsJob
# so the nisab checks see fresh prices.
class ZakatMetalPricesJob < ApplicationJob
  queue_as :scheduled

  def perform(currencies: nil)
    Zakat::MetalPriceSync.new(currencies: currencies || Zakat::MetalPriceSync.currencies_in_use).run
  end
end
