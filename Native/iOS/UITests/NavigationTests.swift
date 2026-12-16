import XCTest

final class NavigationTests: XCTestCase {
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
        try tap(app.buttons["Add listing"].firstMatch)
        try fill(app.textFields["listingName"],"Tinting")
        try fill(app.textFields["listingSummary"],"Glass")
        try fill(app.textFields["listingDetails"],"Window tint")
        try tap(app.buttons["Save"])
        try tap(app.buttons["Manage Tinting"])
        try tap(app.buttons["Disable"])
        capture("Shop")
        try tap(app.segmentedControls.buttons["Buyer"])
        try fill(app.textFields["Search shops or services"],"Tap repair\n")
        try tap(app.buttons.containing(NSPredicate(format:"label CONTAINS 'Tap repair'")).firstMatch)
        _ = app.buttons["Simulate purchase"].waitForExistence(timeout:4)
        capture("Provider")
        try tap(app.buttons["Simulate purchase"])
        try tap(app.buttons["Record purchase"])
        try tap(app.buttons["Reports"])
        _ = app.staticTexts["Transactions"].waitForExistence(timeout:4)
        capture("Reports")
        try tap(app.navigationBars.buttons.firstMatch)
        try tap(app.buttons["History & invoices"])
        try tap(app.buttons.containing(NSPredicate(format:"label CONTAINS 'Tap repair'")).firstMatch)
        capture("Invoice")
        XCTAssertFalse(app.buttons["Download PDF"].exists)
        try tap(app.buttons["Rate purchase"])
        try tap(app.buttons["Shop 5 stars"])
        try tap(app.buttons["Service or item 4 stars"])
        capture("Rating")
        try tap(app.buttons["Save rating"])
        XCTAssertTrue(app.buttons["Edit rating"].waitForExistence(timeout:3))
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
        input.typeText("Fix 2 sockets in Kinama today")
        capture("Typed")
        app.buttons["Done"].firstMatch.tap()
        for _ in 0..<3 {
            if app.buttons["Send Ask"].isHittable {break}
            app.swipeUp()
        }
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
        app.buttons["Mark completed"].tap()
        XCTAssertTrue(app.buttons["New request"].waitForExistence(timeout:4))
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
        XCTAssertTrue(app.textFields["Public reply"].waitForExistence(timeout:4))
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
        XCTAssertTrue(app.buttons["bill-0"].firstMatch.waitForExistence(timeout:4))
        snap("SellerInvoices")
        app.buttons["bill-0"].firstMatch.tap()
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
        XCTAssertTrue(app.buttons["bill-1"].firstMatch.waitForExistence(timeout:4))
        let a=XCTAttachment(screenshot:app.screenshot())
        a.name="BuyerInvoices";a.lifetime = .keepAlways;add(a)
        app.buttons["bill-1"].firstMatch.tap()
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
}
