//
//  SeasonSetupTests.swift
//  FrisFocusTests
//
//  The season conversation (VISION §12) below the screens: the view model
//  talking to the real `season-setup` client over the stub backend (the
//  function answers in its real `{reply, raw}` shape, see
//  Harness/Scenarios+SeasonSetup.swift), the resume snapshot, the
//  commit into the Store, spoken replies, naming defaults, and the
//  speech capture's language.
//

import XCTest
@testable import FrisFocus

// MARK: - Shared driving

@MainActor
class SeasonSetupTestCase: StubTestCase {
    override func setUp() {
        super.setUp()
        MainActor.assumeIsolated {
            SeasonSetupResumeStore.clear()
            HarnessFixtures.installSeasonSetupScript(backend)
        }
        signIn()
    }

    override func tearDown() {
        MainActor.assumeIsolated { SeasonSetupResumeStore.clear() }
        super.tearDown()
    }

    /// Waits for the next reply to land (or fail).
    func waitForReply(_ vm: SeasonSetupViewModel, after revealID: Int, _ what: String = "a reply") async {
        await waitFor(what) { (vm.messageRevealID > revealID || vm.errorMessage != nil) && !vm.isThinking }
    }

    func begin(_ vm: SeasonSetupViewModel) async {
        let before = vm.messageRevealID
        vm.begin()
        await waitForReply(vm, after: before, "the opener")
    }

    func answer(_ vm: SeasonSetupViewModel, _ text: String) async {
        let before = vm.messageRevealID
        vm.send(text)
        await waitForReply(vm, after: before, "the reply to \(text)")
    }

    /// Begin → two answers → the finished season, on review.
    func finishedConversation(_ vm: SeasonSetupViewModel) async {
        await begin(vm)
        await answer(vm, "Getting stronger")
        await answer(vm, "Yes")
        XCTAssertTrue(vm.conversationDone, "the script's third turn is the finished season")
        vm.advanceToReview()
    }

    /// A store holding a live, non-provisional season with history.
    func seasonedStore(startedDaysAgo: Int = 10, provisional: Bool = false) -> Store {
        let store = Store()
        var season = Store.seedSeason()
        let cal = Calendar.current
        season.startDate = cal.date(byAdding: .day, value: -startedDaysAgo, to: cal.startOfDay(for: Date()))!
        season.startedAt = season.startDate
        season.isProvisional = provisional
        season.intention = nil
        store.currentSeason = season
        store.tasks = Store.seedTasks()
        store.todos = Store.seedTodos()
        store.logEntries = Store.seedLogEntries()
        store.notes = Store.seedNotes()
        store.archivedSeasons = []
        store.pastSeasons = []
        store.appMode = .clean
        return store
    }

    func lastSetupBody() -> [String: Any] {
        (requests(to: "/functions/v1/season-setup", method: "POST").last?.bodyJSON as? [String: Any]) ?? [:]
    }

    static func wireRubric(_ object: [String: Any]) -> SetupWireRubric {
        let data = try! JSONSerialization.data(withJSONObject: object)
        return try! JSONDecoder().decode(SetupWireRubric.self, from: data)
    }
}

// MARK: - REQ-136 / REQ-142 / REQ-343: resume

@MainActor
final class SeasonSetupResumeTests: SeasonSetupTestCase {

