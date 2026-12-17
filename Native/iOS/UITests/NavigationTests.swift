import XCTest

final class NavigationTests: XCTestCase {
    // Verify actual reachability, not just presence in the accessibility tree.
    @MainActor private func reach(_ target:XCUIElement,in app:XCUIApplication,limit:Int=9,sheet:Bool=false,file:StaticString=#filePath,line:UInt=#line){
        let tabs=app.tabBars.firstMatch
        // A modal covers the root tab bar, which can remain in the accessibility tree.
        let bottom=(!sheet && tabs.exists) ? tabs.frame.minY:app.frame.maxY
        for _ in 0..<limit {
            if target.exists {
                if target.isHittable && target.frame.maxY<=bottom && target.frame.minY>=0 {return}
                if target.frame.minY<0 {app.swipeDown(velocity:.slow);continue}
                if target.frame.minY<=bottom {
                    let from=app.coordinate(withNormalizedOffset:CGVector(dx:0.55,dy:0.68))
                    let to=app.coordinate(withNormalizedOffset:CGVector(dx:0.55,dy:0.42))
                    from.press(forDuration:0.1,thenDragTo:to,withVelocity:.slow,thenHoldForDuration:0.15)
                    continue
                }
            }
            app.swipeUp(velocity:.fast)
        }
        XCTFail("Could not fully reveal \(target)",file:file,line:line)
    }

    @MainActor func testPhotoCrop() throws {
        let app=XCUIApplication()
        app.launchArguments=["-HafiUITest","-HafiSeedTest"]
        app.launch()
        let profile=app.tabBars.firstMatch.buttons["Profile"]
        XCTAssertTrue(profile.waitForExistence(timeout:10));profile.tap()
        for (title,ratio) in [("Profile picture","Crop square"),("Profile banner","Crop banner")] {
            app.buttons[title].firstMatch.tap()
            app.buttons["Photo library"].firstMatch.tap()
            XCTAssertTrue(app.buttons["Cancel"].firstMatch.waitForExistence(timeout:5))
            let grid=app.otherElements["PXGGridLayout-Group"].firstMatch
            guard grid.waitForExistence(timeout:5) else{throw XCTSkip("Simulator photo library needs an image")}
            grid.coordinate(withNormalizedOffset:CGVector(dx:0.16,dy:0.18)).tap()
            let use=app.buttons["Use photo"].firstMatch
            XCTAssertTrue(use.waitForExistence(timeout:6))
            XCTAssertTrue(app.navigationBars[ratio].exists)
            app.sliders.firstMatch.adjust(toNormalizedSliderPosition:0.3)
            use.tap()
            let menu=app.buttons[title].firstMatch
            XCTAssertTrue(menu.waitForExistence(timeout:5));menu.tap()
            app.buttons["Remove"].firstMatch.tap()
        }
    }

