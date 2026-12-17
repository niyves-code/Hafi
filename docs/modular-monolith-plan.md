# Hafi modular monolith plan

**Status: phases 0 and 1 done on `refactor/modular-monolith`, rebased onto `develop` after AI matching features 1–6 merged (`32419df`). Phase 2 is next.** This plan restructures the shared Swift code into enforced modules inside the same two apps. It changes no behaviour, screen, price or stored record. No backend, merge or release build is part of this work. All source paths below are relative to `Native/`.

## Why

The apps already ship as one monolith per platform, and `Shared/` files are named by business area. The areas are not modules yet:

- Every file compiles into one Swift module (`-module-name Hafi` on Android, the app target on iOS). Nothing stops one area from calling or mutating another.
- One `Market` value holds all data. Eleven files take `inout Market` and write to areas they do not own. `AccountService` rewrites reviews on purchase records. `ChatService` writes quotes into another member's `Desk.orders`. `WalletService` writes `payment.commissionRate` onto trades.
- A type-name dependency scan finds about 30 pairs of files that depend on each other (31 on `develop` at `1a63d65`, and 32 after the AI matching merge, with `Tools/deps.py`). Examples are Orders ↔ Matching, Orders ↔ Payments, Orders ↔ Wallet, Invoices ↔ Chat and Marketplace ↔ almost every service.
- Services change `m.current` to act as another user, for example in `InvoiceService.paidOrder` and `OrderService.reverse`. The acting user is a hidden parameter.
- Screen state lives in shared business code: `Desk.blocks` and its French/English text in `Shared/Hafi.swift`, plus `Shared/OrderFlow.swift` and `Shared/WalletFlow.swift`.
- Participants are positions in `Market.members`. There are 151 `members[…]` lookups, including 49 in `SeedData.swift`.

The README already plans to move orders, payments, stock, invoices and chat to a backend. Clear modules with their own data and contracts make each of those moves one module at a time.

## Goal

A modular monolith in one Swift package, built into the same iOS app and the same Android `libhafi.so`:

1. Each module owns its state. Only that module's code mutates it.
2. Modules expose a small public API. Everything else is `internal`.
3. Dependencies point one way. The package manifest declares them and the compiler rejects undeclared imports and cycles.
4. Cross-module writes go through commands or synchronous in-process events, coordinated by one application module.
5. The acting member is an explicit parameter. Participants use typed IDs.
6. Screen state lives outside the business modules.

### What stays the same

- **One state value and atomic commits.** `OrderService.reconcile` already relies on copying the whole `Market`, changing the copy and committing only on success. The composite state stays a single Codable value type. Every command runs inside one transaction, and event handlers run synchronously inside the same transaction. No asynchronous messaging is introduced.
- **The Android bridge contract.** `hafi(state, action, index, field)` keeps its JSON-in, JSON-out shape.
- **Stored data.** Saved data keeps decoding through phase 5. Phase 6 adds an explicit, tested migration.

## Target modules

