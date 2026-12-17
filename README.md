# Hafi native previews

Double-click **Open Hafi.command** on this Mac to launch the iPhone 17 Pro and Pixel 3a previews. Apple’s Devices window and the Android emulator can stay open at the same time. Neither build needs a browser, Flutter or a local server.

## Try Ask

The five tabs are Ask, Requests, Shop, Profile and More. Open Profile to edit your details, photo and working days. The iPhone and Pixel keep independent data on the device. New accounts have empty private histories. The supplied test login has sample history.

1. Enter “Fix 2 sockets in Kinama today” or “Nahitaji fundi wa umeme Kinama leo”. iOS suggests details while you type. On Android, tap **Suggest details**. Review the category, location, quantity and urgency. The budget is optional and covers the whole Ask. An empty address uses your default neighbourhood.
2. Try “phone” for one clarification, “Deux sacs de ciment à Kinama maintenant” for goods or “Nkeneye umuceri i Kinama ubu” for rice. Try “transport” and “mechanic” on the demo account to see a cancellation and a low rating. Select one provider to ask again or leave everyone matched.
3. Tap **Send Ask**. Prices include sample tax and quantity. Matching offers simulate immediate responses. An unmatched request stays open. Open **Requests → My Asks** to chat locally, accept a price and continue to checkout, or close without buying. A completed purchase is included in spending. Sharing a French message is a separate manual action.
4. In Shop owner, enter a listing name, optionally add a picture and select **Generate with AI**. Both descriptions are editable. In Reports, change the period to recalculate the summary.

## Device support and mock AI

- Dictation uses Apple Speech or the installed Android speech recognizer. Choose English, French, Swahili or Kirundi. Recognition and network use depend on the device, language packs and OS service. The OS may process audio remotely. Type instead when the device lacks support. Check the transcript before sending.
- Camera and system photo pickers store compressed copies inside the app. The Android delegated camera intent returns a thumbnail. Remove a preview to exclude it. The Ask limit is five, and listings accept one. Location uses a one-time approximate coordinate pair, which can be replaced by a typed address.
- Native/Shared/AIService.swift implements local mocks for text, basic picture colour cues, matching, copy and report summaries. It recognises selected phrases in the four languages. The photo heuristic can be wrong and does not identify objects reliably. The UI mainly uses English. Provider distances are sample values, with an extra match for the same named neighbourhood. Calendars use recurring working days and simulated availability. No live delivery estimates, messaging or reservations exist.
- Matching receives public offers, the active buyer’s own purchases and Asks. Reporting uses that account’s spending or sales. Comparisons use the same elapsed days of the preceding calendar interval, capped at its end. No AI key is needed. A future model must run behind an authenticated backend with its secret in the server environment and server-enforced account isolation.
- Native/Shared/SeedData.swift holds the fictional catalogue, demo account and twelve calendar months of history. The initializer and both device restore paths call installSeeds once per store. Remove that bootstrap when replacing local accounts with the backend. Existing simulator stores keep data until migrated. Shared listing IDs let the owner and buyer see the same edits.

## User marketplace

The animated placeholder mark plays at launch. Each cold start opens Sign In. Use the requested test email and password, or create a local phone account. The preview uses 123456 for the fake OTP. Middle name is optional. Return with the same phone and password. Google and Apple are visual previews only. Use fictitious data. Demo records and credential verifiers are stored on this device and are unsuitable for production.

Everyone can switch between Shop owner and Buyer in Shop. Add or edit services and goods, enter pre-tax BIF prices and a percentage tax rate, and set availability. A disabled listing is hidden. An unavailable listing is visible but cannot be purchased. The Buyer tab shows your own enabled listings too. Use a different local account to simulate buying one of them. Each profile has a repeating weekly work schedule and a calendar. Orders simulate business events locally without transferring money.

More includes Chats, Favorites, Settings, in-app Notifications, Reports, History and Sign Out. New marketplace screens use English. Some navigation and request labels also support French. The test account includes fictional purchase history. New accounts start empty. A purchase with an invoice offers a PDF via the iOS Files picker or Android document picker. The sample invoice is not a fiscal document. The report download remains disabled.

