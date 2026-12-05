# Holdings (a stock, fund or coin inside an investment or crypto account)
# the user leaves out of zakat from the pay wizard's accounts panel.
class CreateZakatHoldingExclusions < ActiveRecord::Migration[8.1]
  def change
    create_table :zakat_holding_exclusions, id: :uuid do |t|
      t.references :account, type: :uuid, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :security, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.timestamps
    end
    add_index :zakat_holding_exclusions, %i[account_id security_id], unique: true
  end
end
