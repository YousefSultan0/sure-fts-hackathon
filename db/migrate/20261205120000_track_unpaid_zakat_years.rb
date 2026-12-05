class TrackUnpaidZakatYears < ActiveRecord::Migration[8.1]
  OLD_KINDS = "kind IN ('nisab_reached', 'nisab_lost', 'due_soon', 'due_now')".freeze
  NEW_KINDS = "kind IN ('nisab_reached', 'nisab_lost', 'due_soon', 'due_now', 'overdue')".freeze

  # A zakat year that falls due unpaid is recorded as a statement by the
  # system (auto_recorded), so the debt survives the next year completing or
  # wealth dropping below the nisab. "overdue" reminds the user until it is paid.
  def up
    add_column :zakat_statements, :auto_recorded, :boolean, null: false, default: false

    remove_check_constraint :zakat_notifications, name: "chk_zakat_notifications_kind"
    add_check_constraint :zakat_notifications, NEW_KINDS, name: "chk_zakat_notifications_kind"
  end

  def down
    execute "DELETE FROM zakat_notifications WHERE kind = 'overdue'"
    remove_check_constraint :zakat_notifications, name: "chk_zakat_notifications_kind"
    add_check_constraint :zakat_notifications, OLD_KINDS, name: "chk_zakat_notifications_kind"

    remove_column :zakat_statements, :auto_recorded
  end
end
