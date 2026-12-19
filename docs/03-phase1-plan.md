# Fintrack — Phase 1 Technical Plan

> Spec v0.2 pe based. Goal: ek **stable, bug-free foundation** jispe baaki saare phases bina data migration ke judte jayein.

---

## 1. Phase 1 Scope

### ✅ In
| Area | Kya banega |
|---|---|
| **Accounts** | Cash / Bank / UPI. Bank dropdown, opening balance, edit, archive. Transfer bhi |
| **Quick Add** | Calculator keypad, Debit / Credit / Transfer, category chips, date, account, note |
| **For selector** | `Me · Person · Company`. Har save ke baad reset |
| **Categories** | Debit aur Credit alag. Default list + add/edit/reorder/archive. Sub-category optional |
| **People** | Person (Mom, Bhai…) aur Company (Shree Earthtech…) |
| **History** | Filters, search, date-wise groups, summary card, swipe edit/delete |
| **Dues (basic)** | Company Claims: pending total + "Mark Claimed" (amount + account) |
| **Profile** | Naam, photo, accounts aur balances |
| **Privacy mode** | Amount `₹•••` |
| **Backup** | iCloud Drive folder mein auto backup + manual export/restore |

### ❌ Out (later phases)
Lent, Split, Person dues (Phase 2) · Insights, PDF/Excel, Sheets (Phase 3) · SMS, Back Tap, Siri, Statement import (Phase 4) · AI (Phase 5) · Budgets, Recurring (toggles hidden)

> **Note:** Data model **saare phases** ke liye abhi design hoga (Lent, Split, Shares included), taaki baad mein schema change na karna pade. UI sirf Phase 1 ka banega.

---

## 2. Tech Stack

| | Choice | Kyun |
|---|---|---|
| Language | **Swift 6** (strict concurrency) | Compile-time pe data race bugs pakde jayenge |
| UI | **SwiftUI** | Native, animations |
| Storage | **SwiftData** (versioned schema `FintrackSchemaV1`) | On-device, migrations support |
| Tests | **Swift Testing** + XCUITest | |
| Min iOS | **iOS 18** *(confirm)* | Naye SwiftUI APIs. AI feature (iOS 26) runtime pe check hoga |
| Dependencies | **Zero third-party** | Koi bahar ka code nahi = kam bugs, free |
| Money | **Int paise** (`₹150.50` = `15050`) | Exact math, rounding error zero |

---

## 3. Architecture

```
Fintrack/
├── FintrackCore/          ← Swift Package (pure Swift, no UI, no SwiftData)
│   ├── Money/             Paise type, formatting, calculator parser
│   ├── Ledger/            Saare balance / total calculations
│   └── Validation/        Entry rules
│   └── Tests/             Linux pe bhi chalenge ✅
├── Fintrack/ (App)
│   ├── App/               Entry point, tabs, router
│   ├── Data/              SwiftData models, Store (CRUD), seed defaults
│   ├── Backup/            JSON backup, iCloud Drive folder
│   ├── DesignSystem/      Colors, fonts, spacing, haptics, components
│   └── Features/
│       ├── QuickAdd/
│       ├── History/
│       ├── Dues/
│       ├── Profile/
│       └── Settings/      Accounts, Categories, People, Backup
└── FintrackTests/ + FintrackUITests/
```

**Sabse important rule:** saari calculations sirf `FintrackCore/Ledger` mein hongi. Ye pure functions hain: input mein entries, output mein numbers. UI kabhi khud math nahi karega. Isse har number ek hi jagah se aayega aur poori tarah test hoga.

---

## 4. Data Model (saare phases ke liye)

### `Account`
| Field | Type | Note |
|---|---|---|
| id | UUID | |
| name | String | "HDFC", "Cash", "GPay" |
| kind | enum `cash / bank / upi` | |
| bankCode | String? | Dropdown wala bank (logo/color ke liye) |
| openingBalance | Int (paise) | User set/edit karega |
| sortOrder | Int | |
| archivedAt | Date? | Delete nahi hoga, archive hoga (history safe rahegi) |

### `Category`
| Field | Type | Note |
|---|---|---|
| id, name | | |
| side | enum `debit / credit` | Dono ki list alag |
| icon | String | Emoji ya SF Symbol |
| color | String (hex) | |
| parentId | UUID? | Sub-category |
| sortOrder, archivedAt | | |

### `Person`
| Field | Type | Note |
|---|---|---|
| id, name | | |
| kind | enum `person / company` | Company = claimable |
| photo | Data? | |
| archivedAt | Date? | |

