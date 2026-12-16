# Hafi AI matching plan

**Plan approved.** Feature 1 starts on `feature/ai-matching` from the merged `develop` commit `1a63d65`. Only request understanding is in scope for this commit. All processing stays local. No release build, backend integration or merge is part of this work. The following inventory describes the app before Feature 1.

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

**Stop rule.** A failure, skipped test, unavailable required runner or incomplete lint run blocks completion and the next feature. Fix and rerun the full checks. If blocked, record and report the exact blocker. Passing local mocks does not verify production AI, cross-device stock or remote notifications.

## Implementation log

| Feature | Built | Tests added | Results | Unfinished or unverified |
| --- | --- | --- | --- | --- |
| 1. Understanding | Local request interpretation on both platforms | Shared, bridge, iOS and Android tests below | See validation below | Repository-wide strict Swift lint remains open. Stop before Feature 2. |
| 2. Matching | Pending | None | Not run | Eligibility, score and chat |
| 3. Stock | Pending | None | Not run | Inventory and reminders |
| 4. Past sellers | Pending | None | Not run | Sale history and fallback |
| 5. Listing | Pending | None | Not run | Prefill and confirmation |
| 6. Ratings | Pending | None | Not run | Completion checks and ranking |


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
| Swift lint | Full default `swift-format lint --strict` returned 1 with 44,842 diagnostics, down from 44,968 at the base commit. With four-space indentation and a 120-column line length the strict run returned 1 with 35,873 diagnostics versus 36,546 at the base. None of the four-space diagnostics point at an added line. This is a repository-wide lint failure, not a passing gate. The new provider passes strict lint with the four-space configuration. |

**Reproduction.** Use Xcode 27.2, Swift 6.4.2, swift-format 6.4.4, javac 17.0.9 and Android lint 8.3.0. Run from `Native/` with local demo configuration and the debug signing environment already set. The shell commands below keep test artifacts in ignored build folders. The Android runner README gives the manual sign-in steps.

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
