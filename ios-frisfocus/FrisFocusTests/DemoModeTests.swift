//
//  DemoModeTests.swift
//  FrisFocusTests
//
//  REQ-040 (VISION §3): demo data never syncs, reminders stay off in the
//  demo, and the widget shows its placeholder rather than sample data.
//

import XCTest
@testable import FrisFocus

@MainActor
final class DemoModeTests: StubTestCase {

    private var widgetDefaults: UserDefaults { UserDefaults(suiteName: WidgetBridge.appGroupId)! }

    private func widgetSnapshot() throws -> WidgetSnapshot {
        let data = try XCTUnwrap(widgetDefaults.data(forKey: WidgetBridge.snapshotKey), "no widget snapshot was written")
        return try JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    func testDemoIsLocalOnly() async throws {
        UserDefaults.standard.removeObject(forKey: PlanReminderPrefs.storageKey)   // every reminder kind on
        widgetDefaults.removeObject(forKey: WidgetBridge.snapshotKey)

        // The worst case: a session exists on this phone (someone signed
        // in from inside the demo), so every sync service is started the
        // way ContentView starts them at sign-in.
        signIn()
        let store = Store()
        store.startDemo()
        XCTAssertEqual(store.appMode, .demo)
        XCTAssertEqual(store.currentSeason.name, "Album Season", "the demo holds the sample season")
        XCTAssertFalse(store.friends.isEmpty, "the demo holds the sample friends")

        backend.clearRequests()
        let seasonSync = SeasonSyncService()
        let notesSync = NotesSyncService()
        let socialSync = SocialSyncService()
        let proofSync = ProofLibrarySyncService()
        await seasonSync.start(myUserId: TestHarness.meId, store: store)
        await notesSync.start(myUserId: TestHarness.meId, store: store)
        await socialSync.start(myUserId: TestHarness.meId, store: store)
        await proofSync.start(myUserId: TestHarness.meId, store: store)

        // Data changes: a check-off, a plan edit, a new note, a cheer back.
        let lift = try XCTUnwrap(store.tasks.first { $0.title == "Lift — push day" })
        store.captureUndo("Completed “\(lift.title)”")
        store.completeTask(lift)
        let ship = try XCTUnwrap(store.tasks.first { $0.title == "Ship v2 onboarding to TestFlight" })
        store.unpinTaskFromToday(ship)
        var note = Note()
        note.body = "A sample thought"
        store.addNote(note)
        store.flushPendingSaves()

        // Give every debounce (sync flushes, reminder rebuild) time to fire,
        // then ask the season and journal sync to flush outright.
        try await Task.sleep(for: .seconds(3))
        await seasonSync.flushNow()
        await notesSync.flushNow()
        await socialSync.refreshAll()

        // 1. No sync request of any kind left the phone.
        XCTAssertEqual(backend.requests.map { "\($0.method) \($0.path)" }, [],
                       "the demo must never talk to the server")

        // 2. No plan reminder: the sample plan has open work in the morning,
        //    yet nothing is planned for it.
        let earlyMorning = Calendar.current.date(bySettingHour: 6, minute: 0, second: 0, of: Date())!
        XCTAssertEqual(store.plannedPlanReminders(now: earlyMorning), [], "demo plans no reminders")

        // 3. The widget shows its calm placeholder, never sample data.
        let demoSnapshot = try widgetSnapshot()
        XCTAssertEqual(demoSnapshot.seasonName, "")
        XCTAssertEqual(demoSnapshot.totalCount, 0)
        XCTAssertEqual(demoSnapshot.doneCount, 0)
        XCTAssertNil(demoSnapshot.nextTitle)

        // Control: the very same plan in a real install does remind and does
        // feed the widget, so the emptiness above is the demo rule speaking.
        store.appMode = .clean
        XCTAssertFalse(store.plannedPlanReminders(now: earlyMorning).isEmpty,
                       "a real install with this plan would get reminders")
        WidgetBridge.publish(from: store)
        XCTAssertEqual(try widgetSnapshot().seasonName, "Album Season")
        store.appMode = .demo
        WidgetBridge.publish(from: store)
        XCTAssertEqual(try widgetSnapshot().seasonName, "", "back in the demo the widget is blank again")
    }
}
