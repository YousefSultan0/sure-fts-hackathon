# Personal zakat in Sure

Sure estimates one person's zakat from their accounts. The dashboard shows what is due now, what could be paid early, and any interest identified for purification. The preview implements one Shafi'i rule set. Scholarly review is pending.

Enable **Preview features** in **Settings → Preferences**, then open **Plan → Zakat**. Choose a currency, nisab basis and weight standard. Review each account's purpose, check the result, and use the payment wizard to record full, early or partial payments. The [in-app guide](guide.md) walks through an example.

For the religious references, pricing sources and reasons behind the defaults, see [Sources and assumptions](sources-and-assumptions.md).

For published examples, automated test coverage and the findings from the December review, see [Testing and validation](testing-and-validation.md).

## What counts

Sure selects visible accounts in the user's family that name the user as owner. Each account has one purpose. The default comes from its type and subtype, and the user can change it during review. An unclassified **Other Asset** starts excluded and is flagged for review. A user can exclude individual securities in investment and crypto accounts and enter a signed adjustment with a note. These choices change the zakat calculation without changing the account balance in Sure.

| Account or purpose | How Sure counts it |
| --- | --- |
| Cash, crypto, investments held for trading | The included value counts in full. Overdrawn cash accounts count as zero. Crypto defaults to cash. |
| Long-term shares | 25% of market value enters the money pool as an estimate of the company's zakatable assets. |
| Retirement account | Recognized retirement subtypes start as locked and excluded. Selecting accessible counts the full balance. |
| Home, vehicle or rental property | Personal-use assets and rental buildings are exempt. Rent retained in a counted cash account enters through that balance. Property or a vehicle held for resale counts at full value. |
| Money owed to the user | An expected repayment counts in full. A doubtful receivable stays excluded while classified that way. Sure does not calculate arrears for earlier years on collection. |
| Debts the user owes | Shown separately. The deduction from zakatable wealth is zero. |
| Gold, silver and jewelry | Gold bullion and stored jewelry enter the gold pool. Silver bullion enters the silver pool. Worn jewelry is exempt. For stored silver, use the silver bullion purpose. |

## How the amount is calculated

**Nisab (النصاب)** is the minimum qualifying wealth. **Hawl (الحول)** is the holding period. Sure tests three pools independently. A pool qualifies at or above its own threshold, and the 2.5% rate applies to the full qualifying base. A surplus in one pool cannot bring another across its threshold.

| Pool | Threshold | Amount shown |
| --- | --- | --- |
| Money | Value of silver (default), gold, or whichever available threshold is lower that day | While the hawl runs, 2.5% of today's qualifying balance is an estimate. Once complete, 2.5% of the amount held throughout is due. The balance above that amount generates a suggested advance (*ta'jil*, تعجيل). |
| Gold | 85 g standard or 87.48 g tola | Once the weight qualifies, 2.5% of the entire pure gold value appears as due. |
| Silver | 595 g standard or 612.36 g tola | Once the weight qualifies, 2.5% of the entire pure silver value appears as due. |

For money, Sure compares each day's counted balance with the threshold in the profile currency. An observed day below nisab restarts the clock when the balance recovers. The calculator uses 354 days and estimates the amount held throughout from the **lowest recorded daily total** available for that year, capped at the current balance. It does not date individual deposits. For metals, pure weight is entered grams × purity (default 100%). If grams are missing, Sure estimates them from the account value and the metal price. **Sure does not track or confirm how long a metal was held.** A newly acquired holding can therefore appear as due immediately.

### Worked examples

The calculator tests fix silver at USD 1/g and gold at USD 100/g. Each example stands on its own. The silver-based money threshold is USD 595.

| Inputs | Expected result |
| --- | --- |
| USD 1,000 held for 400 days, then a further USD 2,000 received 30 days ago | **USD 25 due** on the USD 1,000 held throughout. The newer USD 2,000 produces a **USD 50 suggested advance**. |
| USD 1,000 fell to USD 500 one hundred days ago and recovered the next day | **USD 0 due on money** and **USD 25 estimated**. The current hawl started 99 days ago. |
| 80 g pure gold and 590 g pure silver | **USD 0 due on metals**. Each holding is below its own threshold. |
| 100 g stored gold jewelry at 87.5% purity | 87.5 g qualifies. At USD 100/g, the displayed amount is **USD 218.75**. The owner must check the holding period independently. |

