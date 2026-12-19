# Fintrack — Requirement Spec v0.2

> **v0.2 decisions (locked):** Split mein My Spending = sirf mera share · Company claim pe received amount Bank/Cash mein credit · For har save ke baad Me pe reset · Tabs final · Backup free tarike se (iCloud Drive folder) · Insights list final

> Questionnaire ke answers + Tappy screenshots se bana. Abhi **sirf planning** — build baad mein.

---

## 1. Product Summary

| | |
|---|---|
| **User** | Sirf Varun (personal use). Future mein public launch possible |
| **Platform** | iPhone only — Swift + SwiftUI |
| **Data** | Offline-first, on-device (SwiftData). iCloud backup |
| **Login** | Nahi. No server, no account |
| **Currency** | INR only |
| **Theme** | Dark only — Tappy jaisa premium, minimal |
| **Price** | Free, no ads |
| **Core promise** | Har type ka kharcha record ho, aur **har baar sahi amount** dikhe |

**Expy se kya seekhna hai (pain points):**
1. "Spent for Others" feature weak tha
2. **"Me" galti se selected reh jata tha** jab kharcha kisi aur ka tha → Fintrack mein ye problem design se hi khatam karni hai (Section 4.2)

---

## 2. Core Concept — "Kiske liye?" (For Whom)

Har **Debit** entry ka ek **For** hoga. Isi se sahi hisaab banega:

| For | Example | Mera kharcha? | Wapas milega? |
|---|---|---|---|
| **Me** | Haircut, chai | ✅ Poora | ❌ |
| **Family / Person** | Mummy ki dawai, bhai ka recharge | ❌ (Non-Personal) | ❌ |
| **Company** | Office ka saman (Shree Earthtech) | ❌ (Non-Personal) | ✅ Claim balance mein |
| **Lent** | Rahul ko ₹500 udhaar | ❌ | ✅ Person se |
| **Split** | Dinner ₹2000, 4 log | ✅ Sirf mera share (₹500) | ✅ Baaki ₹1500 members se (Dues) |

> Account se poora ₹2000 katega; "My Spending" mein ₹500; ₹1500 Dues mein. ✅ Locked

**Credit** side:
- **Income**: Salary, Freelance, Business, Rent, Interest, Refund, Gift, Other
- **Received back**: Dost ne paisa lautaya, Company ne claim diya → ye income **nahi** hai, sirf pending balance kam hoga

**Transfer**: Bank → Cash, Bank → UPI wallet (na expense, na income)

**Manual dues (I3):** "Mujhe X ko ₹Y dene hain" bhi record kar sakte ho.

---

## 3. Accounts

- Types: **Cash, Bank, UPI Wallet**
- Bank naam ki list dropdown se (HDFC, SBI, ICICI…) + custom naam
- User khud opening balance set karega, aur baad mein edit bhi kar sakta hai
- Balance hamesha calculate hoga: `Opening + Credits − Debits ± Transfers`
- Har transaction mein account **compulsory** hoga
- Default account wahi hoga jo last time use hua tha

---

## 4. Screens

### Bottom tabs (proposal)
`History` · `Home (Add)` · `Dues` · `Insights` · `Profile`

> **Dues** naya tab hai. Ye Tappy mein nahi hai, aur aapki V2 complaint (group / non-personal) yahi solve karega.

### 4.1 Home — Quick Add (Tappy jaisa)
- Upar: "Today ₹543" chip, aur privacy toggle (amount hide 👁)
- Bada amount display + **calculator keypad** (`+ − × ÷ %`, `00`, AC, ⌫)
- `Debit / Credit / Transfer` segmented control
- Category chips horizontal scroll mein (Debit aur Credit ki categories alag)
  - Sub-category: optional. Category pe long-press ya dobara tap karne pe khulegi
- Chips: `Date` · `Account` · `+ Note`
- **For** selector (Section 4.2)
- `Save` (haptic + animation)

### 4.2 "For" selector — Expy wali galti ka fix
Tappy ke `Me | Others` ki jagah:
- Row: `Me · Person · Company · Lent · Split`
- Selected option ka **alag color** hoga (Me = white, Person = cream, Company = blue, Lent/Split = orange), taaki galti turant dikh jaye
- Save button pe bhi likha hoga, jaise **"Save · For Mom"** ya **"Save · Split 4"**
- Rule: har Save ke baad **For** wapas **Me** pe reset ho jayega. Category/Account last-used rahenge, lekin For kabhi sticky nahi rahega ✅ Locked
- Person / Split choose karne pe bottom sheet khulega: person pick karo, phir split Equal / Custom

### 4.3 History
- Filters: Today / This Week / This Month / All + Custom range
- Summary card: **My Spending** · **Non-Personal** · **Received**
- Date-wise groups, saath mein us din ka total
- Row: category icon, title, note, tag (person ka naam / Company / Split), amount, account aur time
- Search + filter (For, category, account)
- Swipe se edit / delete

