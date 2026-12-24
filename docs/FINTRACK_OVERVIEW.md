# Fintrack: Detailed Overview (for improving Expy)

> **Purpose of this file:** a complete description of how Fintrack works: its features, how every kind of transaction is recorded and counted, the data/back-end structure, the money math, the theme, every UI screen, the splash and logo, and what is not built yet.
> It is written so it can be handed to the **Expy** project (and to an AI assistant working on Expy) as a reference for improving Expy.
> Section 14 lists the concrete changes recommended for Expy.

| | |
|---|---|
| App | Fintrack: personal expense tracker, iPhone only |
| Tech | Swift 6 (strict concurrency), SwiftUI, SwiftData, Swift Charts, PhotosUI, App Intents, UserNotifications, Compression. **Zero third-party packages** |
| Minimum iOS | 18.0 (built with Xcode 27) |
| Storage | 100% on device (SwiftData). No server, no login, no account |
| Currency | INR only, Indian grouping (₹1,23,456.50) |
| Theme | Black, white and grey; colour only where it says something (Section 10). Dark only, portrait only |
| Size | ~13,900 lines of Swift in 54 files |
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
    RootView.swift             AppTab enum, floating tab bar, AppRouter (openKeypad, bank inbox), toast + splash overlays
  Core/                        PURE SWIFT, no SwiftUI, no SwiftData (can be tested on macOS)
    Money.swift                Paise typealias, Indian formatting, compact (K / L / Cr)
    Calculator.swift           Keypad input rules + expression evaluator
    Ledger.swift               EntryKind, ShareMode, LedgerEntry, every formula, Validation, LegacyUpgrade
    Period.swift               Today / Week / Month / Quarter / Year / All / Custom date ranges
    BankMessage.swift          Reads Indian bank SMS and email: amount, direction, payee, bank, card digits, reference
    Import/
      SheetReader.swift        .xlsx reader (zip + raw deflate + XML) and RFC 4180 CSV parser
      ImportMapper.swift       heading row + column guessing, Indian dates / amounts, keyword categories, duplicates
    Export/
      ExportPeriod.swift       Last month / this month / financial year / all / custom, and how files name them
      ExportReport.swift       Everything an exported file says, worked out once by Ledger
      ExportCSV.swift          The entries as one plain table
      XLSXWriter.swift         .xlsx writer (cells, styles, formulas, pictures, zip), the other half of SheetReader
  Data/
    Models.swift               SwiftData @Models (V2) + FintrackSchemaV2 + migration plan
    SchemaV1.swift             Frozen copy of the V1 models (needed to migrate old stores)
    DataUpgrade.swift          Store.container; one-time upgrade: groups, old "For" → shares
    Seed.swift                 First-launch accounts, Indian category pack, people groups, tag groups, bank list
    Backup.swift               Versioned JSON backup (v2; v1 still restores)
    BankInbox.swift            Bank messages waiting for review, the log, and card digits → account (a JSON file, not SwiftData)
    CategoryIcons.swift        SF Symbol names for categories; old emoji → symbol
  DesignSystem/
    Palette.swift              Raw colour values + contrast maths. No SwiftUI, so it can be tested on its own
    Theme.swift                What each colour means, spacing, motion, fonts, and Tone (a fill + the label that can be read on it)
    Block.swift                The raised block, block and outline buttons, the main action, the light that passes over Save
    Choices.swift              Kind switcher, segment switch, sliding chips, tick boxes, icon grid, square switch
    Pages.swift                Page lists, sheets with one bottom action, square bar buttons, text fields
    Components.swift           AmountText, cards, stat rows, badges, bars, empty states, privacy eye, toast, Lookup
    Engraving.swift            Banknote rosettes, the hero card, the dial behind the amount
    Coin.swift                 The ₹ coin (splash, About, app icon)
    LogoMark.swift             Wordmark (FINT₹ACK), LogoTile
    CategoryIcon.swift         Draws a category's icon and name
    Haptics.swift              Haptic helpers
  Intents/
    FintrackIntents.swift      Add Expense, Add Personal Expense (Back Tap), Open Keypad, Add from Bank Message,
                               CategoryEntity, TagEntity, App Shortcuts phrases
  Splash/
    SplashView.swift           Animated launch screen
  Features/
    QuickAdd/                  QuickAddModel, QuickAddScreen, QuickAddParts (category row + drawer, keypad, meta bar, tag chips),
                               PeoplePickerSheet (Paid for row, people + split sheet, repayment picker)
    Tags/                      TagPickerSheet (#search, create, pin)
    History/                   HistoryScreen (+ HistoryList, SummaryCard, EntryRow, FilterSheet, CustomRangeSheet)
    Inbox/                     BankPipeline (message → entry), BankReviewSheet (the bell and its cards)
    Dues/                      DuesScreen (+ SettleSheet with write-off, PersonDetail, AddPersonSheet)
    Insights/                  InsightsScreen (scope toggle, totals, donut, trend, tags, people, income)
    Profile/                   ProfileScreen (+ BalanceCard, AccountRow)
    Import/                    ImportScreen (pick file, past imports), ImportSession, ImportReviewView
    Export/                    ExportScreen (+ preview), ExportWorkbook (the Excel design), ReportPages (the PDF pages),
                               ExportFile (makes the file, draws the logo for Excel)
    Settings/                  SettingsScreen, Accounts, Categories, GroupsSettings (people, groups, tags),
                               ShortcutsSettings (Siri & Back Tap), BankSettings (Bank SMS & email)
  Assets.xcassets              AppIcon (light / dark / tinted), AccentColor (off-white #F2F2F2)
Tools/
  make_app_icon.swift          Renders the three 1024×1024 app icons from the app's own Coin
  ContrastCheck/               Checks that every label in Palette.swift can be read on what it is drawn on
  ImportTests/                 Import test harness + real .xlsx / .csv fixtures
  ExportTests/                 Export test harness: numbers against Ledger, files read back with the import reader
```

**Layering rule:** `Core` → knows nothing about the UI or the database. `Data` → SwiftData models, which turn themselves into plain `LedgerEntry` values (`entry.ledger`). `Features` → screens use `@Query` to read models, convert them to `[LedgerEntry]`, and ask `Ledger` for every number.

### Build settings worth copying
- `SWIFT_VERSION = 6.0`, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY = YES`. With MainActor as the default, pure logic in `Core` is marked `nonisolated` so it can run (and be tested) anywhere.
- Value types that conform to `Shape`, `GeometryEffect` or `Layout` must be declared `nonisolated struct …`, otherwise Swift 6 reports "conformance crosses into main actor-isolated code".
- `INFOPLIST_KEY_UIUserInterfaceStyle = Dark` (the system launch screen is black; the splash eases out of it).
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
| kindRaw | String | `cash` / `bank` / `upi` / `unassigned`. The last one is **No account**: one built-in holding place for entries whose account isn't known yet (a bank message without a bank). It is left out of the total balance and shown in Profile only while it holds something |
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
| icon | String | SF Symbol name (`fork.knife`). Old data may still hold an emoji, which is switched to a symbol at launch |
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
| `privacyMode` | Bool: hide what I have and what I earn (account balances, total balance, opening balances, income) as `₹•••`. Spending and dues stay visible (Section 6) |
| `profileName` | String |
| `profilePhoto` | Data: JPEG, shrunk to a 300×300 thumbnail |
| `lastAccountId` | default account for the next entry (also used by Siri and import) |
| `lastDebitCategoryId` / `lastCreditCategoryId` | last-used category per side |
| `activeTagIds` | pinned tags, added to every new entry (comma-separated ids) |
| `importBatchNames` | batch id → file name, for the "Past imports" list |
| `exportDesign` | Bool, on by default: exported Excel and PDF files carry the logo and look of the app (Section 11.10) |
| `bankAutoLog` / `bankNotify` | bank messages: save on their own when safe / show a "Review in Fintrack" notification |
| `bankDigitsAccount` | last digits of a card or account → the account I confirmed for them |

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
2. **Kind**: Debit / Credit / Transfer, an expanding switch: the chosen kind opens up with its name, the other two rest as arrows. Tap one, or slide a finger across.
3. **Category** (debit, credit-income): four tiles and **More**, which opens every category in a drawer. The chosen category is always one of the four. Tap the selected tile again, or hold it, to open its sub-categories. The stored `categoryId` is the sub-category id if one was picked.
4. **Transfer** replaces the category row with a From → To picker (with a swap button).
5. **Date | Account | Note | Tags** bar: one full-width bar in four parts. An icon lights up once something is set; when room runs out, only the longest part is shortened. The date can be today, yesterday or any past date (no future dates).
6. **Tags** opens the tag picker (search, create `#name` in a group, pin). Chosen tags show as chips under the amount; pinned tags show a pin and are already applied.
7. **Paid for** (debit only): a row of chips — **Me**, up to 3 recent people, then **Split**, **More** and the calculator button pinned on the right.
   - Tapping a person picks them with their default mode (person setting → group default). The chip shows the mode icon and name ("Mom · My treat", "Rahul · Pays back"). **Tapping the selected person again flips the mode** for this entry.
   - **More** opens the people sheet: people by group, with "Usually pays you back" / "Usually your treat" under each group, and "Add someone" with a group menu.
   - **Split** opens the split sheet: pick people, **Equal** or **Custom**, and see everyone's share in their own row, with a small Pays back / My treat key. **You** is a row like the others: untick it when you had no share. In Custom, my share = total − others (must be ≥ 0). The button at the bottom ("Split between 3") works once the split is valid.
8. **Credit**: **Income** (uses a credit category) or **Received back** (picker of people by group; sets `creditType = repayment` + `personId`).
9. **Save button** shows what will happen: `For Me`, `Rahul pays back`, `Treat · Mom`, `Split 4`, `Income`, `Received`, `Transfer`. It lies flat, only an outline, until there is an amount; then it stands up as a white block.
10. On Save:
    1. `QuickAddModel.ledgerEntry()` builds a `LedgerEntry` with its shares (`Ledger.equalSplit` or custom amounts) and tags.
    2. `Validation.validate(...)` runs. On error: error haptic, the keypad shakes, and a toast shows the message. Nothing is saved.
    3. The `Entry` (+ `Share` rows) is inserted; `usageCount` goes up on the category and its parent; the context is saved.
    4. The last-used account and categories are written to UserDefaults.
    5. Success haptic, and the number itself lifts, flies down and lands in the History tab. As it lands, a toast "Saved ₹280 · Undo" appears for 4 seconds. It lies over the lowest keys, so it leaves at once when the user types on.
    6. The form resets: **amount and note clear, date → today, Paid for → Me, split cleared, tags → the pinned tags.** Category and account **stay** last-used.
11. **Undo** on that toast deletes the just-created entry.

### 4.2 Edit
Tapping a History row opens the same Quick Add screen in **edit mode** (`QuickAddModel(editing:)`), pre-filled from the entry, including tags and each share's mode (a split is detected as Custom if its shares differ from an equal split). "Update" overwrites the same entry and replaces its shares. A trash button (red outline) in edit mode soft-deletes it. Write-offs are not editable (delete and settle again instead).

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

The same check runs for Siri and Back Tap entries, bank messages, settle up, every imported row and (through `DataUpgrade`) restored data.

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
- **Privacy mode hides what I have and what I earn, not what I spend.** An amount is marked at its call site (`AmountText(…, isPrivate: true)`); a private one shows `₹•••` while `privacyMode` is on, and VoiceOver says "Hidden amount". Nothing else changes.

| Hidden | Stays visible |
|---|---|
| Total balance, every account's balance, opening balances | My spending, For others, day totals, every expense in History |
| Income: "Money in" totals, income rows in History, a tag's money in, the Income card in Insights | Dues: what others owe me and what I owe, and money received back |
| A bank message about money coming in (amount and text), income rows in an import | Bank messages about money going out |

In Insights the Income card also drops its bar, its colour and the words "Saved" / "Spent more than came in": with money out visible, each of them would give the income away.

---

## 7. Calculator keypad (`Core/Calculator.swift`)

Layout: `7 8 9 ⌫ / 4 5 6 / 1 2 3 / 0 (two wide) .`, with a tall **Save** that fills the right column from the second row down. The operators **`÷ × − + %` and AC** live behind a **calculator button** at the end of the Paid for row. Turning it on slides a row of operators in above the pad; turning it off (or saving) hides them, so the everyday pad stays simple. Holding ⌫ clears everything.

The page always fits the screen without scrolling. Where it can't be full size (a small iPhone, or the operator row open), the gaps close first, then the edges, then the keys get lower.

**Input rules**
- Max 2 decimal places per number; max 9 integer digits.
- A leading `0` is replaced by the next digit (`05` → `5`); `00` (no key for it now, still understood) does nothing on an empty number or on `0`.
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

**Debit categories** (SF Symbol · name · colour · sub-categories). The colours are only drawn in the Insights charts:
| | Category | Colour | Sub-categories |
|---|---|---|---|
| `fork.knife` | Food & Dining | #FF9F0A | Restaurant, Food Delivery, Cafe & Snacks, Chai/Tea |
| `cart` | Groceries | #30D158 | Kirana, Vegetables & Fruits, Dairy, Online Grocery |
| `car` | Travel | #0A84FF | Cab & Auto, Metro & Bus, Train, Flight, Hotel |
| `motorcycle` | Vehicle | #5E5CE6 | Fuel, Service & Repair, Parking & Toll, Insurance, Wash |
| `bag` | Shopping | #FF375F | Clothes, Electronics, Online Shopping, Footwear |
| `cross.case` | Health | #FF453A | Medicine, Doctor, Lab Tests, Gym & Fitness |
| `scissors` | Personal Care | #F2B880 | Salon, Grooming, Cosmetics |
| `film` | Entertainment | #BF5AF2 | Movies, Events, Games, Outings |
| `play.rectangle` | Subscriptions | #64D2FF | OTT, Music, Cloud & Apps |
| `lightbulb` | Bills & Utilities | #FFD60A | Electricity, Mobile Recharge, Internet, Gas, Water |
| `house` | Home | #AC8E68 | Rent, Maintenance, Furniture, House Help |
| `graduationcap` | Education | #32ADE6 | Fees, Books, Courses |
| `building.columns` | EMI & Loans | #8E8E93 | Home Loan, Car Loan, Credit Card Bill |
| `chart.line.uptrend.xyaxis` | Investments | #34C759 | SIP, Stocks, FD/RD, Gold |
| `gift` | Gifts & Donations | #FF6482 | Gifts, Donation, Puja |
| `briefcase` | Work | #0A84FF | Office Supplies, Client Meeting |
| `doc.text` | Fees & Charges | #98989D | Bank Charges, Late Fee, Tax |
| `sparkles` | Other | #F2E8D5 | – |

**Credit categories:** Salary (`banknote`) · Freelance (`laptopcomputer`) · Business (`building.2`) · Rent Income (`key`) · Interest & Dividends (`chart.line.uptrend.xyaxis`) · Refund & Cashback (`arrow.uturn.backward`) · Gift (`gift`) · Cash In (`indianrupeesign`) · Other Income (`sparkles`).

**People groups:** Company (briefcase, pays back, companies) · Friends (pays back) · Family (house, my treat).
**Tag groups:** Trips (airplane) · Events (party popper) · Projects (folder). No tags are pre-made.

**Bank list** (account editor dropdown): HDFC, SBI, ICICI, Axis, Kotak, Bank of Baroda, PNB, Yes Bank, IDFC First, IndusInd, Canara, Union Bank, Other.

---

## 9. Backup & restore (`Data/Backup.swift`)

- **Format:** one pretty-printed JSON file `fintrack-backup-v2.json`, `version: 2`, ISO-8601 dates, sorted keys. It contains **every** account, category, people group, person, tag group, tag and entry (deleted entries included), with each entry's shares (and their modes), tags and import batch id. Plain DTO structs keep the file independent of SwiftData.
- **Export:** Settings → Export backup → share sheet (Files, iCloud Drive, AirDrop…).
- A backup is for moving and keeping data; the Excel, PDF and CSV files (Section 11.10) are for reading and sharing.
- **Restore:** Settings → Restore → pick a JSON file → a preview alert ("312 entries, 4 accounts, 6 people · last entry 18 Dec") → **a safety copy of the current data is written first** to the app's Documents folder (`fintrack-safety-<timestamp>.json`) → everything is deleted and replaced, keeping the original ids → `DataUpgrade` runs.
- **Version 1 backups still restore**: their old "For" fields come in as-is and `DataUpgrade` turns them into shares and groups, with identical numbers. A version newer than 2 is refused.

---

## 10. Theme & design system

### Four rules hold the look together
1. **Black, white and grey. Colour only ever says something:** red removes or warns, blue edits, green is money coming in, orange needs attention. The one exception is the charts in Insights, where a category keeps a colour of its own so it can be found again between the ring and the list.
2. **Boxes are square.** Only people (avatars), rings, dots and coins are round. A company's avatar is square.
3. **Something raised is chosen or can be pressed.** A raised block is **white** for the chosen option and for a page's one main action, and **black** for number keys and small actions in a row (Settle, Pay). Everything else is flat with a hairline edge.
4. **Page titles and big amounts are serif**, titles in lower case. Small labels are spaced capitals. The rest is SF Pro.

The raised blocks, the lower-case serif titles and the spaced capitals take after CRED's NeoPOP design language. Only the ideas were taken: no logo, artwork or font comes from there.

### Colours (`Palette.swift` has the numbers, `Theme.swift` their meaning)
| Token | Value | Use |
|---|---|---|
| background | #0D0D0D | every screen |
| surface | #161616 | cards, sheets, flat boxes |
| elevated | #212121 | icon tiles, small labels |
| raised | #2B2B2B | toast |
| separator / outline | white 11% / white 22% | hairlines between rows / the edge of a flat box that can be tapped |
| textPrimary / Secondary / Tertiary | #FAFAFA / #B4B4B4 / #8F8F8F | text on any of the three grounds |
| ink | #0D0D0D | text on white and on the bright colours |
| **danger** (red) | #F2604D | delete, archive, errors |
| **edit** (blue) | #7AA2FF | the way into changing something that is saved |
| **credit** (green) | #06C270 | money coming in, what others owe me |
| **attention** (orange) | #FF8744 | what I owe, a balance below zero, a possible duplicate, the bell's badge |
| Swipe.remove / edit / plain | #C93A28 / #2F5FD0 / #6E6E6E | swipe buttons: deeper, because iOS writes their labels in white |

**A label can never match what is behind it.** Everything filled takes a `Tone`: a colour, the label colour that can be read on it, and the two shades its sides take when it is a block. `Tools/ContrastCheck` tests the real palette: text at least 4.5:1 on every ground, on every tone, and for any colour a user might give a category.

**Category colours** are user data. They are stored as picked and drawn only in the Insights charts, brightened so they can be read. Four default colours that look alike (Investments next to Groceries, for example) are drawn in a neighbouring hue. Everywhere else categories are grey icons.

### Shape, type, motion
- Spacing 4 / 8 / 12 / 16 / 24 / 32. No corner radii. A block stands out 3 pt to the right and downwards; pressed, it goes down onto the page.
- Amounts in rows use SF Pro; the one big amount of a screen uses the bold system serif. Text follows the user's text size: words in boxes of a fixed size stop growing when the box is full, and in rows at the accessibility sizes the amount moves under the words.
- Curves: `spring` (response 0.35, damping 0.8), `snappy` (0.25, 0.85), `bouncy` (0.45, 0.6), `glide` (0.32 s, for the chosen block moving along its track), `grow` (0.75 s, bars and rings), `press` (0.06 s down) and `release` (a small spring back up).

| Motion | Where |
|---|---|
| The white block slides to the chosen option, and the words turn black exactly where it passes | kind switch, segment switches, period chips |
| The arrow of a kind moves the way the money goes: Debit flies out to the upper right, Credit drops in from there, Transfer turns half way round | kind switch |
| Digits roll; the dial behind the amount turns one tick per key and sends a ring outwards on save | Add |
| Save stands up when there is an amount, and a light passes over it once | Add |
| The saved number flies into the History tab, and the tab nods | Add |
| Rosettes, like on banknotes, draw themselves in one line | splash, balance card, dues cards, empty states |
| Bars and rings grow from zero | Insights, History |
| Cards arrive one after another the first time | History, Dues, Insights, Profile |
| The keypad shakes on an error; keys and blocks go down under the finger | Add, every block |

With **Reduce Motion** on, everything that would travel fades instead, and nothing shakes, flies or draws itself.

**Lessons learned with SwiftUI animation:** `KeyframeAnimator(repeating: false)` never plays, use the `trigger:` form · the colour of a `Canvas` does not animate, a `Shape`'s does · `.animation(_:value:)` on a container also catches position changes coming from outside, so two animations drift apart; `.geometryGroup()` around the inner part keeps them together · with nothing on the page reading the typed amount except the number and the keypad, a key press redraws only those two.

### Haptics (`DesignSystem/Haptics.swift`)
| Event | Haptic |
|---|---|
| keypad key | light impact |
| chip / tab / selector change | selection |
| save, settle, restore, import | success |
| delete, undo of a save | warning |
| validation error | error |
| splash coin landing | soft impact |

### Shared components (`DesignSystem/`)
| File | What is in it |
|---|---|
| Block | `Block`, `BlockStyle` (a button that goes down when pressed), `MainButton` (the wide white action with a long arrow), `OutlineStyle`, `Shimmer` |
| Choices | `KindSwitcher`, `SegmentSwitch`, `ChipSlider` (one of these), `Chip` (on or off by itself), `PickRow`, `BoxStepper`, `TickBox`, `IconGrid`, `BoxSwitchStyle`, `BlockReveal` (the text change under the moving block) |
| Pages | `PageList`, `SheetPage` (serif title, close button, one main action at the bottom where a thumb reaches it), `SheetForm`, `FieldBox`, `BarButton`, `ReorderButton`, `OpeningRow`, `Footnote` |
| Components | `AmountText` (privacy-aware amount), `Card`, `StatRow`, `SplitBar`, `RankBar`, `CategoryBadge`, `SymbolBadge`, `RowIcon`, `SectionHeader`, `EmptyState`, `PrivacyToggle` (the eye), `ToastCenter` + `ToastView` (one global toast with an optional Undo, gone after 4 s), `Lookup` (id → model dictionaries plus row titles and tags), `Date.dayTitle` (Today / Yesterday / "Mon, 18 Dec" / "18 Dec 2025") |
| Engraving, Coin, LogoMark | `Rosette`, `Engraving`, `HeroCard`, `AmountDial`, `Coin`, `Wordmark`, `LogoTile` |

---

## 11. Screens (UI in detail)

**Floating tab bar:** **History · Dues · Add · Insights · Profile**. **Add** sits in the middle as a white block with a black `+`; it is the screen shown at launch. A short white bar marks the chosen tab and slides between tabs. Settings opens from Profile.

**Pages opened inside a tab** don't inherit the room that the tab keeps for the floating bar. `PageList`, `actionBar` and the opened history lists read it from the environment (`barRoom`) and keep clear by themselves; sheets set it to 0. A page opened by a navigation stack should not hold a `@Query` with a filter if it can do without: SwiftUI can't tell two filters apart, takes every copy of the page for a new one, and can redraw it without end.

**Sheets** all work the same way: a serif title, an × to close, and one white button at the bottom that says what it will do ("Split between 3", "Add all 3", "Show entries").

### 11.1 Add (Quick Add): top to bottom
1. **Top bar:** "TODAY ₹X" (today's My spending) and the **bell** with the number of bank messages to review. In edit mode: close (×), "edit entry", a trash button in red.
2. **Kind switcher:** Debit / Credit / Transfer. The chosen one opens up as a white block with its name; the others are arrows.
3. **Amount:** a large serif number, exactly centred, with a smaller ₹ (grey "0" when empty) on a dial like the one on a safe. Under it, one line with the tag chips and the expression or the note.
4. **Categories:** four grey tiles (icon + name) and **More**. The chosen one stands up in white; a small square means it has sub-categories. Order: pinned → most used → manual order. **Transfer:** From and To with a swap button. **Credit · Received back:** the row is dimmed.
5. **Date | Account | Note | Tags** bar.
6. **Paid for row** (debit) or **Income / Received back** (credit), with the calculator button at its end.
7. **Keypad** (Section 7). Save shows two lines ("Save" + "For Me" / "Rahul pays back" / "Split 4"). It is an outline while the amount is 0 and a white block as soon as there is one.

### 11.2 History
- Serif title, a **search** button (notes, categories, people, accounts and `#tags`) and a **filter** button, white while filters are on. A "Filtered · Clear" line says that a filter is hiding entries.
- Period chips: Today / Week / **Month** (default) / Year / All / Custom.
- **Summary card:** My spending in large, a bar comparing it with For others, then For others and Money in.
- Day sections with that day's My spending on the right.
- **Row:** a category tile; title (category / "Transfer" / "Received back" / "Closed · Rahul"); a small label ("For Mom", "Rahul · pays back", "Split 4", "Cash → HDFC Bank") + `#tags` · note or account; amount on the right (green when money comes in); underneath, "Your share ₹500" when the entry is only partly mine, otherwise "account · time". A write-off reads "Counted as my spending" or "Counted as spent on them".
- Tap = edit · swipe left = delete (red, with Undo) · swipe right = edit (blue).
- **Filter sheet:** Type, **Paid for** (Only me / Paid for others / Pays me back / My treats), **Tag**, Account, Category, Person. Reset, and "Show entries".
- Reused as account history (from Profile), person history (from Dues) and **tag history** (from Insights) by passing a fixed id.

### 11.3 Dues
- Two dark cards with a rosette: **You'll get back** (green) and **You owe** (orange).
- One section per **people group** (Company, Friends, Family, custom) with the group's pending total in the header.
- Each person: what they owe me (green), what I owe them (orange), or "Settled · paid for ₹X" with what I've paid for them in total; tap opens **Person detail** (their history + "Record payment" or "Pay back"). **Settle** (or **Pay**) is its own small key on the row. Swipe left hides a person; their entries stay, and Settings brings them back.
- **Settle sheet:** "Received" amount (defaults to the full pending amount, editable) + account chips. If less than pending is received, choose what happens to the rest: **Keep pending**, **My spending** or **Spent on them**. Save creates the repayment credit and, if needed, a write-off entry, both validated, with an Undo toast. When I owe them, it creates a pay-back debit instead.
- "+" adds a person into a group.

### 11.4 Insights
- Period chips: Week / **Month** / Quarter / Year / Custom, and a **My spending | All money out** switch.
- **Money out card:** the total, a three-part bar and what its parts are: **My spending** (white), **My treats** (grey), **To get back** (green). A line explains that only My spending is your own cost.
- **Where my money went:** a ring of the chosen scope by parent category (write-offs show as "Written off", the smallest parts as one "Other") and a ranked list with a bar each. Touching either one picks the same category in both and shows its amount and percentage in the middle; "Show all 9 categories" opens the rest.
- **Last six months:** bars of the chosen scope with a dashed average line. This month is lit; tap another to read it.
- **By tag:** each tag's total and my share ("₹2,000 · My share ₹500"), income if any; tap a tag to see its entries.
- **Paid for others:** each person or company, what I paid and what is still owed.
- **Income:** "Saved ₹X" or "Spent more than came in ₹X", with a bar of how much of the income went out.

### 11.5 Profile
- Round avatar (PhotosPicker; initials if there is no photo) + name (tap to edit; a small blue pencil marks it).
- **Total balance:** a raised white card with a rosette, the sum of all active account balances, "Across N accounts", and the **eye** that turns privacy mode on and off.
- Account rows → tap = that account's history. "Manage accounts"; gear → Settings.

### 11.6 Settings
- **Data:** Accounts · Categories · **People & groups** · **Tags** · **Import spreadsheet**.
  - **People & groups:** people listed by group; edit a person's name, group and "When I pay for them: Group default / Pays back / My treat"; **Edit groups** to add, rename, reorder or archive groups, pick an SF Symbol, and set "They usually pay me back" and "These are companies".
  - **Tags:** tag groups with their tags; add a tag, pin it (applied to every new entry until unpinned), archive it; add or edit a group (name + icon).
  - **Categories:** a list that opens in line to show sub-categories; swipe right to pin, swipe left to archive, a button to reorder.
- **Quick entry:** **Siri & Back Tap** (Section 11.7) · **Bank SMS & email** (Section 11.8).
- **Privacy mode** switch, with a line on what it hides (Section 6).
- **Export:** **Export entries** (Section 11.10) and the **Fintrack design** switch.
- **Backup:** Export / Restore (Section 9).
- **About:** the coin, the FINT₹ACK wordmark, version, "Offline · No ads".

### 11.7 Siri, Shortcuts and Back Tap (`Intents/FintrackIntents.swift`)
- **AddExpenseIntent** ("Add Expense"): asks "How much?", optional category (a `CategoryEntity`, debit categories, most used first) and note. It saves a debit for me with the last-used account and category, adds the pinned tags, validates, and answers "Saved ₹X for Food". Runs without opening the app.
- **AddPersonalExpenseIntent** ("Add Personal Expense"), made for Back Tap: asks Amount → Category → Tag → Note one by one and saves a debit for me with the last-used account, without opening the app.
- **OpenQuickAddIntent** ("Open Fintrack Keypad"): opens the app on the Add tab (`AppRouter.openKeypad()`).
- **ReviewBankMessageIntent** ("Add from Bank Message"): Section 11.8.
- **App Shortcuts phrases** (work with no setup): "Add expense in Fintrack", "Add an expense to Fintrack", "Log spending in Fintrack", "Add *Food* expense in Fintrack", "Add personal expense in Fintrack", "Open Fintrack keypad", "Quick add in Fintrack", "Add from bank message in Fintrack". All four actions also appear in the Shortcuts app under Fintrack.
- **Settings → Siri & Back Tap** is one page: the Siri phrases; Back Tap in two numbered steps (tap "Add Personal Expense" in Shortcuts, then Settings → Accessibility → Touch → Back Tap → Double Tap) with **Fintrack in Shortcuts** and **Open Settings** buttons; and **Try it now**. iOS does not let apps switch Back Tap on themselves, so the page guides the user through it.

### 11.8 Bank SMS and email (`Core/BankMessage`, `Data/BankInbox`, `Features/Inbox`)
1. **How a message arrives:** iOS doesn't let apps read messages, so Shortcuts automations (one for messages containing "Rs.", one for "INR", and one per bank for email) hand the text to "Add from Bank Message". A message can also be pasted from the review sheet. Nothing leaves the phone.
2. **Reading:** amount (not a balance or limit), debit or credit by whichever word comes first, who was paid or who paid, the bank, the last digits of the card or account, and the reference. OTPs, payment requests, reminders, balance alerts, failed payments and offers are ignored, with the reason in the log. The same reference (or text) is never taken twice.
3. **Guessing:** the account from the digits I confirmed before, else the bank's name, else my only bank account; otherwise "No account". The category from what the same payee was filed under before, else keywords (Section 11.9), else the last one used. An entry with the same day, amount and type marks it as a possible duplicate.
4. **Then:** with **auto-log** on, a payment whose account is known and that isn't a possible duplicate goes straight to History. Everything else waits under the **bell** on Add, with a "Review in Fintrack" notification.
5. **Review sheet:** a card per message with the amount, the payee, menus for category and account, and the message itself. **Dismiss**, **Edit** (the Add screen, filled in) or **Add**; **Add all** at the bottom leaves possible duplicates for a closer look. Every action can be undone. Adding one teaches Fintrack which account its card belongs to.
6. **Settings → Bank SMS & email:** auto-log and notification switches, the setup steps, a message tester, the remembered cards, and a log of every message with what happened to it.

### 11.9 Spreadsheet import (`Core/Import`, `Features/Import`)
1. **Settings → Import spreadsheet → Choose a file** (.xlsx or .csv / .tsv). Old .xls and Numbers files get a clear "export as .xlsx or CSV" message.
2. **Reading:** `.xlsx` is read with a small built-in zip reader (stored + raw deflate via Apple's Compression) and `XMLParser`: workbook, sheet relations, shared strings, inline strings, and the styles table to recognise date cells (built-in formats 14–22, 27–36, 45–47, 50–58 or custom codes with d / m / y), converting Excel serial dates. CSV follows RFC 4180 (quotes, doubled quotes, line breaks inside quotes, BOM) and detects comma, semicolon, tab or pipe.
3. **Guessing:** the first of the top 15 rows with two or more known headings is the heading row (so bank preambles like "HDFC BANK Ltd." are skipped). Each heading is matched to Date, Amount, Money out (debit), Money in (credit), Note, Category, Account or Dr / Cr; balances, value dates, cheque / ref numbers are skipped. Short keys (Dr, Cr, Rs) only match whole words.
4. **Values:** dates day-first (21/12/2025, 21-Dec-25, 2025-12-21, with or without time); amounts with ₹ / Rs / INR, lakh commas, a decimal comma, Dr / Cr suffixes, − or (brackets) for money out. With one Amount column and no Dr / Cr column, the user says whether plain numbers are money out (bank default) or money in.
5. **Categories:** a Category column is matched by name; otherwise the narration is matched against Indian merchants (Swiggy / Zomato → Food & Dining, Uber / Ola / Rapido → Travel, Amazon / Flipkart → Shopping, BESCOM → Bills, Netflix → Subscriptions, salary / interest / refund → income categories…), else Other / Other Income.
6. **Account:** an Account column is matched by name (GPay / PhonePe / Paytm → the UPI account); otherwise the default account, which is **picked automatically when the file name or statement header names one of my banks** (HDFC-Nov-2025.xlsx → HDFC Bank).
7. **Check & import screen:** file and sheet picker, heading-row stepper, every column with a sample and a menu to change it, defaults, a summary ("27 entries to import · Money out · Money in"), then every row: tap to leave it out, tap its icon to change the category. Rows that match an existing entry (same day, amount, kind, and same or empty note) are marked "Already saved?" and left out, with one switch to include them. Rows without a readable date or amount are listed as skipped with the reason.
8. **Import:** each row is validated and saved as a normal entry (debits "for me", credits as income, **no pinned tags**) with one shared `importBatchId`. A toast offers **Undo**, and **Past imports** lists each file ("27 entries · 1 Nov 25 – 30 Nov 25") with an **Undo** that deletes exactly that file's entries.

**Tested:** `Tools/ImportTests` reads real .xlsx files made by openpyxl (bank statement with preamble and totals row, personal tracker with text dates, ₹ text, Dr/Cr and accounts) and CSVs (semicolon + decimal comma + quoted line breaks, CRLF with Debit/Credit columns) — all pass. On the simulator a 27-row HDFC statement imported into HDFC Bank and moved its balance by exactly +₹47,473.45; importing it again found all 27 as duplicates; Undo restored every balance.

### 11.10 Export (`Core/Export`, `Features/Export`)
Settings → Export entries. Choose **Excel, PDF or CSV**, a **period** (last month, this month, financial year April to March, all, custom) and **what's inside**; a preview shows the start of the real file, its name and how many sheets or pages it has. The button makes the file and opens the share sheet.

| Switch | Off leaves out |
|---|---|
| Summary | the totals, categories, weeks and tags |
| People and dues | the Paid for and Dues sheets, and every name in the entries |
| Income and balances | income entries, the Income column and the accounts. It starts off in privacy mode, because a file is easy to pass on |

- **Fintrack design** (Settings): on gives the coin and wordmark, a black header and serif titles; off gives a plain document with the same numbers. Pages are white in both, so they can be printed. Paper has its own deeper green and orange (`Palette.Paper`). A CSV is text and has no design.
- **Excel, five sheets:** Summary · Entries · Paid for · Dues · Accounts. In Entries **every rupee of a debit or credit is in exactly one of five columns** (My spending, My treats, To get back, Income, Received back), so the columns add up to the same totals as Insights. In the Fintrack design the totals stand above the header and follow the filter; the plain file has its header in row 1, where other programs look for it, and its totals last.
- **PDF:** A4. The first page is the summary with accounts and dues; the entries follow. `ReportPlan` works out beforehand what fits on each page, because every row has a fixed height.
- **CSV:** the Entries table. UTF-8 with a mark so Excel reads Hindi and Gujarati, dates as `2026-11-03`, plain amounts.
- **Same numbers everywhere:** `ExportReport` asks `Ledger` once; the three formats only lay it out. Dues and accounts run as before → changes → after, so each row adds up by itself. Entries under "No account" are not in the accounts table (as in Profile); a note says how much that is.
- **Safety:** a note that starts with `=`, `+`, `-` or `@` can't run as a formula in a CSV (notes can come from a bank message). One file is kept in the temporary folder at a time, protected while the phone is locked.
- **Learned the hard way:** previews on a phone show the ₹ only with the format `[$₹-4009]`, don't draw Excel's own data bars (a row of `▬` works everywhere), don't calculate (each formula needs its value stored beside it), and place a picture only when both its corners are given.

---

## 12. Brand: logo & animated splash

### Logo
The logo is the **FINT₹ACK wordmark**: "FINTRACK" in wide capitals with the **rupee sign ₹ in place of the R**. In the app it is drawn in code (`Wordmark`, system font, semibold, expanded width, 8% letter spacing), not an image, so it stays sharp at every size, takes any colour, and each letter can be animated. The original artwork is navy (#2A324C) on white; in the app it is white on black.

The short mark is the **coin**: a flat white face with a black ₹ and a thick ridged edge that shows as it turns (`Coin`, one angle as its only input). The splash spins it, About shows it, and the **app icon** is the coin part way through its turn, with the rings of the Add screen's dial behind it, on #0D0D0D. `Tools/make_app_icon.swift` draws the icon from the app's own `Coin`, in three versions: standard, dark (transparent, iOS adds its ground) and tinted (greys on black).

### Splash timeline: "Coin spin" (about 2.6 s, `Splash/SplashView.swift`)
| Time | What happens |
|---|---|
| 0 s | From the launch screen's pure black to the app's ground |
| 0.15 s | The coin is tossed up to the centre, turning twice, while a rosette is engraved around it in one line |
| 1.1 s | It lands face on: soft haptic. It shrinks into its own ₹, and F I N T and A C K open out on both sides; the rosette widens into the background |
| 1.55 s | The tagline "EVERY RUPEE, ON TRACK." fades in |
| 2.3 s | The splash zooms in (×1.3) and fades out into the app, then it is removed |

A tap skips it. With **Reduce Motion** on, the finished word stands there from the first frame for 1.2 s and then only fades away.

**Lesson learned:** a fully transparent overlay can still block every tap. The splash sets `allowsHitTesting(false)` while it fades and is removed from the view tree afterwards.

---

## 13. Not built yet / known limitations

| Area | Status |
|---|---|
| "Paid by someone else" (they paid, I owe my share) | Planned next; today "I owe" only appears when someone overpays |
| Automatic iCloud Drive backup | Not built; manual export / restore works |
| Google Sheets sync | Not built (Excel / PDF / CSV export and import are) |
| Exported files | Checked with Quick Look, the official file schemas and a second program that recalculates every formula; not opened in Microsoft Excel itself yet. An export is for reading and sharing: importing one back would turn transfers into expenses, so use a backup to move data |
| AI entry and Q&A (on-device Foundation Models) | Not built |
| Budgets, recurring entries | Not built (no toggles shown) |
| Import: old .xls, Numbers, PDF statements; per-row Paid for or tags during import | Not supported; edit entries after importing |
| Separate Swift package for Core + XCTest / UI test targets + CI | Core, migration and import are tested with standalone harnesses; there is no test target in the Xcode project yet |
| Undo of a new save | Hard-deletes the entry; the category `usageCount` increase is not rolled back |
| Bank messages | iOS has no way for an app to read SMS or email itself: the Shortcuts automation has to be set up once by the user |
| Tested on | The redesign was checked on the iOS Simulator (iPhone 18 Pro, plus iPhone SE and mini page sizes, large text, Reduce Motion, privacy mode). Siri voice, Back Tap and the bank automation need a real device to try end to end |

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
14. **Privacy mode through one `AmountText` component**, and hide only balances and income: with every expense masked too, the app can't be used while it is on.
15. **Settle up with write-offs:** close a partial repayment as my spending or as spent on them, as a zero-money entry, so Dues and spending both stay true.
16. **Give every fill its label colour** (`Tone`, Section 10) and test the palette with a small contrast check. A white label on a white box then can't happen.
17. **Swift 6 tips:** default MainActor isolation; mark pure logic `nonisolated`; declare `Shape`, `GeometryEffect` and `Layout` types `nonisolated struct`.

Expy already has things Fintrack does not, and those should be **kept**: the XLSX writer, the iCloud Drive folder backup, the category predictor, and its test suite. Both apps now have a bank message parser with a review inbox, a statement importer and App Intents; Fintrack's review cards (undo, learned cards, a log of every message), its import screen (column matching, per-row preview, duplicate flags, undo per file) and its one-page Siri & Back Tap setup are worth comparing with Expy's. The changes above are about the data model and the math underneath those features.