    func testReviewEditsSaved() async {
        let vm = SeasonSetupViewModel()
        await finishedConversation(vm)
        XCTAssertEqual(vm.stage, .review)

        func saved() -> RubricDraft? { SeasonSetupResumeStore.load()?.draft }

        // An area.
        vm.updateDraft { $0.categories[0].name = "Body" }
        XCTAssertEqual(saved()?.categories.first?.name, "Body")
        // A task.
        vm.updateDraft { d in d.tasks[d.tasks.firstIndex { $0.name == "Lift" }!].value = 9 }
        XCTAssertEqual(saved()?.tasks.first { $0.name == "Lift" }?.value, 9)
        // A behavior to reduce.
        vm.updateDraft { $0.negatives[0].value = 5 }
        XCTAssertEqual(saved()?.negatives.first?.value, 5)
        // A booster.
        vm.updateDraft { $0.boosters[0].threshold = 4 }
        XCTAssertEqual(saved()?.boosters.first?.threshold, 4)
        // A floor.
        vm.updateDraft { $0.weeklyPenalties.append(DraftWeeklyPenalty(name: "At least two lifts", referenceName: "Lift", threshold: 2, value: 6)) }
        XCTAssertEqual(saved()?.weeklyPenalties.map(\.name), ["At least two lifts"])
        // A milestone and its step.
        vm.updateDraft { d in
            d.milestones[0].name = "Release the EP in May"
            d.milestones[0].steps.append(DraftMilestoneStep(name: "Master it", value: 5))
        }
        XCTAssertEqual(saved()?.milestones.first?.name, "Release the EP in May")
        XCTAssertEqual(saved()?.milestones.first?.steps.map(\.name), ["Mix the songs", "Master it"])
        XCTAssertEqual(SeasonSetupResumeStore.load()?.stage, "review")

        // And a fresh view model picks every edit back up.
        let resumed = SeasonSetupViewModel()
        resumed.resume()
        XCTAssertEqual(resumed.stage, .review)
        XCTAssertEqual(resumed.draft, vm.draft)
    }

    func testResumeEachStage() async {
        // Mid-conversation: back on the question, with its history.
        SeasonSetupResumeStore.save(HarnessFixtures.savedSetupSnapshot(daysAgo: 0))
        let conversation = SeasonSetupViewModel()
        conversation.resume()
        XCTAssertEqual(conversation.stage, .conversation)
        XCTAssertEqual(conversation.currentMessage, HarnessFixtures.setupSecondQuestion)
        XCTAssertEqual(conversation.lastAnswer, "Getting stronger")
        XCTAssertEqual(conversation.threads.map(\.name), ["Strength"])
        XCTAssertNil(conversation.draft)

        // Review, shape and naming, each with its own (edited) draft.
        let vm = SeasonSetupViewModel()
        await finishedConversation(vm)
        vm.updateDraft { $0.dailyTarget = 13 }
        let stages: [(SeasonSetupViewModel.Stage, String, () -> Void)] = [
            (.review, "review", {}),
            (.shape, "shape", { vm.advanceToShape() }),
            (.naming, "naming", { vm.advanceToNaming() }),
        ]
        for (stage, name, move) in stages {
            move()
            XCTAssertEqual(SeasonSetupResumeStore.load()?.stage, name)
            let reopened = SeasonSetupViewModel()
            reopened.resume()
            XCTAssertEqual(reopened.stage, stage, "reopens on \(name)")
            XCTAssertEqual(reopened.draft?.dailyTarget, 13, "\(name) keeps its draft")
            XCTAssertEqual(reopened.draft, vm.draft)
            XCTAssertEqual(reopened.suggestedName, HarnessFixtures.setupSuggestedName)
        }
    }

    func testCorruptDropped() async {
        UserDefaults.standard.set(Data("{not a snapshot".utf8), forKey: "seasonSetup.resumeSnapshot.v1")
        XCTAssertTrue(SeasonSetupResumeStore.hasSaved)
        XCTAssertNil(SeasonSetupResumeStore.load())
        XCTAssertFalse(SeasonSetupResumeStore.hasSaved, "a corrupt snapshot is dropped, not kept")

        // Reopening with a corrupt save starts a fresh conversation.
        UserDefaults.standard.set(Data("garbage".utf8), forKey: "seasonSetup.resumeSnapshot.v1")
        let vm = SeasonSetupViewModel()
        let before = vm.messageRevealID
        vm.resume()
        await waitForReply(vm, after: before, "a fresh opener")
        XCTAssertEqual(vm.stage, .conversation)
        XCTAssertEqual(vm.currentMessage, HarnessFixtures.setupOpener)
        XCTAssertFalse(SeasonSetupResumeStore.hasSaved)
    }

