# Fintrack: Detailed Overview (for improving Expy)

> **Purpose of this file:** a complete description of how Fintrack works: its features, how every kind of transaction is recorded and counted, the data/back-end structure, the money math, the theme, every UI screen, the splash and logo, and what is not built yet.
> It is written so it can be handed to the **Expy** project (and to an AI assistant working on Expy) as a reference for improving Expy.
> Section 14 lists the concrete changes recommended for Expy.

| | |
|---|---|
| App | Fintrack: personal expense tracker, iPhone only |
| Tech | Swift 6 (strict concurrency), SwiftUI, SwiftData, Swift Charts, PhotosUI. **Zero third-party packages** |
| Minimum iOS | 18.0 (built with Xcode 27) |
| Storage | 100% on device (SwiftData). No server, no login, no account |
| Currency | INR only, Indian grouping (₹1,23,456.50) |
| Theme | Dark only, portrait only |
| Size | ~4,500 lines of Swift in 23 files |
| Bundle id | `com.varunthacker.fintrack` |

---

## 1. Core philosophy (the rules everything follows)

1. **Money is always `Int` paise.** ₹150.50 is stored as `15050`. `Double` is never used for money. (Only chart axes convert to `Double` for drawing.)
2. **Balances are never stored.** Every balance and total is calculated from the list of entries each time. So a balance can never be out of sync with its entries.
3. **The UI never does money math.** Every number shown on screen comes from one pure-Swift file, `Core/Ledger.swift`. Views only call it.
4. **One clear `For` enum** instead of loose flags. Every debit says who it was for: `me / person / company / lent / split`.
5. **A split is one entry with shares inside it**, never two separate entries, so editing or deleting a split can never leave half of it behind.
6. **An invalid entry can never be saved.** `Core/Validation.swift` checks every entry before it is written.
7. **Nothing is hard-deleted by the user.** Entries are soft-deleted (`deletedAt`), while accounts, categories and people are archived (`archivedAt`).
8. **"For" always resets to Me after every save**, so "Me" can never stay selected (or not selected) by mistake on the next entry.
9. **Repayments are not income.** Money coming back from a friend or company only reduces what they owe.
10. **Transfers are neither expense nor income.**

---

## 2. Project / folder structure

```
Fintrack.xcodeproj            objectVersion 77, file-system-synchronized group (no file list to maintain)
Fintrack/
  App/
    FintrackApp.swift          @main, builds the ModelContainer, runs Seed, injects ToastCenter
    RootView.swift             AppTab enum, 5-tab TabView, toast overlay, splash overlay
  Core/                        PURE SWIFT, no SwiftUI, no SwiftData (can be unit-tested on macOS)
    Money.swift                Paise typealias, Indian formatting, compact (K / L / Cr)
    Calculator.swift           Keypad input rules + expression evaluator
    Ledger.swift               Domain enums, LedgerEntry, every formula, Validation
    Period.swift               Today / Week / Month / Quarter / Year / All / Custom date ranges
  Data/
    Models.swift               SwiftData @Model classes + FintrackSchemaV1 + migration plan
    Seed.swift                 First-launch accounts + Indian category pack + bank list
    Backup.swift               Versioned JSON backup: export, decode, safety copy, restore
  DesignSystem/
    Theme.swift                All colours, spacing, radii, springs, fonts
    Haptics.swift              Haptic helpers
    Components.swift           AmountText, Card, PillChip, CategoryBadge, Toast, Lookup, etc.
    LogoMark.swift             Wordmark (FINT₹ACK), LogoMark (₹), LogoTile
  Splash/
    SplashView.swift           Animated launch screen
  Features/
    QuickAdd/                  QuickAddModel, QuickAddScreen, QuickAddParts, ForPickerSheet
    History/                   HistoryScreen (+ HistoryList, SummaryCard, EntryRow, FilterSheet, CustomRangeSheet)
    Dues/                      DuesScreen (+ SettleSheet, PersonDetail, AddPersonSheet)
    Insights/                  InsightsScreen (Swift Charts)
    Profile/                   ProfileScreen (+ AccountCard)
    Settings/                  SettingsScreen, AccountsSettings, CategoriesSettings, PeopleSettings
  Assets.xcassets              AppIcon (light / dark / tinted), AccentColor (off-white #F2F2F2)
Tools/
  make_app_icon.swift          Renders the 1024×1024 app icons with CoreGraphics
```

**Layering rule:** `Core` → knows nothing about the UI or the database. `Data` → SwiftData models, which turn themselves into plain `LedgerEntry` values (`entry.ledger`). `Features` → screens use `@Query` to read models, convert them to `[LedgerEntry]`, and ask `Ledger` for every number.