Weekly begins Monday. Monthly begins on the first. Three and six months include the current partial calendar month and the preceding two or five months. Yearly means January 1 through today. The reporting day follows Bujumbura time. Tax rounds to whole BIF per line. Reports count completed checkout orders on the completion date. Standalone documents count on their issue date, including unpaid and partially paid documents. Payments update the outstanding balance. Credit notes reverse the amount, tax and withholding on the credit date. Drafts and undocumented orders are excluded.

## Service duration pricing

- In **Shop → Shop owner**, edit **Socket installation** or create a service. Add an hourly, daily, custom multi-day, weekly, monthly or yearly price. Each option has its own VAT, minimum number of periods, note and availability switch. Save the option and the listing. Services without duration options keep their fixed price.
- Manual pricing sets the pre-tax amount for one period. Automatic pricing for multi-day and longer periods multiplies the daily rate by the actual number of calendar days. One month from January 31 ends on the last day of February at the same time. Search compares the minimum bookable totals including VAT and uses today for estimates. Checkout recalculates for the selected start. An accepted offer keeps its agreed amount.
- In **Shop → Buyer**, try **Equipment rental** for three days. At 25 000 FBu per day, the invoice shows 75 000 FBu plus 13 500 FBu VAT, totalling 88 500 FBu. Try **Car rental** for weekly and automatic monthly pricing, **Cleaner** for yearly pricing and **Electrician** for a two-hour minimum.
- Starts use whole hours in Bujumbura time. The booking occupies a continuous interval across all the provider’s services. Every date touched must be a working day. A second booking can start exactly when the previous one ends. Cancellation and refund reopen the interval. This preview enforces conflicts on one device. Production needs an atomic reservation on the server before charging across devices.

## Orders and payments

Both apps use the same Swift order and payment logic. The seeded demo includes buyer, seller and rider examples. Devices have separate data. Register two accounts on one device to play both sides of a new sale. The fictional seeded providers cannot sign in or answer new orders automatically.

- **Shop → Buyer** offers a cart grouped by seller, My Orders, and product and service search. For goods, try Rice or Cement. Change quantities, choose pickup, seller delivery or a Hafi rider, then review tax, delivery and the total. For services, pick an available time in the provider’s weekly calendar. A booked slot is unavailable for a second order.
- **Payment** uses a local wallet prompt or a simulated card token selector. Try a decline and retry. No card credentials are collected. Cash is available only for seller delivery and shop pickup. Cash reserves stock until the seller confirms receipt, when stock is deducted. Electronic payments deduct stock immediately. Cancellation and refunds restore deducted stock once.
- **Shop → Shop owner** has Order management, Delivery jobs and Delivery settings. Set seller fees or add a vehicle, rider fee and active transport listing. Follow the status actions. A rider accepts an assigned job after the seller accepts and can collect once the seller is preparing the order.
- **My Orders** links the chat, invoice, timeline, return evidence and verified review. Buyer confirmation or automatic completion releases held funds. Returns pause automatic completion. If a return is declined, the buyer can open a dispute. Admin resolution is outside this preview. A claim after release simulates recovering the earlier payout into a hold. Actual recovery would require payment-provider support. Cash refunds are confirmed in person.
- **More → Notifications** shows participant-specific updates. Device notifications are opt-in local alerts for the current account. The SMS preview flag identifies paid, on-the-way and delivered alerts. The app never sends SMS or remote push. Deadline checks run locally during use and resume on reopening. A production service must own scheduled jobs, authorization, escrow, stock, messaging and durable payment callbacks.

Native/Shared/OrderConfig.swift sets the two-hour acceptance limit, 48-hour completion window from delivery or job completion, three-day return period from the same event and seller commission settings. OrderService.swift validates the actor and stage. PaymentService.swift and NotificationService.swift are local integration boundaries. OrderFlow.swift supplies actions to both native interfaces. SeedData.swift contains the fixtures.

## Commission and Seller Wallet

Go to **Shop → Shop owner → Seller Wallet**. Choose All shops or an individual shop. The demo owner has a primary shop and Atelier Gihosha. In the listing editor, select the wallet for each service or product. Goods from separate shops check out separately. These are accounting branches under the same seller profile, with shared contact and billing details. Creating additional shop profiles is outside this preview.