    func testPausedDaysSentOnce() async {
        SeasonSetupResumeStore.save(HarnessFixtures.savedSetupSnapshot(daysAgo: 3))
        let vm = SeasonSetupViewModel()
        vm.resume()
        backend.clearRequests()

        await answer(vm, "Yes")
        XCTAssertEqual(lastSetupBody()["paused_days"] as? Int, 3, "the first turn back says how long it was")
        XCTAssertEqual((lastSetupBody()["messages"] as? [[String: Any]])?.count, 4, "the saved history is replayed")

        await answer(vm, "Looks right")
        XCTAssertEqual(requests(to: "/functions/v1/season-setup", method: "POST").count, 2)
        XCTAssertNil(lastSetupBody()["paused_days"], "and only once")
    }

    func testSnapshotOnlyAfterEngagement() async {
        let vm = SeasonSetupViewModel()
        await begin(vm)
        XCTAssertEqual(vm.currentMessage, HarnessFixtures.setupOpener)
        vm.saveProgress()
        XCTAssertFalse(SeasonSetupResumeStore.hasSaved, "reading the opener is not a conversation")

        await answer(vm, "Getting stronger")
        let first = SeasonSetupResumeStore.load()
        XCTAssertEqual(first?.userTurns, 1, "the first exchange saves")
        XCTAssertEqual(first?.currentMessage, HarnessFixtures.setupSecondQuestion)

        await answer(vm, "Yes")
        let second = SeasonSetupResumeStore.load()
        XCTAssertEqual(second?.userTurns, 2, "and every exchange after it")
        XCTAssertEqual(second?.history.count, 5)
        XCTAssertNotNil(second?.draft)

        // The starter board counts as engagement too.
        SeasonSetupResumeStore.clear()
        let skipper = SeasonSetupViewModel()
        await begin(skipper)
        XCTAssertFalse(SeasonSetupResumeStore.hasSaved)
        skipper.skipToStarter()
        skipper.updateDraft { $0.dailyTarget = 11 }
        XCTAssertEqual(SeasonSetupResumeStore.load()?.draft?.dailyTarget, 11)
        XCTAssertEqual(SeasonSetupResumeStore.load()?.usedStarter, true)
    }

    func testClearedAtLockIn() async {
        let store = seasonedStore()
        let vm = SeasonSetupViewModel()
        await finishedConversation(vm)
        XCTAssertTrue(SeasonSetupResumeStore.hasSaved)
        vm.lockIn(store: store, name: "Strong & Sounding", endMode: .openEnded, endDate: nil)
        XCTAssertEqual(vm.stage, .begins)
        XCTAssertFalse(SeasonSetupResumeStore.hasSaved, "lock-in clears the snapshot")

        // Start fresh clears it.
        let fresh = SeasonSetupViewModel()
        await begin(fresh)
        await answer(fresh, "Getting stronger")
        XCTAssertTrue(SeasonSetupResumeStore.hasSaved)
        let again = SeasonSetupViewModel()
        again.begin()
        XCTAssertFalse(SeasonSetupResumeStore.hasSaved, "Start fresh clears the snapshot")
        await waitFor("the fresh opener") { !again.currentMessage.isEmpty && !again.isThinking }

        // Discard clears it.
        let kept = SeasonSetupViewModel()
        await begin(kept)
        await answer(kept, "Getting stronger")
        XCTAssertTrue(SeasonSetupResumeStore.hasSaved)
        kept.discardSavedProgress()
        XCTAssertFalse(SeasonSetupResumeStore.hasSaved, "Discard clears the snapshot")
    }
}

// MARK: - REQ-138..141: the commit

@MainActor
final class SeasonCommitTests: SeasonSetupTestCase {

    func testIntentionSaved() async {
        let store = seasonedStore()
        let vm = SeasonSetupViewModel()
        await finishedConversation(vm)
        vm.advanceToShape()
        vm.advanceToNaming()
        vm.lockIn(store: store, name: vm.initialSeasonName, endMode: .openEnded, endDate: nil,
                  intention: "  Make the EP real  ")
        store.flushPendingSaves()

        XCTAssertEqual(store.currentSeason.intention, "Make the EP real")
        XCTAssertEqual(store.mySeasonCard.intention, "Make the EP real", "the season card friends see carries it")
        XCTAssertEqual(Store().currentSeason.intention, "Make the EP real", "it survives a relaunch")

        // Provisional seasons keep it too.
        let provisional = seasonedStore(startedDaysAgo: 2, provisional: true)
        let second = SeasonSetupViewModel()
        await finishedConversation(second)
        second.lockIn(store: provisional, name: "Two", endMode: .openEnded, endDate: nil, intention: "Steady, not perfect")
        XCTAssertEqual(provisional.currentSeason.intention, "Steady, not perfect")
        XCTAssertEqual(provisional.mySeasonCard.intention, "Steady, not perfect")
    }