| Module | Owns | Takes from today's files | May depend on |
| --- | --- | --- | --- |
| `HafiKernel` | Typed IDs (`MemberID`, `ShopRef`, `ListingID`, `OrderID`), `Days`, clock, BIF money formatting, `TaxConfig` math, `Attachment`, the `t(fr,en)` helper, the event protocol | Parts of `Marketplace.swift`, `AIService.swift` and `Hafi.swift`; all of `TaxConfig.swift` | Foundation only |
| `Identity` | Accounts, credentials, names, account lifecycle, blocks and reports, profile settings | `AccountService.swift` (without `MediaService`), `ProfileConfig.swift`, identity fields of `Member` | Kernel |
| `Catalog` | Shop profiles and branches, listings, service duration rates, working days, booking calendar, **inventory with reservations**, saved shops | `ShopService.swift`, `ShopForm.swift`, `DurationPricing.swift`, `Listing` and `Provider` from `Marketplace.swift`, `Market.reserved`, `MatchingService.available`, `WalletService.Shop` branch list | Kernel, Identity |
| `Reviews` | Reviews keyed by order ID, owner replies, reports, star aggregates | `Reviews.swift`, review fields of `RankingConfig.swift`, `Record.review` | Kernel, Identity |
| `Requests` | Ask drafts, requests, quotes, AI interpretation, Nearby feed | `AIProvider.swift`, `AIService.swift`, `Quote` and `Request` from `Hafi.swift`, request data from `Desk`, `Nearby` and `NearbyFilters` | Kernel, Identity |
| `Matching` | Eligibility and ranking (holds no stored state) | `MatchingService.swift`, ranking fields of `RankingConfig.swift` | Kernel, Identity, Catalog, Reviews. It reads sales counts through an `OrderStats` protocol it declares. |
| `Ordering` | Cart, trades, stages, delivery and riders, payments and escrow, completed purchase history | `OrderService.swift`, `PaymentService.swift`, order fields of `OrderConfig.swift`, `Record` | Kernel, Identity, Catalog. It declares `ReceiptIssuer` and `CommissionPolicy` protocols. |
| `Billing` | Billing profiles, documents, numbering, payments on documents, PDFs, QR codes, tax reports | `InvoiceService.swift`, `DocumentPDF.swift`, `Summary` and `Market.report` | Kernel. It takes a `BillRequest` input, not a `Trade`. |
| `Wallet` | Commission ledger, balances, statements, transfers | `WalletService.swift` (minus the branch list), commission fields of `OrderConfig.swift` | Kernel. It takes `WalletPosting` inputs, not trades. |
| `Messaging` | Threads, messages, read state, attachments in chat | `ChatService.swift`, `ChatMessage`, `Room`; messages now stored in `Quote.messages` | Kernel, Identity |
| `Notifications` | In-app notices and device alert requests | `NotificationService.swift` | Kernel |
| `HafiMarketplace` | The composite `Market` state, transactions, event wiring, cross-module workflows, persistence codec and migration, media file inventory | The rest of `Marketplace.swift`, `MediaService` | All business modules |
| `HafiDemo` | Fictional seeds and the local demo login | `SeedData.swift`, generated `LocalDemo.swift` | HafiMarketplace |
| `HafiPresentation` | Screen state shared by both clients | `Block`, the screen parts of `Desk`, `OrderFlow.swift`, `WalletFlow.swift`, the `Screen` and `ReturnPoint` types from `Android/Bridge.swift` | HafiMarketplace |

The iOS app depends on `HafiPresentation`, `HafiMarketplace` and `HafiDemo`. The Android library target holds `Android/Bridge.swift` and `Android/bridge.c` and depends on the same three. Neither client imports a business module directly.

### Dependency rules

```
HafiKernel
  ├─ Identity ─┬─ Catalog ─┬─ Ordering
  │            │           └─ Matching ◄── Reviews
  │            ├─ Reviews
  │            ├─ Requests
  │            └─ Messaging
  ├─ Billing
  ├─ Wallet
  └─ Notifications
HafiMarketplace ◄── every module above
HafiDemo, HafiPresentation ◄── HafiMarketplace
```

- A module never imports `HafiMarketplace`, `HafiPresentation` or another module's internals.
- When a lower module needs a higher one, the lower module declares a protocol and `HafiMarketplace` supplies the implementation. Examples: `Ordering.ReceiptIssuer` (implemented with Billing), `Ordering.CommissionPolicy` (implemented with Wallet) and `Matching.OrderStats` (implemented with Ordering).
- Each module has one `<Module>API.swift` that lists its public types, commands, queries and events. Its state type is `public` for encoding. Its stored properties are `internal` or `public private(set)`.

### Workflows that cross modules

These move into `HafiMarketplace`. Each runs inside one transaction.