## Payments, statements and purification

- **Payments.** A recorded payment is credited to the user and the hawl due date. The dashboard's remaining balance compares payments with the current year's estimate, or with due plus suggested advance once the hawl completes. It can therefore exceed the unpaid obligation due now. Excess is displayed as voluntary charity. Payments store an amount without a currency, so changing the profile currency can make earlier payment totals misleading.
- **Statements and unpaid years.** Each statement belongs to one user and one hawl due date. The Hijri year labels the statement. An early statement is provisional until settlement on or after its due date. Settlement reuses the statement currency, nisab choices and manual prices, and values the year as of its due date. A completed hawl or a user override locks the figure immediately. A completed year recorded automatically as unpaid carries forward only the outstanding obligation. Later payments are credited to that year, and its balance does not reduce the following year's base.
- **Purification.** Sure lists incoming transactions whose name or category matches an English or Arabic interest term. The full converted amount is shown separately. The calculator does not subtract interest already present in an account balance, so it can still affect the zakat estimate. Unmatched transactions and entries without a conversion rate can be missed.

## Known limits

- **Coverage and intent.** Accounts without an owner, joint ownership percentages, crops, livestock, mined wealth and zakat al-fitr are outside the preview. Current investment holdings can be excluded individually. Historical calculations use account-level balances and purposes. Sure has no daily record of which holdings a user previously excluded or which manual adjustment was in force.
- **Balance and price history.** Sure carries balances and rates between observations. Older metal prices are usually weekly, and a manual price applies to every date. Short history, missing exchange rates or an unobserved dip can change the apparent start date and amount due. An earlier start date can be supplied for short history, but an observed dip takes precedence. [Pricing details](sources-and-assumptions.md#prices-and-historical-data)
- **Calendar and annual cycles.** The tracker walks available money-account history, anchors the year on reaching nisab, and advances in fixed 354-day intervals. Dates can differ from local lunar anniversaries. Where balances start late, an entered start date can establish the year, but continuity before the first observation is an assumption.
- **Trade goods and metals.** Resale assets follow the money pool's daily dip rule. The tracker has no separate year-end test for trade goods. Payment tracking and statement settlement use the money pool's hawl. With qualifying metals alone, the dashboard can show metal zakat while offering no year for an early payment. A provisional statement can settle at zero if the money hawl is incomplete.

## Code, migrations and tests

| Submission item | Where to verify it |
| --- | --- |
| Rules and calculation | [Shafi'i rules](../../app/models/zakat/rules/shafii.rb), [account purposes](../../app/models/zakat/classifier.rb), [daily hawl calculation](../../app/models/zakat/hawl_tracker.rb), [calculator and totals](../../app/models/zakat/calculator.rb) |
| Yearly review and payments | [Review controller](../../app/controllers/zakat/reviews_controller.rb), [statement lifecycle](../../app/models/zakat_statement.rb), [payment recording](../../app/controllers/zakat/payments_controller.rb) |
| Year tracking and tests | [Unpaid years](../../app/models/zakat/unpaid_years.rb), [refresh job](../../app/jobs/zakat_refresh_job.rb), [test inventory and command](testing-and-validation.md#automated-coverage) |

### Database changes

The nine Zakat migrations are listed below in application order. The [schema](../../db/schema.rb) shows the resulting tables and constraints.

| Migration group | Files |
| --- | --- |
| Initial calculation and payments | [Core tables](../../db/migrate/20261204120000_create_zakat_tables.rb), [notifications](../../db/migrate/20261204130000_create_zakat_notifications.rb), [payments linked to a hawl](../../db/migrate/20261204140000_link_zakat_payments_to_hawl.rb) |
| Thresholds and annual records | [Nisab standards](../../db/migrate/20261205100000_add_nisab_standard_to_zakat_profiles.rb), [one statement per due date](../../db/migrate/20261205110000_make_zakat_statements_unique_per_zakat_year.rb), [unpaid years](../../db/migrate/20261205120000_track_unpaid_zakat_years.rb) |
| Account-level choices | [Holding exclusions](../../db/migrate/20261205130000_create_zakat_holding_exclusions.rb), [amount adjustments](../../db/migrate/20261205140000_create_zakat_amount_adjustments.rb), [signed adjustments](../../db/migrate/20261205150000_make_zakat_amount_adjustments_signed.rb) |
