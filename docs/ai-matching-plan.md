# Hafi AI matching plan

**Feature 1 approved.** Feature 2 builds on `4080e12` and Feature 3 on `ea4281b`, both on `feature/ai-matching`, originally branched from `develop` at `1a63d65`. All processing stays local. No release build, backend integration or merge is part of this work. The following inventory describes the app before Feature 1.

## What exists

The app is a native, single-device preview. SwiftUI on iOS 17+ and Java Views on Android API 28+ use the same Swift marketplace logic. Android compiles Swift for arm64, calls it through JNI in `Android/bridge.c`, and renders the screen descriptions from `Android/Bridge.swift`. There is no Flutter or web runtime in this project.

Both clients encode a Codable `Market` as JSON. iOS uses UserDefaults and Android uses SharedPreferences. The tracked backend contains only an environment template. There is no running model endpoint, inventory database, cross-device synchronization or scheduled worker in this checkout. The plan keeps the existing local preview and the earlier requirement for swappable mock AI. Production inference, shared stock transactions, verified identity and delivery of reminders while the app is closed require a backend.

All source paths below are relative to `Native/`. No new SQL tables are proposed. New persisted fields will decode older stores using optional values or explicit defaults. Keep existing IDs and user data. Add fictional examples only in `Shared/SeedData.swift`.

| Entity | Current representation | Consequence for matching |
| --- | --- | --- |
| User | `Market.members` holds `Member` values. `current` and transaction participants are array indices. Each member has an account, provider profile, personal `Desk`, preferences and saved shops. | One person can buy and sell. Scope drafts and personal history to the signed-in buyer. Exclude self, blocked users and inactive accounts. |
| Shop | A member has a primary `Provider`, wallet branches and keyed `ShopDetails`. `ShopService` supplies contact, area, map pin, hours, publication status and completeness. | Use owner plus shop key. Branch IDs are local to an owner. A provider's stored `km` is a demo value, independent of the current buyer. |
| Listing | `Provider.listings` contains UUID-backed `Listing` values. `walletShop` selects a branch, with nil meaning main. Fields include goods/service, BIF price, discounts, tax, unit, optional stock, photo, flags and duration rates. | Category is inferred from the name. Missing stock defaults to 20. `bookable` checks availability and active rates but ignores physical stock. |
| Ask and chat | `Desk.savedDraft` holds an `AskDraft`. `Desk.orders` holds `Request` values with quotes, seller, optional branch, listing, thread and messages. | A request is separate from a paid order. Reuse enquiry threads without creating a purchase or sharing a precise address. |
| Order | `Market.trades` holds `Trade` values with buyer, seller, branch, product lines, listing IDs, payment, events, completion time and `stockTaken`. A completed trade creates a `Record`. | A record stores only the first listing ID. Read every trade line for multi-item sales. Count an order once for seller experience. |
| Rating | A purchase `Record` can hold one `Review` with shop and service stars, text, image, reply and flags. `Market.stars` aggregates by seller or listing and includes demo counts. | Keep seller ratings across the owner's shops, matching today's model. Do not count a service score as another seller review. |

## Approved behavior and implementation order

Each feature gets one isolated commit with the tests and its results recorded here. Shared tests go in `Tests/main.swift`, Android bridge integration in `Tests/AndroidFlow.swift`, iOS UI tests in `iOS/UITests/NavigationTests.swift` and Android device checks in `Tests/AndroidAccess/AccessRunner.java`. Those four files apply to each section. Register new shared Swift sources in `iOS/Hafi.xcodeproj/project.pbxproj`. The Android build already includes shared Swift files by wildcard.

### 1. Understand the request in the background

**Current.** Both clients capture speech, text, photos and location. `AIService.suggest` uses four-language keywords, a short list of areas and rules for quantities, urgency and questions. The photo mock uses filenames and colors. The draft requires text and budget is entered manually. iOS analyzes on edits. Android can require a review action and a second tap to send.

**Change.** Put one replaceable provider protocol behind `AIService`. Use a deterministic local implementation and injectable test responses. Process final voice transcripts, typed changes and photos without a visible parsing stage. Debounce typing, cancel stale work and discard results from an old account or draft. On Android update suggestions without rebuilding the focused input on each keystroke. Keep editable transcripts and corrections. Send once against the latest valid interpretation.

Accept a clear photo-only request. If recognition is uncertain, ask for the item. Ask one short question at a time only for missing information that prevents matching. Use a confirmed area when GPS is denied. Quantity defaults to one where sensible, urgency to flexible and unspecified budget to unrestricted. A stated price ceiling or range must be parsed as BIF, separate from quantity, size and duration. Keep exact coordinates local and out of provider prompts and public requests.

**Files.** Add `Shared/AIProvider.swift`. Edit `Shared/AIService.swift`, `Shared/Hafi.swift`, `iOS/Ask.swift`, `iOS/Capture.swift`, `Android/Bridge.swift` and `Android/MainActivity.java`.

**Data.** Add a typed interpretation with item key, category, quantity, unit, budget bounds, urgency, location and missing fields. Reuse draft values and manual edits. Store optional item key, unit and numeric budget bounds on submitted requests. Keep transient coordinates, confidence and revision IDs outside saved state.

**Tests.** Equivalent typed and dictated prompts in all four languages, recognized and ambiguous photos, denied permission, quantity versus price, optional budget, one necessary question, correction precedence, delayed responses and account switching. Verify one submission with no review gate.

### 2. Find nearby listings and rank them

**Current.** `Market.search` and `Market.matches` use different filtering paths. Ask checks quantity against remaining stock minus reservations, while ordinary search can return sold-out goods. `Market.score` combines reputation, distance, availability and a 30-day boost. `AIService.match` adjusts the score again and collapses results by seller. Tapping an Ask result selects the seller. Shop enquiries already support chat.

**Change.** Use one eligible-listing query and one scoring function for Ask and buyer search. Require a matching item, published open shop, enabled and available listing, valid nearby location and enough unreserved units. Services use calendar availability for the requested period. Maintain seller access to all their inventory. Revalidate on tap and checkout. Continue supporting ordinary listing details and booking from Shop.

Use buyer coordinates and each shop pin for straight-line distance. The approved starting radius is **5 km**. With only a verified neighbourhood, use exact area matches labeled as approximate and avoid fabricated kilometres. Ask for an area if the buyer has neither. Give every eligible listing a stable result ID using owner, branch and listing ID.