| Workflow | Today | Target |
| --- | --- | --- |
| Pay for an order | `OrderService.paid` calls `InvoiceService.paidOrder`, which switches `m.current` to the seller, then adjusts stock | Ordering asks its `ReceiptIssuer` for a document ID. Ordering asks Catalog to take stock. It emits `OrderPaid`. |
| Complete an order | `OrderService.complete` calls `PaymentService.release`, `WalletService.record`, `closeChat` and inserts a `Record` | Ordering releases escrow and stores the purchase. It emits `OrderCompleted`. Handlers post to the wallet, close the request and send notices. |
| Reverse an order | `OrderService.reverse` calls the wallet, payments and `InvoiceService.credit` after switching `m.current` | Ordering emits `OrderReversed`. Handlers reverse the wallet, issue the credit note with the seller as explicit actor, restore stock through Catalog and mark the request closed. |
| Accept a quote | `ChatService.accept` and `InvoiceService.accepted` reach into requests, orders and documents | `AcceptQuote` validates the quote in Requests, creates the trade in Ordering and links the thread in Messaging. |
| Commission reminder | `WalletService` calls `NotificationService.commissionReminder` directly | Wallet emits `CommissionThresholdCrossed`. Notifications handles it. |
| Delete an account | `AccountService` edits trades, records, notices and the basket | Identity emits `AccountErased`. Each module removes or anonymises its own data. `HafiMarketplace` collects the media files to delete. |

Events are plain values. Handlers are registered in `HafiMarketplace` in a fixed order and run synchronously. If a handler fails, the whole transaction is discarded, as `reconcile` does today.

## Before you start

**Do this after the AI matching work is merged.** Features 3–6 in `docs/ai-matching-plan.md` edit `Marketplace.swift`, `OrderService.swift`, `MatchingService.swift`, `ChatService.swift` and `SeedData.swift`. Running both at once would cause constant conflicts. Phase 0 only adds files, so it can start earlier.

Work on `refactor/modular-monolith`, branched from `develop`. Make each phase one commit, or a short series of commits, each passing every check below. Use `git mv` so file history follows the code. Rebase onto `develop` after the AI matching merge, then re-record the dependency baseline with `--update` and the snapshot with `--record` in a commit of their own, before phase 1 starts.

### Who does each phase

The phase 0 checks make any agent's work cheap to verify: run the checks, then review the diff.

| Phases | Done by | Why |
| --- | --- | --- |
| 1, 3, 4 (4a–4e), 7 | A cheaper agent (Codex CLI or a smaller Claude model) that can run the local builds, with a careful diff review | Mostly moving files, adding `public` and fixing imports |
| 2, 5 (Ordering step), 6 | Claude, with careful review | One subtle mistake here changes money, stock or stored data |
| 5 (other steps) | Either, decided at the time | Depends on how cleanly phase 4 went |

## Phases

### 0. Safety nets and build spike

**Change.** No production code changes.

- **Stored-data fixtures.** Save `market.v1` (iOS) and `market1` (Android) JSON from the current build into `Tests/Fixtures/`: the seeded demo store, a store after a full goods order through refund, a duration booking, an issued invoice with a credit note, wallet settlements and a chat with media. Add a test that decodes each fixture, re-encodes it and compares field by field.
- **Behaviour snapshot.** Add a deterministic scenario test with a fixed clock that runs the seeded store through register, Ask, match, enquiry, quote acceptance, checkout, cash receipt, completion, review, refund, invoice, wallet settlement and account deletion. Normalise random IDs by order of first appearance and save the resulting JSON. Every later phase must produce the same normalised output, unless the phase explicitly migrates stored data.
- **Dependency check.** Check in `Tools/deps.py`, which scans type names across files (ignoring comments and strings), and record the current count in `Tools/deps-baseline`: 31 two-way pairs on `develop` at `1a63d65`, re-recorded as 32 after the AI matching merge (see the implementation log). The count may only go down, and must reach zero in phase 7.
- **Android SwiftPM spike.** In a scratch package, confirm that the extracted toolchain's `swift-build` with `.tools/swift-6.4.3-RELEASE_android.artifactbundle` builds a multi-target package into one stripped arm64 `.so` with `-static-stdlib`, 16 KB page alignment and the C bridge as a C target. Compare its size and launch time with the current library.

**Tests.** All existing suites pass unchanged. The new fixture and scenario tests pass on the current code.

