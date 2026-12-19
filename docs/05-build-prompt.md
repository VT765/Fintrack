# Fintrack: Build Prompt (Questions + Answers)

> Copy everything below the line and give it to an AI coding assistant.
> Source: docs/01-questionnaire.md (questions), docs/02-spec.md v0.2 (answers, locked), docs/03-phase1-plan.md, docs/04-category-pack.md.
> Where the questionnaire was never answered, the item is listed under "Open questions". The AI must ask about those and must not guess.

---

You are a senior iOS engineer and product designer. Build a new iPhone app called **Fintrack** from scratch: a personal expense tracker in Swift and SwiftUI. Read the whole brief before writing code. Work milestone by milestone (Section 9). After each milestone, stop and wait for my feedback.

## 1. Requirements: questions and my answers

### A. Goal and users
- **Who is it for?** Only me (personal use). A public launch is possible later, so keep the code clean enough for that.
- **Most important job:** Record every kind of spending, and always show the correct amount.
- **Pain points from my previous app:**
  1. "Spent for others" was weak.
  2. "Me" often stayed selected by mistake when the expense was for someone else. The design must make this mistake impossible.

### B. Platform and tech
- **Platform:** iPhone only. **Tech:** native Swift 6 (strict concurrency) and SwiftUI.
- **Data:** offline-first, on device, using SwiftData with a versioned schema (`FintrackSchemaV1`). No server, no backend.
- **Offline entry:** yes, always.
- **Dependencies:** zero third-party packages.
- **Minimum iOS:** 18. My iPhone runs iOS 27. Check features that need iOS 26 or later (on-device AI) at runtime.
- **Signing:** free Apple ID for now, so no CloudKit, no push notifications and no paid capabilities.

### C. Onboarding and login
- **Login:** none, and no account.
- **Profile:** name, photo, accounts list with balances, account count.

### D. Accounts
- **Types:** Cash, Bank, UPI Wallet. Bank names come from a dropdown (HDFC, SBI, ICICI…) or a custom name.
- **Balance tracking:** yes. I set the opening balance and can edit it later. The balance is always calculated, never stored.
- **Transfers between accounts:** yes (Bank → Cash, Bank → UPI). A transfer is neither an expense nor income.
- **Account on a transaction:** compulsory. The default is the last-used account.
- **Deleting:** accounts are archived, never deleted.

### E. Transaction entry (Quick Add)
- **Taps:** as few as possible.
- **Keypad:** calculator style. It accepts input like `120+80×2` and shows the live result. Keys: `+ − × ÷ %`, `00`, AC, ⌫. Max 2 decimal places.
- **Kinds:** Debit / Credit / Transfer.
- **Fields:** amount, category (sub-category optional), date, account, note, For.
- **Defaults after Save:** amount and note clear. Category and account stay last-used. Date resets to Today. **For always resets to Me** (locked).
- **Old dates, edit, delete:** yes. Delete is a soft delete with an Undo toast.
- **Splitting one bill across several categories:** not now. Keep an optional `billId` in the model for later.

### F. Categories
- **Default list:** a ready Indian pack, with emoji icons (Section 6).
- **Sub-categories:** yes, optional. They open on a second tap or a long-press of the category chip.
- **Custom categories:** yes, with icon and colour. They can be added, edited, reordered and archived, but never deleted.
- **Debit and Credit lists:** separate.
- **Quick Add order:** sorted by usage, and I can pin categories manually.

### G. Personal vs Non-Personal: the "For" concept
Every Debit has a **For**:

| For | Example | Counts as my spending? | Comes back? |
|---|---|---|---|
| Me | Haircut, chai | Yes, in full | No |
| Person (family) | Mom's medicine, brother's recharge | No (Non-Personal) | No |
| Company | Office supplies (my employer) | No (Non-Personal) | Yes, tracked as a claim |
| Lent | ₹500 lent to Rahul | No | Yes, from that person |
| Split | ₹2000 dinner, 4 people | Only my share (₹500) | The rest (₹1500) from members, tracked in Dues |