### `Entry` (har transaction)
| Field | Type | Note |
|---|---|---|
| id | UUID | |
| kind | enum `debit / credit / transfer` | |
| amount | Int (paise) | Hamesha > 0 |
| date | Date | |
| accountId | UUID | **Compulsory** |
| toAccountId | UUID? | Sirf transfer |
| categoryId | UUID? | Transfer aur repayment mein nil |
| note | String | |
| **forWhom** | enum `me / person / company / lent / split` | Sirf debit |
| **creditType** | enum `income / repayment` | Sirf credit |
| personId | UUID? | person/company/lent/repayment mein compulsory |
| billId | UUID? | Future: ek bill ko multiple categories mein todna |
| createdAt, updatedAt | Date | |
| deletedAt | Date? | Soft delete (undo ke liye) |

### `Share` (Phase 2: Split)
| Field | Type | Note |
|---|---|---|
| id, entryId | UUID | Entry ke andar hi (cascade delete) |
| personId | UUID? | nil = **Me** |
| amount | Int (paise) | Sab shares ka sum = entry.amount |

### Validation rules (save se pehle check honge)
1. `amount > 0`
2. `debit` → `forWhom` required. `person / company / lent` → `personId` required, aur person ka kind match hona chahiye
3. `credit` → `creditType` required. `repayment` → `personId` required
4. `transfer` → `toAccountId` required aur `≠ accountId`, saath mein `forWhom`, `creditType` aur `category` nil
5. `split` → shares ka sum == amount, aur exactly ek "Me" share

Galat combination **save hi nahi hoga**. Expy wali flag-mismatch problem yahin khatam ho jayegi.

---

## 5. Ledger — Calculations (single source of truth)

| Number | Formula |
|---|---|
| **Account balance** | opening + Σcredit − Σdebit − Σtransfer out + Σtransfer in |
| **My Spending** | Σdebit(`me`) + Σ(mera share in `split`) |
| **Non-Personal** | Σdebit(`person`) + Σdebit(`company`) |
| **Income** | Σcredit(`income`) |
| **Received back** | Σcredit(`repayment`) |
| **Company pending** | Σdebit(`company`, X) − Σcredit(`repayment`, X) |
| **Person owes me** *(P2)* | Σlent(X) + Σsplit shares(X) − Σrepayment(X) |

- Deleted entries (`deletedAt != nil`) kisi bhi calculation mein count nahi honge
- Transfer kabhi spending ya income mein nahi aayega
- **Invariant test:** random 10,000 entries generate karke check hoga ki Σ(saare account balances) == Σopening + income + repayments − saare debits. Ye hamesha true hona chahiye

---

## 6. Screens — Phase 1 Behaviour

### 6.1 Quick Add (Home tab)
**Layout (upar se neeche):**
`Today ₹543` chip · 👁 privacy · 🔔 (Phase 4) → "How much?" + bada amount → Debit/Credit/Transfer → category chips → Date · Account · Note → **For selector** → keypad → Save

**State rules:**
| Field | Save ke baad |
|---|---|
| Amount, Note | Clear |
| Category | Last-used (kind ke hisaab se alag) |
| Account | Last-used |
| Date | Today |
| **For** | **Hamesha `Me`** |

**Keypad:** `120+80×2` jaisa likh sakte ho, live result dikhega. `%`, `00`, ⌫ aur AC bhi honge. Max 2 decimal places.

**For selector:**
- `Me` white · `Person` cream · `Company` blue
- Person ya Company pe tap karo to bottom sheet mein person picker khulega, saath mein "+ New" option
- Save button pe label dikhega: `Save` / `Save · For Mom` / `Save · Shree Earthtech`

**Credit mode:** For selector nahi hoga. Credit categories (Salary, Freelance…) dikhenge, saath mein ek "Received back" chip jisse person/company pick karoge.

**Transfer mode:** category ki jagah `From → To` account picker aayega.

**Save:** validation → haptic → amount "fly to History" animation → toast "Saved · Undo"

### 6.2 History
- Header: search 🔍 aur filter
- Period chips: Today / This Week / This Month / All / Custom
- Summary card: **My Spending · Non-Personal · Received**
- Day sections, har section pe us din ka net
- Row: icon, category, note, tag (Mom / Company), amount, account aur time
- Tap → detail card (edit). Swipe → delete (undo toast ke saath)
- Filters: kind, For, category, account, person

### 6.3 Dues (basic)
- Top: **Claim pending ₹X**
- Company list, har company ka pending amount
- Company detail: entries list + **Mark Claimed** → sheet mein amount (default pending total) + account → `credit(repayment)` entry banegi
- Claimed history: last 6 weeks