**Exit.** If the spike fails, use the fallback in "Decisions needed" before phase 1.

### 1. Package skeleton and kernel

**Change.** Add `Native/Package.swift` with `HafiKernel` and one temporary target, `HafiLegacy`, which holds every other `Shared/` file. Move the pure kernel types. Add `MemberID` as a wrapper around `Int` that encodes as a plain number, so stored JSON does not change. Link the iOS app to the local package in `iOS/Hafi.xcodeproj/project.pbxproj` and remove the direct `Shared/` file references. Build Android with SwiftPM (or the fallback). Change the shared tests and bridge tests into executable targets that use `@testable import`, and update the commands in the README and in this plan.

**Tests.** Everything from phase 0. Fixture round trip and behaviour snapshot unchanged. Both apps launch with an existing simulator store and an existing emulator store.

**As built.** The iOS app, the Android bridge (`HafiAndroid`) and the test runners reach `HafiLegacy` with `@testable import`, and `HafiLegacy` and `HafiAndroid` are always compiled with `-enable-testing`. The alternative was making every legacy declaration `public`, only to remove most of that again as modules split out. Each module extracted in phases 4–5 gets a real public API, and the `@testable` imports end with `HafiLegacy` in phase 7. `HafiLegacy` re-exports `HafiKernel` until then. The `t(fr,en)` helper stays on `Desk` because it reads the screen's language. The event protocol and the other typed IDs arrive with their first users in phases 2, 5 and 6.

### 2. Explicit actor and typed participants

**Change.** Every command that acts for someone takes `actor: MemberID`. Remove every temporary write to `m.current` inside services (`InvoiceService.paidOrder`, `OrderService.reverse` and others found by search). `Market.current` becomes the signed-in session only, read by the clients and `HafiPresentation`. Replace `Int` participant fields (`buyer`, `seller`, `rider`, `owner`, `sender`, blocked and saved sets) with `MemberID`, still encoded as `Int`.

**Tests.** Snapshot unchanged. New tests: a seller action cannot be performed by the buyer ID, and a failed credit note leaves the session member unchanged.

### 3. Move screen state out of the business code

**Change.** Create `HafiPresentation`. Move `Block`, `Desk.blocks`, `Desk.tabs`, `Desk.askTitle`, the localised screen text, `OrderFlow`, `WalletFlow`, and the `Screen` and `ReturnPoint` types from `Android/Bridge.swift`. Request data stays with the business code for now. Add a `MarketplaceCommands` facade in `HafiLegacy`. Change the iOS views and `Bridge.swift` to call the facade instead of individual services, and remove direct `market.` writes from views (`Ask.swift`, `Commerce.swift`, `Settings.swift`).

**Tests.** Snapshot unchanged. The Android block JSON is identical for every screen in the scenario. All iOS UI tests and Android instrumentation modes pass.

### 4. Pull out the leaf modules

Pull out one module per commit, in this order: the modules with the fewest dependants go first. For each one:

1. Create the target and its `<Module>API.swift`.
2. Move its types and functions.
3. Give it its own state section inside the composite `Market`. Use custom `CodingKeys` that keep today's JSON shape.
4. Replace outside writes with commands or events.
5. Make everything not in the API `internal`.

| Order | Module | Main change |
| --- | --- | --- |
| 4a | Notifications | Notices become event handlers. `WalletService` and `OrderService` stop calling it directly. |
| 4b | Reviews | Reviews are stored by order ID. They still encode inside `Record.review` until phase 6. Matching reads star aggregates through the Reviews API. |
| 4c | Billing | `paidOrder`, `accepted` and `credit` take a `BillRequest` and an explicit seller actor. Ordering's `ReceiptIssuer` is implemented in the legacy target with Billing. |
| 4d | Wallet | `record` and `reverse` take a `WalletPosting`. The checkout commission rate comes from `CommissionPolicy`, so Wallet no longer writes `payment.commissionRate`. Branch names are read from the shop data. |
| 4e | Messaging | Thread messages get a Messaging-owned store keyed by thread ID. They still encode inside `Quote.messages` until phase 6. Blocks are read from Identity. |