    func testNewSeasonArchivesOld() async {
        let store = seasonedStore()
        let old = store.currentSeason
        let oldTasks = store.tasks.count, oldTodos = store.todos.count
        let logs = store.logEntries.map(\.id), notes = store.notes.map(\.id)
        XCTAssertGreaterThan(oldTodos, 0)
        XCTAssertGreaterThan(logs.count, 0)
        XCTAssertGreaterThan(notes.count, 0)

        let vm = SeasonSetupViewModel()
        await finishedConversation(vm)
        vm.lockIn(store: store, name: "Strong & Sounding", endMode: .openEnded, endDate: nil)

        XCTAssertNotEqual(store.currentSeason.id, old.id, "a new season")
        XCTAssertEqual(store.currentSeason.name, "Strong & Sounding")
        XCTAssertEqual(Set(store.tasks.map(\.title)), ["Lift", "Studio session", "Practice scales"])
        XCTAssertTrue(store.todos.isEmpty, "to-dos clear")
        XCTAssertEqual(store.logEntries.map(\.id), logs, "logs remain")
        XCTAssertEqual(store.notes.map(\.id), notes, "notes remain")

        let archive = store.archivedSeason(for: old.id)
        XCTAssertNotNil(archive, "the old season is archived")
        XCTAssertEqual(archive?.tasks.count, oldTasks)
        XCTAssertEqual(archive?.todos.count, oldTodos)
        XCTAssertTrue(store.pastSeasons.contains { $0.id == old.id })

        // Restorably: it comes back whole.
        XCTAssertTrue(store.reactivatePastSeason(old.id))
        XCTAssertEqual(store.currentSeason.id, old.id)
        XCTAssertEqual(store.currentSeason.name, old.name)
        XCTAssertEqual(store.tasks.count, oldTasks)
        XCTAssertEqual(store.todos.count, oldTodos)
    }

    func testProvisionalEditedInPlace() async {
        let store = seasonedStore(startedDaysAgo: 5, provisional: true)
        let before = store.currentSeason
        let logs = store.logEntries.map(\.id)

        let vm = SeasonSetupViewModel()
        await finishedConversation(vm)
        vm.lockIn(store: store, name: "Strong & Sounding", endMode: .openEnded, endDate: nil)

        XCTAssertEqual(store.currentSeason.id, before.id, "same season")
        XCTAssertEqual(store.currentSeason.startDate, before.startDate, "same start date")
        XCTAssertEqual(store.currentSeason.startedAt, before.startedAt)
        XCTAssertFalse(store.currentSeason.isProvisional, "no longer provisional")
        XCTAssertEqual(store.currentSeason.name, "Strong & Sounding")
        XCTAssertEqual(store.logEntries.map(\.id), logs, "logs kept")
        XCTAssertEqual(Set(store.tasks.map(\.title)), ["Lift", "Studio session", "Practice scales"])
        XCTAssertFalse(store.archivedSeasons.contains { $0.id == before.id }, "nothing archived")
        XCTAssertEqual(store.currentSeason.milestones.map(\.title), ["Release the EP"])
    }