- The example settings in `Native/Shared/OrderConfig.swift` are 500 basis points (5%), a 10 000 FBu cash debt limit per shop, an 80% reminder and a 2 000 FBu withdrawal minimum. Category overrides take precedence. The order stores the rate at checkout. Commission rounds once to the nearest franc on the entire amount, including VAT and delivery. Buyers pay no Hafi fee. Their invoices and receipts remain unchanged.
- Digital releases credit the order, deduct commission, then pay down that shop's cash commission from the proceeds. Cash received records debt immediately. Crossing the reminder threshold triggers a private seller notification. Above the limit only new cash acceptances are paused.
- **Settle now** clears outstanding cash commission. **Withdraw** pays the positive net amount (available less owed) subject to the minimum. Withdrawing reserves what is owed without settling it. Both actions simulate mobile money. No funds move.
- **Transaction history** shows changes in net balance. Automatic netting reduces available and owed equally. Refunds and disputes append corrections. A reversal after payout can produce a negative balance. Monthly statements show opening debt, order charges and credits, settlements (including deductions from releases) and remaining debt. Download is a placeholder.
- **Sales & taxes** reports completed sales by completion date and offsets reversed sales when reversed. Cash commission can appear on a statement before completion. The existing billed totals and taxes follow document dates and credits.

`WalletService.swift` implements a local demonstration only. Production must authenticate ownership on the backend, recompute all rates, amounts and balances from trusted records, and atomically post immutable ledger entries and order changes. Deduplicate gateway callbacks, persist transaction references and reconcile transfers with the payment provider before confirming them. Never trust a client balance or ship a payment credential with the app.

## Invoices and receipts

1. In the Profile tab, enter contact details, an optional tax identification number (TIN), VAT registration, preferred document language and terms. A tax invoice requires both VAT registration and a nonblank TIN. Other sellers issue receipts. A business buyer can supply their TIN in the same profile.
2. Order payments automatically issue a paid document, including when the seller confirms cash. Refunds create linked credit notes. For these orders use the order's return actions. Shop → Shop owner → Invoices also lets the seller start a draft for a completed order with no document. The seeded demo account has a draft, an unbilled sale and examples of issued documents.
3. Review the item, unit, discount, quantity, tax, due date, withholding and terms. Listing prices are before tax. A negotiated offer is an inclusive total. The linked listing supplies its tax rate when available. Issue allocates the next seller-specific number for that document type. R, T and C identify receipts, tax invoices and credits. The series continue across years.
4. Record partial payments or settle the remaining balance. Issued content is locked. Issue a full credit note to cancel the original. The original and its payments remain available for reconciliation. A refund is separate.
5. In Shop → Buyer → Invoices, filter by seller, status or date. Open a document, switch between English and French, follow its reference, preview, download or share the PDF, or open the seller chat. User-entered item names and terms keep their original language.

Shared/InvoiceService.swift controls document access and transitions. Sources/HafiKernel/TaxConfig.swift holds the Burundi preview VAT default and country settings. Other markets have no configured default rate yet. Shared/DocumentPDF.swift generates the PDF and QR code. Shared/SeedData.swift provides local fixtures. iOS/Billing.swift and Android/Bridge.swift provide the two native flows.

The QR opens a Hafi link and checks the signed-in participant’s local record. It cannot certify a printed amount or verify a different device’s data. Tax authority validation is a placeholder. Before production, move issuance, seller identity, sequence allocation, audit history, payment updates and verification to an authenticated backend with atomic transactions and idempotent retries. Add the applicable tax authority integration there. Clearing application data resets the local ledger.

## Source

- Native/Shared/Hafi.swift defines requests, quotes, state, validation, language and the Android screen descriptions. The iOS views use SwiftUI directly with native tab, form, toolbar and navigation components. iOS 26 and later use Liquid Glass with a standard button fallback on older systems.
- Native/iOS/Hafi.xcodeproj opens in Xcode. The SwiftUI interface runs on iOS 17 and later. Native/iphone.command builds and launches the simulator target. Override IPHONE_ID for another iPhone.
- Native/Package.swift is one Swift package for both apps. Sources/HafiKernel holds shared basics such as days, the clock, BIF formatting, tax math and member IDs. Shared/ is the temporary HafiLegacy target with the rest of the shared code. The iOS app links the package, and Android builds libhafi.so from it (docs/modular-monolith-plan.md).
- Native/Android uses a Swift shared library and JNI with Java Android Views. Native/android.command builds when sources change, installs and launches on the ARM64 emulator. Default target emulator-5554. Override HAFI_DEVICE to use an existing device serial. Minimum API 28. The script uses Android SDK 34, Java 17 (Homebrew Temurin, or set HAFI_JAVA_HOME) and the existing Android debug keystore. The signed debug APK is in Native/.build/android/Hafi.apk.
- Android rebuilds use the Swift 6.4.3 release compiler, Swift Android SDK and Android NDK r30 extracted in Native/.tools. Those SDKs are local build dependencies and are excluded from source control. Keep the project in place to preserve SDK links. No global toolchain selection changed.
- Run the Swift checks from Native with swift build --product FlowTests && .build/debug/FlowTests. Tests/snapshot.zsh runs the stored-data fixtures and the behaviour snapshot.

