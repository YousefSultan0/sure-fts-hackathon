class CreateZakatTables < ActiveRecord::Migration[8.1]
  def change
    # One zakat profile per person: zakat is owed by an individual, not by the
    # family, so it hangs off the user.
    create_table :zakat_profiles, id: :uuid do |t|
      t.references :user, null: false, foreign_key: true, type: :uuid, index: { unique: true }
      t.string :madhhab, null: false, default: "shafii"
      t.string :nisab_basis, null: false, default: "silver"
      t.string :currency, null: false
      # Manual prices per gram of pure metal, in the profile currency. Used
      # when no XAU/XAG rate is stored, or to override it.
      t.decimal :gold_price_per_gram, precision: 19, scale: 4
      t.decimal :silver_price_per_gram, precision: 19, scale: 4
      # When balance history does not reach back a full lunar year, the user
      # can say when their wealth first reached the nisab.
      t.date :hawl_start_override
      t.timestamps
    end
    add_check_constraint :zakat_profiles, "nisab_basis IN ('gold', 'silver')", name: "chk_zakat_profiles_nisab_basis"
    add_check_constraint :zakat_profiles, "madhhab IN ('shafii')", name: "chk_zakat_profiles_madhhab"

    # How one account takes part in the zakat calculation (its purpose), plus
    # the metal details Sure does not otherwise store.
    create_table :zakat_account_settings, id: :uuid do |t|
      t.references :account, null: false, foreign_key: true, type: :uuid, index: { unique: true }
      t.string :purpose, null: false
      t.decimal :metal_grams, precision: 19, scale: 4
      t.decimal :metal_purity, precision: 6, scale: 4
      t.timestamps
    end
    add_check_constraint :zakat_account_settings, "metal_purity IS NULL OR (metal_purity > 0 AND metal_purity <= 1)", name: "chk_zakat_account_settings_purity"
    add_check_constraint :zakat_account_settings, "metal_grams IS NULL OR metal_grams >= 0", name: "chk_zakat_account_settings_grams"

    # A finalized yearly calculation. Frozen: it keeps the prices, rates and
    # line items it was computed with so it can be audited later.
    create_table :zakat_statements, id: :uuid do |t|
      t.references :user, null: false, foreign_key: true, type: :uuid
      t.string :madhhab, null: false
      t.date :zakat_date, null: false
      t.integer :hijri_year, null: false
      t.string :currency, null: false
      t.decimal :zakatable_amount, precision: 19, scale: 4, null: false, default: 0
      t.decimal :due_amount, precision: 19, scale: 4, null: false, default: 0
      t.decimal :advance_amount, precision: 19, scale: 4, null: false, default: 0
      t.decimal :purification_amount, precision: 19, scale: 4, null: false, default: 0
      t.jsonb :details, null: false, default: {}
      t.datetime :finalized_at, null: false
      t.timestamps
    end
    add_index :zakat_statements, %i[user_id hijri_year], unique: true

    create_table :zakat_payments, id: :uuid do |t|
      t.references :zakat_statement, null: false, foreign_key: true, type: :uuid
      t.decimal :amount, precision: 19, scale: 4, null: false
      t.date :paid_on, null: false
      t.string :note
      t.timestamps
    end
    add_check_constraint :zakat_payments, "amount > 0", name: "chk_zakat_payments_amount_positive"
  end
end
