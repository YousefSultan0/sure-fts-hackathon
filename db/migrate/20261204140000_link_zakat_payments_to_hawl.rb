class LinkZakatPaymentsToHawl < ActiveRecord::Migration[8.1]
  # Payments belong to a zakat year (identified by the day its hawl
  # completes), not only to a finalized statement, so a payment made early
  # (ta'jil) still counts when the amount due changes before that day.
  def up
    add_reference :zakat_payments, :user, type: :uuid, foreign_key: true
    add_column :zakat_payments, :hawl_due_on, :date
    change_column_null :zakat_payments, :zakat_statement_id, true

    add_column :zakat_statements, :hawl_due_on, :date
    # When a statement finalized before its due date was re-calculated on
    # that date and locked.
    add_column :zakat_statements, :settled_at, :datetime

    execute <<~SQL
      UPDATE zakat_statements SET hawl_due_on = zakat_date WHERE hawl_due_on IS NULL;
      UPDATE zakat_payments p
         SET user_id = s.user_id, hawl_due_on = s.hawl_due_on
        FROM zakat_statements s
       WHERE p.zakat_statement_id = s.id;
    SQL

    change_column_null :zakat_payments, :user_id, false
    change_column_null :zakat_payments, :hawl_due_on, false
    add_index :zakat_payments, %i[user_id hawl_due_on]
  end

  def down
    remove_index :zakat_payments, %i[user_id hawl_due_on]
    remove_column :zakat_statements, :settled_at
    remove_column :zakat_statements, :hawl_due_on
    change_column_null :zakat_payments, :zakat_statement_id, false
    remove_column :zakat_payments, :hawl_due_on
    remove_reference :zakat_payments, :user, foreign_key: true
  end
end
