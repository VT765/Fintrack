# Fintrack — Requirement Questionnaire

**Kaise bharna hai:** Har sawaal ke aage apna option likho (jaise `A1: b`) ya free text. Multiple options allowed jahan **[multi]** likha hai. Jo samajh na aaye, `skip` likh do — hum discuss kar lenge.

---

## A. Goal & Users

**A1.** App kiske liye hai?
- a) Sirf mere personal use ke liye
- b) Mere + family/friends ke liye (private)
- c) App Store / Play Store pe public launch

**A2.** Abhi aap expenses kaise track karte ho? (Excel, Splitwise, notes, koi app, kuch nahi)

**A3.** Current tarike mein sabse badi problem kya hai? (Top 3)

**A4.** Ek line mein — Fintrack ka sabse important kaam kya hona chahiye?

**A5.** Roughly mahine mein kitni transactions hoti hain? (a) <50 (b) 50–200 (c) 200+

---

## B. Platform & Tech

**B1.** Platform: **[multi]**
- a) iPhone
- b) Android
- c) Web (browser)
- d) iPad / Mac

**B2.** Pehle kaunsa platform launch ho?

**B3.** Tech preference hai? (a) Native SwiftUI (b) Flutter (c) React Native (d) Koi bhi — aap suggest karo

**B4.** Data kahan rahe?
- a) Sirf phone pe (offline, no account)
- b) Cloud sync (multiple devices + groups ke liye zaroori)
- c) Dono — offline-first + cloud sync

**B5.** Backend preference? (a) Supabase (b) Firebase (c) Apna server (d) Aap suggest karo

**B6.** Offline mein entry possible honi chahiye? (Yes / No)

---

## C. Onboarding & Login

**C1.** Login method: **[multi]**
- a) Google
- b) Apple
- c) Phone OTP
- d) Email + password
- e) Bina login ke use (guest mode)

**C2.** Onboarding mein kya kya setup karwana hai? **[multi]**
- a) Currency
- b) Pehla account/wallet
- c) Monthly budget
- d) Categories choose karna
- e) Kuch nahi — seedha app

**C3.** Profile mein kya info chahiye? (Naam, photo, UPI ID, phone…)

---

## D. Accounts / Wallets

**D1.** Kaunse account types chahiye? **[multi]**
- a) Cash
- b) Bank account
- c) Credit card
- d) Debit card
- e) UPI / Wallet (Paytm etc.)
- f) Investment / Savings
- g) Loan / EMI

**D2.** Har account ka balance track karna hai? (Yes / No)

**D3.** Accounts ke beech transfer (Bank → Cash) record karna hai? (Yes / No)

**D4.** Credit card ke liye: bill date, due date, limit track karna hai? (Yes / No)

**D5.** Account track karna optional ho ya har transaction mein compulsory?

---

## E. Transaction Entry (Quick Add)

**E1.** Ek expense add karne mein ideal kitne taps? (a) 2–3 (b) 4–5 (c) farak nahi padta

**E2.** Add screen pe compulsory fields kaunse hon? **[multi]**
- a) Amount
- b) Category
- c) Type (Personal / Non-Personal / Group)
- d) Account
- e) Date
- f) Note

**E3.** Optional fields: **[multi]**
- a) Note / description
- b) Receipt photo
- c) Tags
- d) Location
- e) Payee / merchant naam
- f) Payment method

**E4.** Quick entry ke shortcuts: **[multi]**
- a) Home screen widget
- b) Siri / Google Assistant shortcut
- c) Notification se quick add
- d) Apple Watch
- e) Calculator-style keypad (amount mein `120+80` likh sako)

**E5.** Default category/account last-used wala ho, ya time/location ke hisaab se smart suggest kare?

**E6.** Purani date ki entry, edit, delete, duplicate — sab chahiye? (Yes / No / kuch specify karo)

**E7.** Ek transaction ko multiple categories mein split karna hai? (Jaise ek bill mein ₹500 grocery + ₹200 household) (Yes / No)

---

## F. Categories & Tags

**F1.** Default categories ki list aap doge ya hum common Indian list banayein? (Food, Travel, Rent, Fuel, Shopping, Bills, Medical, Entertainment…)

**F2.** Sub-categories chahiye? (Food → Swiggy, Groceries, Restaurant) (Yes / No)

**F3.** Custom category banana, icon/color choose karna? (Yes / No)

**F4.** Tags chahiye? (Jaise `#goa-trip`, `#diwali`) (Yes / No)

**F5.** Personal aur Non-Personal ki categories alag-alag hon ya same?

---

## G. Personal vs Non-Personal

**G1.** "Non-Personal" ka matlab aapke liye: **[multi]**
- a) Office / business expense
- b) Reimbursable (company wapas degi)
- c) Family / ghar ke kharche
- d) Kisi aur ki taraf se kiya gaya kharcha
- e) Kuch aur: ______