### Build settings worth copying
- `SWIFT_VERSION = 6.0`, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY = YES`. With MainActor as the default, pure logic in `Core` is marked `nonisolated` so it can run (and be tested) anywhere.
- Value types that conform to `Shape`, `GeometryEffect` or `Layout` must be declared `nonisolated struct …`, otherwise Swift 6 reports "conformance crosses into main actor-isolated code".
- `INFOPLIST_KEY_UIUserInterfaceStyle = Dark` (system launch screen is black, matches the splash).
- Launch arguments: `-uiTesting` → in-memory store; `-skipSplash` → no splash (for UI tests).

---

## 3. Data model (SwiftData, `FintrackSchemaV1`)

All ids are `UUID` with `@Attribute(.unique)`. Enums are stored as raw `String`s (`kindRaw`, `forRaw`…) with typed computed properties on top, so the schema stays simple and readable in a backup file. Entries refer to accounts / categories / people **by id**, not by relationship, which keeps `Core` independent of SwiftData.

### Account
| Field | Type | Notes |
|---|---|---|
| id | UUID | |
| name | String | e.g. "HDFC Bank" |
| kindRaw | String | `cash` / `bank` / `upi` |
| bankCode | String? | "HDFC", "SBI"… (from the bank list), nil for custom |
| openingBalance | Int (paise) | can be negative; editable at any time |
| sortOrder | Int | |
| archivedAt | Date? | archived, never deleted |
| createdAt | Date | |

### Category
| Field | Type | Notes |
|---|---|---|
| id | UUID | |
| name | String | |
| sideRaw | String | `debit` / `credit` (separate lists) |
| icon | String | emoji |
| colorHex | Int | e.g. `0xFF9F0A` |
| parentId | UUID? | set → this is a sub-category |
| sortOrder | Int | manual order (drag to reorder) |
| pinned | Bool | pinned categories always come first in Quick Add |
| usageCount | Int | +1 on every new save (also +1 on the parent when a sub is used) |
| archivedAt | Date? | |

### Person (a person **or** a company)
| Field | Type | Notes |
|---|---|---|
| id | UUID | |
| name | String | |
| kindRaw | String | `person` / `company`; a company is just a Person with kind = company |
| archivedAt | Date? | |
| createdAt | Date | |

### Entry (one transaction)
| Field | Type | Used when |
|---|---|---|
| id | UUID | always |
| kindRaw | String | `debit` / `credit` / `transfer` |
| amount | Int (paise) | always, must be > 0 |
| date | Date | always (can be in the past, not the future) |
| accountId | UUID | always (compulsory). For a transfer this is the **From** account |
| toAccountId | UUID? | transfer only (the **To** account) |
| categoryId | UUID? | debit, and credit-income. Can be a sub-category id. Never for transfers |
| note | String | optional text |
| forRaw | String? | debit only: `me/person/company/lent/split` |
| creditTypeRaw | String? | credit only: `income/repayment` |
| personId | UUID? | debit person/company/lent, credit repayment |
| billId | UUID? | reserved for future "split one bill across categories" |
| createdAt / updatedAt | Date | |
| deletedAt | Date? | soft delete. Non-nil = ignored by every calculation |
| shares | [Share] | split only, cascade-deleted with the entry |

### Share (one part of a split)
| Field | Type | Notes |
|---|---|---|
| id | UUID | |
| personId | UUID? | **nil = me** |
| amount | Int (paise) | |
| entry | Entry? | inverse of `Entry.shares` (cascade delete) |

**Split invariant:** exactly one share with `personId == nil` (my share), at least one other share, no person twice, no negative share, and all shares add up to exactly `entry.amount`.

### Schema versioning
```swift
enum FintrackSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] { [Account.self, Category.self, Person.self, Entry.self, Share.self] }
}
enum FintrackMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [FintrackSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}
```
The container is created with `Schema(versionedSchema:)` and the migration plan from day one, so future schema changes become a migration stage instead of a data loss.

### Small settings (UserDefaults / @AppStorage)
| Key | Meaning |
|---|---|
| `privacyMode` | Bool: mask every amount as `₹•••` |
| `profileName` | String |
| `profilePhoto` | Data: JPEG, shrunk to a 300×300 thumbnail |
| `lastAccountId` | default account for the next entry |
| `lastDebitCategoryId` / `lastCreditCategoryId` | last-used category per side |

### Plain value types used by the Ledger (`Core/Ledger.swift`)
```swift
enum EntryKind: String { case debit, credit, transfer }
enum ForWhom: String { case me, person, company, lent, split }
enum CreditType: String { case income, repayment }
enum PersonKind: String { case person, company }