    @MainActor func testProfileSettings(){
        let app=XCUIApplication()
        app.launchArguments=["-HafiUITest","-HafiSeedTest"]
        app.launch()
        let tabs=app.tabBars.firstMatch.buttons
        XCTAssertTrue(tabs["Profile"].waitForExistence(timeout:10));tabs["Profile"].tap()
        for title in ["Profile picture","Profile banner"] {
            let button=app.buttons[title].firstMatch
            reach(button,in:app);button.tap()
            let remove=app.buttons["Remove"].firstMatch
            XCTAssertTrue(remove.waitForExistence(timeout:3));remove.tap()
        }
        tabs["Shop"].tap()
        app.buttons["Shop Profile"].firstMatch.tap()
        let shop=app.buttons.containing(NSPredicate(format:"label CONTAINS '100% complete'")).firstMatch
        XCTAssertTrue(shop.waitForExistence(timeout:4));shop.tap()
        let name=app.descendants(matching:.any)["shop.name"].firstMatch
        reach(name,in:app);name.tap();name.typeText(" Test")
        app.navigationBars.buttons["Save"].tap()
        XCTAssertTrue(app.alerts["Shop profile saved."].waitForExistence(timeout:4));app.alerts.buttons["OK"].tap()
        app.swipeDown()
        app.buttons["Public shop page"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Shop reviews"].waitForExistence(timeout:5))
        tabs["More"].tap();app.buttons["Settings"].tap()
        let delete=app.buttons["Delete account"].firstMatch
        reach(delete,in:app);delete.tap()
        XCTAssertTrue(app.staticTexts["Delete your Hafi account?"].waitForExistence(timeout:5))
        app.buttons["Proceed"].tap()
        XCTAssertTrue(app.buttons.containing(NSPredicate(format:"label CONTAINS 'Active orders'")).firstMatch.waitForExistence(timeout:5))
        XCTAssertFalse(app.buttons["Continue"].exists)
    }

    @MainActor func testCleanAccount(){
        let app=XCUIApplication()
        let start=UUID().uuidString,changed=UUID().uuidString+"a1"
        app.launchArguments=["-HafiUITest","-HafiSeedTest","-HafiCleanTest"]
        app.launchEnvironment["HAFI_TEST_INPUT"]=start
        app.launch()
        let more=app.tabBars.firstMatch.buttons["More"]
        XCTAssertTrue(more.waitForExistence(timeout:10));more.tap()
        app.buttons["Settings"].tap()
        app.buttons["Change password"].tap()
        for (label,value) in [("Current password",start),("New password",changed),("Confirm new password",changed)]{
            let field=app.secureTextFields[label].firstMatch
            field.tap();field.typeText(value)
        }
        let save=app.buttons["Save password"]
        save.tap()
        XCTAssertTrue(app.alerts["Password changed"].waitForExistence(timeout:5))
        app.alerts.buttons["Done"].tap()
        let delete=app.buttons["Delete account"].firstMatch
        reach(delete,in:app);delete.tap()
        app.buttons["Proceed"].tap();app.buttons["Continue"].tap()
        let word=app.textFields["Type DELETE"];word.tap();word.typeText("DELETE")
        let proof=app.secureTextFields["Current password"].firstMatch
        proof.tap();proof.typeText(changed)
        app.buttons["Delete account"].firstMatch.tap()
        app.alerts.buttons["Yes, delete my account"].tap()
        let restore=app.buttons["Restore my account"]
        XCTAssertTrue(restore.waitForExistence(timeout:5));restore.tap()
        XCTAssertTrue(more.waitForExistence(timeout:5))
    }

    @MainActor func testAccessAndReturn() {
        let app=XCUIApplication()
        app.launchArguments=["-HafiUITest","-HafiSeedTest"]
        app.launch()
        let tabs=app.tabBars.firstMatch.buttons
        XCTAssertTrue(tabs["Ask"].waitForExistence(timeout:10))
        let send=app.buttons["Send Ask"].firstMatch
        reach(send,in:app)
        XCTAssertLessThanOrEqual(send.frame.maxY,app.tabBars.firstMatch.frame.minY)
        tabs["More"].tap()
        let alerts=app.buttons["Notifications"].firstMatch
        reach(alerts,in:app);alerts.tap()
        let order=app.buttons["noticeOrder"].firstMatch
        XCTAssertTrue(order.waitForExistence(timeout:4))
        reach(order,in:app);order.tap()
        XCTAssertTrue(app.navigationBars["Order details"].waitForExistence(timeout:5))
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Notifications"].waitForExistence(timeout:4))
        app.navigationBars.buttons.firstMatch.tap()
        let logout=app.buttons["Sign Out"].firstMatch
        reach(logout,in:app)
        XCTAssertLessThanOrEqual(logout.frame.maxY,app.tabBars.firstMatch.frame.minY)
        tabs["Shop"].tap()
        app.segmentedControls.buttons["Buyer"].tap()
        let field=app.textFields["Search shops or services"].firstMatch
        reach(field,in:app);field.tap();field.typeText("unmatchedservice\n")
        let reset=app.buttons["Reset search"].firstMatch
        reach(reset,in:app);reset.tap()
        XCTAssertFalse(reset.exists)
    }

    @MainActor func testStockReminder() {
        let app = XCUIApplication()
        app.launchArguments = ["-HafiUITest", "-HafiSeedTest"]
        app.launch()
        let tabs = app.tabBars.firstMatch.buttons
        XCTAssertTrue(tabs["More"].waitForExistence(timeout: 10))
        tabs["More"].tap()
        let alerts = app.buttons["Notifications"].firstMatch
        reach(alerts, in: app)
        alerts.tap()
        // The seeded demo listing has not been checked for over a week.
        let notice = app.buttons["noticeStock"].firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 6))
        XCTAssertTrue(notice.label.contains("PVC elbow 25 mm"))
        reach(notice, in: app)
        notice.tap()
        let name = app.textFields["listingName"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(name.value as? String, "PVC elbow 25 mm")
        app.buttons["Cancel"].firstMatch.tap()
        let confirm = app.buttons["confirmStock"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 4))
        reach(confirm, in: app)
        confirm.tap()
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 4))
        XCTAssertTrue(app.buttons["noticeStock"].firstMatch.exists)
    }

    @MainActor func testPastSellers() {
        let app = XCUIApplication()
        app.launchArguments = ["-HafiUITest", "-HafiSeedTest"]
        app.launch()
        let input = app.descendants(matching: .any)["askText"].firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: 8))
        input.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 4))
        // The seeded mangoes sold out. Only a past seller is offered, never stock to buy.
        input.typeText("Mangoes in Kinama")
        let heading = app.staticTexts["nothingFound"].firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: 6))
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Odette Niyonzima"].firstMatch.exists)
        XCTAssertTrue(
            app.staticTexts["This seller sold it before. Would you like to ask if they have more?"].firstMatch.exists)
        XCTAssertFalse(app.buttons["matchChat"].firstMatch.exists)
        let ask = app.buttons["pastSellerChat"].firstMatch
        reach(ask, in: app)
        ask.tap()
        // Consent opens an empty chat. The prompt waits in the composer for the buyer to send.
        let prompt = app.textFields.matching(
            NSPredicate(format: "value == %@", "Hello, do you have mango available now?")
        ).firstMatch
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["No messages yet. Send a message below."].exists)
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(heading.waitForExistence(timeout: 5))
    }

    // Rating a completed purchase moves that seller ahead of an unrated equal in the same Ask.
    @MainActor func testRatingRanking() {
        let app = XCUIApplication()
        app.launchArguments = ["-HafiUITest", "-HafiSeedTest"]
        app.launch()
        let input = app.descendants(matching: .any)["askText"].firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: 8))
        input.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 4))
        input.typeText("Fresh milk in Kinama")
        let top = app.buttons.matching(identifier: "matchChat").firstMatch
        XCTAssertTrue(top.waitForExistence(timeout: 6))
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(top.label.contains("Laiterie Amahoro"), top.label)
        let tabs = app.tabBars.firstMatch.buttons
        tabs["Shop"].tap()
        app.segmentedControls.buttons["Buyer"].tap()
        app.buttons["My Orders"].firstMatch.tap()
        XCTAssertTrue(app.segmentedControls.buttons["Completed"].waitForExistence(timeout: 4))
        app.segmentedControls.buttons["Completed"].tap()
        let order = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Fresh milk'")).firstMatch
        XCTAssertTrue(order.waitForExistence(timeout: 4))
        reach(order, in: app, sheet: true)
        order.tap()
        app.buttons["Rate"].tap()
        app.buttons["Shop 5 stars"].tap()
        app.buttons["Service or item 5 stars"].tap()
        app.buttons["Save rating"].tap()
        XCTAssertTrue(app.buttons["Edit rating"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["Your rating counts toward this shop’s ranking."].exists)
        app.buttons["Done"].firstMatch.tap()
        tabs["Ask"].tap()
        let rated = NSPredicate(format: "label CONTAINS %@", "Ferme Ubuntu · 5.0 ★ · 1 ratings")
        XCTAssertTrue(
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: rated, object: top)], timeout: 6) == .completed,
            top.label)
    }

    @MainActor func testListingFromOffer() {
        let app = XCUIApplication()
        app.launchArguments = ["-HafiUITest", "-HafiSeedTest"]
        app.launch()
        let shop = app.tabBars.firstMatch.buttons["Shop"]
        XCTAssertTrue(shop.waitForExistence(timeout: 8))
        shop.tap()
        let add = app.buttons["Add listing"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        // The seller types the offer. Name, price, unit and type fill. The count is asked for.
        let offer = app.descendants(matching: .any)["listingOffer"].firstMatch
        XCTAssertTrue(offer.waitForExistence(timeout: 5))
        offer.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 4))
        offer.typeText("Mangoes, 500 each")
        XCTAssertEqual(app.textFields["listingName"].firstMatch.value as? String, "Mangoes")
        XCTAssertEqual(app.staticTexts["listingQuestion"].firstMatch.label, "How many are in stock?")
        app.buttons["Done"].firstMatch.tap()
        let generate = app.buttons["Generate with AI"].firstMatch
        reach(generate, in: app, sheet: true)
        generate.tap()
        // The Form loads rows lazily. Reveal each field before reading it.
        let price = app.textFields["listingPrice"].firstMatch
        reach(price, in: app, sheet: true)
        XCTAssertEqual(price.value as? String, "500")
        let unit = app.textFields["listingUnit"].firstMatch
        reach(unit, in: app, sheet: true)
        XCTAssertEqual(unit.value as? String, "piece")
        // No invented count: saving without one asks for it.
        app.buttons["Save"].firstMatch.tap()
        let invalid = app.alerts["Check this listing"]
        XCTAssertTrue(invalid.waitForExistence(timeout: 4))
        XCTAssertTrue(invalid.staticTexts["How many are in stock?"].exists)
        invalid.buttons["OK"].tap()
        let stock = app.textFields["listingStock"].firstMatch
        reach(stock, in: app, sheet: true)
        stock.tap()
        stock.typeText("40")
        app.buttons["Done"].firstMatch.tap()
        // The first Save shows the summary. Only the confirmation saves.
        app.buttons["Save"].firstMatch.tap()
        let review = app.alerts["Check AI suggestions"]
        XCTAssertTrue(review.waitForExistence(timeout: 4))
        XCTAssertTrue(review.staticTexts["Mangoes · 500 BIF per piece · 40 in stock"].exists)
        review.buttons["Keep editing"].tap()
        let editor = app.navigationBars["Listing"]
        XCTAssertTrue(review.waitForNonExistence(timeout: 4) && editor.exists)
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(review.waitForExistence(timeout: 4))
        review.buttons["Save listing"].tap()
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5))
        let saved = app.buttons["Manage Mangoes"]
        reach(saved, in: app)
        XCTAssertTrue(saved.exists)
    }

    @MainActor func testLargeTextAccess() {
        let app=XCUIApplication()
        app.launchArguments=["-HafiUITest","-HafiSeedTest","-UIPreferredContentSizeCategoryName","UICTContentSizeCategoryAccessibilityXL"]
        app.launch()
        let tabs=app.tabBars.firstMatch.buttons
        XCTAssertTrue(tabs["More"].waitForExistence(timeout:10))
        reach(app.buttons["Send Ask"].firstMatch,in:app)
        tabs["More"].tap()
        let reports=app.buttons["Reports"].firstMatch
        reach(reports,in:app);reports.tap()
        let end=app.buttons.containing(NSPredicate(format:"label CONTAINS 'Download'")).firstMatch
        reach(end,in:app,limit:18)
        XCTAssertLessThanOrEqual(end.frame.maxY,app.tabBars.firstMatch.frame.minY)
        let shot=XCTAttachment(screenshot:app.screenshot())
        shot.name="LargeTextReport";shot.lifetime = .keepAlways;add(shot)
        app.navigationBars.buttons.firstMatch.tap()
        reach(app.buttons["Sign Out"].firstMatch,in:app)
    }

    @MainActor func testAuthAndMenuAccess() {
        let app=XCUIApplication()
        app.launchArguments=["-HafiUITest"]
        app.launch()
        XCTAssertTrue(app.buttons["loginAccount"].waitForExistence(timeout:10))
        for label in ["Sign in with Google","Sign in with Apple"] {
            let button=app.buttons[label].firstMatch
            reach(button,in:app);button.tap()
            XCTAssertTrue(app.alerts["Coming soon"].waitForExistence(timeout:4))
            app.alerts.buttons["OK"].tap()
        }
        app.launchArguments=["-HafiUITest","-HafiSeedTest"]
        app.launch()
        let more=app.tabBars.firstMatch.buttons["More"]
        XCTAssertTrue(more.waitForExistence(timeout:10));more.tap()
        XCTAssertFalse(app.cells.containing(NSPredicate(format:"label CONTAINS 'Profile'")).firstMatch.exists)
        let tabs=app.tabBars.firstMatch.buttons
        XCTAssertEqual(tabs.count,5)
        let profile=tabs["Profile"]
        XCTAssertTrue(profile.isHittable)
        profile.tap()
        XCTAssertTrue(app.navigationBars["Profile"].waitForExistence(timeout:5))
        let nextMonth=app.buttons["Next month"].firstMatch
        reach(nextMonth,in:app)
        nextMonth.tap()
        let shot=XCTAttachment(screenshot:app.screenshot())
        shot.name="ProfileCalendar";shot.lifetime = .keepAlways;add(shot)
        reach(app.switches["Sunday"].firstMatch,in:app)
        more.tap()
        let settings=app.buttons["Settings"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout:5))
        reach(settings,in:app);settings.tap()
        XCTAssertTrue(app.switches["In-app notifications"].firstMatch.waitForExistence(timeout:5))
        app.navigationBars.buttons.firstMatch.tap()
        reach(app.buttons["Sign Out"].firstMatch,in:app)
    }

    @MainActor func testNativeTabsAndPickup() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-HafiUITest"]
        app.launch()
        func tap(_ item: XCUIElement, file: StaticString=#filePath,line:UInt=#line) throws {
            guard item.exists || item.waitForExistence(timeout:4) else {
                XCTFail("Missing \(item)\n\(app.debugDescription)",file:file,line:line)
                throw NSError(domain:"HafiUITests",code:1)
            }
            item.tap()
        }
        func capture(_ name:String) {
            let attachment=XCTAttachment(screenshot:app.screenshot())
            attachment.name=name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        func fill(_ element:XCUIElement,_ value:String) throws {
            try tap(element)
            // A form can still be scrolling for the keyboard. Tap again until the field has focus.
            for _ in 0..<3 where element.value(forKey: "hasKeyboardFocus") as? Bool != true {
                element.tap()
            }
            element.typeText(value)
        }
        try tap(app.segmentedControls.buttons["Sign Up"])
        try fill(app.textFields.firstMatch,"25712345678")
        try fill(app.secureTextFields.firstMatch,String(UUID().uuidString.lowercased().prefix(8)))
        try tap(app.buttons["createAccount"])
        let later=XCUIApplication(bundleIdentifier:"com.apple.springboard").buttons["Not Now"]
        if later.waitForExistence(timeout:1) {later.tap()}
        try fill(app.textFields["Six-digit code"],"123456")
        try tap(app.buttons["Verify code"])
        try fill(app.textFields["First name"],"Alex")
        try fill(app.textFields["Middle name (optional)"],"B")
        try fill(app.textFields["Last name"],"Demo")
        try tap(app.buttons["Continue"])
        let tabs = app.tabBars.firstMatch.buttons
        XCTAssertTrue(tabs["Ask"].waitForExistence(timeout:5))
        capture("Ask")
        try tap(tabs["More"])
        try tap(app.buttons["How to use Hafi"])
        try tap(app.buttons["Done"])
        capture("More")
        try tap(tabs["Shop"])
        if !app.buttons["Add listing"].firstMatch.isHittable {app.swipeUp()}
        try tap(app.buttons["Add listing"].firstMatch)
        try fill(app.textFields["listingName"],"Tinting")
        try fill(app.textFields["listingSummary"],"Glass")
        try fill(app.textFields["listingDetails"],"Window tint")
        try tap(app.buttons["Save"])
        let manage=app.buttons["Manage Tinting"]
        reach(manage,in:app)
        try tap(manage)
        try tap(app.buttons["Disable"])
        capture("Shop")
        app.swipeDown()
        try tap(app.segmentedControls.buttons["Buyer"])
        if !app.textFields["Search shops or services"].isHittable {app.swipeUp()}
        try fill(app.textFields["Search shops or services"],"Tap repair\n")
        try tap(app.buttons.containing(NSPredicate(format:"label CONTAINS 'Tap repair'")).firstMatch)
        try tap(app.buttons["Book a slot"])
        capture("Appointment")
        let address=app.textFields["Service address"].firstMatch
        try fill(address,"Kinama")
        app.swipeUp()
        try tap(app.buttons["Continue to payment"])
        try tap(app.buttons["Decline prompt"])
        XCTAssertTrue(app.staticTexts["Payment failed"].waitForExistence(timeout:5))
        capture("PaymentFailure")
        try tap(app.buttons["Try again"])
        try tap(app.buttons["Approve payment"])
        XCTAssertTrue(app.staticTexts["Payment successful"].waitForExistence(timeout:6))
        capture("PaymentSuccess")
        try tap(app.buttons["View order details"])
        XCTAssertTrue(app.buttons["View invoice"].waitForExistence(timeout:4))
        capture("Booked")
        try tap(app.buttons["Done"].firstMatch)
        try tap(app.buttons["Done"].firstMatch)
        try tap(tabs["Requests"])
        try tap(tabs["Ask"])
        XCTAssertTrue(tabs["Ask"].exists)
    }

    @MainActor func testAsk() throws {
        let app=XCUIApplication()
        app.launchArguments=["-HafiUITest","-HafiSeedTest"]
        app.launch()
        func capture(_ name:String){
            let attachment=XCTAttachment(screenshot:app.screenshot())
            attachment.name=name;attachment.lifetime = .keepAlways;add(attachment)
        }
        let input=app.descendants(matching:.any)["askText"].firstMatch
        XCTAssertTrue(input.waitForExistence(timeout:8))
        capture("AskHome")
        input.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout:4))
        input.typeText("Fix 2 sockets in Kinama under 50 000 FBu")
        let maximum = app.textFields["askMaximum"]
        XCTAssertTrue(
            XCTWaiter.wait(
                for: [
                    XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "50000"), object: maximum)
                ],
                timeout: 5) == .completed)
        capture("Typed")
        app.buttons["Done"].firstMatch.tap()
        for _ in 0..<3 {
            if app.buttons["Send Ask"].isHittable {break}
            app.swipeUp()
        }
        let suggestion = app.buttons["matchChat"].firstMatch
        reach(suggestion, in: app)
        suggestion.tap()
        XCTAssertTrue(app.textFields["Message"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["No messages yet. Send a message below."].exists)
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        reach(app.buttons["Send Ask"], in: app)
        capture("Suggestions")
        app.buttons["Send Ask"].tap()
        let chat=app.buttons["Chat"].firstMatch
        let found=chat.waitForExistence(timeout:5)
        capture("Responses")
        guard found else{XCTFail("No chat");return}
        chat.tap()
        let field=app.textFields["Message"]
        XCTAssertTrue(field.waitForExistence(timeout:4))
        field.tap()
        field.typeText("What time?")
        app.buttons["Send"].tap()
        app.buttons["Done"].firstMatch.tap()
        app.buttons["Accept"].firstMatch.tap()
        let payment=app.buttons["Continue to payment"].firstMatch
        reach(payment,in:app,sheet:true)
        capture("OfferCheckout")
        payment.tap()
        XCTAssertTrue(app.buttons["Approve payment"].waitForExistence(timeout:5))
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Continue checkout"].waitForExistence(timeout:4))
        app.navigationBars.buttons.firstMatch.tap()
        capture("Asks")
        app.tabBars.buttons["More"].tap()
        app.buttons["Reports"].tap()
        XCTAssertTrue(app.staticTexts["Transactions"].waitForExistence(timeout:4))
        capture("SeedReports")
    }

    @MainActor func testCommunity() throws {
        let app=XCUIApplication()
        app.launchArguments=["-HafiUITest","-HafiSeedTest"]
        app.launch()
        func capture(_ name:String){
            let a=XCTAttachment(screenshot:app.screenshot())
            a.name=name;a.lifetime = .keepAlways;add(a)
        }
        let tabs=app.tabBars.firstMatch.buttons
        XCTAssertTrue(tabs["Requests"].waitForExistence(timeout:8))
        tabs["Requests"].tap()
        app.segmentedControls.buttons["Nearby Asks"].tap()
        XCTAssertTrue(app.buttons["Respond"].firstMatch.waitForExistence(timeout:4))
        capture("Nearby")
        app.buttons["Respond"].firstMatch.tap()
        let price=app.textFields["Price · BIF"]
        capture("Respond")
        price.tap();price.typeText("18000")
        let note=app.textFields["Short message"]
        note.tap();note.typeText("I can come today")
        app.buttons["Send response"].tap()
        XCTAssertTrue(app.buttons["Send offer"].waitForExistence(timeout:5))
        capture("SellerChat")
        app.buttons["Done"].firstMatch.tap()
        tabs["More"].tap()
        app.buttons["Favorites"].tap()
        XCTAssertTrue(app.buttons["Ask again"].firstMatch.waitForExistence(timeout:4))
        capture("Favorites")
        app.buttons["Ask again"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching:.any)["askText"].firstMatch.waitForExistence(timeout:4))
        capture("AskAgain")
        app.buttons["openChats"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Chats"].waitForExistence(timeout:4))
        capture("Chats")
        app.buttons["Done"].firstMatch.tap()
        tabs["Shop"].tap()
        app.buttons["Shop reviews"].firstMatch.tap()
        reach(app.textFields["Public reply"].firstMatch,in:app)
        capture("Reviews")
    }

    @MainActor func testBilling() throws {
        let app=XCUIApplication()
        app.launchArguments=["-HafiUITest","-HafiSeedTest"]
        app.launch()
        func snap(_ name:String){
            let a=XCTAttachment(screenshot:app.screenshot())
            a.name=name;a.lifetime = .keepAlways;add(a)
        }
        let tabs=app.tabBars.firstMatch.buttons
        XCTAssertTrue(tabs["Shop"].waitForExistence(timeout:8))
        tabs["Shop"].tap()
        app.buttons["Invoices"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Invoices"].firstMatch.waitForExistence(timeout:5))
        snap("SellerInvoices")
        let draft=app.buttons["bill-0"].firstMatch
        reach(draft,in:app)
        draft.tap()
        snap("Draft")
        for _ in 0..<4 {
            if app.buttons["Issue"].firstMatch.isHittable {break}
            app.swipeUp()
        }
        app.buttons["Issue"].firstMatch.tap()
        app.sheets.buttons["Issue"].firstMatch.tap()
        app.swipeUp()
        XCTAssertTrue(app.buttons["Mark as paid"].waitForExistence(timeout:5))
        snap("Payment")
        app.buttons["Mark as paid"].tap()
        XCTAssertTrue(app.buttons["Issue Credit Note"].waitForExistence(timeout:4))
        app.buttons["Issue Credit Note"].tap()
        app.sheets.buttons["Issue full credit note"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Credit Note"].waitForExistence(timeout:4))
        snap("CreditNote")
    }

    @MainActor func testBuyerDocuments() throws {
        let app=XCUIApplication()
        app.launchArguments=["-HafiUITest","-HafiSeedTest"]
        app.launch()
        let tabs=app.tabBars.firstMatch.buttons
        XCTAssertTrue(tabs["Shop"].waitForExistence(timeout:8))
        tabs["Shop"].tap()
        app.segmentedControls.buttons["Buyer"].tap()
        app.buttons["Invoices"].firstMatch.tap()
        XCTAssertTrue(app.buttons["bill-3"].firstMatch.waitForExistence(timeout:4))
        let a=XCTAttachment(screenshot:app.screenshot())
        a.name="BuyerInvoices";a.lifetime = .keepAlways;add(a)
        app.buttons["bill-3"].firstMatch.tap()
        app.segmentedControls.buttons["Français"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Télécharger"].exists && app.buttons["Partager"].exists)
        app.buttons["Aperçu PDF"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout:3))
        let preview=XCTAttachment(screenshot:app.screenshot())
        preview.name="BuyerPDF";preview.lifetime = .keepAlways;add(preview)
        app.buttons["Done"].tap()
        let report=app.buttons["Signaler un problème"].firstMatch
        XCTAssertTrue(report.waitForExistence(timeout:5))
        if !report.isHittable {app.swipeUp()}
        report.tap()
        XCTAssertTrue(app.textFields["Message"].waitForExistence(timeout:5))
        let problem=XCTAttachment(screenshot:app.screenshot())
        problem.name="InvoiceChat";problem.lifetime = .keepAlways;add(problem)
    }

    @MainActor func testReturnAccess() {
        let app=XCUIApplication()
        app.launchArguments=["-HafiUITest","-HafiSeedTest"]
        app.launch()
        let shop=app.tabBars.buttons["Shop"].firstMatch
        XCTAssertTrue(shop.waitForExistence(timeout:10));shop.tap()
        app.segmentedControls.buttons["Buyer"].tap()
        app.buttons["My Orders"].firstMatch.tap()
        let dispute=app.buttons.containing(NSPredicate(format:"label CONTAINS 'Disputed'")).firstMatch
        reach(dispute,in:app,sheet:true);dispute.tap()
        XCTAssertTrue(app.staticTexts["Under review by Hafi support"].waitForExistence(timeout:5))
        app.navigationBars.buttons["Back"].firstMatch.tap()
        app.segmentedControls.buttons["Cancelled"].tap()
        XCTAssertTrue(app.buttons.containing(NSPredicate(format:"label CONTAINS 'Refunded'")).firstMatch.waitForExistence(timeout:4))
        app.segmentedControls.buttons["Completed"].tap()
        app.buttons.containing(NSPredicate(format:"label CONTAINS 'Rice'")).firstMatch.tap()
        let refund=app.buttons["Request return / refund"].firstMatch
        reach(refund,in:app,sheet:true);refund.tap()
        let reason=app.textFields["Reason"].firstMatch
        XCTAssertTrue(reason.waitForExistence(timeout:5));reason.tap()
        reason.typeText("Item damaged on delivery")
        reach(app.buttons["Submit"].firstMatch,in:app,sheet:true)
        app.navigationBars.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Order details"].waitForExistence(timeout:5))
    }

    @MainActor func testSellerWallet() {
        let app=XCUIApplication()
        app.launchArguments=["-HafiUITest","-HafiSeedTest"]
        app.launch()
        let shop=app.tabBars.firstMatch.buttons["Shop"]
        XCTAssertTrue(shop.waitForExistence(timeout:8))
        shop.tap()
        let wallet=app.buttons["Seller Wallet"].firstMatch
        reach(wallet,in:app)
        wallet.tap()
        let settle=app.buttons["Settle now"].firstMatch
        XCTAssertTrue(settle.waitForExistence(timeout:5))
        let shot=XCTAttachment(screenshot:app.screenshot())
        shot.name="SellerWallet";shot.lifetime = .keepAlways;add(shot)
        for title in ["Transaction history","Monthly statements"] {
            let item=app.buttons.containing(NSPredicate(format:"label CONTAINS %@",title)).firstMatch
            reach(item,in:app,sheet:true)
            item.tap()
            let expected=title=="Transaction history" ? title:"Commission statement"
            XCTAssertTrue(app.staticTexts[expected].firstMatch.waitForExistence(timeout:4))
            app.navigationBars.buttons["Back"].firstMatch.tap()
        }
        reach(settle,in:app,sheet:true)
        settle.tap()
        let confirm=app.buttons["Confirm settlement"].firstMatch
        reach(confirm,in:app,sheet:true)
        confirm.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label CONTAINS 'Settlement simulated'")).firstMatch.waitForExistence(timeout:5))
        XCTAssertFalse(settle.isEnabled)
        app.buttons["Withdraw"].firstMatch.tap()
        let pay=app.buttons["Confirm withdrawal"].firstMatch
        reach(pay,in:app,sheet:true)
        pay.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label CONTAINS 'Withdrawal simulated'")).firstMatch.waitForExistence(timeout:5))
        XCTAssertFalse(app.buttons["Withdraw"].firstMatch.isEnabled)
    }

    @MainActor func testOrders() throws {
        let app=XCUIApplication()
        app.launchArguments=["-HafiUITest","-HafiSeedTest"]
        app.launch()
        func snap(_ name:String){
            let a=XCTAttachment(screenshot:app.screenshot())
            a.name=name;a.lifetime = .keepAlways;add(a)
        }
        let tabs=app.tabBars.firstMatch.buttons
        XCTAssertTrue(tabs["Shop"].waitForExistence(timeout:8))
        tabs["Shop"].tap()
        app.buttons["Order management"].firstMatch.tap()
        XCTAssertTrue(app.buttons.containing(NSPredicate(format:"label CONTAINS 'Tap repair'")).firstMatch.waitForExistence(timeout:4))
        snap("SalesQueue")
        app.buttons.containing(NSPredicate(format:"label CONTAINS 'Tap repair'")).firstMatch.tap()
        app.buttons["Confirm booking"].tap()
        XCTAssertTrue(app.buttons["Mark On the way"].waitForExistence(timeout:4))
        snap("Confirmed")
        app.buttons["Done"].firstMatch.tap()
        app.buttons["Delivery jobs"].firstMatch.tap()
        XCTAssertTrue(app.buttons.containing(NSPredicate(format:"label CONTAINS 'Rice'")).firstMatch.waitForExistence(timeout:4))
        snap("RiderJobs")
        app.buttons.containing(NSPredicate(format:"label CONTAINS 'Rice'")).firstMatch.tap()
        app.buttons["Accept job"].tap()
        app.buttons["Picked up"].tap()
        XCTAssertTrue(app.buttons["Mark Delivered"].waitForExistence(timeout:4))
        snap("RiderPickup")
        app.buttons["Done"].firstMatch.tap()
        app.segmentedControls.buttons["Buyer"].tap()
        app.buttons["My Orders"].firstMatch.tap()
        XCTAssertTrue(app.segmentedControls.buttons["Completed"].waitForExistence(timeout:4))
        snap("MyOrders")
        app.segmentedControls.buttons["Completed"].tap()
        app.buttons.containing(NSPredicate(format:"label CONTAINS 'Rice'")).firstMatch.tap()
        app.buttons["Rate"].tap()
        app.buttons["Shop 5 stars"].tap()
        app.buttons["Service or item 4 stars"].tap()
        snap("OrderRating")
        app.buttons["Save rating"].tap()
        XCTAssertTrue(app.buttons["Edit rating"].waitForExistence(timeout:4))
    }

    @MainActor func testGoodsCheckout() throws {
        let app=XCUIApplication()
        app.launchArguments=["-HafiUITest","-HafiSeedTest"]
        app.launch()
        func snap(_ name:String){
            let a=XCTAttachment(screenshot:app.screenshot())
            a.name=name;a.lifetime = .keepAlways;add(a)
        }
        let tabs=app.tabBars.firstMatch.buttons
        XCTAssertTrue(tabs["Shop"].waitForExistence(timeout:8))
        tabs["Shop"].tap()
        app.segmentedControls.buttons["Buyer"].tap()
        let search=app.textFields["Search shops or services"]
        if !search.isHittable {app.swipeUp()}
        search.tap();search.typeText("Rice\n")
        app.buttons.containing(NSPredicate(format:"label CONTAINS 'Rice 1 kg'")).firstMatch.tap()
        app.buttons["Add to cart"].tap()
        let checkout=app.buttons.containing(NSPredicate(format:"label BEGINSWITH 'Checkout'")).firstMatch
        XCTAssertTrue(checkout.waitForExistence(timeout:4))
        snap("Cart")
        checkout.tap()
        snap("GoodsCheckout")
        app.buttons["Continue to payment"].tap()
        XCTAssertTrue(app.buttons["Approve payment"].waitForExistence(timeout:4))
        snap("WalletPrompt")
        app.buttons["Approve payment"].tap()
        XCTAssertTrue(app.buttons["View order details"].waitForExistence(timeout:6))
        app.buttons["View order details"].tap()
        app.buttons["Cancel order"].tap()
        app.sheets.buttons["Cancel order"].firstMatch.tap()
        XCTAssertTrue(app.buttons["View credit note"].waitForExistence(timeout:5))
        snap("Refunded")
    }

    @MainActor func testDurationBooking() throws {
        let app=XCUIApplication()
        app.launchArguments=["-HafiUITest","-HafiSeedTest"]
        app.launch()
        func snap(_ name:String){
            let a=XCTAttachment(screenshot:app.screenshot())
            a.name=name;a.lifetime = .keepAlways;add(a)
        }
        let tabs=app.tabBars.firstMatch.buttons
        XCTAssertTrue(tabs["Shop"].waitForExistence(timeout:8))
        tabs["Shop"].tap()
        app.segmentedControls.buttons["Buyer"].tap()
        let search=app.textFields["Search shops or services"]
        if !search.isHittable {app.swipeUp()}
        search.tap();search.typeText("Equipment\n")
        let item=app.buttons.containing(NSPredicate(format:"label CONTAINS 'Equipment rental'")).firstMatch
        if !item.isHittable {app.swipeUp()}
        item.tap()
        let three=app.buttons.containing(NSPredicate(format:"label CONTAINS '3 days'")).firstMatch
        XCTAssertTrue(three.waitForExistence(timeout:5))
        three.tap()
        snap("DurationOptions")
        app.buttons["Book a slot"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Total · 88 500 FBu"].firstMatch.waitForExistence(timeout:5))
        snap("DurationSummary")
        let address=app.textFields["Service address"].firstMatch
        address.tap();address.typeText("Kinama")
        app.swipeUp()
        app.buttons["Continue to payment"].tap()
        app.buttons["Approve payment"].tap()
        XCTAssertTrue(app.buttons["View order details"].waitForExistence(timeout:6))
        app.buttons["View order details"].tap()
        snap("DurationOrder")
        app.buttons["View invoice"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Preview PDF"].firstMatch.waitForExistence(timeout:4))
        app.buttons["Preview PDF"].tap()
        XCTAssertTrue(app.buttons["Done"].firstMatch.waitForExistence(timeout:4))
        snap("DurationPDF")
    }

    @MainActor func testDurationEditor() throws {
        let app=XCUIApplication()
        app.launchArguments=["-HafiUITest","-HafiSeedTest"]
        app.launch()
        let tabs=app.tabBars.firstMatch.buttons
        XCTAssertTrue(tabs["Shop"].waitForExistence(timeout:8))
        tabs["Shop"].tap()
        app.swipeUp()
        app.buttons.containing(NSPredicate(format:"label CONTAINS 'Socket installation' AND NOT label BEGINSWITH 'Manage'")).firstMatch.tap()
        let edit=app.buttons.containing(NSPredicate(format:"label CONTAINS 'Per hour'")).firstMatch
        if !edit.isHittable {app.swipeUp()}
        XCTAssertTrue(edit.waitForExistence(timeout:4))
        let shot=XCTAttachment(screenshot:app.screenshot())
        shot.name="ProviderRates";shot.lifetime = .keepAlways;add(shot)
        edit.tap()
        XCTAssertTrue(app.navigationBars["Duration price"].waitForExistence(timeout:4))
        let a=XCTAttachment(screenshot:app.screenshot())
        a.name="DurationEditor";a.lifetime = .keepAlways;add(a)
        app.switches["rate-enabled"].firstMatch.tap()
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Listing"].waitForExistence(timeout:4))
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Shop"].waitForExistence(timeout:4))
    }
}