| Approved scoring component | Rule |
| --- | --- |
| Stock | Mandatory eligibility check before scoring, including the requested quantity. |
| Distance, 40 points | Decrease linearly from the buyer to the configured radius. Use a neutral value for same-area estimates. |
| Seller reputation, 35 points | Reuse the existing prior and rating count to smooth the shop average. Give unrated sellers the prior. |
| Budget fit, 25 points | Compare the quantity or duration total after discounts and tax to the supplied bounds. Full credit inside the range, decreasing with relative deviation outside it. Omit and renormalize this component when no budget is given. Handle zero explicitly. |
| New seller, 5 bonus points | Award while the seller has 0–4 distinct completed, non-refunded orders across shops. Stop at the fifth sale. Replace the age boost for matching. |

Keep tuning in `Shared/RankingConfig.swift`. Break ties by known distance then stable ID. Preserve useful history explanations separately from the score. Tapping an Ask result opens or reuses the chat for that request, shop and listing. It must not accept an offer, create an order or send a message automatically.

**Files.** Add `Shared/MatchingService.swift`. Edit `Shared/RankingConfig.swift`, `Shared/Reviews.swift`, `Shared/AIService.swift`, `Shared/Marketplace.swift`, `Shared/ShopService.swift`, `Shared/ChatService.swift`, `Shared/DurationPricing.swift`, `Shared/SeedData.swift`, `iOS/Ask.swift`, `iOS/Commerce.swift`, `iOS/Messaging.swift`, `Android/Bridge.swift` and `Android/MainActivity.java`.

**Data.** Reuse map pins, service calendars, quote listing IDs and target shops. Add transient result identity, distance precision, price, score and explanation. Derive completed sales from unique order IDs. Avoid double counting records mirrored from trades.

**Tests.** Zero, reserved and insufficient stock never appear. With other inputs equal the nearer seller wins. Verify no-rating inclusion, the 4-to-5 sale boundary, multiple lines and branches, refunds, rating confidence, budget boundaries, distance cutoff, blocked sellers, stable ties and identical ordering on both clients. Open the correct chat twice and check no duplicate thread, order or location disclosure.

### 3. Keep stock current

**Current.** `OrderService.paid` already deducts goods on successful digital payment or confirmed cash receipt. `stockTaken` guards repeated posting and reversals restore stock. The seller can edit inventory. Existing notices cover orders and commission. There is no stock freshness date or restock reminder.

**Change.** Keep a single deduction point. Reconcile the reservation calculations used by Ask, cart and checkout, including unplaced draft orders. Validate every line before mutation. For a negotiated good, require a concrete listing and quantity before taking stock. Never deduct again at completion. At physical stock transition from positive to zero, hide it from buyer discovery and issue one owner-only restock notice linked to its editor. A reservation alone can hide a listing but must not trigger the restock notice.

For positive-stock goods, use **7 days** without stock activity before “Do you still have this?” Allow confirmation or editing. Reset the timer on a stock movement or explicit stock confirmation. Avoid repeat alerts during one stale interval. A seller's off-app cash sales are unknown until confirmed. Run checks on launch, resume and reconciliation with an injected clock. Use local notifications where permitted. Reliable closed-app delivery needs server scheduling.

**Files.** Edit `Shared/OrderConfig.swift`, `Shared/Marketplace.swift`, `Shared/MatchingService.swift`, `Shared/OrderService.swift`, `Shared/OrderFlow.swift`, `Shared/NotificationService.swift`, `Shared/SeedData.swift`, `iOS/Account.swift`, `iOS/Commerce.swift`, `iOS/Orders.swift`, `Android/Bridge.swift` and `Android/MainActivity.java`.

**Data.** Add optional listing freshness and last-reminder timestamps, a configurable stale interval and seller-scoped inventory notices with type, listing, shop, timestamp and deduplication key. Give migrated stocked listings a first-check date to avoid a notification flood.

**Tests.** Pay for multiple quantities and lines through cart, Ask and chat. Verify correct remaining units, cash reservation and receipt, rejected or repeated payment, completion, cancellation, refund and no service deduction. Check one alert at zero, restock and depletion again, stale threshold just before and at day X, confirmation, relaunch, notification permission denial and cross-account isolation.

### 4. Show past sellers when nothing is available

**Current.** Search shows a generic empty message. Ask can omit suggestions. Buyer history can explain recommendations for current results. There is no lookup for past sellers of the same item.

**Change.** Only after a successful, resolved search with no qualifying local stock, display **“Nothing found right now”**. Group qualifying completed sale lines by seller and shop, keep the latest for the requested item and sort newest first. Use the same geography, blocking and publication rules. Exclude cancelled, refunded, disputed and unrelated sales. Ignore live stock only for this separate list.

Show **“This seller sold it before. Would you like to ask if they have more?”** Open a prefilled enquiry only on consent. Leave sending to the buyer. If there is no history, offer to edit the Ask or area. Keep network errors, incomplete input and unavailable service slots distinct from a stock miss.

**Files.** Edit `Shared/MatchingService.swift`, `Shared/OrderService.swift`, `Shared/Marketplace.swift`, `Shared/ChatService.swift`, `Shared/ShopService.swift`, `Shared/SeedData.swift`, `iOS/Ask.swift`, `iOS/Commerce.swift`, `iOS/Messaging.swift` and `Android/Bridge.swift`.

**Data.** Snapshot an optional stable item key per sold product line. Reuse trade completion time, seller and branch. For older data use reliable listing links or exact normalized item and unit matches. Skip ambiguous lines and duplicate records. Derive a public seller-only result. Never expose another buyer's identity, receipt, order, price, location or purchase date. Production should perform this aggregation on the server.

**Tests.** All sold out, most recent seller first, repeated seller, second line of a basket, renamed listing, similar product with a different unit, excluded sellers and reversals, no history, restock removing the fallback, consent and privacy. Verify that the historical result cannot be purchased as available stock.

### 5. Make listing creation easier

**Current.** Both listing editors support photos, price, unit, stock and manual saving. “Generate with AI” produces descriptions. It does not parse a seller's spoken offer into listing fields.

**Change.** Reuse the existing editor, native capture and provider from feature 1. Let the seller dictate or type alongside a photo. Prefill editable fields, preserve manual corrections, and require explicit review and confirmation. “Mangoes, 500 each” supplies the title, price and unit. Ask for the missing stock count rather than publishing an invented quantity or the legacy default. Keep service duration pricing intact.

**Files.** Edit `Shared/AIProvider.swift`, `Shared/AIService.swift`, `Shared/Marketplace.swift`, `Shared/MatchingService.swift`, `Shared/SeedData.swift`, `iOS/Commerce.swift`, `iOS/Capture.swift`, `Android/Bridge.swift` and `Android/MainActivity.java`.