**Tests.** After each commit: snapshot unchanged, fixtures round trip, and the dependency count goes down. Each module gets its own contract tests in a new `Tests/<Module>/` folder, covering its public API, its events and that its state cannot be changed from outside.

### 5. Pull out the core modules

Same steps as phase 4, in this order:

1. **Identity.** Accounts, credentials and blocks. Account erasure becomes `AccountErased`, handled by each module.
2. **Catalog.** Listings, shops, branches, duration pricing and inventory. `reserve`, `take`, `release` and `available` move here from `Market.reserved` and `MatchingService.available`. This removes the Ordering ↔ Matching cycle.
3. **Requests.** Ask drafts, requests and quotes leave `Desk`. AI interpretation and Nearby move with them.
4. **Matching.** Reads Catalog, Reviews and `OrderStats`. Holds no stored state.
5. **Ordering.** Trades, cart, payments, delivery and purchase history. It emits `OrderPaid`, `OrderCompleted` and `OrderReversed`.

`HafiLegacy` should then contain only the composite state, workflows and seeds. Rename it `HafiMarketplace` and move seeds to `HafiDemo`.

**Tests.** As in phase 4. The scenario test also checks the order of events for completion and refund.

### 6. Stored data version 2 and string IDs

**Change.** This is the only phase that changes stored data.

- Encode each module's state as its own section.
- Change `MemberID` to a UUID string. Existing members get new IDs from a deterministic legacy map.
- Move reviews and chat messages out of their old embedded locations.
- Write the new keys `market.v2` and `market2`.
- On first launch, migrate from `market.v1`, `market1` or the older `desk` key. Leave the old key untouched so a previous build can still open it.
- Bump the seed version once, so seeds install into the new layout without duplicates.

**Tests.** Every phase 0 fixture migrates and matches the normalised behaviour snapshot. Migration runs only once. A damaged store is left as it is, as `hafi()` does today for unreadable data. Switching account and restoring after migration keep data separate per account.

### 7. Enforce and clean up

**Change.**

- Delete `Shared/`.
- Remove any remaining `public` declarations that only one module uses.
- `Tools/deps.py` must report zero two-way pairs. It also checks that every target's imports match `Package.swift` and that no module outside `HafiMarketplace` mentions `Market`.
- Update the README "Source" section and the file paths in `docs/ai-matching-plan.md`.

**Tests.** All checks below, run from a clean checkout.

## Verification after each phase

