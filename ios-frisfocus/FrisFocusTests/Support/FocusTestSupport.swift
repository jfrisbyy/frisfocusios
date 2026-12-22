//
//  FocusTestSupport.swift
//  FrisFocusTests
//
//  Stand-ins for the two OS boundaries a focus session crosses: Apple's
//  Screen Time stack (it can't be authorized in the simulator) and
//  ActivityKit. Everything the app decides runs for real on top of them.
//

import XCTest
import FamilyControls
@testable import FrisFocus

/// Apple's Screen Time, as the OS would answer. The shield state lives
/// here like Apple's ManagedSettingsStore: it survives the app.
@MainActor
final class FakeScreenTime: ScreenTimeControlling {
    var status: FocusBlockingService.AuthStatus
    /// What Apple answers when asked (nil: the status it lands on is approved).
    var answer: Result<FocusBlockingService.AuthStatus, Error> = .success(.approved)
    var pickedCount: Int
    private(set) var authRequests = 0
    private(set) var shieldApplied = false
    private(set) var clears = 0

    init(status: FocusBlockingService.AuthStatus, pickedCount: Int = 0) {
        self.status = status
        self.pickedCount = pickedCount
    }

    var authorizationStatus: FocusBlockingService.AuthStatus { status }

    func requestAuthorization() async throws {
        authRequests += 1
        switch answer {
        case .success(let s): status = s
        case .failure(let e): throw e
        }
    }

    func itemCount(in selection: FamilyActivitySelection) -> Int { pickedCount }
    func applyShield(_ selection: FamilyActivitySelection) { shieldApplied = true }
    func clearShield() {
        shieldApplied = false
        clears += 1
    }
}

/// ActivityKit, recording each payload the app hands it.
@MainActor
final class RecordingActivityPublisher: FocusActivityPublishing {
    enum Call: Equatable {
        case start(label: String?, FocusActivityAttributes.ContentState)
        case update(FocusActivityAttributes.ContentState)
        case end
    }
    private(set) var calls: [Call] = []

    func start(attributes: FocusActivityAttributes, state: FocusActivityAttributes.ContentState, staleDate: Date) {
        calls.append(.start(label: attributes.label, state))
    }
    func update(state: FocusActivityAttributes.ContentState, staleDate: Date) {
        calls.append(.update(state))
    }
    func end() { calls.append(.end) }
}

@MainActor
enum FocusFixture {
    /// A throwaway defaults suite so Screen Time prefs never leak between tests.
    static func defaults(_ name: String = #function) -> UserDefaults {
        let suite = "focus.tests.\(name)"
        let d = UserDefaults(suiteName: suite)!
        d.removePersistentDomain(forName: suite)
        return d
    }

    /// A store with no session running and an empty ledger.
    static func store() -> Store {
        let store = Store()
        store.activeFocusSession = nil
        store.activeSharedFocusBlock = nil
        store.focusSessions = []
        store.sharedFocusBlocks = []
        store.focusPresences = []
        store.logEntries = []
        store.appMode = .clean
        // A season that began yesterday, so today's entries count.
        let yesterday = Date().addingTimeInterval(-86_400)
        var season = Store.seedSeason()
        season.startDate = Calendar.current.startOfDay(for: yesterday)
        season.startedAt = yesterday
        store.currentSeason = season
        return store
    }
}

extension XCTestCase {
    /// Polls (yielding to the main actor) until `condition` holds.
    func waitFor(_ what: String, timeout: TimeInterval = 5, _ condition: @escaping () -> Bool) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() && Date() < deadline {
            try? await Task.sleep(for: .milliseconds(50))
        }
        if !condition() { XCTFail("timed out waiting for " + what) }
    }
}