**Data.** Add optional listing category and item key. Reuse name, unit, price, stock and photo. Track suggested fields and missing values in an unsaved draft. No automatic publication.

**Tests.** Parse the mango example and a version with explicit stock. Cover price versus count, voice and photo conflicts, manual corrections, zero stock, permission denial, cancellation, wrong branch and incomplete shop. Confirm a saved listing appears in matching only after publication.

### 6. Verify ratings feed ranking

**Current.** Completed purchase records already support 1–5 shop and service stars, one review per order, a seven-day edit window, optional text and photo, one owner reply and reports. Existing tests cover review rules and rating confidence. Eligibility currently trusts a non-cancelled purchase record.

**Change.** Reuse the existing rating form and verify the signed-in buyer, seller and completed order at submission. Exclude self-reviews, open returns, disputes, cancellations and refunds. Preserve verified legacy purchases where completion can be established. Recompute the seller component after a review, edit or reversal. Keep the same component introduced in feature 2.

**Files.** Edit `Shared/Reviews.swift`, `Shared/OrderService.swift`, `Shared/MatchingService.swift`, `iOS/ReviewsUI.swift`, `iOS/Orders.swift` and `Android/Bridge.swift`.

**Data.** Reuse `Trade.id`, `Record.id` and `Record.review`. No new rating table, duplicate stars or separate stored score.

**Tests.** Complete a purchase, submit a rating and repeat the same search. Verify a change in score and ranking, one review after editing, edit cutoff, rejection of an unrelated account or incomplete order, reversal after refund and continued inclusion of unrated sellers.

## Verification required after each feature

Write the new tests first. Use deterministic fixtures, fixed clocks and a replaceable AI provider. Run the whole suite from `Native/` for every feature, including the earlier features. Record exact commands, versions, results, skips and unresolved limitations below.

| Check | Planned run |
| --- | --- |
| Shared unit and integration tests | `swiftc Shared/*.swift Tests/main.swift -o .build/flow-tests && .build/flow-tests` |
| Android Swift bridge integration | `swiftc Shared/*.swift Android/Bridge.swift Tests/AndroidFlow.swift -o .build/android-test && .build/android-test` |
| iOS | Run `./iphone.command` and `./test-ios.zsh`. Check the XCTest summary for failures and skips, including the photo-library precondition. |
| Android | Run `HAFI_DEVICE=emulator-5554 ./android.command`, build the runner with `zsh Tests/AndroidAccess/build.zsh`, install and run the full instrumentation suite plus the navbar, profiles and blockers modes in `Tests/AndroidAccess/README.md`. Check the runner's explicit pass result. |
| Lint | No checked-in lint configuration or lint command was found. Xcode's `swift-format` and the SDK's Android `lint` are installed. Before feature 1, validate strict Swift lint over tracked sources and Android lint with the current manual Java build, manifest, sources and compiled classes. Document a reproducible invocation and any pre-existing failures. Never silently suppress failures or treat an unsupported invocation as success. |
| Commit | Review the scoped diff, check for secrets and run `git diff --check`. Include the evidence entry in the corresponding feature commit. |

### Accepted Swift lint baseline

The approved reference is Feature 1 at `4080e12`, measured from `Native/` with Xcode 27.2 and swift-format 6.4.4. Count both errors and diagnostic notes, as in the original log. The two commands have different style settings and must be compared to their own baseline.

| Command | Diagnostic lines | Errors | Notes |
| --- | ---: | ---: | ---: |
| `xcrun swift-format lint --strict $(git ls-files '*.swift') 2>&1` | 44,842 | 44,824 | 18 |
| `xcrun swift-format lint --strict --configuration '{"indentation":{"spaces":4},"lineLength":120}' $(git ls-files '*.swift') 2>&1` | 35,873 | 35,855 | 18 |

**Feature 3 baseline, accepted by the owner.** 44,797 default diagnostic lines (44,779 errors) and 34,752 four-space lines (34,734 errors). The four-space total fell. The default total rose by 354 because the unconfigured formatter expects two-space indentation and 100 columns: 497 of its 584 findings on Feature 3's added lines are indentation. New code formatted for the project's four-space style cannot satisfy both. Compare later features with these totals.

**Feature 4 baseline, accepted by the owner.** 45,493 default diagnostic lines (45,475 errors) and 34,737 four-space lines (34,719 errors). The four-space total fell by 15. The default total rose by 696 for the same reason as Feature 3: 632 of its 743 findings on Feature 4's added lines are indentation and 99 are line length at 100 columns. Compare later features with these totals.

**Feature 5 baseline, accepted by the owner.** 46,130 default diagnostic lines (46,112 errors) and 34,561 four-space lines (34,543 errors). The four-space total fell by 176. The default total rose by 637 for the same reason as Features 3 and 4: all 830 of its findings on Feature 5's added lines are indentation (737), line length at 100 columns (78) or wrapping that follows from it (15). Compare later features with these totals.

**Feature 6 baseline, accepted by the owner.** 46,520 default diagnostic lines (46,502 errors) and 34,538 four-space lines (34,520 errors). The four-space total fell by 23. The default total rose by 390 for the same reason as Features 3–5: of its 427 findings on Feature 6's 386 added lines, 372 are indentation, 50 are line length at 100 columns and 5 are line breaks and trailing commas. One of those is the pre-existing `SeedData.swift` report described in the Feature 6 section. Compare later features with these totals.

Set `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` and stage new Swift files before counting. Both strict invocations return 1 on the accepted formatting backlog. Capture their complete output, count lines with `wc -l` and errors with `grep -c ': error:'`. Neither total may increase. Continue using the four-space, 120-column configuration for changed lines. Intersect the reported file and line numbers with the added lines from `git diff --relative -U0 <previous-commit> -- '*.swift'`, including whole new files. Require zero findings there. A tool error, missing file or incomplete run is a failure. Repository-wide reformatting is deferred.

**Stop rule.** A new lint finding on changed lines, an increased baseline, a failed or skipped test, an unavailable required runner or an incomplete lint run blocks completion and the next feature. Fix and rerun the full checks. If blocked, record and report the exact blocker. Passing local mocks does not verify production AI, cross-device stock or remote notifications.

## Implementation log

