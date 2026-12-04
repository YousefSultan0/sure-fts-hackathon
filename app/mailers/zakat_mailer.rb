class ZakatMailer < ApplicationMailer
  # One email per notifier run, listing every new zakat alert.
  def alerts
    @user = params[:user]
    @notifications = @user.zakat_notifications.where(id: params[:notification_ids]).recent.to_a
    return if @notifications.empty?

    @notifications.each { |n| n.update_column(:emailed_at, Time.current) }
    subject = @notifications.size == 1 ? @notifications.first.title : t(".subject", count: @notifications.size)
    mail(to: @user.email, subject: subject)
  end
end
