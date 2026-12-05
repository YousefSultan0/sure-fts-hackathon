# Testing and validation

Reviewed against the application code on `main` at `8a99062c9`. The repository contains **110 Zakat tests across 11 files**. This review checked their inputs and expected values against the submission examples. The Rails suite was not rerun for this documentation update.

## Reference calculations

The table gives expected amounts a reviewer can reproduce. For money examples, assume the stated balance qualified throughout the hawl. For metal examples, assume the owner has independently confirmed the holding period. The published examples are encoded in [the reference tests](../../test/models/zakat/real_world_examples_test.rb). The amounts below identify what those tests expect.

| Case | Calculation and expected amount | Reference |
| --- | --- | --- |
| Cash held for a year | SAR 25,000 × 2.5% = **SAR 625**. | [ZATCA, §3.1](https://www.zatca.gov.sa/en/HelpCenter/guidelines/Documents/ZakatJurisIndivisuals.pdf#page=17) |
| Pure gold | 150 g × SAR 70/g × 2.5% = **SAR 262.50**. | [ZATCA, §3.2](https://www.zatca.gov.sa/en/HelpCenter/guidelines/Documents/ZakatJurisIndivisuals.pdf#page=18) |
| Stored 21-karat gold | 120 g × 21/24 = 105 g pure. At SAR 70/g, the result is **SAR 183.75**. The testing notes supply the inputs for this application of ZATCA's formula. Permissible jewelry held for personal use gives **zero** under the selected rule. | [ZATCA, §§3.2.1–3.2.2](https://www.zatca.gov.sa/en/HelpCenter/guidelines/Documents/ZakatJurisIndivisuals.pdf#page=19) |
| SAR 10,000 cash and a SAR 2,000 debt | With a collectible receivable, SAR 12,000 × 2.5% = **SAR 300**. With a doubtful receivable, the base stays SAR 10,000 and gives **SAR 250**. If the owner owes the SAR 2,000, the base also stays SAR 10,000. | [ZATCA, §3.4](https://www.zatca.gov.sa/en/HelpCenter/guidelines/Documents/ZakatJurisIndivisuals.pdf#page=20) |
| Trade goods near the threshold | At a SAR 200 threshold, SAR 150 of goods alone gives **zero**. Adding SAR 70 cash takes the pool to SAR 220, giving **SAR 5.50**. | [ZATCA, §3.5.1](https://www.zatca.gov.sa/en/HelpCenter/guidelines/Documents/ZakatJurisIndivisuals.pdf#page=22) |
| Fund units held for trading | 100 units × SAR 20 × 2.5% = **SAR 50**. | [ZATCA, §3.9](https://www.zatca.gov.sa/en/HelpCenter/guidelines/Documents/ZakatJurisIndivisuals.pdf#page=26) |
| Long-term equity fund | GBP 4,000 × 25% × 2.5% = **GBP 25** from the fund. The test adds GBP 1,000 of cash, so its expected combined total is **GBP 50**. | [Islamic Finance Guru, worked fund example](https://www.islamicfinanceguru.com/articles/calculate-zakat-on-funds-pension-funds-mutual-funds-index-funds-etc) |

To repeat the cash check in Sure, use a test user whose only account is a SAR cash account with a recorded SAR 25,000 balance 400 days before review and no subsequent changes. In Zakat setup, select SAR, choose the silver basis and enter a fixed silver price of SAR 1/g. The review should show a SAR 595 threshold, a completed hawl, **SAR 625 due** and **SAR 0 suggested advance**. Those fixed inputs make the check repeatable on another day.

The UK National Zakat Foundation (NZF) gives GBP 250 on GBP 10,000 of savings when the owner forgoes a mortgage deduction. Its example also allows a deduction for eligible repayments. Sure implements the no-deduction case. SeekersGuidance gives USD 2,500 on a USD 100,000 trading portfolio. The test uses that trading example from its Hanafi guidance. [NZF on liabilities](https://nzf.org.uk/knowledge/payment-of-zakat-deductible-liabilities/) · [SeekersGuidance on investments](https://seekersguidance.org/answers/hanafi-fiqh/how-is-zakat-calculated-on-long-term-investments/)

## Automated coverage

| Test files | Cases | What they check |
| --- | ---: | --- |
| [Calculator](../../test/models/zakat/calculator_test.rb) and [classifier](../../test/models/zakat/classifier_test.rb) | 11 + 4 | Full and interrupted hawls, advances, debts, separate metal thresholds, purity, interest and account-purpose defaults. |
| [Published examples](../../test/models/zakat/real_world_examples_test.rb) and [portfolio scenarios](../../test/models/zakat/scenarios_test.rb) | 20 + 15 | Reference amounts, exact threshold boundaries, ownership, overdrafts, transfers, incomplete history, a broken hawl after an early payment, individual holding exclusions and signed adjustments. |
| [Payments](../../test/models/zakat/payments_test.rb), [year rollover](../../test/models/zakat/zakat_years_test.rb) and [unpaid years](../../test/models/zakat/unpaid_years_test.rb) | 6 + 8 + 8 | Partial and early payments, stable due dates, frozen statement settings, due-date valuations, overdue amounts and clearing a recorded debt. |
| [Price sync](../../test/models/zakat/metal_price_sync_test.rb) and [Hijri dates](../../test/models/zakat/hijri_test.rb) | 7 + 5 | Fixed-feed conversion, manual prices, backfill, refresh retries, date conversion and the tabular calendar. |
| [Controller](../../test/controllers/zakat_controller_test.rb) and [refresh jobs](../../test/jobs/zakat_refresh_job_test.rb) | 21 + 5 | Preview access, guide sections, yearly review, payment wizard, account adjustments, ownership checks and recalculation after price or balance changes. |

Run these files in a configured Rails checkout with a PostgreSQL test database. The [CI workflow](../../.github/workflows/ci.yml) also discovers them in its unit and integration suite.

```sh
bin/rails test test/models/zakat test/controllers/zakat_controller_test.rb test/jobs/zakat_refresh_job_test.rb
```

## Portfolio and payment checks

The combined portfolio fixture counts **USD 98,000** in money. An overdraft contributes zero, and the mortgage and credit card leave the money base unchanged. **USD 2,450** on money plus **USD 287.50** on 115 g of pure gold at USD 100/g gives **USD 2,737.50**. The silver holding falls below its threshold, and the USD 120 interest entry is reported separately. The fixture supplies each account's balance, classification and holding period. [Portfolio scenario](../../test/models/zakat/scenarios_test.rb)

Three regressions reported during development have corresponding assertions on `main`. An overdraft cannot offset savings in another account. Days before the first balance do not zero the annual minimum when the user supplies an earlier start. An early payment applied to a future due date that ceased to be valid after a dip is reported as voluntary charity. Separate tests cover lower-of-gold-or-silver selection, both tola weights and a previous year's unpaid balance surviving a later dip below nisab. [Reference calculations](../../test/models/zakat/real_world_examples_test.rb) · [Hawl and payment scenarios](../../test/models/zakat/scenarios_test.rb) · [Unpaid years](../../test/models/zakat/unpaid_years_test.rb)

## Market-price comparison

The testing notes record silver thresholds of **GBP 683.58** in Sure and **GBP 628.28** at NZF. The latter is **8.09% lower** relative to the Sure figure. The notes omit the timestamped quotes and exchange rates. The difference cannot be attributed to dealer pricing without those inputs and the weight standard used. The automated tests use fixed inputs. At GBP 1.026/g, 612.36 g gives GBP 628.28 to the nearest penny. For 87.48 g of gold at GBP 83.37/g, the test compares against GBP 7,292.94 with a GBP 0.50 tolerance. [NZF threshold method](https://nzf.org.uk/knowledge/todays-nisab-rates/) · [Tola test cases](../../test/models/zakat/real_world_examples_test.rb) · [Price-sync tests](../../test/models/zakat/metal_price_sync_test.rb)

The rounded gold quote in the notes, USD 3,795 per troy ounce, converts to **USD 122.01/g** using 31.1034768 g/oz. A more precise original quote could round to the reported USD 122.02/g. For repeat comparisons, record the unrounded price, currency, timestamp, metal weight and source. Manual per-gram prices have four decimal places in the profile. Synced market rates are stored per ounce after rounding to ten decimal places. [Conversion](../../app/models/zakat/prices.rb) · [Sync](../../app/models/zakat/metal_price_sync.rb) · [Schema](../../db/schema.rb)
