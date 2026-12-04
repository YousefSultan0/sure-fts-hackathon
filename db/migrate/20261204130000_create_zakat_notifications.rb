class CreateZakatNotifications < ActiveRecord::Migration[8.1]
  def change
    # Personal zakat alerts. Kept per user (not family insights) because a
    # member's zakat position is private to them.
    create_table :zakat_notifications, id: :uuid do |t|
      t.references :user, null: false, foreign_key: true, type: :uuid
      t.string :kind, null: false
      t.string :dedup_key, null: false
      t.jsonb :data, null: false, default: {}
      t.datetime :read_at
      t.datetime :emailed_at
      t.timestamps
    end
    add_index :zakat_notifications, %i[user_id dedup_key], unique: true
    add_index :zakat_notifications, %i[user_id read_at]
    add_check_constraint :zakat_notifications, "kind IN ('nisab_reached', 'nisab_lost', 'due_soon', 'due_now')",
                         name: "chk_zakat_notifications_kind"

    add_column :zakat_profiles, :email_notifications, :boolean, null: false, default: true
  end
end
