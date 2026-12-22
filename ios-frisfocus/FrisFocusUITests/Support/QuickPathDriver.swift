//
//  QuickPathDriver.swift
//  FrisFocusUITests
//
//  Steps through the quick path ("Build it in about a minute") and reads
//  the DEBUG harness probe on the home. Shared by the quick-path and
//  onboarding UI tests.
//

import XCTest

extension XCUIApplication {
    // MARK: Elements

    func element(_ identifier: String) -> XCUIElement {
        descendants(matching: .any)[identifier].firstMatch
    }

    func button(containing text: String) -> XCUIElement {
        buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    var forkTitle: XCUIElement { anyElement(containing: "want to start?") }
    var pickTitle: XCUIElement { anyElement(containing: "focused on right now?") }
    var tray: XCUIElement { element("coldStartTray") }

    func band(_ band: String) -> XCUIElement { element("coldStartBand.\(band)") }

    /// A card on the board, in whichever band it sits.
    func boardCard(_ label: String, in band: String) -> XCUIElement {
        self.band(band).descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    func trayCard(_ label: String) -> XCUIElement {
        tray.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    // MARK: Steps

    /// From the fork, through the quick door, to the direction picker.
    func openQuickPath(file: StaticString = #filePath, line: UInt = #line) {
        // Offline, the fork waits out the bounded cloud-restore retries.
        forkTitle.waitToAppear(45, file: file, line: line)
        buttons["Build it in about a minute"].tap()
        pickTitle.waitToAppear(file: file, line: line)
    }

    /// Tap a direction tile by its title ("Health & Fitness").
    func pickDirection(_ title: String) {
        button(containing: title).waitToAppear().tap()
    }

    /// "Something else" with the person's own words.
    func pickSomethingElse(_ text: String) {
        button(containing: "Something else").waitToAppear().tap()
        let field = textFields.matching(NSPredicate(format: "placeholderValue CONTAINS[c] %@", "half-marathon")).firstMatch
        field.waitToAppear().tap()
        field.typeText(text)
        buttons["Add"].firstMatch.tap()
        // The sheet closes itself a beat after "Added".
        field.waitToVanish(5)
    }

    func continueFromPick() {
        buttons["Continue"].waitToAppear().tap()
        tray.waitToAppear()
    }

    /// Place a tray card: a tap lands it in "A normal day"; the edit
    /// sheet's band choice moves it to the others.
    func place(_ label: String, in band: String, file: StaticString = #filePath, line: UInt = #line) {
        let card = trayCard(label).waitToAppear(file: file, line: line)
        card.tap()
        let placed = boardCard(label, in: "normal").waitToAppear(file: file, line: line)
        guard band != "normal" else { return }
        placed.tap()
        element("editBand.\(band)").waitToAppear(file: file, line: line).tap()
        buttons["Save"].firstMatch.tap()
        boardCard(label, in: band).waitToAppear(file: file, line: line)
    }

    /// "Next" / "Start tracking" on a board page.
    func nextBoardPage() {
        let next = buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Next' OR label CONTAINS[c] 'Start tracking'")).firstMatch
        next.waitToAppear().tap()
        // The one gentle "rough day?" ask, when the bad-day band is empty.
        let notThisTime = buttons["Not this time"]
        if notThisTime.waitForExistence(timeout: 1.5) { notThisTime.tap() }
    }

    var capstoneTitle: XCUIElement { anyElement(containing: "season a win?") }
    var calibrateTitle: XCUIElement { anyElement(containing: "good\nday look like?") }
    var seasonNameTitle: XCUIElement { anyElement(containing: "Name this season.") }

    func addMilestone(_ text: String) {
        capstoneTitle.waitToAppear()
        let field = element("capstoneMilestone.0").waitToAppear()
        field.tap()
        field.typeText(text)
    }

    /// Footer of the capstone ("Continue" with milestones, "Skip for now" without).
    func leaveCapstone() {
        let go = buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Continue' OR label CONTAINS[c] 'Skip for now'")).firstMatch
        go.waitToAppear().tap()
        element("calibrateTarget").waitToAppear()
    }

    var calibratedTarget: Int {
        let target = element("calibrateTarget").waitToAppear()
        return Int((target.value as? String) ?? "") ?? -1
    }

    func acceptTarget() {
        button(containing: "That sounds right").waitToAppear().tap()
        seasonNameTitle.waitToAppear()
    }

    func nameSeason(_ name: String) {
        let field = element("seasonNameField").waitToAppear()
        field.tap()
        field.typeText(name)
    }

    func beginSeason() {
        button(containing: "Begin the season").waitToAppear().tap()
        anyElement(containing: "Bring your people").waitToAppear(10)
    }

    /// The people card's "Not now" → the live home.
    func notNowToHome() {
        buttons["Not now"].firstMatch.waitToAppear().tap()
        anyElement(containing: "or don't.").waitToVanish(15)
        element("harnessProbe").waitToAppear(15)
    }

    // MARK: Probe

    /// What the Store holds, read from the DEBUG harness probe on the home.
    func probe(file: StaticString = #filePath, line: UInt = #line) -> [String: Any] {
        let el = element("harnessProbe").waitToAppear(15, file: file, line: line)
        guard let text = el.value as? String,
              let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            XCTFail("unreadable probe: \(String(describing: el.value))", file: file, line: line)
            return [:]
        }
        return obj
    }
}

/// Typed reads of the probe snapshot.
struct ProbeSnapshot {
    let raw: [String: Any]
    init(_ raw: [String: Any]) { self.raw = raw }

    var season: [String: Any] { raw["season"] as? [String: Any] ?? [:] }
    var seasonName: String? { season["name"] as? String }
    var isProvisional: Bool { season["isProvisional"] as? Bool ?? false }
    var endMode: String? { season["endMode"] as? String }
    var endDate: String? { season["endDate"] as? String }
    var dailyGoal: Int? { season["dailyGoal"] as? Int }
    var milestones: [String] { season["milestones"] as? [String] ?? [] }
    var categories: [[String: Any]] { season["categories"] as? [[String: Any]] ?? [] }
    var tasks: [[String: Any]] { raw["tasks"] as? [[String: Any]] ?? [] }
    var taskTitles: [String] { tasks.compactMap { $0["title"] as? String } }
    var todaysPlanCount: Int? { raw["todaysPlanCount"] as? Int }

    func task(_ title: String) -> [String: Any]? { tasks.first { $0["title"] as? String == title } }
}