- For a split, the account is debited the full ₹2000, My Spending shows ₹500, and ₹1500 goes into Dues (locked).
- **For selector:** `Me · Person · Company · Lent · Split`. Each has its own colour: Me = white, Person = cream, Company = blue, Lent/Split = orange.
- **Save button label:** shows the For, e.g. `Save · For Mom` or `Save · Split 4`.
- **Picking a Person or Split** opens a bottom sheet with a person picker and "+ New". For a split, choose Equal or Custom.
- **Dashboard:** shows Personal and Non-Personal totals separately.

### H. Reimbursements (company claims)
- **Track claims:** yes. A company is a `Person` with `kind = company`.
- **Mark Claimed:** a sheet asks for the received amount (default = pending total, editable) and the account it arrived in. Saving creates a `credit(repayment)` entry.
- **Repayments are not income.** They only reduce the pending balance.
- Claimed history stays visible for about 6 weeks.

### I/J. Friends, splits and settling up
- **Friends don't use the app.** Only I keep the record.
- **1-on-1 dues:** yes ("Rahul paid me back ₹300"). I can also record "I owe X ₹Y".
- **Split types:** Equal and Custom (exact amounts).
- **What I see in my own spending:** only my share.
- **Settle up:** "Record Payment", full or partial, from the person's detail page.

### K. Income
- **Track income:** yes. Sources: Salary, Freelance, Business, Rent, Interest, Refund, Gift, Other.
- **Received back:** a separate Credit chip (a friend or company returning money). It creates a repayment, not income.

### L/M. Budgets and recurring
- **Budgets and recurring entries:** later. Their toggles exist and default to OFF, and they stay hidden in Phase 1.

### N. Reports (Insights tab)
- **Charts:** category donut, month-wise trend, Personal vs Non-Personal comparison, Income vs Expense.
- **Time filters:** Week / Month / Quarter / Year / Custom (locked).
- **Export:** PDF, Excel/CSV, and Google Sheets sync. For the sync, I deploy a Google Apps Script in my own sheet, and the app POSTs to its URL. No login.

### P. Automation
- **Bank SMS:** an iOS Shortcuts message automation (text contains "HDFC", "debited", "sent"…) sends the SMS text to an App Intent. The app parses amount, account and merchant into a **Review Inbox** (bell icon), where I confirm or edit.
- **Back Tap:** Back Tap → Shortcut → opens Quick Add directly.
- **Siri:** "Hey Siri, add 200 in Fintrack" → App Intent.
- **Statement import:** CSV/PDF → preview → duplicate check → import.
- **AI:** natural-language entry ("2000 dinner split with Rahul and Amit" auto-fills the form) and questions ("How much did travel cost this month?"). Use Apple's on-device Foundation Models only (free, offline), behind a runtime availability check.

### Q. Currency
- INR only. Use Indian formatting: ₹1,23,456.50.

### R. Privacy
- **Privacy mode:** an eye toggle that masks amounts as `₹•••`.

### S. Backup
- **Format:** versioned JSON (`fintrack-backup-v1.json`), containing every model.
- **Auto backup:** to a folder in iCloud Drive that I choose once (works with a free Apple ID; no CloudKit). It runs 30 s after a change, when the app goes to background, and at least daily. Keep the last 30 days.
- **Manual:** Export (share sheet) and Import.
- **Restore:** first show a preview ("312 entries, 4 accounts, last entry 18 Dec"). Then make a safety copy of the current data, then replace it.

### T. Design
- **Theme:** dark only. Style: premium, minimal, highly polished, with springs, haptics and micro-animations.
- **Originality is mandatory.** Tappy is my reference for the *feeling* only. Do not copy its layout or any reference screenshot. Every screen must be an original composition.
- **Bottom tabs (final):** `History · Home (Quick Add) · Dues · Insights · Profile`. Settings opens from Profile.
- **Haptics:** key tap = light, save = success, delete = warning.

### U. Money
- Free, no ads.