| Feature | Built | Tests added | Results | Unfinished or unverified |
| --- | --- | --- | --- | --- |
| 1. Understanding | Local request interpretation on both platforms | Shared, bridge, iOS and Android tests below | See validation below | Formatting backlog accepted as the baseline above. |
| 2. Matching | Local nearby search and private match chat | Shared, bridge and native regressions | Passed full suites and baseline checks below | Mock data only. Tooling warnings documented below. |
| 3. Stock | One validated deduction point, shared reservations, restock and freshness notices | Shared, bridge, iOS and Android tests below | See validation below | Mock data only. Closed-app reminders need a server. |
| 4. Past sellers | “Nothing found right now” fallback with past sellers of the item and a consented, prefilled enquiry | Shared, bridge, iOS and Android tests below | See validation below | Mock data only. Production should aggregate sale history on the server. |
| 5. Listing | Spoken or typed offer prefills the listing editor, asks for a missing count and saves only after a confirmed review | Shared, bridge, iOS and Android tests below | See validation below | Mock parser only. Dictation needs on-device speech support. |
| 6. Ratings | Only reviews on verified, completed and unreversed purchases count, and each review, edit or reversal changes the seller component of the next search | Shared, bridge, iOS and Android tests below | See validation below | Mock data only. Ratings are stored on this device. |


### Feature 1 implementation and validation

**Scope.** A buyer can type, dictate or attach a photo. Both clients use the same Swift `AIProvider` through `AIService`. The local provider gets cleaned text and image clues. It receives no account history, stored photo paths or GPS readings. The interpreter proposes an item key, category, quantity, unit, minimum and maximum BIF budget, urgency and area. Requests save the new fields as optional values so existing records can still decode. No database migrations or new keys are needed.

**Interaction.** Text previews wait 280 ms after the last edit. Both clients reject stale previews. The Android runner verifies that the active text field and cursor survive a preview. Send uses the latest draft even if its preview has not finished. A missing item, mobile network or neighbourhood triggers one question at a time. Buyers can type a neighbourhood without granting location access. GPS coordinates are rounded to two decimals on device and numeric coordinate pairs are stripped from the question before parsing. A buyer can overwrite a suggestion. Missing optional values mean one unit, flexible timing and no budget restriction.

**Mock limitations.** The local parser recognizes a finite vocabulary and selected neighbourhoods. Named photos such as `rice.jpg` can identify a product. A colour hint alone cannot identify the item. A camera or photo picker may supply only a generated filename, which requires a follow-up. Dictation depends on installed on-device language support. Android requires API 31 or later and a compatible offline recognizer for dictation. Earlier devices keep text and photos. The tests exercise returned transcripts and photo clues, not physical microphones, cameras or live GPS. No real AI service was called.

| Check | Evidence |
| --- | --- |
| Shared Swift | Passed. Four-language phrases, budget ceilings and ranges, bag quantities, bundle sizes, hire durations, editable values, photo-only and ambiguous requests, missing location and manual fallback, coordinate removal, alternate provider and stale revision checks. Existing order, stock, invoice, review and wallet tests ran in the same suite. |
| Android Swift bridge | Passed. Equivalent dictation and typing for four languages, photo-only submission, ambiguous image follow-up and one submission per Send, alongside the existing flows. |
| Android API 34, emulator-5554 | Passed full, navbar, profiles and blockers modes. Full instrumentation reported `ask/preview/focus/single-send`. The test typed two successive prompts, kept the same input and selection, overrode the budget and submitted new text immediately. It asserted the resulting order count and fields. |
| iPhone 17 Pro simulator | Both full runs passed 17/17, including Ask with a BIF ceiling and one-tap submission. The final xcresult summary confirms 17 passed, 0 failed and 0 skipped in the suite. Xcode could not collect post-test simulator diagnostics because its collector could not locate simctl. The simulator and standalone simctl worked. |
| Android lint | 0 errors and 2 existing manifest warnings for backup rules and the application icon. The Java compiler reported 11 existing deprecation warnings. |
| Swift lint | Full default `swift-format lint --strict` returned 1 with 44,842 diagnostics, down from 44,968 at the base commit. With four-space indentation and a 120-column line length the strict run returned 1 with 35,873 diagnostics versus 36,546 at the base. None of the four-space diagnostics point at an added line. These counts became the accepted baseline after Feature 1 review. The new provider passes strict lint with the four-space configuration. |

