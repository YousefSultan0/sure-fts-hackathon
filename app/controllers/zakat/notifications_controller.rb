# Dismisses zakat alerts from the dashboard tile and the zakat page.
class Zakat::NotificationsController < ApplicationController
  include ZakatProfiled

  def update
    Current.user.zakat_notifications.find(params[:id]).mark_read!
    redirect_back_or_to zakat_path
  end

  def read_all
    Current.user.zakat_notifications.unread.update_all(read_at: Time.current)
    redirect_back_or_to zakat_path
  end
end
