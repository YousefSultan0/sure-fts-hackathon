class MakeZakatStatementsUniquePerZakatYear < ActiveRecord::Migration[8.1]
  # A statement covers one zakat year, identified by the day its hawl
  # completes. The Hijri year it was finalized in is only a label: a year
  # finalized early and again after its due date would otherwise get two
  # statements sharing the same payments.
  def change
    change_column_null :zakat_statements, :hawl_due_on, false
    remove_index :zakat_statements, %i[user_id hijri_year], unique: true
    add_index :zakat_statements, %i[user_id hawl_due_on], unique: true
  end
end