    func testTargetsCapped() {
        var rubric = HarnessFixtures.setupRubric
        rubric["daily_target"] = 500
        rubric["weekly_target"] = 9_999
        let draft = RubricDraft(wire: Self.wireRubric(rubric))
        // Lift 6 + Studio session 8 + Practice scales 3; one booster worth 10.
        let everythingInADay = 17, boosterHeadroom = 10

        for provisional in [false, true] {
            let store = seasonedStore(provisional: provisional)
            let season = provisional
                ? store.editProvisionalSeason(from: draft, name: "Big", endMode: .openEnded, endDate: nil)
                : store.startSeason(from: draft, name: "Big", endMode: .openEnded, endDate: nil)
            XCTAssertLessThanOrEqual(season.dailyGoal, everythingInADay, "daily ≤ everything possible in a day (provisional: \(provisional))")
            XCTAssertEqual(season.dailyGoal, everythingInADay)
            XCTAssertLessThanOrEqual(season.weeklyGoal, season.dailyGoal * 7 + boosterHeadroom, "weekly ≤ 7×daily + boosters")
            XCTAssertEqual(season.weeklyGoal, everythingInADay * 7 + boosterHeadroom)
            XCTAssertEqual(store.currentSeason.dailyGoal, season.dailyGoal)
        }

        // A reachable rubric is left as the conversation set it.
        let store = seasonedStore()
        let fine = store.startSeason(from: RubricDraft(wire: Self.wireRubric(HarnessFixtures.setupRubric)),
                                     name: "Fine", endMode: .openEnded, endDate: nil)
        XCTAssertEqual(fine.dailyGoal, 14)
        XCTAssertEqual(fine.weeklyGoal, 100)
    }
}

// MARK: - REQ-341: spoken replies

@MainActor
final class RecordingReplySpeaker: SetupReplySpeaking {
    private(set) var spoken: [String] = []
    private(set) var stops = 0
    private(set) var isSpeaking = false
    func speak(_ text: String) { spoken.append(text); isSpeaking = true }
    func stop() { stops += 1; isSpeaking = false }
}

@MainActor
final class SeasonSetupVoiceTests: SeasonSetupTestCase {

    func testSpokenRepliesToggle() async {
        let speaker = RecordingReplySpeaker()
        let vm = SeasonSetupViewModel(speaker: speaker)
        XCTAssertFalse(vm.speakReplies, "off by default")

        await begin(vm)
        XCTAssertEqual(vm.currentMessage, HarnessFixtures.setupOpener)
        XCTAssertEqual(speaker.spoken, [], "nothing is spoken while it's off")

        vm.speakReplies = true
        await answer(vm, "Getting stronger")
        XCTAssertEqual(speaker.spoken, [HarnessFixtures.setupSecondQuestion], "the question is read aloud")
        XCTAssertTrue(speaker.isSpeaking)

        vm.personStartedAnswering()
        XCTAssertFalse(speaker.isSpeaking, "it stops when the person starts answering")

        vm.speakReplies = false
        await answer(vm, "Yes")
        XCTAssertEqual(speaker.spoken.count, 1, "and is silent again once turned off")
    }
}

// MARK: - REQ-342: naming defaults

@MainActor
final class SeasonSetupNamingTests: SeasonSetupTestCase {

    /// The finished turn with some fields changed.
    private func installFinish(_ change: @escaping (inout [String: Any]) -> Void) {
        backend.onFunction("season-setup") { body, _, _ in
            var reply = HarnessFixtures.setupReply(userTurns: HarnessFixtures.setupUserTurns(body))
            if reply["done"] as? Bool == true { change(&reply) }
            return .json(HarnessFixtures.setupEnvelope(reply))
        }
    }

    func testSuggestedNameAndEnding() async {
        // The suggestion is pre-filled; nothing said about an end → open.
        let vm = SeasonSetupViewModel()
        await finishedConversation(vm)
        XCTAssertEqual(vm.initialSeasonName, HarnessFixtures.setupSuggestedName)
        XCTAssertEqual(vm.initialEndMode, .openEnded)

        // No suggestion → "New Season"; a named end date → that date.
        let cal = Calendar.current
        let end = cal.date(byAdding: .day, value: 75, to: cal.startOfDay(for: Date()))!
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        let endString = fmt.string(from: end)
        installFinish { reply in
            reply["suggested_name"] = NSNull()
            reply["suggested_end_date"] = endString
        }
        let dated = SeasonSetupViewModel()
        await finishedConversation(dated)
        XCTAssertEqual(dated.initialSeasonName, "New Season")
        XCTAssertEqual(dated.initialEndMode, .date)
        XCTAssertEqual(cal.startOfDay(for: dated.initialEndDate), end)

        // The pre-selection survives a resume onto the naming screen.
        dated.advanceToShape()
        dated.advanceToNaming()
        let resumed = SeasonSetupViewModel()
        resumed.resume()
        XCTAssertEqual(resumed.stage, .naming)
        XCTAssertEqual(resumed.initialEndMode, .date)

        // And it can be changed: what is locked in is what was chosen.
        let store = seasonedStore()
        dated.lockIn(store: store, name: dated.initialSeasonName, endMode: .milestones, endDate: nil)
        XCTAssertEqual(store.currentSeason.name, "New Season")
        XCTAssertEqual(store.currentSeason.endMode, .milestones)
        XCTAssertNil(store.currentSeason.endDate)
    }
}

