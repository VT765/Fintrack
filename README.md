# Fintrack

A personal expense tracker for iPhone: personal, non-personal (family, company claims) and friends' expenses, with numbers that are always right.

Native SwiftUI · rupees only · all data stays on the device (no server, no account) · dark only · free.

## Status

**Phase 1 · M0: project setup.** The app opens on five tabs (History · Home · Dues · Insights · Profile) with placeholder screens. Next: **M1**, the core engine (money, calculator, ledger, validation).

## Layout

```
FintrackCore/      Swift package: every calculation lives here. No UI, no SwiftData.
  Sources/FintrackCore/Money/   Paise (exact money), Indian ₹ formatting
  Tests/                        Swift Testing; runs on macOS and Linux
Fintrack/          The iOS app (Xcode synchronized folder: new files are picked up automatically)
  App/             Entry point, tabs
  DesignSystem/    Theme tokens (colours, spacing, radius, motion), typography
  Features/        QuickAdd, History, Dues, Insights, Profile
FintrackTests/     App unit tests
FintrackUITests/   UI tests
Tools/             make_app_icon.py (regenerates the icon; needs Pillow)
```

## Rules

- Money is `Paise` (whole paise as `Int`), never `Double`.
- Screens never do arithmetic: every total comes from `FintrackCore`.
- Colours, sizes and motion come from `Theme`; nothing hard-coded in screens.
- No third-party dependencies.

## Run it

**Needs:** Xcode 16 or later, iOS 18+.

1. Open `Fintrack.xcodeproj`.
2. Target **Fintrack** → **Signing & Capabilities** → pick your **Team**. If the bundle ID `com.varunthacker.fintrack` is taken, change it.
3. Pick your iPhone or a simulator and press **⌘R**. **⌘U** runs the tests.

On a phone: **Settings → Privacy & Security → Developer Mode** on. With a free Apple ID the app runs for 7 days, then needs reinstalling from Xcode (data is kept).

Core tests without Xcode:

```bash
cd FintrackCore && swift test
```

CI (`.github/workflows/ci.yml`) runs the core tests on Linux and builds the app + unit tests on a macOS simulator for every push.
