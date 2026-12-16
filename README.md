# Hafi native previews

Double-click **Open Hafi.command** on this Mac to launch the iPhone 17 Pro and Pixel 3a previews. Apple’s Devices window and the Android emulator can stay open at the same time. Neither build needs a browser, Flutter or a local server.

## Try Ask

Use the four tabs to Ask, manage Requests, switch Shop roles or open More. The iPhone and Pixel keep independent data on the device. New accounts have empty private histories. The supplied test login has sample history.

1. Enter “Fix 2 sockets in Kinama today” or “Nahitaji fundi wa umeme Kinama leo”. iOS suggests details while you type. On Android, tap **Suggest details**. Review the category, location, quantity and urgency. The budget is optional and covers the whole Ask. An empty address uses your default neighbourhood.
2. Try “phone” for one clarification, “Deux sacs de ciment à Kinama maintenant” for goods or “Nkeneye umuceri i Kinama ubu” for rice. Try “transport” and “mechanic” on the demo account to see a cancellation and a low rating. Select one provider to ask again or leave everyone matched.
3. Tap **Send Ask**. Prices include sample tax and quantity. Matching offers simulate immediate responses. An unmatched request stays open. Open **Requests → My Asks** to chat locally, accept, mark completed, review, or close without buying. A completed purchase is included in spending. Sharing a French message is a separate manual action.
4. In Shop owner, enter a listing name, optionally add a picture and select **Generate with AI**. Both descriptions are editable. In Reports, change the period to recalculate the summary.

## Device support and mock AI

- Dictation uses Apple Speech or the installed Android speech recognizer. Choose English, French, Swahili or Kirundi. Recognition and network use depend on the device, language packs and OS service. The OS may process audio remotely. Type instead when the device lacks support. Check the transcript before sending.
- Camera and system photo pickers store compressed copies inside the app. The Android delegated camera intent returns a thumbnail. Remove a preview to exclude it. The Ask limit is five, and listings accept one. Location uses a one-time approximate coordinate pair, which can be replaced by a typed address.
- Native/Shared/AIService.swift implements local mocks for text, basic picture colour cues, matching, copy and report summaries. It recognises selected phrases in the four languages. The photo heuristic can be wrong and does not identify objects reliably. The UI mainly uses English. Provider distances are sample values, with an extra match for the same named neighbourhood. Calendars use recurring working days and simulated availability. No live delivery estimates, messaging or reservations exist.
- Matching receives public offers, the active buyer’s own purchases and Asks. Reporting uses that account’s spending or sales. Comparisons use the same elapsed days of the preceding calendar interval, capped at its end. No AI key is needed. A future model must run behind an authenticated backend with its secret in the server environment and server-enforced account isolation.
- Native/Shared/SeedData.swift holds the fictional catalogue, demo account and twelve calendar months of history. The initializer and both device restore paths call installSeeds once per store. Remove that bootstrap when replacing local accounts with the backend. Existing simulator stores keep data until migrated. Shared listing IDs let the owner and buyer see the same edits.

## User marketplace

The animated placeholder mark plays at launch. Each cold start opens Sign In. Use the requested test email and password, or create a local phone account. The preview uses 123456 for the fake OTP. Middle name is optional. Return with the same phone and password. Google and Apple are visual previews only. Use fictitious data. Demo records and credential verifiers are stored on this device and are unsuitable for production.

Everyone can switch between Shop owner and Buyer in Shop. Add or edit services and goods, enter pre-tax BIF prices and a percentage tax rate, and set availability. A disabled listing is hidden. An unavailable listing is visible but cannot be purchased. The Buyer tab shows your own enabled listings too. Use a different local account to simulate buying one of them. Each profile has a repeating weekly work schedule and a calendar. Simulated purchases record order history without moving money. Issued documents drive reports.

More includes Profile, Settings, in-app Notifications, Reports, History and Sign Out. New marketplace screens use English. Some navigation and request labels also support French. The test account includes fictional purchase history. New accounts start empty. A purchase with an invoice offers a PDF via the iOS Files picker or Android document picker. The sample invoice is not a fiscal document. The report download remains disabled.

Weekly begins Monday. Monthly begins on the first. Three and six months include the current partial calendar month and the preceding two or five months. Yearly means January 1 through today. The reporting day follows Bujumbura time. Tax rounds to whole BIF per line. Reports count the full issued amount on the issue date, including unpaid and partially paid documents. Payments update the outstanding balance. Credit notes reverse the amount, tax and withholding on the credit date. Drafts and undocumented orders are excluded.

## Invoices and receipts

1. In More → Profile, enter contact details, an optional tax identification number (TIN), VAT registration, preferred document language and terms. A tax invoice requires both VAT registration and a nonblank TIN. Other sellers issue receipts. A business buyer can supply their TIN in the same profile.
2. Accepting a response in My Asks or a chat price offer creates a seller-only draft. Switch to the seller account on the same device to review it. Shop → Shop owner → Invoices also lets the seller start a draft for a completed order with no document. The seeded demo account has a draft, an unbilled sale and examples of issued documents.
3. Review the item, unit, discount, quantity, tax, due date, withholding and terms. Listing prices are before tax. A negotiated offer is an inclusive total. The linked listing supplies its tax rate when available. Issue allocates the next seller-specific number for that document type. R, T and C identify receipts, tax invoices and credits. The series continue across years.
4. Record partial payments or settle the remaining balance. Issued content is locked. Issue a full credit note to cancel the original. The original and its payments remain available for reconciliation. A refund is separate.
5. In Shop → Buyer → Invoices, filter by seller, status or date. Open a document, switch between English and French, follow its reference, preview, download or share the PDF, or open the seller chat. User-entered item names and terms keep their original language.