// MARK: - REQ-134: voice in the chosen language

/// The microphone and recognizer, as the OS would drive them.
@MainActor
final class ScriptedSpeechEngine: SpeechRecognitionEngine {
    /// Locales this phone has a recognizer for.
    var supported: Set<String> = ["en-US", "es-ES", "fr-FR"]
    private(set) var preparedFor: [Locale] = []
    private(set) var recognitionStarts = 0
    private(set) var audioRunning = false
    private var onEvent: (@MainActor (SpeechRecognitionEvent) -> Void)?

    func requestPermission() async -> Bool { true }

    func prepareRecognizer(for locale: Locale) -> Locale? {
        preparedFor.append(locale)
        return supported.contains(locale.identifier) ? locale : Locale(identifier: "en-US")
    }

    func startAudio(onLevel: @escaping @MainActor (Double) -> Void) -> String? {
        audioRunning = true
        onLevel(0.4)
        return nil
    }

    func startRecognition(onEvent: @escaping @MainActor (SpeechRecognitionEvent) -> Void) {
        recognitionStarts += 1
        self.onEvent = onEvent
    }

    func cancelRecognition() { onEvent = nil }
    func stopAudio() { audioRunning = false }

    func hear(_ event: SpeechRecognitionEvent) { onEvent?(event) }
}

@MainActor
final class SpeechCaptureTests: XCTestCase {
    private var savedLanguage: AppLanguage = .english

    override func setUp() {
        super.setUp()
        savedLanguage = AppLanguageStore.shared.language
    }

    override func tearDown() {
        AppLanguageStore.shared.language = savedLanguage
        super.tearDown()
    }

    func testUsesChosenLocale() async {
        // Settings → Language: Spanish.
        AppLanguageStore.shared.language = .spanish
        let engine = ScriptedSpeechEngine()
        let speech = SpeechCaptureService(engine: engine)

        await speech.start()
        XCTAssertNil(speech.failureMessage)
        XCTAssertTrue(speech.isListening)
        XCTAssertEqual(engine.preparedFor.map(\.identifier), ["es-ES"], "the recognizer is built for the chosen language")
        XCTAssertEqual(speech.activeLocale?.identifier, "es-ES")

        // Partial results update the live transcript; a finished phrase
        // is kept while listening carries on.
        engine.hear(.partial("Quiero"))
        XCTAssertEqual(speech.transcript, "Quiero")
        engine.hear(.final("Quiero terminar mi disco"))
        XCTAssertEqual(speech.transcript, "Quiero terminar mi disco")
        XCTAssertEqual(engine.recognitionStarts, 2, "a finished phrase keeps listening")
        engine.hear(.partial("este verano"))
        XCTAssertEqual(speech.transcript, "Quiero terminar mi disco este verano")

        // Stop: the transcript is handed over to be edited before sending.
        speech.stop()
        XCTAssertFalse(speech.isListening)
        XCTAssertFalse(engine.audioRunning)
        XCTAssertEqual(speech.consumeTranscript(), "Quiero terminar mi disco este verano")
        XCTAssertEqual(speech.transcript, "")

        // Changing the language takes effect on the next tap of the mic.
        AppLanguageStore.shared.language = .french
        await speech.start()
        XCTAssertEqual(engine.preparedFor.last?.identifier, "fr-FR")
        XCTAssertEqual(speech.activeLocale?.identifier, "fr-FR")
        speech.cancel()

        // A language with no recognizer here falls back to English.
        AppLanguageStore.shared.language = .korean
        await speech.start()
        XCTAssertEqual(engine.preparedFor.last?.identifier, "ko-KR")
        XCTAssertEqual(speech.activeLocale?.identifier, "en-US")
        speech.cancel()
    }
}
