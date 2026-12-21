//
//  AgeGateTests.swift
//  FrisFocusTests
//
//  The age check keeps only its outcome (REQ-020), and an account that
//  passed on another phone skips it (REQ-022).
//

import XCTest
@testable import FrisFocus

@MainActor
final class AgeGateTests: StubTestCase {

    private let passedKey = "ageGate.passed.v1"
    private let blockedKey = "ageGate.blocked.v1"

    override func setUp() {
        super.setUp()
        clearLocalOutcome()
    }

    override func tearDown() {
        clearLocalOutcome()
        super.tearDown()
    }

    nonisolated private func clearLocalOutcome() {
        UserDefaults.standard.removeObject(forKey: "ageGate.passed.v1")
        UserDefaults.standard.removeObject(forKey: "ageGate.blocked.v1")
    }

    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    /// Every way the birth date could have been written down.
    private func fingerprints(of birth: Date) -> [String] {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: birth)
        let y = c.year!, m = c.month!, d = c.day!
        let mm = String(format: "%02d", m), dd = String(format: "%02d", d)
        let iso = ISO8601DateFormatter()
        return [
            "\(y)-\(mm)-\(dd)", "\(mm)/\(dd)/\(y)", "\(dd)/\(mm)/\(y)", "\(y)\(mm)\(dd)",
            String(iso.string(from: birth).prefix(10)),
            DateFormatter.localizedString(from: birth, dateStyle: .medium, timeStyle: .none),
            DateFormatter.localizedString(from: birth, dateStyle: .short, timeStyle: .none),
            String(Int(birth.timeIntervalSince1970)), String(Int(birth.timeIntervalSinceReferenceDate)),
        ]
    }

    /// Walks a stored value, failing on any Date or any text carrying the birth date.
    private func assertNoBirthDate(in value: Any, key: String, birth: Date, marks: [String]) {
        switch value {
        case let date as Date:
            XCTAssertFalse(Calendar.current.isDate(date, inSameDayAs: birth), "\(key) holds the birth date")
        case let text as String:
            for mark in marks { XCTAssertFalse(text.contains(mark), "\(key) holds the birth date as \(mark)") }
        case let data as Data:
            if let text = String(data: data, encoding: .utf8) {
                assertNoBirthDate(in: text, key: key, birth: birth, marks: marks)
            }
            if let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) {
                assertNoBirthDate(in: plist, key: key + "<plist>", birth: birth, marks: marks)
            }
        case let number as NSNumber:
            let n = number.doubleValue
            XCTAssertFalse(abs(n - birth.timeIntervalSince1970) < 86_400 || abs(n - birth.timeIntervalSinceReferenceDate) < 86_400,
                           "\(key) holds the birth date as a timestamp")
        case let array as [Any]:
            for (i, v) in array.enumerated() { assertNoBirthDate(in: v, key: "\(key)[\(i)]", birth: birth, marks: marks) }
        case let dict as [String: Any]:
            for (k, v) in dict { assertNoBirthDate(in: v, key: "\(key).\(k)", birth: birth, marks: marks) }
        default:
            break
        }
    }

    /// REQ-020: passing and being turned away both leave only a flag on
    /// the phone, and nothing sent carries the date.
    func testBirthDateNotStored() async throws {
        signIn()
        backend.insert("profiles", [HarnessFixtures.profile(TestHarness.meId, TestHarness.meName, TestHarness.meHandle)])
        let before = Set(UserDefaults.standard.dictionaryRepresentation().keys)
        let now = Date()

        // A pass: the flow's own decision, then the pass carried to the account.
        let adult = date(1991, 7, 23)
        XCTAssertEqual(AgeGate.submit(birthDate: adult, now: now), .passed)
        XCTAssertTrue(AgeGate.hasPassed)
        await AgeGate.recordPassOnAccount()
        let needsAfterPass = await AgeGate.needsCheckAfterSignIn()
        XCTAssertFalse(needsAfterPass)
        XCTAssertFalse(requests(to: "/rpc/record_age_check_passed", method: "POST").isEmpty, "the pass should reach the account")

        // A block, on the same install.
        let child = Calendar.current.date(byAdding: .year, value: -9, to: now)!
        XCTAssertEqual(AgeGate.submit(birthDate: child, now: now), .blocked)
        XCTAssertTrue(AgeGate.isBlocked)
        try await Task.sleep(for: .milliseconds(300))

        // Local storage: the only new age keys are the two flags, both plain booleans.
        let stored = UserDefaults.standard.dictionaryRepresentation()
        let ageKeys = stored.keys.filter { $0.lowercased().contains("age") && !before.contains($0) && $0.hasPrefix("ageGate") }
        XCTAssertEqual(Set(ageKeys), [passedKey, blockedKey])
        XCTAssertEqual(stored[passedKey] as? Bool, true)
        XCTAssertEqual(stored[blockedKey] as? Bool, true)
        for birth in [adult, child] {
            let marks = fingerprints(of: birth)
            for (key, value) in stored { assertNoBirthDate(in: value, key: key, birth: birth, marks: marks) }
            // Nothing sent: no request path, query or body carries the date.
            for req in backend.requests {
                let text = req.path + " " + req.query.description + " " + (req.body.flatMap { String(data: $0, encoding: .utf8) } ?? "")
                for mark in marks { XCTAssertFalse(text.contains(mark), "\(req.method) \(req.path) sent the birth date as \(mark)") }
                if let json = req.bodyJSON { assertNoBirthDate(in: json, key: req.path, birth: birth, marks: marks) }
            }
        }
        // Files the app keeps on disk hold no trace of it either.
        let fm = FileManager.default
        for dir in [FileManager.SearchPathDirectory.documentDirectory, .applicationSupportDirectory] {
            guard let root = fm.urls(for: dir, in: .userDomainMask).first,
                  let walker = fm.enumerator(at: root, includingPropertiesForKeys: nil) else { continue }
            for case let url as URL in walker.allObjects {
                guard let data = try? Data(contentsOf: url), data.count < 2_000_000,
                      let text = String(data: data, encoding: .utf8) else { continue }
                for birth in [adult, child] {
                    for mark in fingerprints(of: birth).prefix(5) {
                        XCTAssertFalse(text.contains(mark), "\(url.lastPathComponent) holds the birth date")
                    }
                }
            }
        }
    }

    /// REQ-022: an account whose profile records a pass from another phone
    /// skips the check on a phone that never asked; one without it is asked.
    func testPassedAccountSkipsGate() async throws {
        var me = HarnessFixtures.profile(TestHarness.meId, TestHarness.meName, TestHarness.meHandle)
        me["age_check_passed"] = true
        backend.insert("profiles", [me, HarnessFixtures.profile(HarnessFixtures.jun.id, HarnessFixtures.jun.name, HarnessFixtures.jun.handle)])

        // A new phone: nothing answered here. The account passed elsewhere.
        XCTAssertFalse(AgeGate.hasPassed)
        signIn()
        let needs = await AgeGate.needsCheckAfterSignIn()
        XCTAssertFalse(needs, "an account that already passed must not see the age check")
        XCTAssertFalse(requests(to: "/rpc/my_age_check_passed", method: "POST").isEmpty, "the account's flag was not consulted")
        XCTAssertTrue(AgeGate.hasPassed, "the account's pass is remembered on this phone")

        // Another account on a phone that never asked: the check shows.
        clearLocalOutcome()
        signIn(HarnessFixtures.jun.id)
        let juns = await AgeGate.needsCheckAfterSignIn()
        XCTAssertTrue(juns, "an account with no recorded pass must see the age check")

        // Jun passes here: the pass lands on Jun's own profile only.
        XCTAssertEqual(AgeGate.submit(birthDate: date(1990, 1, 2)), .passed)
        await AgeGate.recordPassOnAccount()
        let jun = backend.rows("profiles").first { ($0["id"] as? String) == HarnessFixtures.jun.id }
        XCTAssertEqual(jun?["age_check_passed"] as? Bool, true)

        // The flag can't be read: the account is unreadable → ask.
        clearLocalOutcome()
        backend.fail("my_age_check_passed")
        let unreadable = await AgeGate.needsCheckAfterSignIn()
        XCTAssertTrue(unreadable, "an unreadable flag must not skip the check")

        // A blocked phone is always asked, whatever the account says.
        backend.unfail("my_age_check_passed")
        signIn()
        AgeGate.recordBlock()
        let blocked = await AgeGate.needsCheckAfterSignIn()
        XCTAssertTrue(blocked)
    }
}