### 4.4 Dues (naya)
- Top: **Mujhe milna hai ₹X** · **Mujhe dena hai ₹Y**
- Sections:
  - **People**: har person ka net balance (lent + splits − received)
  - **Company Claims**: total pending + list. **"Mark Claimed"** dabane pe sheet khulegi:
    - **Received amount** (default = pending total, edit kar sakte ho)
    - **Kis account mein aaya**: Bank / Cash / UPI picker
    - Save → account mein credit (income nahi, sirf repayment), pending balance kam / 0
    - Claimed history kuch weeks tak dikhegi
- Person detail: saari entries + **"Record Payment"** (full ya partial)

### 4.5 Insights
- Category donut chart
- Month-wise trend
- Personal vs Non-Personal comparison
- Income vs Expense
- Time filter: Week / Month / Quarter / Year / Custom ✅ Locked

### 4.6 Profile / Settings
- Naam, photo, accounts list aur balances, account count
- Categories manage (Debit aur Credit alag, sub-categories)
- People list
- Toggles: **Budgets (OFF)** · **Recurring (OFF)** · **Privacy mode**
- Backup: iCloud Drive folder mein auto backup + manual export / restore (free Apple ID pe chalta hai, CloudKit nahi)
- Export: PDF, Excel/CSV · Google Sheets sync
- Pending review (SMS se aayi entries)

---

## 5. Automation

### 5.1 Bank SMS → Fintrack (iOS Shortcuts)
- iOS Shortcuts mein **Message automation** banegi: jab message mein "HDFC", "debited" ya "sent" jaisa text ho, tab shortcut chalega
- Shortcut message ka text Fintrack ke **App Intent** ko bhejega
- Fintrack amount, account aur merchant parse karega aur entry **Review Inbox** mein daal dega (bell icon). Aap confirm ya edit karke save karoge
- Expy ka parsing code reference ke liye use hoga

### 5.2 Back Tap
Back Tap → Shortcut → Fintrack ki Quick Add screen seedha khul jayegi.

### 5.3 Siri
"Hey Siri, Fintrack mein 200 add karo" → App Intent.

### 5.4 AI entry (advanced)
- Natural language input: "2000 dinner Rahul Amit ke saath split" → form auto-fill ho jayega
- Sawaal pooch sakte ho: "Is mahine travel pe kitna gaya?"
- **Free option**: Apple ka on-device model (Foundation Models, iOS 26+). Iske liye Apple Intelligence wala iPhone chahiye. Offline chalega aur ₹0 lagega

### 5.5 Statement import
Bank statement (CSV / PDF) → preview → duplicates check → import.

---

## 6. Export & Sync
- **PDF / Excel** download (date range choose kar sakte ho)
- **Google Sheets auto-sync** (jab internet ho, monthly data). Bina app login ke possible hai: aap apni sheet mein ek Google Apps Script deploy karoge, aur Fintrack us URL pe data bhejega

---

## 7. Engineering Principles ("No bugs, strong calculations")
- Paisa hamesha `Decimal` mein, kabhi `Double` nahi (rounding errors nahi aayenge)
- Saare balances **ledger se calculate** honge, kahin store nahi honge. Isse mismatch ho hi nahi sakta
- Har calculation ke liye unit tests (splits, dues, balances, transfers)
- Delete / edit karne pe saare dependent balances apne aap theek ho jayenge
- Animations: SwiftUI springs + haptics

---

## 8. Expy se kya lena hai (code review)

Expy already kaafi mature hai (~20k lines, SwiftUI + SwiftData, tests). Fintrack mein:

**Naya banega (yahin bugs ki jad hai):**
- **Data model**: Expy mein entry ka type alag-alag flags se banta hai (`forOthers`, `settlement`, aur "borrowed" ke liye category ID). Ye combinations galat ho sakte hain. Fintrack mein ek clear `For` enum hoga (`me / person / company / lent / split`) aur split ki shares usi entry ke andar rahengi.
- **Split storage**: Expy split ko 2 alag entries mein todta hai (mera part + unka part). Fintrack mein ek hi entry hogi, isliye edit/delete pe ek half kabhi orphan nahi hogi.
- **Company**: Expy mein ye UserDefaults ka ek mark hai. Fintrack mein ye proper `Person.kind = company` hoga.
- **Me/Others toggle → For selector** (Section 4.2)

**Reuse / reference (proven logic + tests):**
- Bank SMS/email parser, account matcher, Review Inbox
- Statement parser (CSV/XLSX), XLSX writer, CSV export
- iCloud Drive folder backup (`CloudBackup`, free Apple ID pe chalta hai)
- Calculator keypad, amount input rules, haptics
- App Intents (Log Transaction, Add from Bank Message), category predictor
- Paise mein amount store karna (Int). Isse Decimal jaisa hi exact result milta hai

---

## 9. Phases

| Phase | Scope |
|---|---|
| **1 — MVP** | Accounts, Quick Add (Debit/Credit/Transfer), Categories, For = Me/Person/Company, History, iCloud backup, Privacy mode |
| **2** | Lent + Split + Dues tab + Record Payment |
| **3** | Insights + PDF/Excel export + Google Sheets sync |
| **4** | SMS Shortcut + Review Inbox, Back Tap, Siri, Statement import |
| **5** | AI entry + AI Q&A |
| **Later** | Budgets, Recurring (toggles abhi OFF rahenge), public launch |