### 6.4 Profile
- Photo, naam
- Accounts cards (balance, tap karo to us account ki history)
- Total balance, accounts count
- Settings link

### 6.5 Settings
Accounts · Categories (Debit/Credit tabs, drag reorder, sub-categories) · People & Companies · Privacy mode · Backup & Restore · About

---

## 7. Design System

| Token | Value |
|---|---|
| Background | `#000000` / Surface `#1C1C1E` / Elevated `#2C2C2E` |
| Text | White / Secondary `#8E8E93` |
| Accents | iOS Blue `#0A84FF` · Cream `#F2E8D5` · Orange `#FF9F0A` · Green `#30D158` (credit) · Red `#FF453A` (delete) |
| Font | SF Pro Rounded (amount), SF Pro (baaki) |
| Corners | 14 / 20 / 28 |
| Haptics | Key tap: light · Save: success · Delete: warning |
| Motion | Spring (response 0.35, damping 0.8). Amount digits roll, chips scale |

Sab colors aur sizes ek hi `Theme` file mein rahenge, kahin bhi hard-coded value nahi hogi.

---

## 8. Backup & Restore
- Format: versioned **JSON** (`fintrack-backup-v1.json`) jisme saare models honge
- **Auto backup:** Settings mein iCloud Drive ka ek folder ek baar choose karna hoga. Uske baad backup hoga: change ke 30 sec baad, app background mein jaane pe, aur roz kam se kam ek baar. Last 30 din ki files rahengi
- **Manual:** Export (share sheet) / Import
- **Restore:** pehle preview dikhega ("312 entries, 4 accounts, last entry 18 Dec"), confirm karne pe current data ka safety copy banega, phir replace hoga
- Round-trip test: export → import → har record same hona chahiye

---

## 9. Testing Strategy
| Layer | Kya test hoga |
|---|---|
| **Core (unit)** | Money parsing/formatting, calculator, har Ledger formula, validation rules, invariant test (random data) |
| **Data** | Store CRUD, soft delete, archive, seed defaults, backup round-trip |
| **UI tests** | Quick Add: Me save, Person save (For reset check), Company save, Transfer, Edit, Delete + Undo, Mark Claimed |
| **Manual checklist** | Har milestone ke end pe iPhone pe 10-step test |

Target: Core logic ka **100% coverage**.

---

## 10. Build Order (Milestones)

| # | Milestone | Deliverable | Test |
|---|---|---|---|
| **M0** | Project setup | GitHub repo, Xcode project, Core package, Theme, empty tabs | App phone pe chalti hai |
| **M1** | Core engine | Money, Calculator, Ledger, Validation + saare tests | Tests green (Linux pe bhi) |
| **M2** | Data layer | SwiftData models, Store, default seed data | Data tests |
| **M3** | Settings | Accounts, Categories, People screens | Manual check |
| **M4** | Quick Add | Keypad, kinds, chips, For selector, save + animations | UI tests |
| **M5** | History | List, filters, search, edit, delete + undo | UI tests |
| **M6** | Dues + Profile | Company claims, Mark Claimed, profile, privacy mode | UI tests |
| **M7** | Backup | Auto + manual backup, restore | Round-trip test |
| **M8** | Polish | Animations, haptics, empty states, bug bash | Full manual checklist |

Har milestone ke end pe ek working build hogi. Aap phone pe test karke feedback doge, phir hum aage badhenge.

---

## 11. Workflow
1. **Code:** main likhunga, ek naye GitHub repo `Fintrack` mein. Har milestone ki ek branch + PR hogi
2. **Core tests:** main yahin cloud mein (Linux) chalaunga
3. **App build:** aapke Mac pe Xcode se. Clone → ⌘R → iPhone pe install
4. **Free Apple ID:** app har 7 din mein expire hogi, data safe rahega. Baad mein friend ke developer account se upload kar doge

---

## 12. Confirm karna hai (M0 se pehle)
1. **Min iOS 18** theek hai? Aapke iPhone ka iOS version kya hai?
2. Naya GitHub repo **`Fintrack`** (private) bana doon?
3. **Mac + Xcode** available hai? Version kya hai?
4. **Default categories** — ye list theek hai?
   - Debit: Food, Travel, Vehicle (Fuel + Maintenance), Shopping, Medical, Entertainment, Personal Care, Subscriptions, Bills, Rent, Groceries, Other
   - Credit: Salary, Freelance, Business, Rent, Interest, Refund, Gift, Other
5. **Icons:** Emoji (Tappy jaisa 💊✈️) ya SF Symbols (Apple wale line icons)?
