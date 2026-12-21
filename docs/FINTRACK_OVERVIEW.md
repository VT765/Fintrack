# Fintrack: Detailed Overview (for improving Expy)

> **Purpose of this file:** a complete description of how Fintrack works: its features, how every kind of transaction is recorded and counted, the data/back-end structure, the money math, the theme, every UI screen, the splash and logo, and what is not built yet.
> It is written so it can be handed to the **Expy** project (and to an AI assistant working on Expy) as a reference for improving Expy.
> Section 14 lists the concrete changes recommended for Expy.

| | |
|---|---|
| App | Fintrack: personal expense tracker, iPhone only |
| Tech | Swift 6 (strict concurrency), SwiftUI, SwiftData, Swift Charts, PhotosUI, App Intents, Compression. **Zero third-party packages** |
| Minimum iOS | 18.0 (built with Xcode 27) |
| Storage | 100% on device (SwiftData). No server, no login, no account |
| Currency | INR only, Indian grouping (₹1,23,456.50) |
| Theme | Dark only, portrait only |
| Size | ~8,200 lines of Swift in 33 files |
| Bundle id | `com.varunthacker.fintrack` |

---

## 1. Core philosophy (the rules everything follows)

1. **Money is always `Int` paise.** ₹150.50 is stored as `15050`. `Double` is never used for money. (Only chart axes convert to `Double` for drawing.)
2. **Balances are never stored.** Every balance and total is calculated from the list of entries each time. So a balance can never be out of sync with its entries.
3. **The UI never does money math.** Every number shown on screen comes from one pure-Swift file, `Core/Ledger.swift`. Views only call it.
4. **Three separate questions, three separate fields.** *Category* = what was bought. *Paid for* = whose money each part was (shares). *Tags* = what it was part of (#Goa). Only **Paid for** decides personal vs non-personal. A tag never changes any number.
5. **Every debit is split into shares**, even a simple "for me" one (one share: me, mine). Each share is `mine`, `paysBack` or `treat`. The shares always add up to the amount. A split is still **one entry**, never two, so editing or deleting it can never leave half behind.
6. **An invalid entry can never be saved.** `Validation` checks every entry (Quick Add, Siri, settle, import, restore) before it is written.
7. **Nothing is hard-deleted by the user.** Entries are soft-deleted (`deletedAt`), while accounts, categories, people, groups and tags are archived (`archivedAt`). The one exception is undoing a whole spreadsheet import.
8. **Paid for always resets to Me after every save**, so a person can never stay selected by mistake on the next entry.
9. **Repayments are not income.** Money coming back from a friend or company only reduces what they owe.
10. **Transfers are neither expense nor income. Write-offs move no money** (they only close a balance).
11. **Money out = My spending + Spent on others + To get back.** Always, for every period.

---

## 2. Project / folder structure

```
Fintrack.xcodeproj            objectVersion 77, file-system-synchronized group (no file list to maintain)
Fintrack/
  App/
    FintrackApp.swift          @main, uses Store.container, injects ToastCenter + AppRouter
    RootView.swift             AppTab enum, custom tab bar, AppRouter (openKeypad), toast + splash overlays
  Core/                        PURE SWIFT, no SwiftUI, no SwiftData (can be tested on macOS)
    Money.swift                Paise typealias, Indian formatting, compact (K / L / Cr)
    Calculator.swift           Keypad input rules + expression evaluator
    Ledger.swift               EntryKind, ShareMode, LedgerEntry, every formula, Validation, LegacyUpgrade
    Period.swift               Today / Week / Month / Quarter / Year / All / Custom date ranges
    Import/
      SheetReader.swift        .xlsx reader (zip + raw deflate + XML) and RFC 4180 CSV parser
      ImportMapper.swift       heading row + column guessing, Indian dates / amounts, keyword categories, duplicates
  Data/
    Models.swift               SwiftData @Models (V2) + FintrackSchemaV2 + migration plan
    SchemaV1.swift             Frozen copy of the V1 models (needed to migrate old stores)
    DataUpgrade.swift          Store.container; one-time upgrade: groups, old "For" → shares
    Seed.swift                 First-launch accounts, Indian category pack, people groups, tag groups, bank list
    Backup.swift               Versioned JSON backup (v2; v1 still restores)
  DesignSystem/
    Theme.swift                All colours, spacing, radii, springs, fonts; ShareMode colours/titles
    Haptics.swift              Haptic helpers
    Components.swift           AmountText, Card, PillChip, CategoryBadge, Toast, Lookup, etc.
    LogoMark.swift             Wordmark (FINT₹ACK), LogoMark (₹), LogoTile
  Intents/
    FintrackIntents.swift      AddExpenseIntent, OpenQuickAddIntent, CategoryEntity, App Shortcuts phrases
  Splash/
    SplashView.swift           Animated launch screen
  Features/
    QuickAdd/                  QuickAddModel, QuickAddScreen, QuickAddParts (keypad, meta bar, tag chips),
                               PeoplePickerSheet (Paid for row, people + split sheet, repayment picker)
    Tags/                      TagPickerSheet (#search, create, pin)
    History/                   HistoryScreen (+ HistoryList, SummaryCard, EntryRow, FilterSheet, CustomRangeSheet)
    Dues/                      DuesScreen (+ SettleSheet with write-off, PersonDetail, AddPersonSheet)
    Insights/                  InsightsScreen (scope toggle, totals, donut, trend, tags, people, income)
    Profile/                   ProfileScreen (+ AccountCard)
    Import/                    ImportScreen (pick file, past imports), ImportSession, ImportReviewView
    Settings/                  SettingsScreen, Accounts, Categories, GroupsSettings (people, groups, tags),
                               ShortcutsSettings (Siri & Back Tap)
  Assets.xcassets              AppIcon (light / dark / tinted), AccentColor (off-white #F2F2F2)
Tools/
  make_app_icon.swift          Renders the 1024×1024 app icons with CoreGraphics
  ImportTests/                 Import test harness + real .xlsx / .csv fixtures
```

**Layering rule:** `Core` → knows nothing about the UI or the database. `Data` → SwiftData models, which turn themselves into plain `LedgerEntry` values (`entry.ledger`). `Features` → screens use `@Query` to read models, convert them to `[LedgerEntry]`, and ask `Ledger` for every number.

### Build settings worth copying
- `SWIFT_VERSION = 6.0`, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY = YES`. With MainActor as the default, pure logic in `Core` is marked `nonisolated` so it can run (and be tested) anywhere.
- Value types that conform to `Shape`, `GeometryEffect` or `Layout` must be declared `nonisolated struct …`, otherwise Swift 6 reports "conformance crosses into main actor-isolated code".
- `INFOPLIST_KEY_UIUserInterfaceStyle = Dark` (system launch screen is black, matches the splash).
- Launch arguments: `-uiTesting` → in-memory store; `-skipSplash` → no splash (for UI tests).
- Types used off the main actor (everything in `Core/Import`, the duplicate key, `XMLParser` delegates) are declared `nonisolated` so their `Equatable`/`Hashable` conformances can be used anywhere. App Intents with `@Parameter` properties must **not** be `nonisolated`.

---

## 3. Data model (SwiftData, `FintrackSchemaV2`)

All ids are `UUID` with `@Attribute(.unique)`. Enums are stored as raw `String`s (`kindRaw`, `modeRaw`…) with typed computed properties on top, so the schema stays simple and readable in a backup file. Entries refer to accounts / categories / people / tags **by id**, not by relationship, which keeps `Core` independent of SwiftData.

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
| kindRaw | String | `person` / `company` |
| groupId | UUID? | **new in V2**: which people group they belong to |
| paysBackOverride | Bool? | **new in V2**: nil = follow the group; true = usually pays me back; false = usually my treat |
| archivedAt | Date? | |
| createdAt | Date | |

### PeopleGroup (new in V2)
| Field | Type | Notes |
|---|---|---|
| id, name, symbol | UUID, String, String | symbol is an SF Symbol |
| paysBackByDefault | Bool | the default Paid-for mode for people in this group |
| isCompany | Bool | "These are companies" (claims) |
| sortOrder, archivedAt, createdAt | | |

Seeded: **Company** (briefcase, pays back, companies) · **Friends** (two people, pays back, so you can see who hasn't paid yet) · **Family** (house, my treat). Users add their own (Flatmates, Office…).

### TagGroup and Tag (new in V2)
| Model | Fields |
|---|---|
| TagGroup | id, name, symbol, sortOrder, archivedAt, createdAt. Seeded: **Trips** (airplane), **Events** (party popper), **Projects** (folder) |
| Tag | id, name (stored without `#`), groupId, archivedAt, createdAt |

### Entry (one transaction)
| Field | Type | Used when |
|---|---|---|
| id | UUID | always |
| kindRaw | String | `debit` / `credit` / `transfer` / `writeOff` |
| amount | Int (paise) | always, must be > 0 |
| date | Date | always (can be in the past, not the future) |
| accountId | UUID | always. For a transfer this is the **From** account. A write-off uses the zero UUID (`Ledger.noAccount`): it moves no money |
| toAccountId | UUID? | transfer only (the **To** account) |
| categoryId | UUID? | debit, and credit-income. Can be a sub-category id. Never for transfers |
| note | String | optional text |
| creditTypeRaw | String? | credit only: `income/repayment` |
| personId | UUID? | credit-repayment (who paid back), write-off (whose balance it closes) |
| shares | [Share] | debit and write-off: whose money each part was. Cascade-deleted with the entry |
| tagIdsRaw | String | **new in V2**: tag ids, comma separated (`entry.tagIds` gives `[UUID]`) |
| importBatchId | UUID? | **new in V2**: set on entries from one spreadsheet import, so it can be undone as a whole |
| forRaw | String? | **legacy**: the old single "For" choice. Only set on V1 data; `DataUpgrade` turns it into shares and clears it |
| billId | UUID? | reserved for "split one bill across categories" |
| createdAt / updatedAt | Date | |
| deletedAt | Date? | soft delete. Non-nil = ignored by every calculation |

### Share (one part of a debit)
| Field | Type | Notes |
|---|---|---|
| id | UUID | |
| personId | UUID? | **nil = me** |
| amount | Int (paise) | |
| modeRaw | String? | **new in V2**: `mine` / `paysBack` / `treat`. Missing (old rows) → me = mine, a person = paysBack |
| entry | Entry? | inverse of `Entry.shares` (cascade delete) |

**Share rules (checked by `Validation`):** shares add up to exactly `entry.amount`; none is negative; I appear at most once and always as `mine`; a person is never `mine`; each person appears once.

### Schema versioning and migration
```swift
enum FintrackSchemaV1: VersionedSchema { /* frozen nested copies of the V1 models, Data/SchemaV1.swift */ }
enum FintrackSchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [Account.self, Category.self, Person.self, PeopleGroup.self, Tag.self, TagGroup.self, Entry.self, Share.self]
    }
}
enum FintrackMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [FintrackSchemaV1.self, FintrackSchemaV2.self] }
    static var stages: [MigrationStage] { [.lightweight(fromVersion: FintrackSchemaV1.self, toVersion: FintrackSchemaV2.self)] }
}
```
The store change itself is lightweight (only new optional fields and new models). The **meaning** change runs in `DataUpgrade.run(context)`, which is idempotent and runs at every launch and after every restore:
1. Creates the default people groups and tag groups if missing.
2. Puts every person without a group into one: companies → Company; people I mostly treated (old "Person" entries outnumber "Lent/Split") → Family; everyone else → Friends.
3. Turns every old `forRaw` debit into shares with `LegacyUpgrade.shares`, then clears `forRaw` and the old `personId`:

| Old "For" | New shares |
|---|---|
| me | [me · mine] |
| person (Mom) | [Mom · treat] |
| company (Apollo) | [Apollo · paysBack] |
| lent (Rahul) | [Rahul · paysBack] |
| split (me + A + B) | [me · mine, A · paysBack, B · paysBack] (same amounts as before) |

**Verified:** a V1 store with every old kind was migrated and every number stayed identical (my spending, non-personal, dues per person, account balances), the upgrade was run twice with no change, and both a v2 backup round trip and a v1 backup restore gave the same numbers.

`Store.container` is one shared `ModelContainer` (used by the app and by App Intents). It seeds on first launch, runs `DataUpgrade`, and is in-memory under `-uiTesting`.

### Small settings (UserDefaults / @AppStorage)
| Key | Meaning |
|---|---|
| `privacyMode` | Bool: mask every amount as `₹•••` |
| `profileName` | String |
| `profilePhoto` | Data: JPEG, shrunk to a 300×300 thumbnail |
| `lastAccountId` | default account for the next entry (also used by Siri and import) |
| `lastDebitCategoryId` / `lastCreditCategoryId` | last-used category per side |
| `activeTagIds` | pinned tags, added to every new entry (comma-separated ids) |
| `importBatchNames` | batch id → file name, for the "Past imports" list |

### Plain value types used by the Ledger (`Core/Ledger.swift`)
```swift
enum EntryKind: String { case debit, credit, transfer, writeOff }   // userKinds = [.debit, .credit, .transfer]
enum ShareMode: String { case mine, paysBack, treat }
enum CreditType: String { case income, repayment }
enum PersonKind: String { case person, company }

struct LedgerShare { var personId: UUID?; var amount: Paise; var mode: ShareMode }   // personId nil = me
struct LedgerEntry {
    var id: UUID, kind: EntryKind, amount: Paise, date: Date, accountId: UUID
    var toAccountId: UUID?, categoryId: UUID?, creditType: CreditType?, personId: UUID?
    var shares: [LedgerShare] = [], tagIds: [UUID] = [], isDeleted: Bool = false
    var mySpending: Paise   // Σ mine shares (debit and write-off)
    var onOthers: Paise     // Σ treat shares
    var toGetBack: Paise    // Σ paysBack shares (debit only)
}
```
`Entry.ledger` converts a SwiftData row into a `LedgerEntry`; `[Entry].ledger` converts a whole query result.

---

## 4. How Fintrack handles every kind of transaction

There are **3 kinds the user picks** (Debit / Credit / Transfer) and one made by Settle up (**Write-off**). A debit's meaning comes only from its **shares**. Each row below shows exactly what is stored and how it affects every number.

| # | User action | Stored as | Account | My spending | Spent on others | To get back | Income | Dues |
|---|---|---|---|---|---|---|---|---|
| 1 | Chai ₹20 for myself | debit · [me 20 mine] | −20 | +20 | – | – | – | – |
| 2 | Mom's medicine ₹500 (Family = my treat) | debit · [Mom 500 treat] | −500 | – | +500 | – | – | – |
| 3 | Office supplies ₹1,200 for Apollo (Company) | debit · [Apollo 1,200 paysBack] | −1,200 | – | – | +1,200 | – | Apollo owes +1,200 |
| 4 | Lent ₹500 to Rahul (Friends) | debit · [Rahul 500 paysBack] | −500 | – | – | +500 | – | Rahul owes +500 |
| 5 | Dinner ₹2,000, me + 3 friends, equal | debit · [me 500 mine, A 500, B 500, C 500 paysBack] | −2,000 | +500 | – | +1,500 | – | A, B, C owe +500 each |
| 6 | Goa booking ₹2,000: my share 500, I treat Mom 500, 2 friends pay back | debit · [me 500 mine, Mom 500 treat, A 500, B 500 paysBack] · #Goa | −2,000 | +500 | +500 | +1,000 | – | A, B owe +500 |
| 7 | Salary ₹50,000 | credit · income · Salary | +50,000 | – | – | – | +50,000 | – |
| 8 | Rahul paid back ₹300 | credit · repayment · Rahul | +300 | – | – | – | – (not income) | Rahul −300 |
| 9 | Moved ₹2,000 Bank → Cash | transfer | Bank −2,000, Cash +2,000 | – | – | – | – | – |
| 10 | Apollo paid 700 of 800; close the rest as **my spending** | credit 700 repayment + writeOff 100 · [me 100 mine] | +700 | +100 | – | – | – | Apollo → 0 |
| 11 | Rahul won't pay ₹200; close it as **spent on him** | writeOff 200 · [Rahul 200 treat] | – | – | +200 | – | – | Rahul → 0 |

Notes:
- **Tags never change numbers.** #Goa in row 6 lets Insights show "Goa: ₹2,000 total · ₹500 mine", but every total above is the same with or without the tag.
- **Treats are not my spending.** They show as "Spent on others", so My spending stays an honest measure of my own life.
- **Money out = My spending + Spent on others + To get back** (row 6: 2,000 = 500 + 500 + 1,000).
- **A split debits the full bill** from the account (that is what really left the bank), but only my share is "my spending".
- **Who pays back is a default, never a lock.** The person's own setting wins, else their group's default; tapping the selected person flips it for this one entry.
- **Settling when I owe someone** (negative balance): "Pay back" creates a debit with one paysBack share for that person, which moves their balance back toward 0.
- **"Paid by someone else" (I owe X for my share)** is planned for later; today a negative balance only appears when someone overpays.
- **Deleted entries never count** anywhere.

### 4.1 The Quick Add save flow (step by step)

1. **Amount**: the user types on the keypad. `Calculator.paise` gives the live result in paise.
2. **Kind**: Debit / Credit / Transfer (a sliding segmented control).
3. **Category** (debit, credit-income): tap a tile. Tap the selected tile again, or long-press it, to open its sub-categories. The stored `categoryId` is the sub-category id if one was picked.
4. **Transfer** replaces the category rail with a From → To picker (with a swap button).
5. **Date | Account | Note** bar: one full-width, centred bar split in three (calendar-clock, account-type icon, pencil / note icons). The date can be today, yesterday or any past date (no future dates).
6. **Tags**: the `#` button left of the amount opens the tag picker (search, create `#name` in a group, pin). Chosen tags show as chips under the amount; pinned tags show a pin and are already applied.
7. **Paid for** (debit only): a row of chips — **Me**, up to 3 recent people, then **Split** and **More** pinned on the right.
   - Tapping a person picks them with their default mode (person setting → group default). The chip shows the mode icon and name ("Mom · My treat", "Rahul · Pays back"). **Tapping the selected person again flips the mode** for this entry.
   - **More** opens the people sheet: people by group, with "Usually pays you back" / "Usually your treat" under each group, and "Add someone" with a group menu.
   - **Split** opens the split sheet: pick people, **Equal** or **Custom**, an **Include my share** toggle, and a live preview where each person has a Pays back / My treat switch. In Custom, my share = total − others (must be ≥ 0). Done is disabled until the split is valid.
8. **Credit**: **Income** (uses a credit category) or **Received back** (picker of people by group; sets `creditType = repayment` + `personId`).
9. **Save button** shows what will happen: `For Me`, `Rahul pays back`, `Treat · Mom`, `Split 4`, `Income`, `Received`, `Transfer`. Its colour follows the share mode.
10. On Save:
    1. `QuickAddModel.ledgerEntry()` builds a `LedgerEntry` with its shares (`Ledger.equalSplit` or custom amounts) and tags.
    2. `Validation.validate(...)` runs. On error: error haptic, the keypad shakes, and a toast shows the message. Nothing is saved.
    3. The `Entry` (+ `Share` rows) is inserted; `usageCount` goes up on the category and its parent; the context is saved.
    4. The last-used account and categories are written to UserDefaults.
    5. Success haptic, the amount "flies" toward History, and a toast "Saved ₹280 · Undo" appears for 4 seconds.
    6. The form resets: **amount and note clear, date → today, Paid for → Me, split cleared, tags → the pinned tags.** Category and account **stay** last-used.
11. **Undo** on that toast deletes the just-created entry.

### 4.2 Edit
Tapping a History row opens the same Quick Add screen in **edit mode** (`QuickAddModel(editing:)`), pre-filled from the entry, including tags and each share's mode (a split is detected as Custom if its shares differ from an equal split). "Update" overwrites the same entry and replaces its shares. A trash button in edit mode soft-deletes it. Write-offs are not editable (delete and settle again instead).

### 4.3 Delete + Undo
Swipe left in History (or trash in edit mode) → `deletedAt = now`, warning haptic, toast "Entry deleted · Undo". Undo sets `deletedAt` back to nil. Because every formula ignores deleted entries, all balances, totals and dues update immediately.

### 4.4 Validation rules (`Core/Ledger.swift → Validation`)
| Rule | Error message |
|---|---|
| amount must be > 0 | Enter an amount above ₹0 |
| debit: shares add up to the amount, none negative, me at most once and as mine, a person never mine, no one twice | Shares must add up to the total |
| split with no one picked | Pick at least one person to split with |
| credit needs a credit type | Choose Income or Received back |
| repayment needs a person | Pick a person |
| credit has no shares | Shares must add up to the total |
| transfer needs a To account | Choose the account to move money to |
| From ≠ To | From and To must be different accounts |
| transfer has no category, credit type or shares | Transfers can't have a category |
| write-off: has a person, one share equal to the amount, either [me · mine] or [that person · treat] | Pick a person / Shares must add up to the total |

The same check runs for Siri entries, settle up, every imported row and (through `DataUpgrade`) restored data.

---

## 5. Ledger formulas (single source of truth)

| Number | Formula | Function |
|---|---|---|
| Account balance | opening + Σcredit − Σdebit − Σtransfer out + Σtransfer in (write-offs: nothing) | `Ledger.balance(account:opening:entries:)` |
| My spending | Σ `mine` shares (debits and write-offs) | `Ledger.mySpending` |
| Spent on others | Σ `treat` shares (debits and write-offs) | `Ledger.spentOnOthers` |
| To get back | Σ `paysBack` shares on debits | `Ledger.paidToGetBack` |
| For others | Spent on others + To get back | `Ledger.forOthers` |
| Money out | Σ all debit amounts (= My spending + Spent on others + To get back) | `Ledger.totalOut` |
| Income | Σcredit(type=income) | `Ledger.income` |
| Received back | Σcredit(type=repayment) | `Ledger.receivedBack` |
| Person / company due | Σ their paysBack shares − Σ their repayments − Σ write-offs closing them. Positive = they owe me, negative = I owe them | `Ledger.due(person:entries:)` |
| Paid for a person | Σ their paysBack + treat shares | `Ledger.paidFor(person:entries:)` |
| Spending by category | my-spending part of each entry, grouped by a key (Insights groups by parent category) | `Ledger.spending(_:by:)` |
| Money out by category | whole debit amounts by a key (Insights "All money out") | `Ledger.moneyOut(_:by:)` |
| Tag totals | per tag: money out, my share, income, count | `Ledger.byTag` |
| Equal split | `total / count` each; leftover paise go to the first shares (me first) | `Ledger.equalShares`, `Ledger.equalSplit` |

Example: ₹10.00 split 3 ways → `[334, 333, 333]` paise. Me = ₹3.34, the others ₹3.33. The total is always exact.

Every function first drops deleted entries (`Ledger.live`). Date filtering uses `Ledger.inRange(entries, interval)`, a half-open range `[start, end)`.

**Checked invariants:** for 5,000 random splits (random people, random modes, with and without me), every entry passes `Validation` (so the shares add up exactly) and Money out == My spending + Spent on others + To get back. The V1 test of 10,000 random entries (Σ all balances == Σopening + income + repayments − all debits) still describes `balance`, which only gained "write-offs move no money".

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

Layout: the number pad is a 4×4 grid `7 8 9 ⌫ / 4 5 6 00 / 1 2 3 . / 0 (wide) + Save (wide)`. The operators **`÷ × − + %` and AC** live behind a **calculator button** (right of the amount). Turning it on slides a row of operator pills in above the pad; turning it off hides them, so the everyday pad stays simple. Holding ⌫ clears everything.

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

**People groups:** Company (briefcase, pays back, companies) · Friends (pays back) · Family (house, my treat).
**Tag groups:** Trips (airplane) · Events (party popper) · Projects (folder). No tags are pre-made.

**Bank list** (account editor dropdown): HDFC, SBI, ICICI, Axis, Kotak, Bank of Baroda, PNB, Yes Bank, IDFC First, IndusInd, Canara, Union Bank, Other.

---

## 9. Backup & restore (`Data/Backup.swift`)

- **Format:** one pretty-printed JSON file `fintrack-backup-v2.json`, `version: 2`, ISO-8601 dates, sorted keys. It contains **every** account, category, people group, person, tag group, tag and entry (deleted entries included), with each entry's shares (and their modes), tags and import batch id. Plain DTO structs keep the file independent of SwiftData.
- **Export:** Settings → Export backup → share sheet (Files, iCloud Drive, AirDrop…).
- **Restore:** Settings → Restore → pick a JSON file → a preview alert ("312 entries, 4 accounts, 6 people · last entry 18 Dec") → **a safety copy of the current data is written first** to the app's Documents folder (`fintrack-safety-<timestamp>.json`) → everything is deleted and replaced, keeping the original ids → `DataUpgrade` runs.
- **Version 1 backups still restore**: their old "For" fields come in as-is and `DataUpgrade` turns them into shares and groups, with identical numbers. A version newer than 2 is refused.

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

**Share-mode colours** (`Theme.color(for: ShareMode)`): Mine = white · Pays back = light grey · My treat = mid grey. The icon and words ("Pays back", "My treat") always go with the colour, so nothing relies on colour alone.
**Kind colours:** Debit = white · Credit = sage · Transfer = grey · Write-off = secondary grey.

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

**Custom tab bar:** **History · Dues · Add · Insights · Profile**. **Add** sits in the middle as a larger, raised **white** circle with a black `+`; it is the screen shown at launch. Settings opens from Profile.

### 11.1 Add (Quick Add): top to bottom
1. **Top bar:** "Today ₹X" chip (today's My spending) + privacy eye toggle. In edit mode: close (×), "Edit entry", a trash button.
2. **Kind switcher:** Debit / Credit / Transfer, a capsule with a sliding pill.
3. **Amount row:** `#` tag button on the left, a large `₹` + amount in the centre (66 pt rounded; grey "0" when empty), the calculator button on the right. Under it, one 26 pt line with the tag chips and the expression or the note.
4. **Category rail:** horizontally scrolling tiles (emoji + name). Selected = border, stronger tint, slightly larger; a small dot means it has sub-categories. Order: pinned → most used → manual order. **Transfer:** From and To cards with a swap button. **Credit · Received back:** the rail is dimmed.
5. **Date | Account | Note** bar (full width, centred).
6. **Paid for row** (debit) or **Income / Received back** chips (credit).
7. **Keypad** (Section 7). Save shows two lines ("Save" + "For Me" / "Rahul pays back" / "Split 4"), dims when the amount is 0, and its colour follows the share mode.

### 11.2 History
- Large title, search bar (notes, categories, people and `#tags`), filter button (filled white when filters are active).
- Period chips: Today / Week / **Month** (default) / Year / All / Custom.
- **Summary card:** My spending · For others · Money in.
- Day sections with that day's My spending on the right.
- **Row:** a category badge; title (category / "Transfer" / "Received back" / "Closed · Rahul"); a tag ("For Mom", "Rahul · pays back", "Split 4", "Cash → HDFC Bank") + `#tags` · note or account; amount on the right; underneath, "Your share ₹500" when the entry is only partly mine, otherwise "account · time". A write-off reads "Counted as my spending" or "Counted as spent on them".
- Tap = edit · swipe left = delete (with Undo) · swipe right = edit.
- **Filter sheet:** Type, **Paid for** (Only me / Paid for others / Pays me back / My treats), Account, Category, Person, **Tag**. Reset / Done.
- Reused as account history (from Profile), person history (from Dues) and **tag history** (from Insights) by passing a fixed id.

### 11.3 Dues
- Two cards: **You'll get back** (sage) and **You owe**.
- One section per **people group** (Company, Friends, Family, custom) with the group's pending total in the header.
- Each person: what they owe / I owe / "Settled up", and what I've paid for them in total; tap opens **Person detail** (their history + "Record payment" or "Pay back"). **Settle** is its own button on the row.
- **Settle sheet:** "Received" amount (defaults to the full pending amount, editable) + account chips. If less than pending is received, choose what happens to the rest: **Keep pending**, **My spending** or **Spent on them**. Save creates the repayment credit and, if needed, a write-off entry, both validated, with an Undo toast. When I owe them, it creates a pay-back debit instead.
- "+" adds a person into a group.

### 11.4 Insights
- Period chips: Week / **Month** / Quarter / Year / Custom, and a **My spending | All money out** toggle.
- **Money out card:** the total, with three tiles — **My spending**, **Spent on others**, **To get back** — and a three-part bar. A footnote explains that only My spending is your own cost.
- **Where it went:** a donut of the chosen scope by parent category (write-offs show as "Written off"); tap a slice to see its amount; the top 6 below.
- **Monthly trend:** the last 6 months of the chosen scope as bars with an average line.
- **By tag:** each tag's total and my share ("₹2,000 · mine ₹500"), income if any; tap a tag to see its entries.
- **Paid for others:** each person or company, what I paid and what is still owed.
- **Income vs money out** with "Saved ₹X" or "Overspent ₹X".

### 11.5 Profile
- Avatar (PhotosPicker; initials on a brand gradient if there is no photo) + name (tap to edit).
- **Total balance** card, the sum of all active account balances, "Across N accounts".
- Account cards → tap = that account's history. "Manage accounts" link; gear → Settings.

### 11.6 Settings
- **Data:** Accounts · Categories · **People & groups** · **Tags** · **Import spreadsheet**.
  - **People & groups:** people listed by group; edit a person's name, group and "Usually: Group default / Pays me back / My treat"; **Edit groups** to add, rename, reorder or archive groups, pick an SF Symbol, and set "They usually pay me back" and "These are companies".
  - **Tags:** tag groups with their tags; add a tag, pin it (applied to every new entry until unpinned), archive it; add or edit a group (name + icon).
- **Quick entry:** **Siri & Back Tap** (Section 11.7).
- **Privacy mode** toggle.
- **Backup:** Export / Restore (Section 9).
- **About:** ₹ logo tile, the FINT₹ACK wordmark, version, "Offline · No ads".

### 11.7 Siri, Shortcuts and Back Tap (`Intents/FintrackIntents.swift`)
- **AddExpenseIntent** ("Add Expense"): asks "How much?", optional category (a `CategoryEntity`, debit categories, most used first) and note. It saves a debit for me with the last-used account and category, adds the pinned tags, validates, and answers "Saved ₹X for Food". Runs without opening the app.
- **OpenQuickAddIntent** ("Open Fintrack Keypad"): opens the app on the Add tab (`AppRouter.openKeypad()`).
- **App Shortcuts phrases** (work with no setup): "Add expense in Fintrack", "Add an expense to Fintrack", "Log spending in Fintrack", "Add *Food* expense in Fintrack", "Open Fintrack keypad", "Quick add in Fintrack". Both actions also appear in the Shortcuts app under Fintrack.
- **Settings → Siri & Back Tap** is one page: the Siri phrases; Back Tap in two numbered steps (make a shortcut with "Open Fintrack Keypad", then Settings → Accessibility → Touch → Back Tap → Double Tap) with **Open Shortcuts** and **Open Settings** buttons; and **Try it now**. iOS does not let apps switch Back Tap on themselves, so the page guides the user through it.

### 11.8 Spreadsheet import (`Core/Import`, `Features/Import`)
1. **Settings → Import spreadsheet → Choose a file** (.xlsx or .csv / .tsv). Old .xls and Numbers files get a clear "export as .xlsx or CSV" message.
2. **Reading:** `.xlsx` is read with a small built-in zip reader (stored + raw deflate via Apple's Compression) and `XMLParser`: workbook, sheet relations, shared strings, inline strings, and the styles table to recognise date cells (built-in formats 14–22, 27–36, 45–47, 50–58 or custom codes with d / m / y), converting Excel serial dates. CSV follows RFC 4180 (quotes, doubled quotes, line breaks inside quotes, BOM) and detects comma, semicolon, tab or pipe.
3. **Guessing:** the first of the top 15 rows with two or more known headings is the heading row (so bank preambles like "HDFC BANK Ltd." are skipped). Each heading is matched to Date, Amount, Money out (debit), Money in (credit), Note, Category, Account or Dr / Cr; balances, value dates, cheque / ref numbers are skipped. Short keys (Dr, Cr, Rs) only match whole words.
4. **Values:** dates day-first (21/12/2025, 21-Dec-25, 2025-12-21, with or without time); amounts with ₹ / Rs / INR, lakh commas, a decimal comma, Dr / Cr suffixes, − or (brackets) for money out. With one Amount column and no Dr / Cr column, the user says whether plain numbers are money out (bank default) or money in.
5. **Categories:** a Category column is matched by name; otherwise the narration is matched against Indian merchants (Swiggy / Zomato → Food & Dining, Uber / Ola / Rapido → Travel, Amazon / Flipkart → Shopping, BESCOM → Bills, Netflix → Subscriptions, salary / interest / refund → income categories…), else Other / Other Income.
6. **Account:** an Account column is matched by name (GPay / PhonePe / Paytm → the UPI account); otherwise the default account, which is **picked automatically when the file name or statement header names one of my banks** (HDFC-Nov-2025.xlsx → HDFC Bank).
7. **Check & import screen:** file and sheet picker, heading-row stepper, every column with a sample and a menu to change it, defaults, a summary ("27 entries to import · Money out · Money in"), then every row: tap to leave it out, tap its icon to change the category. Rows that match an existing entry (same day, amount, kind, and same or empty note) are marked "Already saved?" and left out, with one switch to include them. Rows without a readable date or amount are listed as skipped with the reason.
8. **Import:** each row is validated and saved as a normal entry (debits "for me", credits as income, **no pinned tags**) with one shared `importBatchId`. A toast offers **Undo**, and **Past imports** lists each file ("27 entries · 1 Nov 25 – 30 Nov 25") with an **Undo** that deletes exactly that file's entries.

**Tested:** `Tools/ImportTests` reads real .xlsx files made by openpyxl (bank statement with preamble and totals row, personal tracker with text dates, ₹ text, Dr/Cr and accounts) and CSVs (semicolon + decimal comma + quoted line breaks, CRLF with Debit/Credit columns) — all pass. On the simulator a 27-row HDFC statement imported into HDFC Bank and moved its balance by exactly +₹47,473.45; importing it again found all 27 as duplicates; Undo restored every balance.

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
| "Paid by someone else" (they paid, I owe my share) | Planned next; today "I owe" only appears when someone overpays |
| Automatic iCloud Drive backup | Not built; manual export / restore works |
| PDF / Excel / CSV export, Google Sheets sync | Not built (import is built) |
| Bank SMS → Shortcuts → Review Inbox | Not built (Siri and Back Tap are built) |
| AI entry and Q&A (on-device Foundation Models) | Not built |
| Budgets, recurring entries | Not built (no toggles shown) |
| Import: old .xls, Numbers, PDF statements; per-row Paid for or tags during import | Not supported; edit entries after importing |
| Separate Swift package for Core + XCTest / UI test targets + CI | Core, migration and import are tested with standalone harnesses; there is no test target in the Xcode project yet |
| Undo of a new save | Hard-deletes the entry; the category `usageCount` increase is not rolled back |
| Tested on | iOS Simulator (iPhone 18 Pro) only, not yet on a real iPhone. Siri voice and Back Tap need a real device to try end to end |

---

## 14. What Expy should take from Fintrack (recommended changes)

Ordered by impact on **correct amounts**, the main goal.

1. **Replace loose flags with shares.** Expy builds an entry's meaning from `forOthers`, `settlement` and a "borrowed" category id. Move to `kind (debit/credit/transfer)` + **shares with a mode (`mine / paysBack / treat`)** + `creditType (income/repayment)`. Write a one-time SwiftData migration that maps the old flag combinations to shares (Section 3 shows Fintrack's table), and log any combination it cannot map.
2. **Store a split as ONE entry with shares** (`Share` model, `personId nil = me`, cascade delete). Migrate Expy's two-entry splits by pairing them and merging them. This removes orphaned halves for good.
3. **Put people in groups with a default** (Company = pays back, Friends = pays back, Family = my treat) instead of a company marker, so claims are just `due(person:)` and the right mode is pre-picked.
4. **Keep tags separate from money.** Category = what, Paid for = whose money, #tags = what it was part of. Tags give per-trip / per-project reports without ever changing totals.
5. **Put all math in one pure `Ledger`** (Section 5), in paise, with deleted entries filtered in one place, and make every screen use it. Add the 10,000-random-entries invariant test.
6. **Add `Validation`** (Section 4.4) and call it before every insert or update, including imports, SMS-parsed entries and restores.
7. **Paid for resets to Me after every save,** and the Save button says who the entry is for ("For Me", "Rahul pays back", "Treat · Mom"). This directly fixes the "Me stayed selected by mistake" problem.
8. **Repayments are not income**, and **treats are not my spending.** Keep Income, Received back, My spending and Spent on others as separate totals.
9. **Never store balances**; compute `opening + credits − debits ± transfers`.
10. **Soft delete + Undo toast** for entries; archive (never delete) accounts, categories and people so old entries never point at missing rows.
11. **Versioned schema + migration plan** (`VersionedSchema`, `SchemaMigrationPlan`) and a **versioned JSON backup** with a preview and a safety copy before restore.
12. **Calculator rules** from Section 7 (percentage of the running total, operator replace, 2-decimal limit, Decimal → paise rounding).
13. **Equal split remainder rule:** extra paise go to the first shares (me first), so shares always add up exactly.
14. **Privacy mode through one `AmountText` component.**
15. **Settle up with write-offs:** close a partial repayment as my spending or as spent on them, as a zero-money entry, so Dues and spending both stay true.
16. **Swift 6 tips:** default MainActor isolation; mark pure logic `nonisolated`; declare `Shape`, `GeometryEffect` and `Layout` types `nonisolated struct`.

Expy already has things Fintrack does not, and those should be **kept**: the bank SMS / email parser and account matcher, the Review Inbox, the XLSX writer, the iCloud Drive folder backup, the category predictor, and its test suite. Both apps now have a statement importer and App Intents; Fintrack's import screen (column matching, per-row preview, duplicate flags, undo per file) and its one-page Siri & Back Tap setup are worth comparing with Expy's. The changes above are about the data model and the math underneath those features.
