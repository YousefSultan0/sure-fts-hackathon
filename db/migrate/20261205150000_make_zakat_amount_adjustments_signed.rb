# Adjustments are now made on the whole account from the Zakat page, and can
# add to it as well as take from it: the amount is signed (negative takes
# off). Holding-level rows are dropped; existing account rows, all
# deductions until now, become negative.
class MakeZakatAmountAdjustmentsSigned < ActiveRecord::Migration[8.1]
  def up
    execute "DELETE FROM zakat_amount_adjustments WHERE security_id IS NOT NULL"
    remove_index :zakat_amount_adjustments, name: "index_zakat_amount_adjustments_on_holding"
    remove_index :zakat_amount_adjustments, name: "index_zakat_amount_adjustments_on_account"
    remove_reference :zakat_amount_adjustments, :security, type: :uuid, foreign_key: { on_delete: :cascade }, index: true

    remove_check_constraint :zakat_amount_adjustments, name: "chk_zakat_amount_adjustments_amount"
    execute "UPDATE zakat_amount_adjustments SET amount = -amount"
    add_check_constraint :zakat_amount_adjustments, "amount <> 0", name: "chk_zakat_amount_adjustments_amount"
    add_index :zakat_amount_adjustments, :account_id, unique: true
  end

  def down
    remove_index :zakat_amount_adjustments, :account_id
    remove_check_constraint :zakat_amount_adjustments, name: "chk_zakat_amount_adjustments_amount"
    execute "DELETE FROM zakat_amount_adjustments WHERE amount > 0"
    execute "UPDATE zakat_amount_adjustments SET amount = -amount"
    add_check_constraint :zakat_amount_adjustments, "amount > 0", name: "chk_zakat_amount_adjustments_amount"

    add_reference :zakat_amount_adjustments, :security, type: :uuid, foreign_key: { on_delete: :cascade }, index: true
    add_index :zakat_amount_adjustments, :account_id, unique: true, where: "security_id IS NULL",
                                                      name: "index_zakat_amount_adjustments_on_account"
    add_index :zakat_amount_adjustments, %i[account_id security_id], unique: true, where: "security_id IS NOT NULL",
                                                                     name: "index_zakat_amount_adjustments_on_holding"
  end
end