Shared/InvoiceService.swift controls document access and transitions. Shared/TaxConfig.swift holds the Burundi preview VAT default and country settings. Other markets have no configured default rate yet. Shared/DocumentPDF.swift generates the PDF and QR code. Shared/SeedData.swift provides local fixtures. iOS/Billing.swift and Android/Bridge.swift provide the two native flows.

The QR opens a Hafi link and checks the signed-in participant’s local record. It cannot certify a printed amount or verify a different device’s data. Tax authority validation is a placeholder. Before production, move issuance, seller identity, sequence allocation, audit history, payment updates and verification to an authenticated backend with atomic transactions and idempotent retries. Add the applicable tax authority integration there. Clearing application data resets the local ledger.

## Source

- Native/Shared/Hafi.swift defines requests, quotes, state, validation, language and the Android screen descriptions. The iOS views use SwiftUI directly with native tab, form, toolbar and navigation components. iOS 26 and later use Liquid Glass with a standard button fallback on older systems.
- Native/iOS/Hafi.xcodeproj opens in Xcode. The SwiftUI interface runs on iOS 17 and later. Native/iphone.command builds and launches the simulator target. Override IPHONE_ID for another iPhone.
- Native/Android uses a Swift shared library and JNI with Java Android Views. Native/android.command builds when sources change, installs and launches on the ARM64 emulator. Default target emulator-5554. Override HAFI_DEVICE to use an existing device serial. Minimum API 28. The script uses Android SDK 34, Android Studio’s Java 17 runtime and the existing Android debug keystore. The signed debug APK is in Native/.build/android/Hafi.apk.
- Android rebuilds use the Swift 6.4.3 release compiler, Swift Android SDK and Android NDK r30 extracted in Native/.tools. Those SDKs are local build dependencies and are excluded from source control. Keep the project in place to preserve SDK links. No global toolchain selection changed.
- Run the Swift checks from Native with swiftc Shared/*.swift Tests/main.swift -o .build/flow-tests && .build/flow-tests.

These are local demo builds for the simulators. Prices are illustrative. No remote accounts, server, SMS, push, payment processing or production signing is included.

Run Native/test-ios.zsh to exercise the four iOS tabs and the buyer and shop workflow in a temporary in-memory session.

Shared/Marketplace.swift contains the shared marketplace, report intervals and order history. Account.swift and Commerce.swift present these in SwiftUI. Android/Bridge.swift provides the same operations for Android. For bridge tests, run swiftc Shared/*.swift Android/Bridge.swift Tests/AndroidFlow.swift -o .build/android-test && .build/android-test from Native.

## Fresh checkout

Run `cd Native && ./prepare.zsh` before direct Xcode or Swift builds. Launcher scripts also run this step. A clean checkout creates an ignored LocalDemo.swift with a non-login fixture. Register locally or launch the iOS preview with both -HafiUITest and -HafiSeedTest for isolated sample data. Test credentials on the original Mac are private. Set HAFI_STORE_PASSWORD locally for the Android debug keystore. The SDKs in .tools and simulator IDs are machine-specific. Set IPHONE_ID and HAFI_DEVICE as needed.

## Favorites and verified ratings

Open Shop → Buyer and search by shop name, item or category. A listing links to its provider’s shop ratings, working calendar, bookmark and heart. Either save action adds the shop to More → Favorites. Toggle them separately. Ask again starts a draft for the selected provider using a recent purchase or an available listing.

Open History & invoices and select a completed purchase. Rate the shop and the service in one submission with an optional public comment and picture. A review belongs to a single completed order. The seven-day edit window uses Bujumbura calendar days, including the submission day. An edit preserves its original date, owner reply and reports. Shop → Shop owner → Shop reviews allows a single public reply. Reports for fake or abusive content stay local.

RankingConfig.swift centralizes tuning. Search and Ask share a weighted score with a smoothed star average, diminishing returns on review count, listing-level review evidence, proximity, calendar readiness and a small boost for the first 30 days. A Top rated label requires five ratings and a 4.5 average by default. The initial histogram includes anonymous demo counts alongside individual verified sample reviews. Seeded distances are illustrative. Unmeasured distances use a neighbourhood estimate.

## Requests and messaging

Requests → My Asks reuses the buyer history. Nearby Asks shows other buyers’ open requests with filters for category, proximity and urgency. Pick a working date and send a quote and short message. Open Chats from the message icon or More to search by name, negotiate, share media and block or report a user. Profile pictures appear when available, with initials otherwise. The buyer can accept the latest quote in either the room or My Asks. Confirm completion in My Asks to create the purchase. A directed Ask appears only to the selected seller. Only fictional shops respond automatically.

ChatService.swift is a same-device mock. Switch between two local accounts to try both sides. Files live in the app sandbox. Messages, flags and unread counts do not sync or go to a moderation team. The seller sees a neighbourhood until the buyer accepts. Do not put sensitive details into free text, images or voice notes.

## Before a real backend goes live

- Authenticate both roles and scope every read and mutation to its authorized participant. Return a sanitized Nearby projection. Keep exact coordinates and media private, grant precise location only to the accepted provider and enforce blocks in both directions.
- Verify order completion, buyer identity and distinct seller identity on the server. Enforce one review per order and one owner reply per review with database uniqueness constraints. Apply the original submission deadline using server time and reject edits to ownership, order ID or timestamp. Never accept client-supplied rating totals or aggregate counts.
- Make offer acceptance transactional. Reject stale offers and closed Asks, verify availability and deliver messages only to participants. Use private uploads, abuse reporting, moderation and per-user read receipts. Keep adjustable values in a versioned server configuration. Verified-order rules must remain fixed.