**G2.** Kya "Family / Household" alag type chahiye?

**G3.** Kya aapko multiple "Books" / "Spaces" chahiye? (Jaise Personal, Office, Home, Side Business — har ek ka alag hisaab)

**G4.** Dashboard pe Personal aur Non-Personal ka total alag dikhe ya combined?

**G5.** Non-Personal expense ko "Personal" mein convert/move kar sako? (Yes / No)

---

## H. Reimbursements (Office claims)

**H1.** Reimbursement track karna hai? (Yes / No — No ho to section skip)

**H2.** Status stages: **[multi]**
- a) Pending
- b) Submitted / Claimed
- c) Approved
- d) Received
- e) Rejected

**H3.** Multiple companies / clients ke liye alag tracking?

**H4.** Claim report export chahiye? (a) PDF with receipts (b) Excel/CSV (c) Dono

**H5.** Reimbursement mil gaya to income mein count ho ya bas expense cancel ho?

**H6.** Pending claims ka reminder chahiye? (Yes / No)

---

## I. Groups & Friends

**I1.** Group expense kis type ke liye mostly? **[multi]**
- a) Trips
- b) Flatmates / rent sharing
- c) Dinners / outings
- d) Office team
- e) Family

**I2.** Dost bhi app use karenge?
- a) Haan — sab ka account ho, sab entry karein, real-time sync
- b) Nahi — sirf main hisaab rakhunga (dost bas share link / summary dekhein)
- c) Dono support ho (jo app pe nahi hai unke liye "ghost member")

**I3.** Bina group ke 1-on-1 dost ke saath expense? (Jaise "Rahul ne mere ₹300 diye") (Yes / No)

**I4.** Group members ko invite kaise karein? **[multi]**
- a) Invite link
- b) Phone contacts se
- c) QR code
- d) Username / email

**I5.** Group mein kaun edit/delete kar sake? (a) Sab (b) Sirf jisne add kiya (c) Group admin

**I6.** Group activity feed / comments chahiye? (Yes / No)

**I7.** Group archive / close karna (trip khatam hone ke baad)? (Yes / No)

**I8.** Group ka total budget set karna? (Jaise Goa trip budget ₹50,000) (Yes / No)

---

## J. Splitting & Settle Up

**J1.** Split types: **[multi]**
- a) Equal
- b) Exact amounts
- c) Percentage
- d) Shares (2:1:1)
- e) Item-wise (bill ke items alag-alag logon ko)

**J2.** Ek expense mein multiple payers? (A ne ₹1000 aur B ne ₹500 diye) (Yes / No)

**J3.** Debt simplify karna? (A→B→C ki jagah direct A→C) (Yes / No / Group setting mein option)

**J4.** Settle up ka tarika: **[multi]**
- a) Sirf "Paid" mark karna
- b) UPI deep link se seedha pay (GPay/PhonePe)
- c) Partial settlement
- d) Cash settlement record

**J5.** Group expense aapke personal expense mein kaise dikhe?
- a) Sirf aapka share (jaise ₹2000 bill, aapka share ₹500)
- b) Poora amount jo aapne pay kiya
- c) Setting se choose karo

**J6.** Payment reminder dost ko bhejna? (a) In-app notification (b) WhatsApp message share (c) Dono (d) Nahi

---

## K. Income

**K1.** Income track karna hai? (Yes / No)

**K2.** Income sources: **[multi]** Salary, Freelance, Business, Rent, Interest, Refund, Gift, Other

**K3.** Net savings (Income – Expense) dashboard pe chahiye? (Yes / No)

---

## L. Budgets

**L1.** Budget type: **[multi]**
- a) Overall monthly budget
- b) Category-wise
- c) Weekly
- d) Custom period (trip ke liye)
- e) Personal / Non-Personal alag

**L2.** Bacha hua budget next month mein carry forward ho? (Yes / No)

**L3.** Alerts kab? (a) 50% (b) 80% (c) 100% (d) Custom

**L4.** "Aaj kitna kharch kar sakte ho" (daily safe-to-spend) dikhana? (Yes / No)

---

## M. Recurring & Subscriptions

**M1.** Recurring entries chahiye? (Rent, EMI, SIP, Netflix, Gym) (Yes / No)

**M2.** Auto-add ho ya pehle confirm puchhe?

**M3.** Frequency: Daily / Weekly / Monthly / Yearly / Custom

**M4.** Alag "Subscriptions" page chahiye jahan sab subscriptions + total monthly cost dikhe? (Yes / No)

**M5.** Bill due date reminders? (Yes / No)

---

## N. Reports & Analytics