**Reproduction.** Use Xcode 27.2, Swift 6.4.2, swift-format 6.4.4, javac 17.0.9 and Android lint 8.3.0. From Feature 5, use JDK 17 at `/Library/Java/JavaVirtualMachines/temurin-17.jdk/Contents/Home` for `JAVA_HOME`, because Android Studio 2026.2 bundles JDK 25. Run from `Native/` with local demo configuration and the debug signing environment already set. The shell commands below keep test artifacts in ignored build folders. The Android runner README gives the manual sign-in steps.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
export ANDROID_HOME="$HOME/Library/Android/sdk"
export PATH="$DEVELOPER_DIR/usr/bin:$ANDROID_HOME/platform-tools:$PATH"
out="$PWD/.build/understanding"
mkdir -p "$out"
swiftc -module-cache-path "$PWD/.build/queue-check/cache" Shared/*.swift Tests/main.swift -o "$out/flow-tests"
"$out/flow-tests"
swiftc -module-cache-path "$PWD/.build/queue-check/cache" Shared/*.swift Android/Bridge.swift Tests/AndroidFlow.swift -o "$out/android-test"
"$out/android-test"
./iphone.command && ./test-ios.zsh
HAFI_DEVICE=emulator-5554 ./android.command
zsh Tests/AndroidAccess/build.zsh
adb -s emulator-5554 install --no-incremental -r .build/accessRunner/checks.apk
runner=bi.hafi.access/bi.hafi.nativepreview.AccessRunner
adb -s emulator-5554 shell am instrument -w "$runner"
for mode in navbar profiles blockers; do
    adb -s emulator-5554 shell am instrument -w -e "$mode" true "$runner"
done
```

The Java build is manual. Stage its manifest, package directory and compiled classes together so Android lint can resolve the activity and document provider. The first direct invocation against the flat Android folder incorrectly flagged both as missing classes. This layout corrected that failure without disabling checks.

```sh
proj="$out/lint-project"
mkdir -p "$proj/src/bi/hafi/nativepreview" "$proj/bin/classes"
cp Android/AndroidManifest.xml "$proj/"
cp Android/*.java "$proj/src/bi/hafi/nativepreview/"
cp -R .build/android/classes/bi "$proj/bin/classes/"
echo 'target=android-34' > "$proj/project.properties"
"$ANDROID_HOME/cmdline-tools/latest/bin/lint" --exitcode "$proj"
xcrun swift-format lint --strict $(git ls-files '*.swift')
xcrun swift-format lint --strict --configuration '{"indentation":{"spaces":4},"lineLength":120}' $(git ls-files '*.swift')
```

For the changed-line comparison, intersect the four-space diagnostics by file and line with the added ranges from `git diff -U0 1a63d65 HEAD -- '*.swift'`. Use the full diagnostic log for the repository status. No lint rules were disabled. The project-wide formatting backlog was left outside this feature commit.

### Feature 2 implementation and validation

**Scope.** Ask and buyer search call the same local Swift eligibility and scoring code in `Shared/MatchingService.swift`. Only open shops, active accounts, enabled listings, sufficient unreserved goods and bookable services qualify. The buyer's own listings and blocked relationships are excluded. Service prices and availability use the selected duration and calendar. Public inventory, result taps and checkout recheck availability. Owners can still manage unavailable inventory.

**Ranking.** `Shared/RankingConfig.swift` sets a 5 km straight-line radius, 40 points for distance, 35 for confidence-adjusted seller reputation and 25 for budget fit on the quoted total. Missing budgets rescale the other two components to 100. The first five completed sales rule adds 5 points at 0–4 sales. Unique order IDs across branches prevent double counting mirrored purchase records. A refunded order does not count. The age badge and personal history do not affect rank. Ties use distance and then a stable owner, branch and listing ID.

**Location and privacy.** A coordinate search requires valid pins. Text-only searches use exact normalized neighbourhood matches and show an approximate label without invented distances. Seed version 10 replaces the old shared placeholder on fictional shops with distinct mock pins. Both clients open a private enquiry from an Ask result. Optional `enquiryKey` fields on the draft and request allow repeat taps to reuse a conversation. Opening one sends no message, starts no purchase and shares no precise address. Shop browsing retains listing details and booking.

**Test sequence.** Added the shared regression tests first and confirmed the pre-change types failed compilation on the new listing assertions. Reused the Feature 1 commands above with `.build/matching` as the output directory and `4080e12` as the diff base.

| Check | Result |
| --- | --- |
| Shared Swift | Passed. Covered stock and reservations, stale checkout, self and blocked accounts, inactive shops and sellers, valid and invalid pins, radius boundaries, nearer equal sellers, unrated sellers, rating confidence, budget bounds and missing budgets, multi-day calendar coverage, sales 4→5, mirrored orders, refunds, stable ties, separate listings, private branch chat and stale taps. Existing order-flow checks also passed. |
| Android Swift bridge | Passed. Checked the listing action, linked chat, Back, reopening and existing order flows. |
| Android API 34 | All four instrumentation modes passed on `emulator-5554` (full, navbar, profiles and blockers). The full suite opened the match twice, checked for an empty offer, verified no duplicate enquiry and sent the edited Ask once. The initial emulator disconnected after installation. A cold, headless restart, debug reinstall and runner install succeeded. After all four passing results, the emulator process returned 139 on explicit shutdown with `adb emu kill`. |
| iPhone 17 Pro simulator | The Xcode result bundle confirmed 17 passed, 0 failed, 0 skipped. The Ask test opened an empty chat, returned to the draft and sent it. After the suite, Xcode's diagnostic collector again failed to locate `simctl` (exit 72). Standalone `xcrun --find simctl` resolved it. |
| Android lint | 0 errors and 2 existing manifest warnings. The Java compiler's 11 deprecation warnings matched the previous log. |
| Swift lint | Default strict output fell from 44,842 to 44,443 lines (44,425 errors and 18 notes). Four-space strict output fell from 35,873 to 34,953 (34,935 errors and 18 notes). Both returned 1 as expected. Across 661 added lines in 16 Swift files, the four-space changed-line check found zero diagnostics. The unconfigured formatter still reports 698 on those lines due to its different indentation, line length and blank-line rules. |

**Limitations.** The tests use simulated coordinates, accounts, inventory and chats on a single device. They do not validate real GPS accuracy, concurrent inventory updates or remote message delivery. Stock reminders and past-seller fallback remain separate features.

### Feature 3 implementation and validation

**Deduction.** `OrderService.paid` remains the single point that takes goods stock, on digital payment or confirmed cash receipt. `canTake` checks every line before any mutation, and the payment fails without change if a listing is missing or short. Completion never deducts. Cancellation, declines, timeouts and approved returns restore stock through the same `adjustStock`. A goods line moves stock only with a concrete listing and a positive quantity. A negotiated good without a listing moves none. A Nearby reply now attaches a goods listing only when its name contains the request's item key, so an offer cannot deduct an unrelated product in the same category.

**Reservations.** Ask, buyer search, cart, checkout and payment use one count, `Market.unreserved`. Placed orders whose stock is not yet taken reserve units. Unplaced drafts, including accepted Ask offers, hold nothing and are revalidated when submitted. The cart shows available rather than physical units.

**Notices.** When a sale takes a listing from positive to zero, its owner gets one restock notice, deduplicated by the depleting order. A reservation alone hides a listing without a notice. Stocked goods with no movement or confirmation for `OrderConfig.staleStockDays` (7) get "Do you still have …?", repeated at most once per interval while unanswered. A sale, restore, editor save or "Still in stock" resets the timer. `OrderService.reconcile` runs the check on launch, resume and each reconciliation with an injectable clock. Listings without a date get one on first check, so older stores receive no burst. Reminders go only to accounts that can sign in. Notices carry an optional kind, listing, shop and key, so older stores still decode. Both clients list them under Stock in Notifications, open the listing editor from the notice or a device notification, and offer "Still in stock" once per open reminder. Device notifications use the existing permissions and are titled "Hafi · Stock". Seed version 11 gives the fictional demo listing "PVC elbow 25 mm" an eight-day-old check.

**Test sequence.** Wrote the shared tests first and confirmed they failed to compile against the missing types. Ran the commands above from `Native/` with `ea4281b` as the diff base.

| Check | Result |
| --- | --- |
| Shared Swift | Passed. Covered multi-line cart quantities, a declined and a repeated payment, completion without a second deduction, refund and cancellation restores, an Ask offer through Nearby and chat, cash reservation and receipt, a short line blocking cash receipt without mutation, services, one restock notice per depletion, reservation-only hiding, restock and depletion again, the day-7 boundary, confirmation, relaunch, repeat intervals, notifications switched off and cross-account isolation. Existing suites also passed. |
| Android Swift bridge | Passed. The demo reminder opens the editor, Back returns to Notifications, "Still in stock" appears once and disappears after confirming, and a stock notification ID opens the editor. |
| iPhone 17 Pro simulator | The Xcode result bundle confirmed 18 passed, 0 failed, 0 skipped, including the new stock reminder test. |
| Android API 34 | All four instrumentation modes passed on `emulator-5554` (full, navbar, profiles and blockers). The full suite opened the demo stock reminder, reached the listing editor, returned to Notifications and confirmed the reminder once. Heavy host load froze the emulator's launcher and then System UI, whose hidden dialogs took the Back keys. A reboot left core services missing, so the emulator was cold-booted without snapshots before the passing runs. Two runs timed out at the manual sign-in and passed when repeated. |
| Android lint | 0 errors and the 2 existing manifest warnings. |
| Swift lint | Zero four-space findings across 516 added lines in 15 Swift files, after formatting only the added ranges with `swift-format format --lines`. Repository totals are recorded as the Feature 3 baseline above. |

**Limitations.** Single-device mock data. Off-app sales stay unknown until the seller confirms. Reminders while the app is closed need server scheduling. Concurrent stock changes across devices are not covered.

### Feature 4 implementation and validation

**Outcome.** Ask and buyer search share one result in `Shared/MatchingService.swift`: matches, unresolved, no openings or nothing found. Only a resolved search reports a stock miss. A missing item, area or network question, an invalid or active price filter and a draft whose analysis has not finished stay unresolved and keep their existing message. A nearby, relevant service with no opening in the requested time shows “No open times nearby for this service” instead. There is no network path in this local preview, so no network error can be mistaken for a miss. Otherwise both clients show **“Nothing found right now”**.

**Past sellers.** The list reads completed goods orders only and ignores live stock. Cancelled, refunded, disputed, return-requested, self and unrelated sales do not count. The trade is authoritative, so a mirrored record cannot revive a reversed order. Each seller and shop appears once, at its latest sale, newest first. Search geography, blocking, account and shop publication rules, a targeted provider and a valid branch all apply. Each row says **“This seller sold it before. Would you like to ask if they have more?”** with “Ask if they have more”. With no history the buyer is offered to edit the Ask or area, or to edit the search. Restocking returns the listing as an ordinary result and removes the fallback.

**Data.** Completion snapshots an item key per product line in the optional `Trade.itemKeys`. A listed line keeps the key of its sale-time name, so a later rename does not change it. A negotiated line uses the buyer's Ask key. A name with more than one known item gets an empty key and is skipped. Older trades without snapshots use an exact normalized key from the sale-time line name and, when the buyer names a unit, the same sale unit. Older records count only through a link to one of the seller's goods listings. `LocalAIProvider.unit` became internal so matching can normalize units. The public row holds only the seller, shop key, shop name and distance. It never carries another buyer, order, receipt, price, location or sale date, and the sale time is used only for sorting. Seed version 12 gives the fictional shop Odette Niyonzima a sold-out “Mangoes” listing and one completed fictional sale two days earlier. It is built directly so that the fictional owner receives no restock notice.

**Consent.** Showing the list creates nothing. “Ask if they have more” revalidates the row, then opens or reuses one private, pending enquiry per seller, shop and item. The enquiry has no listing, a zero total and no messages. The composer is prefilled with “Hello, do you have … available now?” and the buyer decides whether to send it. A historical row has no listing to add to a cart or check out, and nothing can be accepted until the seller makes an offer.

**Test sequence.** Wrote the shared tests first and confirmed they failed to compile on the missing types and members (`PastSeller`, `askOutcome`, `searchOutcome`, `Trade.itemKeys`, `OrderService.itemKeys`, `ChatService.askPastSeller` and `pastSellerPrompt`). Ran the commands above from `Native/` with `.build/past` as the output directory and `87b1ea6` as the diff base.

| Check | Result |
| --- | --- |
| Shared Swift | Passed. Covered the seeded demo, live stock taking precedence, a real checkout that sells the last units and snapshots `rice`, newest first, a repeated seller, the second line of a basket, a renamed listing, a different sale unit with and without a requested unit, blocked, closed, out-of-radius, erased and self sellers, refunded, disputed and cancelled orders, a mirrored record of a refund, an older linked record, an ambiguous unsnapshotted line, no history, buyer search, missing area and item, an active price filter, a service with no opening now but one later, consent creating one empty enquiry, reuse, privacy of the row's fields, rejection as a match, accept and cart, the seller's view, restock removing stale rows and decoding without snapshots. Existing suites also passed. |
| Android Swift bridge | Passed. The seeded mangoes show “Nothing found right now” and Odette Niyonzima with the prompt, and no match row. “Ask if they have more” opens a chat with the prefilled message field, no bubbles, “Awaiting offer” and no accept action. Back returns to the Ask with its text. Asking again adds no enquiry. Eggs offer to edit the Ask or area. A missing neighbourhood is not a stock miss. Shop search shows the same fallback and returns to Shop from the chat. Existing flows also passed. |
| iPhone 17 Pro simulator | `./iphone.command` built, installed and launched the app. The Xcode result bundle confirmed 19 passed, 0 failed, 0 skipped, including the new past-sellers test. It typed “Mangoes in Kinama”, found the heading, seller and prompt with no match button, opened the chat with the prompt in the composer and no messages, and returned to the Ask. Xcode's diagnostic collector again could not locate `simctl` after the suite. |
| Android API 34 | All four instrumentation modes passed on `emulator-5554` (full, navbar, profiles and blockers), each with a manual sign-in. The full suite reported `ask/past-seller/consent`. It typed the mango Ask, found the fallback and prompt with no match action, opened the chat with the prefilled message and no bubbles, and reopened it without a duplicate enquiry. No launcher or System UI freeze occurred. |
| Android lint | 0 errors and the 2 existing manifest warnings. The Java compiler printed its existing deprecation note. |
| Swift lint | Zero four-space findings across 660 added lines in 12 Swift files, after formatting only the added ranges with `swift-format format --lines`. Four `TrailingComma` reports in `SeedData.swift` fall inside the added range but belong to existing collections. The unchanged file reports the same 14, some at line numbers past its end, so the rule's positions are unreliable. Repository totals are recorded as the Feature 4 baseline above. Both strict runs returned 1 as expected. |

**Limitations.** Single-device mock data and a finite item vocabulary. History is read from this device's store. Production should aggregate sale history on the server and return only public seller rows.

### Feature 5 implementation and validation

**Outcome.** Both listing editors gain a “Describe what you sell” field with a microphone. iOS uses the existing on-device `AskCapture` dictation and Android the existing offline recognizer, in the Ask's voice language. The same Swift `AIProvider` parses the text and the listing photo through a new `listing` requirement, which has a default so existing providers still conform. “Mangoes, 500 each” fills the name “Mangoes”, price 500, unit “piece” and type Goods, and asks “How many are in stock?”. iOS fills as the seller types. Android fills after dictation, after a photo, or with “Fill listing”, so the focused field is never rebuilt while typing.

**Parsing.** A price needs a money marker: “each”, “per kg”, “la pièce”, “kila moja”, BIF or FBu, or “at 500”. A count needs a stock marker: “40 in stock”, “none left”, “sold out”, “I have 40”, “nina 25”, or a number before the item or a bag, piece or box. A naked number is neither, matching Feature 1's rule that a naked number is not a price. Zero is an accepted count. The spoken item wins over a photo. A photo of a different item shows “The photo looks like rice. Check the name.” A photo alone names the item. The vocabulary is the existing finite item list in four languages. Coordinates are redacted before parsing, and no account data reaches the provider.

**Draft and confirmation.** `ListingDraft` is unsaved editor state. It records suggested and manual fields and is never persisted with the market. A field the seller changes is not overwritten by later dictation, and a suggestion that the new text no longer supports is cleared rather than kept. An existing listing's values count as the seller's own, so dictation fills only its empty fields. A new goods listing starts with an empty stock field instead of the legacy default of 20, and saving without a count asks for it. When any field was suggested, the first Save shows a summary such as “Mangoes · 450 BIF per piece · 40 in stock”. iOS shows it as an alert. Android shows it above “Confirm and save” and “Keep editing”. Only the confirmation saves. Cancel or Back discards the draft. Duration prices are never changed, and a timed service's price, unit and type are left alone. Saving still requires one of the seller's own branches, and matching still requires a published, complete shop, an enabled listing and unreserved stock.

**Data.** `Listing` gains optional `category` and `itemKey`, so older stores decode unchanged. They come from the offer or photo. When the name itself identifies a known item, saving replaces an older clue with that item. Matching uses the stored category when present and adds the item key to the listing's words, so “Fresh fruit” with a mango photo matches a mango Ask. Seed data is unchanged: no new fictional example was needed.

**Test sequence.** Wrote the shared tests first and confirmed they failed to compile on the missing types and members (`ListingInput`, `ListingInterpretation`, `ListingDraft`, `AIService.prefill`, `LocalAIProvider.listing`, `Listing.category`, `Listing.itemKey` and `Listing.stockField`). Ran the commands above from `Native/` with `.build/listing` as the output directory and `f52367b` as the diff base.

| Check | Result |
| --- | --- |
| Shared Swift | Passed. Covered the mango example and explicit stock, price versus count both ways, a naked number, kg pricing with a kg count, French and Swahili offers, zero and “none left”, a photo that conflicts with the spoken item, a photo alone, a plumber service, denied or cancelled dictation, prefill on a new listing, manual corrections surviving another dictation, a cleared suggestion, the review summary, an existing timed service whose duration prices and fields stay unchanged, cancellation leaving the store untouched, a wrong branch, an unpublished and an incomplete shop, publication, a sold-out listing, a photo clue matching a vaguely named listing, a rename replacing the clue and decoding without the new fields. Existing suites also passed. |
| Android Swift bridge | Passed. The editor shows the offer field, voice tools and “What are you selling?”. Empty dictation changes nothing. The voice language follows the picker. “Mangoes, 500 each” fills the name, price, unit and type and asks for the count. Save without a count shows “How many are in stock?”. A typed price survives the next dictation. The first Save shows the summary without saving, “Keep editing” returns, and the confirmation saves Mangoes with item key and category. Back discards a draft. A photo alone names Rice, and a spoken item then replaces it with the conflict note. Existing flows also passed. |
| iPhone 17 Pro simulator | `./iphone.command` built, installed and launched the app. The final Xcode result bundle confirmed 20 passed, 0 failed, 0 skipped, including the new listing test. It types “Mangoes, 500 each”, checks the filled name, price and unit and the stock question, is refused without a count, enters 40, sees “Mangoes · 500 BIF per piece · 40 in stock”, keeps editing once, confirms and finds the saved listing. Earlier runs failed only in the new test, on rows the lazy Form had not loaded and the keyboard covering a button. The editor gained a keyboard Done button, as on Ask. One run then failed in the existing listing step of `testNativeTabsAndPickup`, because the taller editor was still scrolling for the keyboard when it tapped the next field. That test's local `fill` helper now taps again until the field has keyboard focus. Xcode's diagnostic collector again could not locate `simctl`. The result bundle lists the existing runtime warnings from `HafiApp.swift`, which this feature does not change. |
| Android API 34 | All four instrumentation modes passed on `emulator-5554` (full, navbar, profiles and blockers), with a manual sign-in for full, navbar and blockers. The full suite reported `listing/offer/review`. It dictated “Mangoes, 500 each” into the editor, checked the filled name, price and unit and the stock question, was refused without a count, entered 40, found the summary and “Confirm and save”, and saw Mangoes in the shop. No launcher or System UI freeze occurred. |
| Android toolchain | The first build failed. Android Studio updated to 2026.2 at about 16:22, after Feature 4's build, and replaced its bundled JDK 17.0.9 with JDK 25.0.4.1. JDK 25's javac writes nameless `MethodParameters` entries for inner-class constructors, so build-tools 34's d8 (R8 8.2.2) failed with a `NullPointerException` on `HafiNavigationBar$Tab.class`, at `f52367b` too. Lint 8.3.0 cannot run on JDK 25. The owner installed Temurin 17.0.21 at `/Library/Java/JavaVirtualMachines/temurin-17.jdk`. `Android/package.zsh` and `Tests/AndroidAccess/build.zsh` now use it unless `HAFI_JAVA_HOME` names another JDK. That script change is a separate commit. |
| Android lint | 0 errors and the 2 existing manifest warnings, run with `JAVA_HOME` set to the JDK 17 above. The Java compiler printed its existing deprecation note. |
| Swift lint | Zero four-space findings across 767 added lines in 9 Swift files, after formatting only the added ranges with `swift-format format --lines` and fixing semicolons and one numeric literal by hand. Repository totals are recorded as the Feature 5 baseline above. The 830 default findings on the added lines are 737 indentation, 78 line length, and 10 line breaks and 5 trailing commas from wrapping at 100 columns. Both strict runs returned 1 as expected. |

**Limitations.** Single-device mock data and a finite item vocabulary. The parser recognizes common price and stock phrases in four languages, not free-form speech. Dictation needs on-device speech support. The tests use typed and injected transcripts, not a microphone.

### Feature 6 implementation and validation

**Verification.** A review counts only when its purchase is verified. `Market.verifiedPurchase` in `Shared/Reviews.swift` reads the order behind a purchase record: the trade with the same ID, or a placed trade for the same Ask. Buyer and seller must be different existing accounts and the record must not be cancelled. When a trade exists, it must have the same buyer and seller, be completed with a completion time, and have a payment that was not refunded. A record whose Ask belongs to a placed trade with another ID duplicates that order and never counts. A legacy record without a trade, such as an older pickup or a seeded purchase, was written only when the purchase finished, so it stays verified and its review keeps counting. Open returns, declined returns that can still be disputed, disputes, cancellations and refunds all fail the check.

**Submission.** Both clients keep the existing rating form. `Market.eligible` decides whether the form and the Rate action appear, and `Market.rate` rereads it on Save. It now requires the signed-in, active buyer of a verified purchase, a seller account that still exists, a purchase dated on or before today and an open seven-day edit window. Self-reviews, other accounts, incomplete orders (including through a mirrored record), open returns or disputes and reversed orders are rejected. An edit replaces the stars on the same `Record.review`, so one order keeps one review.

**Ranking.** `Market.stars` counts reviews on verified purchases only, alongside the existing demo counts. `MatchingService.reputation` returns the same smoothed `Stars.quality` that feeds Feature 2's 35-point seller component, and every search recomputes it. A review, an edit, a return, a dispute or a refund therefore changes that component and the order of the next identical search. No score is stored. A reversed order keeps the buyer's review in the store, but the review leaves the stars, the ranking and the public review list. The shop review lists on both clients (iOS `ShopReviews`, the Android reviews page) show only reviews on verified purchases, so every review labelled verified is one the stars count. Unrated sellers keep the prior and stay in the results.

**Status note.** When a purchase has a review, the order detail (shared `OrderFlow`, both clients) and the purchase detail (iOS `ReceiptView`, the Android purchase page) show one line. It reads “Your rating counts toward this shop’s ranking.”, “Rating paused while a return or dispute is open.” or “Rating not counted. This order was refunded or cancelled.”

**Data.** There is no new stored field, rating table, duplicate stars or stored score. Seed version 13 adds a fictional example: two unrated dairy shops in Kinama, Laiterie Amahoro and Ferme Ubuntu. Each sells “Fresh milk” at 1,500 BIF per litre and uses shop details copied from the fictional Bâtir Kinama. The seed also adds one completed, unrated cash purchase of 2 litres from Ferme Ubuntu by the demo buyer, made one day earlier. The two shops tie, and the stable ID puts Laiterie Amahoro first. Older stores receive the example once, and every seeded review that counted before still counts.

**Test sequence.** Wrote the shared tests first and confirmed they failed to compile on the missing members `MatchingService.reputation`, `Market.ratingStatus` and `Market.verifiedPurchase`. The new bridge test compiled against the old code and failed at its first ranking precondition, because the fictional shops did not exist yet. Ran the commands above from `Native/` with `.build/ratings` as the output directory and `ebbf952` as the diff base.

| Check | Result |
| --- | --- |
| Shared Swift | Passed. Covered seeded reviews that counted before still counting, the seeded tie, a rating that raises the reputation and score and moves the rated shop first, an edit to 1 star with one review that moves it behind, the closed edit window on day 7 and an edit on day 6, the seller and another account being refused, a delivered but unconfirmed order (directly and through a mirrored record), a legacy pickup record duplicating a placed Ask order before and after completion, an open return, a declined return and a dispute pausing the rating, a refund removing a rating and lowering the score, the unrated seller staying in the results, a legacy `log` purchase, a self-purchase, idempotent seeding and a JSON round trip. Existing suites also passed. |
| Android Swift bridge | Passed. Signed in as the in-process demo identity, as the existing bridge test does. “Fresh milk in Kinama” lists Laiterie Amahoro, then Ferme Ubuntu with “No ratings”. The buyer's completed milk order offers Rate. Saving 5 and 5 stars returns to the order with “Edit rating” and the status note and stores one review. The same Ask then lists Ferme Ubuntu first with “5.0 ★ · 1 ratings”. Ferme Ubuntu's review page shows the review and one 5-star rating. After the buyer requests a return on the milk order, the order shows the paused note and the review page shows no review and “No ratings yet”. Run against a copy of the bridge without the review-list filter, this check failed. Existing flows also passed. |
| iPhone 17 Pro simulator | `./iphone.command` built, installed and launched the final build. The final Xcode result bundle confirmed 21 passed, 0 failed and 0 skipped, including the new `testRatingRanking`. The test types the milk Ask, checks that Laiterie Amahoro is first, opens My Orders, then Completed, rates the milk order 5 and 5 stars, finds “Edit rating” and the status note, returns to Ask and waits for Ferme Ubuntu with “5.0 ★ · 1 ratings” at the top. |
| Android API 34 | All four instrumentation modes passed on `emulator-5554`: profiles, then full, navbar and blockers, each with a manual sign-in. The full suite reported `rating/ranking`. It typed the milk Ask and found Laiterie Amahoro first with “No ratings”, opened the Completed milk order in My Orders, rated it 5 and 5 stars, found “Edit rating” and the status note, returned to Ask and found Ferme Ubuntu first with “5.0 ★ · 1 ratings”. The first full run timed out at the manual sign-in and passed when repeated. After the review-list filter was added, profiles and full were run again on the final build and passed. Navbar and blockers passed on the build before that one-line filter. Neither visits a shop review page. No launcher or System UI freeze occurred. |
| Android lint | 0 errors and the 2 existing manifest warnings, run with `JAVA_HOME` set to JDK 17. The Java compiler printed its existing deprecation note. |
| Swift lint | Four-space strict lint of the 10 changed Swift files found no new findings on the 386 added lines, after three long lines were wrapped. One `TrailingComma` report, at `SeedData.swift:494:78`, falls inside the new seed function. The unchanged base file reports the same 14 positions, including 493:78, which is past its last line (490). The one line added above shifts that report into the new range, so it is the unreliable-position artifact noted for Feature 4, not new code. Repository totals are recorded as the Feature 6 baseline above. Both strict runs returned 1 as expected. |

**Limitations.** Single-device mock data. Verification reads this device's orders and records, so production should check purchases and recompute reputation on the server. A dispute has no resolution action in this preview, so a disputed order's rating stays paused.
