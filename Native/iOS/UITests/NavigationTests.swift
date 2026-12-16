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
        try fill(app.secureTextFields.firstMatch,String(UUID().uuidString.prefix(10)))
        try tap(app.buttons["createAccount"])
        try fill(app.textFields.firstMatch,"123456")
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
        XCTAssertTrue(app.buttons["Download invoice · PDF"].exists)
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
}