**N1.** Kaunse reports chahiye? **[multi]**
- a) Category-wise pie / donut chart
- b) Month-wise trend (bar/line)
- c) Daily spending calendar / heatmap
- d) Personal vs Non-Personal comparison
- e) Account-wise breakdown
- f) Top merchants / payees
- g) Income vs Expense
- h) Year summary ("Wrapped" style)

**N2.** Time filters: Week / Month / Quarter / Year / Custom range

**N3.** Pichhle mahine se comparison (“Is mahine Food pe 20% zyada”)? (Yes / No)

**N4.** Export format: (a) CSV (b) Excel (c) PDF (d) Google Sheets sync

**N5.** Insights / smart tips chahiye? (Yes / No)

---

## O. Notifications

**O1.** Kaunse notifications chahiye? **[multi]**
- a) Daily reminder — "Aaj ke kharche add karo"
- b) Budget alerts
- c) Bill / EMI due
- d) Group mein naya expense
- e) Settle up reminder
- f) Weekly / monthly summary
- g) Reimbursement pending

**O2.** Daily reminder ka time? ______

---

## P. Automation (Auto-entry)

**P1.** Inmein se kya chahiye? **[multi]**
- a) Bank SMS se auto-detect (sirf Android pe possible)
- b) Receipt photo se OCR (amount, date, merchant auto-fill)
- c) Bank statement import (PDF / CSV)
- d) Email se bills / receipts read karna
- e) UPI app notifications read karna (Android)
- f) Kuch nahi — manual hi theek hai

**P2.** Auto-categorization (Swiggy → Food automatic)? (Yes / No)

**P3.** AI features chahiye? **[multi]**
- a) Natural language entry ("200 chai Rahul ke saath split")
- b) Voice se entry
- c) Spending ke baare mein sawaal pooch sako ("Is mahine travel pe kitna gaya?")
- d) Nahi chahiye

---

## Q. Currency

**Q1.** Default currency INR? (Yes / Other: ____)

**Q2.** Multi-currency chahiye (foreign trips)? (Yes / No)

**Q3.** Exchange rate automatic ho ya manual daalein?

---

## R. Security & Privacy

**R1.** App lock: (a) Face ID / Fingerprint (b) PIN (c) Dono (d) Nahi

**R2.** Amounts hide karne ka option (privacy mode — public mein khole to ₹•••)? (Yes / No)

**R3.** Data encryption / sensitive data ko lekar koi specific concern?

---

## S. Backup, Sync & Data

**S1.** Backup: (a) Auto cloud (b) iCloud / Google Drive (c) Manual export (d) Sab

**S2.** Multiple devices pe same account? (Yes / No)

**S3.** Purana data import karna hai? (Kahan se — Excel, Splitwise, koi app?)

**S4.** Account delete karne pe sab data delete + export option? (Yes / No)

---

## T. Design & UI

**T1.** Theme: (a) Light (b) Dark (c) Dono + system ke hisaab se

**T2.** Design style: (a) Minimal / clean (b) Colorful / playful (c) Premium / dark (d) Tappy jaisa

**T3.** Koi brand color pasand hai?

**T4.** Navigation: (a) Bottom tab bar (b) Side menu (c) Aap suggest karo

**T5.** Bottom tabs mein kaunse 4–5 sections hon? (Home, Transactions, Groups, Reports, Settings…)

**T6.** Animations / haptics / sound effects (entry add karne pe)? (Yes / No)

**T7.** Language: (a) English (b) Hindi (c) Dono

**T8.** Home screen pe sabse upar kya dikhe? (Total spend / Balance / Budget left / Owe-Owed)

---

## U. Monetization (sirf agar public launch hai)

**U1.** (a) Free (b) Freemium — premium features paid (c) One-time purchase (d) Subscription

**U2.** Ads? (Yes / No)

**U3.** Kaunse features premium ho sakte hain?

---

## V. Reference — Tappy

**V1.** Tappy ke kaunse features sabse zyada pasand hain? (Top 3–5)

**V2.** Tappy mein kya missing hai ya kya pasand nahi?

**V3.** Koi aur app jiska koi feature chahiye? (Splitwise, Walnut, Money Manager, YNAB, Axio…) — kaunsa feature?

**V4.** Koi screenshots / design references hain to share karo.

---

## W. Priority & Timeline

**W1.** Inko priority order mein lagao (1 = sabse pehle):
- ___ Personal expense tracking
- ___ Non-Personal / Reimbursements
- ___ Group / Friends split
- ___ Budgets
- ___ Reports
- ___ Recurring / Subscriptions
- ___ Automation (SMS / OCR)

**W2.** MVP (pehla version) kab tak chahiye?

**W3.** Aap khud code karoge / seekhoge, ya poora main banaun?

**W4.** Koi budget (hosting, Apple Developer account ₹8,000/yr etc.) ka limit?

**W5.** Kuch aur jo upar cover nahi hua? ______