struct LedgerShare { var personId: UUID?; var amount: Paise }          // personId nil = me
struct LedgerEntry {
    var id: UUID, kind: EntryKind, amount: Paise, date: Date, accountId: UUID
    var toAccountId: UUID?, categoryId: UUID?, forWhom: ForWhom?, creditType: CreditType?, personId: UUID?
    var shares: [LedgerShare] = [], isDeleted: Bool = false
}
```
`Entry.ledger` converts a SwiftData row into a `LedgerEntry`; `[Entry].ledger` converts a whole query result.

---

## 4. How Fintrack handles every kind of transaction

There are **3 kinds** of entry. A debit has **5 "For" options** and a credit has **2 types**, which gives **8 distinct cases**. Each row below shows exactly what is stored and how it affects every number in the app.

| # | User action | Stored as | Account balance | My Spending | Non-Personal | Income | Received back | Dues |
|---|---|---|---|---|---|---|---|---|
| 1 | Chai ₹20 for myself | debit, for=me | −20 | +20 | – | – | – | – |
| 2 | Mom's medicine ₹500 | debit, for=person, personId=Mom | −500 | – | +500 | – | – | – (family money does not come back) |
| 3 | Office supplies ₹1,200 for my company | debit, for=company, personId=Company | −1,200 | – | +1,200 | – | – | Company owes me +1,200 (claim) |
| 4 | Lent ₹500 to Rahul | debit, for=lent, personId=Rahul | −500 | – | – | – | – | Rahul owes me +500 |
| 5 | Dinner ₹2,000 split 4 ways (me + 3) | debit, for=split, shares: me 500, A 500, B 500, C 500 | −2,000 (full bill) | +500 (only my share) | – | – | – | A, B, C each owe me +500 |
| 6 | Salary ₹50,000 | credit, type=income, category=Salary | +50,000 | – | – | +50,000 | – | – |
| 7 | Rahul paid me back ₹300 | credit, type=repayment, personId=Rahul | +300 | – | – | – (not income) | +300 | Rahul owes −300 |
| 8 | Moved ₹2,000 Bank → Cash | transfer, accountId=Bank, toAccountId=Cash | Bank −2,000, Cash +2,000 | – | – | – | – | – |

Notes:
- **Lent is not Non-Personal.** It is money that will come back, so it is tracked only in Dues.
- **A split debits the full bill** from the account (that is what really left the bank), but only my share is "my spending". The others' shares go to Dues.
- **A company claim** is a debit with for=company. When the company pays, the user records a **repayment credit** (Mark claimed), which brings the pending amount down.
- **Settling when I owe someone** (negative balance): "Pay back" creates a debit with for=lent to that person, which moves their balance back toward 0.
- **Deleted entries never count** anywhere.

### 4.1 The Quick Add save flow (step by step)

1. **Amount**: the user types on the calculator keypad. `Calculator.paise` gives the live result in paise.
2. **Kind**: Debit / Credit / Transfer (a sliding segmented control).
3. **Category** (debit, credit-income): tap a tile. Tap the selected tile again, or long-press it, to open its sub-categories ("Just Food" or a sub such as "Restaurant"). The stored `categoryId` is the sub-category id if one was picked.
4. **Transfer** replaces the category rail with a From → To picker (with a swap button).
5. **Date · Account · Note** chips. The date can be today, yesterday or any past date (no future dates).
6. **For** (debit only): Me · Person · Company · Lent · Split.
   - Me is one tap.
   - Person / Company / Lent open a sheet listing people of the right kind (person or company) with "+ New" inline. Picking one sets `forWhom` + `personId`.
   - Split opens a sheet: multi-select people, **Equal** or **Custom**, and a live preview of every share. In Custom you type each other person's amount and **my share = total − others**, which must be ≥ 0. Done is disabled until the split is valid.
   - Cancelling the sheet leaves the previous choice unchanged.
   - The selected segment is filled with its own colour and shows the person's name ("Mom", "Split 4"), so a wrong pick is visible.
7. **Credit**: the chips are **Income** (uses a credit category) or **Received back** (opens a picker of people and companies; sets `creditType = repayment` + `personId`).
8. **Save button** label shows what will happen: `Save · For Me`, `Save · For Mom`, `Save · Lent · Rahul`, `Save · Split 4`, `Save · Income`, `Save · Received`, `Save · Transfer`. Its colour follows the For/kind colour.
9. On Save:
   1. `QuickAddModel.ledgerEntry()` builds a `LedgerEntry` (split shares come from `Ledger.equalShares` or the custom amounts).
   2. `Validation.validate(...)` runs. On error: error haptic, the keypad shakes, and a toast shows the message (e.g. "Pick a person"). Nothing is saved.
   3. The `Entry` (+ `Share` rows) is inserted; `usageCount` is increased on the category and its parent; the context is saved.
   4. The last-used account and categories are written to UserDefaults.
   5. Success haptic, the amount "flies" down toward the History tab, and a toast "Saved ₹280 · Undo" appears for 4 seconds.
   6. The form resets: **amount and note clear, date → today, For → Me, split people cleared, credit type → Income.** Category and account **stay** last-used.
10. **Undo** on that toast deletes the just-created entry.

### 4.2 Edit
Tapping a History row opens the same Quick Add screen in **edit mode** (`QuickAddModel(editing:)`), pre-filled from the entry (a split is detected as Custom if its shares differ from an equal split). "Update" overwrites the same entry and replaces its shares. A trash button in edit mode soft-deletes it.

### 4.3 Delete + Undo
Swipe left in History (or trash in edit mode) → `deletedAt = now`, warning haptic, toast "Entry deleted · Undo". Undo sets `deletedAt` back to nil. Because every formula ignores deleted entries, all balances, totals and dues update immediately.

### 4.4 Validation rules (`Core/Ledger.swift → Validation`)
| Rule | Error message |
|---|---|
| amount must be > 0 | Enter an amount above ₹0 |
| debit needs a For | Choose who this was for |
| person / lent need a person whose kind is `person` | Pick a person |
| company needs a person whose kind is `company` | Pick a company for company spends |
| split: one Me share, ≥1 other, no duplicates, no negatives, sum == amount | Split shares must add up to the total |
| credit needs a credit type | Choose Income or Received back |
| repayment needs a person | Pick a person |
| transfer needs a To account | Choose the account to move money to |
| From ≠ To | From and To must be different accounts |
| transfer must have no For, credit type or category | Transfers can't have a category |

---

## 5. Ledger formulas (single source of truth)

| Number | Formula | Function |
|---|---|---|
| Account balance | opening + Σcredit − Σdebit − Σtransfer out + Σtransfer in | `Ledger.balance(account:opening:entries:)` |
| My Spending | Σdebit(for=me) + Σ(my share in each split) | `Ledger.mySpending` |
| Non-Personal | Σdebit(for=person) + Σdebit(for=company) | `Ledger.nonPersonal` |
| Income | Σcredit(type=income) | `Ledger.income` |
| Received back | Σcredit(type=repayment) | `Ledger.receivedBack` |
| Total out (for Income vs Expense) | Σ all debits | `Ledger.totalOut` |
| Person / company due | Σdebit(company or lent, to X) + Σsplit shares(X) − Σrepayment(from X). Positive = they owe me, negative = I owe them | `Ledger.due(person:entries:)` |
| Spending by category | my-spending part of each entry, grouped by a key (Insights groups by the parent category) | `Ledger.spending(_:by:)` |
| Equal split | `total / count` each; the leftover paise go to the first shares (me first) | `Ledger.equalShares(total:count:)` |

Example: ₹10.00 split 3 ways → `[334, 333, 333]` paise. Me = ₹3.34, the others ₹3.33. The total is always exact.

Every function first drops deleted entries (`Ledger.live`). Date filtering uses `Ledger.inRange(entries, interval)`, a half-open range `[start, end)`.

**Checked invariant:** for 10,000 random entries, Σ(all account balances) == Σopening + income + repayments − all debits. (Transfers cancel out.) This, plus formatting, calculator, split, due, balance and validation cases, was run and passed.

### Periods (`Core/Period.swift`)
Today, Week, Month, Quarter (calendar quarter: Jan–Mar, Apr–Jun…), Year, All (no filter), Custom (start of the From day to the end of the To day). Uses the user's current calendar (week start follows the locale).

---

## 6. Money formatting (`Core/Money.swift`)

- `Money.format(12345650)` → `₹1,23,456.50` (Indian grouping: last 3 digits, then groups of 2).
- Whole rupees drop the decimals: `₹100`, not `₹100.00`.
- Negative uses a real minus sign: `−₹50.05`.
- Sign styles: `.none`, `.always` (`+₹300` for credits), `.negative` (`−₹280` for debits).
- `Money.compact` for charts: `₹950`, `₹45.3K`, `₹1.2L`, `₹3Cr`.
- Privacy mode: every amount goes through `AmountText`, which shows `₹•••` when `privacyMode` is on. There is a single place to change it.

---

## 7. Calculator keypad (`Core/Calculator.swift`)

Keys: digits, `00`, `.`, `+ − × ÷`, `%`, AC (clear), ⌫ (backspace).

**Input rules**
- Max 2 decimal places per number; max 9 integer digits.
- A leading `0` is replaced by the next digit (`05` → `5`); `00` does nothing on an empty number or on `0`.
- `.` on an empty number becomes `0.`; only one dot per number.
- Pressing an operator right after another one **replaces** it (`12+−` → `12−`); an operator cannot start the expression.
- A trailing dot is dropped before an operator or `%`.

**Evaluation**
- Normal precedence: `120+80×2 = 280`.
- `%` after `+` / `−` means a percentage of the running total: `200+10% = 220`, `200−10% = 180`. Otherwise `%` means ÷100: `50×10% = 5`.
- A trailing operator is ignored (`120+` = 120). Division by zero → no result (Save is not allowed).
- Arithmetic in `Decimal`, rounded half-up to 2 decimals, then converted to paise.

**Display:** the big number shows what was typed with Indian grouping (keeping a trailing dot). When there is an operator, it shows the live result, with the expression in small grey text underneath. Digits animate with `.contentTransition(.numericText())`.

---

## 8. Seed data (first launch only)

**Accounts:** Cash (cash), HDFC Bank (bank, code HDFC), UPI Wallet (upi), all with opening balance ₹0.

**Debit categories** (emoji · name · colour · sub-categories):
| | Category | Colour | Sub-categories |
|---|---|---|---|
| 🍔 | Food & Dining | #FF9F0A | Restaurant, Food Delivery, Cafe & Snacks, Chai/Tea |
| 🛒 | Groceries | #30D158 | Kirana, Vegetables & Fruits, Dairy, Online Grocery |
| 🚕 | Travel | #0A84FF | Cab & Auto, Metro & Bus, Train, Flight, Hotel |
| 🏍️ | Vehicle | #5E5CE6 | Fuel, Service & Repair, Parking & Toll, Insurance, Wash |
| 🛍️ | Shopping | #FF375F | Clothes, Electronics, Online Shopping, Footwear |
| 💊 | Health | #FF453A | Medicine, Doctor, Lab Tests, Gym & Fitness |
| 💇 | Personal Care | #F2B880 | Salon, Grooming, Cosmetics |
| 🎬 | Entertainment | #BF5AF2 | Movies, Events, Games, Outings |
| 📺 | Subscriptions | #64D2FF | OTT, Music, Cloud & Apps |
| 💡 | Bills & Utilities | #FFD60A | Electricity, Mobile Recharge, Internet, Gas, Water |
| 🏠 | Home | #AC8E68 | Rent, Maintenance, Furniture, House Help |
| 📚 | Education | #32ADE6 | Fees, Books, Courses |
| 🏦 | EMI & Loans | #8E8E93 | Home Loan, Car Loan, Credit Card Bill |
| 📈 | Investments | #34C759 | SIP, Stocks, FD/RD, Gold |
| 🎁 | Gifts & Donations | #FF6482 | Gifts, Donation, Puja |
| 💼 | Work | #0A84FF | Office Supplies, Client Meeting |
| 🧾 | Fees & Charges | #98989D | Bank Charges, Late Fee, Tax |
| ✨ | Other | #F2E8D5 | – |

**Credit categories:** 💰 Salary · 💻 Freelance · 🏢 Business · 🏘️ Rent Income · 📈 Interest & Dividends · ↩️ Refund & Cashback · 🎁 Gift · 💵 Cash In · ✨ Other Income.

**Bank list** (account editor dropdown): HDFC, SBI, ICICI, Axis, Kotak, Bank of Baroda, PNB, Yes Bank, IDFC First, IndusInd, Canara, Union Bank, Other.

---

## 9. Backup & restore (`Data/Backup.swift`)

- **Format:** one pretty-printed JSON file `fintrack-backup-v1.json`, `version: 1`, ISO-8601 dates, sorted keys. It contains **every** account, category, person and entry (deleted entries included), with each entry's shares nested inside it. Plain DTO structs (`AccountDTO`, `CategoryDTO`, `PersonDTO`, `EntryDTO`, `ShareDTO`) keep the file independent of SwiftData.
- **Export:** Settings → Export backup → share sheet (Files, iCloud Drive, AirDrop…).
- **Restore:** Settings → Restore → pick a JSON file → a preview alert ("312 entries, 4 accounts, 6 people · last entry 18 Dec") → **a safety copy of the current data is written first** to the app's Documents folder (`fintrack-safety-<timestamp>.json`) → everything is deleted and replaced, keeping the original ids.
- A file with a different `version` is rejected.

---

## 10. Theme & design system

### Colours (`DesignSystem/Theme.swift`)
| Token | Value | Use |
|---|---|---|
| background | #000000 | every screen |
| surface | #141416 | cards, keys, chips |
| elevated | #232326 | chips, inputs |
| raised | #2E2E32 | toast |
| separator | white 8% | borders, dividers |
| textPrimary / Secondary / Tertiary | white / #8E8E93 / #5C5C61 | |
| **accent** (brand, off-white) | #F2F2F2 | accent, Save for Me, selected chips, tint |
| **accentDeep** (brand, grey) | #8E8E93 | darker brand grey |
| coin | white | highlights |
| brandGradient | white → #A1A1A6 (top-leading → bottom-trailing) | total-balance card, charts, empty states |
| blue (grey) | #A1A1A6 | transfer, company |
| lilac (light grey) | #C7C7CC | person (family) |
| orange (mid grey) | #8E8E93 | lent, split, "you owe" |
| green (sage) | #6DB892 | credit, income, "you'll receive" |
| red (brick) | #D9685B | delete, errors, negative balance |

**Palette direction (temporary):** black, white and grey with minimal colour, while the final theme is decided. Only two colours carry meaning: sage green for money coming in and brick red for errors, deletes and negative balances. The token names (`blue`, `lilac`, `orange`) are kept so the final theme can be dropped in by changing `Theme.swift` alone. **Category colours** are user data and are often bright, so they are drawn through `Theme.category(hex)`, which mixes 78% toward grey (a faint hint of the hue stays, so chart segments can still be told apart). The stored hex values stay unchanged.

**For colours:** Me = white · Person = light grey · Company = grey · Lent / Split = mid grey (the icon and label tell them apart).
**Kind colours:** Debit = white · Credit = sage · Transfer = grey.

### Shape, type, motion
- Spacing 4 / 8 / 12 / 16 / 24 / 32. Corner radii 14 / 20 / 28 (continuous corners).
- Amounts use **SF Pro Rounded** with monospaced digits; everything else uses SF Pro.
- Springs: `spring` (response 0.35, damping 0.8), `snappy` (0.25, 0.85), `bouncy` (0.45, 0.6).
- Micro-animations: numeric digit rolling, matched-geometry sliding for the kind and For selectors, chips that scale when selected, keys that shrink and brighten when pressed, the keypad shaking on a validation error, the amount flying to History on save, and bouncing toasts.

### Haptics (`DesignSystem/Haptics.swift`)
| Event | Haptic |
|---|---|
| keypad key | light impact |
| chip / tab / selector change | selection |
| save, settle, restore | success |
| delete, undo of a save | warning |
| validation error | error |
| splash coin landing | soft impact |

### Shared components (`DesignSystem/Components.swift`)
`AmountText` (privacy-aware amount), `Card`, `PillChip`, `PressableStyle`, `CategoryBadge`, `SectionHeader`, `EmptyState` (pulsing icon), `PrivacyToggle` (eye button), `ToastCenter` + `ToastView` (one global toast with an optional Undo action, auto-hides after 4 s), `Lookup` (id → model dictionaries plus row titles and tags), `Date.dayTitle` (Today / Yesterday / "Mon, 18 Dec" / "18 Dec 2025").

---

## 11. Screens (UI in detail)

Bottom tabs: **History · Add (home, selected at launch) · Dues · Insights · Profile**. Settings opens from Profile.

### 11.1 Add (Quick Add): top to bottom
1. **Top bar:** "Today ₹X" chip (today's My Spending) + privacy eye toggle. In edit mode: close (×), "Edit entry", a trash button.
2. **Kind switcher:** Debit / Credit / Transfer, a capsule with a sliding coloured pill.
3. **Amount:** a large `₹` + amount (66 pt rounded, coloured by kind; grey "0" when empty). Under it, the expression, or the note.
4. **Category rail:** horizontally scrolling 56 pt tiles (emoji on a tinted rounded square + name). Selected = coloured border, stronger tint and slightly larger; a small dot means it has sub-categories; the selected sub's name replaces the label. Order: pinned → most used → manual order. **Transfer:** From and To cards with a rotating swap button. **Credit · Received back:** the rail is dimmed.
5. **Meta chips:** 📅 date (opens a sheet with Today / Yesterday + a calendar), account (menu), note (alert with a text field).
6. **For selector** (debit) or **Income / Received back** chips (credit).
7. **Keypad:** an operator strip `AC % ÷ × − +` (grey pills, AC in brick red), then a 4×4 grid `7 8 9 ⌫ / 4 5 6 00 / 1 2 3 . / 0 (wide) + Save (wide)`. Save shows two lines ("Save" + "For Mom"), dims when the amount is 0, and its colour follows the For selection.

### 11.2 History
- Large title, search bar ("Search notes, categories, people"), filter button (filled white when filters are active).
- Period chips: Today / Week / **Month** (default) / Year / All / Custom (shows the date range on the chip).
- **Summary card:** My spending (white dot) · Non-personal (light grey) · Money in (sage, = income + received back).
- Day sections (Today, Yesterday, dates) with that day's My Spending on the right.
- **Row:** a category badge (transfer = blue arrows, repayment = green return arrow); title (category / "Transfer" / "Received back"); a coloured tag ("For Mom", "Lent · Rahul", "Split 4", "Company name", "From Rahul", "Cash → HDFC Bank") + note or account; amount on the right (−₹ white for debit, +₹ green for credit, blue for transfer); underneath, "Your share ₹500" for a split, otherwise "account · time".
- Tap = edit · swipe left = delete (with Undo) · swipe right = edit.
- **Filter sheet:** Type, For, Account, Category, Person (all chips). Reset / Done.
- Reused as **account history** (from Profile) and **person history** (from Dues) by passing a fixed account or person id.

### 11.3 Dues
- Two cards: **You'll receive** (green) and **You owe** (orange) totals.
- **Company claims:** per company, the pending amount (blue) and a **Mark claimed** button → Settle sheet.
- **People:** each person with "Owes you" (green) / "You owe" (orange) / "Settled up", sorted by size → tap opens **Person detail** (that person's history + a bottom button "Record payment" or "Pay back").
- **Settle sheet:** amount (default = the full pending amount, editable) + "Arrived in" / "Paid from" account chips → Save creates a repayment credit (they paid me) or a lent debit (I paid them), with an Undo toast.
- "+" in the toolbar adds a person or company.

### 11.4 Insights
- Period chips: Week / **Month** / Quarter / Year / Custom.
- **Where my money went:** a donut (SectorMark, inner radius 64%) of My Spending by parent category. Tapping a slice highlights it and shows its name and amount in the centre; below, the top 6 with emoji, % and amount.
- **Monthly trend:** the last 6 months of My Spending as gradient bars, with a dashed average line and compact (₹K / ₹L) axis labels.
- **Personal vs non-personal:** a two-colour bar with both amounts.
- **Income vs expense:** horizontal bars plus "Saved ₹X" (green) or "Overspent ₹X" (red).
- The charts grow in from zero when the screen first appears.

### 11.5 Profile
- Avatar (PhotosPicker; initials on a brand gradient if there is no photo) + name (tap to edit).
- **Total balance** card: the white-to-grey brand gradient with a faint ₹ watermark, the sum of all active account balances, and "Across N accounts".
- Account cards (icon tinted by type: cash green, bank blue, UPI orange; balance shown red if negative) → tap = that account's history.
- "Manage accounts" link; gear → Settings.

### 11.6 Settings
- **Accounts:** add / edit (type, bank dropdown that auto-fills the name, custom name, opening balance, which may be negative) / archive / unarchive.
- **Categories:** Debit / Credit tabs; expand to see sub-categories; add category (name + 20 emoji choices + 12 colours) or sub-category; swipe right = pin / unpin, swipe left = archive; archived section with Restore; drag to reorder (Edit).
- **People & companies:** lists by kind, add, archive.
- **Privacy mode** toggle.
- **Backup:** Export / Restore (Section 9).
- **About:** ₹ logo tile, the FINT₹ACK wordmark, version, "Offline · No ads".

---

## 12. Brand: logo & animated splash

### Logo
The logo is the **FINT₹ACK wordmark**: "FINTRACK" in wide capitals with the **rupee sign ₹ in place of the R**. In the app it is drawn in code (`Wordmark`, system font, semibold, expanded width, 8% letter spacing), not an image, so it stays sharp at every size, takes any colour, and each letter can be animated. The original artwork is navy (#2A324C) on white; in the current monochrome theme it is white on black.

The short mark is the **₹ on its own** (`LogoMark`). The app icon (`Tools/make_app_icon.swift`) draws a white-to-light-grey ₹ on a graphite (#2C2C2E) to black tile, with dark (transparent background) and tinted (white on black) variants. `LogoTile` is the same look in SwiftUI for the About row.

### Splash timeline (about 2.6 s, `Splash/SplashView.swift`)
| Time | What happens |
|---|---|
| 0.15 s | "F", "I", "N", "T" rise in one after another (rise + un-blur) |
| 0.6 s | The ₹ drops in from above like a coin, with a bounce |
| 0.9 s | Soft haptic; two white ripple rings spread from the ₹; a soft white glow fades in |
| 0.9 s | "A", "C", "K" slide in from the right; a thin underline draws out from the centre |
| 1.4 s | Tagline "Every rupee, on track." fades in; a light sweep crosses the word |
| 2.4 s | The splash zooms in (×1.3) and fades out into the app, then it is removed |

With **Reduce Motion** on, everything appears at once and fades out after 1 s.
**Lesson learned:** a fully transparent overlay can still block every tap. The splash sets `allowsHitTesting(false)` while it fades and is removed from the view tree afterwards.

---

## 13. Not built yet / known limitations

| Area | Status |
|---|---|
| Automatic iCloud Drive backup (30 s after a change, on background, daily, keep 30 days) | Not built; manual export / restore works |
| PDF / Excel / CSV export, Google Sheets sync | Not built |
| Bank SMS → Shortcuts → App Intent → Review Inbox, Back Tap, Siri | Not built |
| AI entry and Q&A (on-device Foundation Models) | Not built |
| Budgets, recurring entries | Not built (no toggles shown) |
| Separate Swift package for Core + XCTest / UI test targets + CI | Core was tested with a standalone script; there is no test target in the Xcode project yet |
| "I owe X" as a direct entry | Only shown when a person's balance goes negative (e.g. they paid me back more than they owed). There is no "they paid for me" entry type yet |
| Undo of a new save | Hard-deletes the entry; the category `usageCount` increase is not rolled back |
| Claimed history ("visible ~6 weeks") | Repayments appear in the person / company history but there is no separate claimed list |
| Tested on | iOS Simulator (iPhone 18 Pro) only, not yet on a real iPhone |

---

## 14. What Expy should take from Fintrack (recommended changes)

Ordered by impact on **correct amounts**, the main goal.

1. **Replace loose flags with one enum.** Expy builds an entry's meaning from `forOthers`, `settlement` and a "borrowed" category id. Move to `kind (debit/credit/transfer)` + `forWhom (me/person/company/lent/split)` + `creditType (income/repayment)`. Write a one-time SwiftData migration that maps the old flag combinations to the new fields, and log any combination it cannot map.
2. **Store a split as ONE entry with shares** (`Share` model, `personId nil = me`, cascade delete). Migrate Expy's two-entry splits by pairing them and merging them. This removes orphaned halves for good.
3. **Make a company a `Person` with `kind = company`** instead of a UserDefaults marker, so claims are just `due(person:)`.
4. **Put all math in one pure `Ledger`** (Section 5), in paise, with deleted entries filtered in one place, and make every screen use it. Add the 10,000-random-entries invariant test.
5. **Add `Validation`** (Section 4.4) and call it before every insert or update, including imports, SMS-parsed entries and restores.
6. **"For" resets to Me after every save,** and the Save button says who the entry is for (`Save · For Mom`). This directly fixes the "Me stayed selected by mistake" problem.
7. **Repayments are not income.** Keep Income and Received back as separate totals.
8. **Never store balances**; compute `opening + credits − debits ± transfers`.
9. **Soft delete + Undo toast** for entries; archive (never delete) accounts, categories and people so old entries never point at missing rows.
10. **Versioned schema + migration plan** (`VersionedSchema`, `SchemaMigrationPlan`) and a **versioned JSON backup** with a preview and a safety copy before restore.
11. **Calculator rules** from Section 7 (percentage of the running total, operator replace, 2-decimal limit, Decimal → paise rounding).
12. **Equal split remainder rule:** extra paise go to the first shares (me first), so shares always add up exactly.
13. **Privacy mode through one `AmountText` component.**
14. **Swift 6 tips:** default MainActor isolation; mark pure logic `nonisolated`; declare `Shape`, `GeometryEffect` and `Layout` types `nonisolated struct`.

Expy already has things Fintrack does not, and those should be **kept**: the bank SMS / email parser and account matcher, the Review Inbox, the statement parser (CSV / XLSX), the XLSX writer, the iCloud Drive folder backup, App Intents, the category predictor, and its test suite. The changes above are about the data model and the math underneath those features.