Run everything from `Native/`, with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` for the host Swift commands. Record commands, versions, results and anything skipped in the log below. Since phase 1 the Swift checks build from `Package.swift`.

| Check | Command |
| --- | --- |
| Shared tests | `swift build --product FlowTests && .build/debug/FlowTests` (before phase 1: `swiftc Shared/*.swift Tests/main.swift -o .build/flow-tests && .build/flow-tests`) |
| Android bridge tests | `swift build --product AndroidFlowTests && .build/debug/AndroidFlowTests` (before phase 1: `swiftc Shared/*.swift Android/Bridge.swift Tests/AndroidFlow.swift -o .build/android-test && .build/android-test`) |
| Fixtures and behaviour snapshot | `Tests/snapshot.zsh`. It fixes the clock at 2026-03-12 12:00 Bujumbura time, the hash seed and the time zone. `--record` rewrites the fixtures and snapshot. Only phase 6 and the post-merge rebase may record. `--dump DIR` writes every step's full store for diffing against an older commit. |
| iOS | `./iphone.command` and `./test-ios.zsh`. Confirm 17 or more passed, 0 failed, 0 skipped in the xcresult summary. |
| Android | `HAFI_DEVICE=emulator-5554 ./android.command`, then the full, navbar, profiles and blockers modes from `Tests/AndroidAccess/README.md` |
| Android lint | Same staged project as the AI matching plan. 0 errors, no new warnings. |
| Swift lint | Both strict `swift-format` totals must not go up from the accepted baseline. No diagnostics on changed lines with the four-space, 120-column configuration. Lines that only moved with `git mv` are compared with their old location. A new four-space file always raises the default-configuration total, because that configuration expects two-space indentation and 100 columns. Record that increase per file instead of reformatting against the project style. |
| Dependencies | `python3 -I Tools/deps.py`. The two-way count must not go up. Zero at phase 7. |
| Commit | Review the scoped diff, check for secrets, run `git diff --check`, and add the evidence row below. |

**Stop rule.** A changed behaviour snapshot outside phase 6, a fixture that fails to decode, a failed or skipped test, a new lint finding on changed lines or a higher dependency count blocks the next phase. Fix it and rerun everything.

## Risks

| Risk | Mitigation |
| --- | --- |
| The Android SwiftPM build does not work with the extracted toolchain | Phase 0 spike. Fallback: compile each module with `swiftc -emit-module` in dependency order inside `Android/swift-build.zsh`, then link one `.so`. |
| A bigger `.so` or slower actions on Android | Release builds with whole-module and cross-module optimisation. Compare against phase 0 numbers each phase. |
| Saved data silently stops decoding | Fixture round trip in every phase. Only phase 6 changes keys, and it keeps the old key. |
| Hidden behaviour changes while moving code | Normalised behaviour snapshot, plus the existing suites on both platforms. |
| Conflicts with feature work | Start after AI matching features 3–6 merge. Keep phases small and rebase often. |
| Hand-written Xcode project | Make one reviewed `project.pbxproj` change in phase 1, then build and run the UI tests. |
| Over-exposed public APIs | Phase 7 review, plus contract tests that only use the public API. |

## Decisions needed

1. **Timing.** Decided: phase 0 now, phases 1–7 after AI matching features 3–6 merge into `develop`.
2. **Enforcement.** SwiftPM targets, so the compiler enforces boundaries. The phase 0 spike passed, so the per-module `swiftc` fallback is not needed.
3. **ID format.** Recommended: UUID strings in phase 6, so a future backend can issue the same IDs. Alternative: keep integer IDs and skip phase 6's ID change.
4. **Payments placement.** Recommended: keep payments inside Ordering until a real gateway exists, then split out a `Payments` module.

## Out of scope

Backend services, real AI, payment gateways, cross-device sync, new screens, new features, repository-wide reformatting and release signing.

## Implementation log

| Phase | Built | Tests added | Results | Open items |
| --- | --- | --- | --- | --- |
| 0. Safety nets | `Tests/snapshot.zsh` with `Tests/Snapshot/` (test-only fixed clock), seven stored-data fixtures, `Tools/deps.py`. No production code changed. | Fixture round trips (iOS and Android formats, plus an Android bridge restart). A 13-step behaviour snapshot, stable across repeated runs and on a simulated clean checkout. A 0.01% commission change and a renamed stored field were both caught. The demo login from `LocalDemo.swift` is replaced before anything is saved. | Shared and bridge suites passed. iOS: 17 of 17 passed, 0 skipped. Android full, navbar, profiles and blockers modes passed. Android lint: 0 errors, 2 existing warnings. Dependencies: 31 pairs (baseline). Four-space lint: 0 findings on the new Swift file. The default configuration adds 394 findings, all from indentation and line length. Spike passed: package-built `.so` is arm64, stripped, 16 KB aligned and exports the JNI symbol. Size 57.3 MB debug and 55.2 MB release, against 56.3 MB today. Median cold start 203–204 ms, against 205 ms today, after a 30 s settle. | Early Android attempts failed because the emulator's Pixel launcher had frozen under heavy host load. Its hidden "not responding" dialog held window focus and took every Back key. Restarting the launcher fixed it. Before an Android run, check `dumpsys window displays` for "Application Not Responding". |
| 0. Rebase onto `develop` | Rebased onto `develop` at `32419df`, the merge of AI matching features 1–6 (pull request #2). The Back-wait commit was dropped as already applied (`99434e9`). The snapshot test reads `Match.distanceLabel` instead of `Match.days`, which feature 2 removed. Fixtures, snapshot and dependency baseline re-recorded. Still no production code changed. | None new | The old phase 0 fixtures still decoded, re-encoded and restarted the Android bridge before re-recording. The snapshot changes all come from the merged features: two seeded dairy accounts (seed v13) shift IDs; feature 2's ranking changes match scores and reasons and drops Jean Ndayishimiye from nearby matches, so the enquiry has 1 quote instead of 2; the review quality score is now 0–1; the new seed adds 2 orders and 2 records. Payment, wallet, refund, invoice and stock results are unchanged. After re-recording: snapshot passes on three runs, no private demo email or verifier in fixtures. Shared and bridge suites pass. Dependencies: 32 pairs, raised from 31 by hand because `--update` refuses to raise. New pairs: `AIProvider`↔`AIService`, `AIProvider`↔`MatchingService`, `ChatService`↔`MatchingService`, `MatchingService`↔`OrderService`. Removed: `AIService`↔`ChatService`, `AIService`↔`OrderService`, `AIService`↔`ShopService`. iOS and Android were not rerun, because the branch adds only tests, fixtures, tools and docs on top of `develop`, which passed them for feature 6. | The four new pairs belong to the Matching and AI areas and must be broken in phases 4–5 like the others. |
| 1. Package and kernel | `Package.swift` with `HafiKernel` (`Sources/HafiKernel`: `TaxConfig` moved with `git mv`, `Days`, `Attachment`, `Clock`, `BIF` formatting, new `MemberID`), the temporary `HafiLegacy` target (`Shared/`), `HafiAndroid` (`Android/Bridge.swift`), `CBridge` (`Android/bridge.c`) and three executable test targets (`Tests/Flow`, `Tests/AndroidFlow`, `Tests/Snapshot`, moved with `git mv`). `OrderService.now` and `Desk.money` now call `Clock` and `BIF`. The iOS project links the local package and has no `Shared/` references. It also sets `ONLY_ACTIVE_ARCH = YES` for Debug, because the package builds only the active simulator architecture. `Android/swift-build.zsh` builds `libhafi.so` with the toolchain's `swift-build` (called by full path so it finds its resources, with the NDK's ELF `ld` kept off `PATH` for the host-side manifest link). `Tests/snapshot.zsh`, `android.command` and the README use the package. | Kernel checks in the shared suite: `MemberID` encodes and decodes as a plain number and sorts by value, and BIF grouping matches `Desk.money`. | Package builds with no warnings. Shared and bridge suites pass. Fixture round trips, Android bridge restart and the 13-step snapshot pass unchanged (no `--record`). iOS: app builds and launches over the existing simulator store; 21 of 21 UI tests passed, 0 failed, 0 skipped. Android: the package-built `libhafi.so` is arm64, stripped, 16 KB aligned, has the same five `NEEDED` libraries and exports `hafi` and the JNI entry point; 57.8 MB against 56.6 MB before. The APK installed over the existing emulator store and launched. Full, navbar, profiles and blockers modes passed. Android lint: 0 errors, the 2 existing warnings. Dependencies: 31 pairs, down from 32 (`Marketplace`↔`OrderConfig` went away with `Days`); baseline lowered with `--update`. Four-space lint: 0 findings on 202 changed lines. Totals against the rebased `HEAD`: default 46,914 → 46,778, four-space 34,538 → 34,340. | The first Android launch after the long iOS run timed out: the emulator's load average was 30 and system apps failed to attach. A cold boot left a stale `multiinstance.lock` and never registered with adb; removing the lock and booting again fixed it. If the emulator stops responding, cold-boot it and remove leftover `.lock` files in the AVD folder. |
| 2. Explicit actor | Pending | None | Not run | |
| 3. Screen state | Pending | None | Not run | |
| 4. Leaf modules | Pending | None | Not run | |
| 5. Core modules | Pending | None | Not run | |
| 6. Stored data v2 | Pending | None | Not run | |
| 7. Enforcement | Pending | None | Not run | |