### V. Lessons from my old app (Expy)
- Expy built the entry type from loose flags (`forOthers`, `settlement`, a "borrowed" category). Fintrack uses one clear `For` enum.
- Expy stored a split as two separate entries, so editing one could orphan the other. Fintrack stores one entry, with shares inside it.
- Expy marked a company in UserDefaults. Fintrack uses `Person.kind = company`.
- Reusable logic from Expy (if I share it): bank SMS parser, statement parser (CSV/XLSX), XLSX writer, iCloud Drive backup, keypad rules, haptics, App Intents, category predictor.

### W. Priority (phases)
1. **MVP:** Accounts, Quick Add (Debit/Credit/Transfer), Categories, For = Me/Person/Company, History, Dues (company claims only), Profile, Settings, iCloud backup, Privacy mode.
2. Lent, Split, full Dues tab, Record Payment.
3. Insights, PDF/Excel export, Google Sheets sync.
4. SMS Shortcut and Review Inbox, Back Tap, Siri, statement import.
5. AI entry and AI Q&A.
6. Later: budgets, recurring, public launch.

**Who builds it:** you write all the code. I build it on my Mac with Xcode and test it on my iPhone.

## 2. Open questions (never answered; ask me, don't assume)
Tags (#goa-trip) · receipt photo · app lock (Face ID / PIN) · notifications and daily reminder time · home screen widget · language (English / Hindi) · importing old data · multi-currency · credit card accounts (bill date, limit) · brand colour.

## 3. Architecture
```
FintrackCore/   Swift Package: pure Swift, no UI, no SwiftData; tests also run on Linux
  Money/        Paise type, ₹ formatting, calculator parser
  Ledger/       ALL balance and total calculations (pure functions)
  Validation/   Entry rules
Fintrack/ (App)
  App/ · Data/ (SwiftData models, Store, seed) · Backup/ · DesignSystem/ (Theme tokens, components, haptics)
  Features/ QuickAdd · History · Dues · Insights · Profile · Settings
FintrackTests/ · FintrackUITests/ · GitHub Actions CI
```
**Core rule:** the UI never does math. Every number comes from `FintrackCore/Ledger`.

## 4. Data model (designed now for all phases)
- **Money:** always `Int` paise (₹150.50 = 15050). Never `Double`.
- **Account:** id, name, kind `cash/bank/upi`, bankCode?, openingBalance, sortOrder, archivedAt?
- **Category:** id, name, side `debit/credit`, icon (emoji), color hex, parentId?, sortOrder, archivedAt?
- **Person:** id, name, kind `person/company`, photo?, archivedAt?
- **Entry:** id, kind `debit/credit/transfer`, amount (>0), date, accountId (required), toAccountId?, categoryId?, note, forWhom `me/person/company/lent/split` (debit only), creditType `income/repayment` (credit only), personId?, billId?, createdAt, updatedAt, deletedAt? (soft delete)
- **Share** (split): id, entryId (cascade delete), personId? (nil = Me), amount. The shares must sum to entry.amount, with exactly one Me share.

**Validation** (an invalid entry can never be saved):
1. Debit → forWhom required. person/company/lent → personId required, and the person's kind must match.
2. Credit → creditType required. Repayment → personId required.
3. Transfer → toAccountId required and ≠ accountId. forWhom, creditType and category must be nil.
4. Split → the shares rules above.

## 5. Ledger formulas (single source of truth)

| Number | Formula |
|---|---|
| Account balance | opening + Σcredit − Σdebit − Σtransfer out + Σtransfer in |
| My Spending | Σdebit(me) + Σ(my share in split) |
| Non-Personal | Σdebit(person) + Σdebit(company) |
| Income | Σcredit(income) |
| Received back | Σcredit(repayment) |
| Company pending | Σdebit(company X) − Σcredit(repayment X) |
| Person owes me | Σlent(X) + Σsplit shares(X) − Σrepayment(X) |

- Deleted entries never count. Transfers never count as spending or income.
- **Invariant test:** generate 10,000 random entries and check that Σ(all balances) == Σopening + income + repayments − all debits.
- Unit-test every formula, every validation rule, and the calculator. Target 100% coverage of Core.

## 6. Default categories (seed on first launch)
**Debit:** 🍔 Food & Dining #FF9F0A · 🛒 Groceries #30D158 · 🚕 Travel #0A84FF · 🏍️ Vehicle #5E5CE6 · 🛍️ Shopping #FF375F · 💊 Health #FF453A · 💇 Personal Care #F2B880 · 🎬 Entertainment #BF5AF2 · 📺 Subscriptions #64D2FF · 💡 Bills & Utilities #FFD60A · 🏠 Home #AC8E68 · 📚 Education #32ADE6 · 🏦 EMI & Loans #8E8E93 · 📈 Investments #34C759 · 🎁 Gifts & Donations #FF6482 · 💼 Work #0A84FF · 🧾 Fees & Charges #98989D · ✨ Other #F2E8D5
(Each has Indian sub-categories, e.g. Food → Restaurant, Food Delivery, Cafe & Snacks, Chai/Tea; Vehicle → Fuel, Service & Repair, Parking & Toll, Insurance, Wash.)

**Credit:** 💰 Salary · 💻 Freelance · 🏢 Business · 🏘️ Rent Income · 📈 Interest & Dividends · ↩️ Refund & Cashback · 🎁 Gift · 💵 Cash In · ✨ Other Income

## 7. Screens (Phase 1 behaviour)
- **Quick Add (Home):** contents are a Today total chip, privacy toggle, big amount, Debit/Credit/Transfer, categories, Date · Account · Note, For selector, keypad, Save. Credit mode hides For and shows the "Received back" chip. Transfer mode replaces categories with a From → To account picker. On Save: validation → haptic → amount "flies" to History → "Saved · Undo" toast. **The layout must be your own original design.** Propose 3 distinct directions first and let me pick.
- **History:** search, filters (kind, For, category, account, person), period chips (Today / Week / Month / All / Custom), summary card (My Spending · Non-Personal · Received), day groups with totals. Each row shows icon, category, note, For tag, amount, account and time. Tap to edit; swipe to delete with Undo.
- **Dues:** "I'll receive ₹X · I owe ₹Y". Sections: People (net balance each) and Company Claims (pending total, list, Mark Claimed). Person detail shows all their entries and Record Payment.
- **Insights:** charts per Section 1.N.
- **Profile:** photo, name, account cards with balances (tap → that account's history), total balance, Settings link.
- **Settings:** Accounts · Categories (Debit/Credit tabs, drag to reorder, sub-categories) · People & Companies · Privacy mode · Backup & Restore · Budgets/Recurring toggles (OFF) · About.

## 8. Design tokens (starting point; keep all of them in one Theme file, nothing hard-coded)
- **Colours:** background #000000 · surface #1C1C1E · elevated #2C2C2E · text white / secondary #8E8E93 · blue #0A84FF · cream #F2E8D5 · orange #FF9F0A · green #30D158 (credit) · red #FF453A (delete).
- **Fonts:** SF Pro Rounded for amounts, SF Pro for everything else.
- **Shape and motion:** corner radii 14/20/28 · springs (response 0.35, damping 0.8) · amount digits roll, chips scale.

## 9. Milestones (stop after each one for my feedback)

| # | Milestone | Done when |
|---|---|---|
| M0 | Repo, Xcode project, Core package, Theme, 5 empty tabs, app icon, CI | App runs on my phone, CI is green |
| M1 | Core: Money, Calculator, Ledger, Validation | All tests green (also on Linux) |
| M2 | SwiftData models, Store, seed data | Data tests pass |
| M3 | Settings: Accounts, Categories, People | Manual check |
| M4 | Quick Add: keypad, kinds, chips, For selector, save, animations | UI tests pass (incl. For resets to Me) |
| M5 | History: list, filters, search, edit, delete + undo | UI tests pass |
| M6 | Dues (company claims) + Profile + privacy mode | UI tests pass |
| M7 | Backup: auto + manual + restore | Export → import round-trip test passes |
| M8 | Polish: animations, haptics, empty states, bug bash | Full manual checklist |

Before M1, design each UI screen one at a time, in this order: Quick Add → History → Dues → Profile → Settings. Wait for my feedback after each screen.

**Communication:** reply in Hinglish (technical terms in English, explanations in Hindi), short and direct.