These are local demo builds for the simulators. Prices are illustrative. No remote accounts, server, SMS, push, payment processing or production signing is included.

Run Native/test-ios.zsh to exercise the five iOS tabs and the buyer and shop workflow in a temporary in-memory session.

Shared/Marketplace.swift contains the shared marketplace, report intervals and order history. Account.swift and Commerce.swift present these in SwiftUI. Android/Bridge.swift provides the same operations for Android. For bridge tests, run swift build --product AndroidFlowTests && .build/debug/AndroidFlowTests from Native.

## Fresh checkout

Run `cd Native && ./prepare.zsh` before direct Xcode or Swift builds. Launcher scripts also run this step. A clean checkout creates an ignored LocalDemo.swift with a non-login fixture. Register locally or launch the iOS preview with both -HafiUITest and -HafiSeedTest for isolated sample data. Test credentials on the original Mac are private. Set HAFI_STORE_PASSWORD locally for the Android debug keystore. The SDKs in .tools and simulator IDs are machine-specific. Set IPHONE_ID and HAFI_DEVICE as needed.

## Favorites and verified ratings

Open Shop → Buyer and search by shop name, item or category. A listing links to its provider’s shop ratings, working calendar, bookmark and heart. Either save action adds the shop to More → Favorites. Toggle them separately. Ask again starts a draft for the selected provider using a recent purchase or an available listing.

Open History & invoices and select a completed purchase. Rate the shop and the service in one submission with an optional public comment and picture. A review belongs to a single completed order. The seven-day edit window uses Bujumbura calendar days, including the submission day. An edit preserves its original date, owner reply and reports. Shop → Shop owner → Shop reviews allows a single public reply. Reports for fake or abusive content stay local.

RankingConfig.swift centralizes tuning. Search and Ask share a weighted score with a smoothed star average, diminishing returns on review count, listing-level review evidence, proximity, calendar readiness and a small boost for the first 30 days. A Top rated label requires five ratings and a 4.5 average by default. The initial histogram includes anonymous demo counts alongside individual verified sample reviews. Seeded distances are illustrative. Unmeasured distances use a neighbourhood estimate.

## Requests and messaging

Requests → My Asks reuses the buyer history. Nearby Asks shows other buyers’ open requests with filters for category, proximity and urgency. Pick a working date and send a quote and short message. Open Chats from the message icon or More to search by name, negotiate, share media and block or report a user. Profile pictures appear when available, with initials otherwise. The buyer can accept the latest quote in either the room or My Asks. Accepting opens checkout directly. Reopen it from My Asks, the chat or My Orders. A directed Ask appears only to the selected seller. Only fictional shops respond automatically.

ChatService.swift is a same-device mock. Switch between two local accounts to try both sides. Files live in the app sandbox. Messages, flags and unread counts do not sync or go to a moderation team. The seller sees a neighbourhood until the buyer accepts. Do not put sensitive details into free text, images or voice notes.

## Before a real backend goes live

- Authenticate both roles and scope every read and mutation to its authorized participant. Return a sanitized Nearby projection. Keep exact coordinates and media private, grant precise location only to the accepted provider and enforce blocks in both directions.
- Verify order completion, buyer identity and distinct seller identity on the server. Enforce one review per order and one owner reply per review with database uniqueness constraints. Apply the original submission deadline using server time and reject edits to ownership, order ID or timestamp. Never accept client-supplied rating totals or aggregate counts.
- Make offer acceptance transactional. Reject stale offers and closed Asks, verify availability and deliver messages only to participants. Use private uploads, abuse reporting, moderation and per-user read receipts. Keep adjustable values in a versioned server configuration. Verified-order rules must remain fixed.
