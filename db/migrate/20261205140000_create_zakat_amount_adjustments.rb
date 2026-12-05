# Part of an account or of one holding that belongs to someone else (money
# held in trust, a shared purchase), with the user's note on why. Zakat is
# worked out on what is left.
class CreateZakatAmountAdjustments < ActiveRecord::Migration[8.1]
  def change
    create_table :zakat_amount_adjustments, id: :uuid do |t|
      t.references :account, type: :uuid, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :security, type: :uuid, foreign_key: { on_delete: :cascade }
      t.decimal :amount, precision: 19, scale: 4, null: false
      t.text :note
      t.timestamps
    end
    add_index :zakat_amount_adjustments, :account_id, unique: true, where: "security_id IS NULL",
                                                      name: "index_zakat_amount_adjustments_on_account"
    add_index :zakat_amount_adjustments, %i[account_id security_id], unique: true, where: "security_id IS NOT NULL",
                                                                     name: "index_zakat_amount_adjustments_on_holding"
    add_check_constraint :zakat_amount_adjustments, "amount > 0", name: "chk_zakat_amount_adjustments_amount"
  end
end
