import XCTest
@testable import FrisFocus

final class CrashReportingTests: XCTestCase {
    private final class Spy: CrashReporting {
        var started: [CrashReportingOptions] = []
        func start(_ options: CrashReportingOptions) { started.append(options) }
    }

    func testStartsOnlyWithDSN() {
        // Empty and whitespace-only DSNs never start the reporter.
        for empty in ["", "   ", "\n"] {
            let spy = Spy()
            XCTAssertFalse(CrashReportingConfig.startIfConfigured(dsn: empty, environment: "t", reporter: spy))
            XCTAssertTrue(spy.started.isEmpty, "empty DSN must not start")
        }
        // A DSN starts it once, with that DSN and no account identifiers.
        let spy = Spy()
        let dsn = "https://abc@o1.ingest.sentry.io/2"
        XCTAssertTrue(CrashReportingConfig.startIfConfigured(dsn: " \(dsn) ", environment: "t", reporter: spy))
        XCTAssertEqual(spy.started, [CrashReportingOptions(dsn: dsn, sendDefaultPII: false, attachUser: false, environment: "t")])

        // Reading the DSN: plist, then environment; unexpanded variable = empty.
        XCTAssertEqual(CrashReportingConfig.dsn(info: ["FRISFOCUS_SENTRY_DSN": dsn], environment: [:]), dsn)
        XCTAssertEqual(CrashReportingConfig.dsn(info: [:], environment: ["FRISFOCUS_SENTRY_DSN": dsn]), dsn)
        XCTAssertEqual(CrashReportingConfig.dsn(info: ["FRISFOCUS_SENTRY_DSN": "$(FRISFOCUS_SENTRY_DSN)"], environment: [:]), "")
        XCTAssertEqual(CrashReportingConfig.dsn(info: ["FRISFOCUS_SENTRY_DSN": ""], environment: [:]), "")
        XCTAssertEqual(CrashReportingConfig.dsn(info: nil, environment: [:]), "")
        // This build has no DSN set, so launching starts nothing.
        XCTAssertEqual(CrashReportingConfig.dsn(), "")
        XCTAssertFalse(CrashReportingConfig.startAtLaunch())
    }

    func testSentryAdapterCompiledIn() {
        #if canImport(Sentry)
        XCTAssertTrue(CrashReportingConfig.sentryCompiledIn)
        XCTAssertTrue(CrashReportingConfig.defaultReporter is SentryReporter)

        // Empty DSN: the recording adapter is never asked to start.
        var recorded: [SentryConfigurationSnapshot] = []
        let reporter = SentryReporter(recorder: { recorded.append($0) })
        XCTAssertFalse(CrashReportingConfig.startIfConfigured(dsn: "", environment: "t", reporter: reporter))
        XCTAssertTrue(recorded.isEmpty)

        // With a DSN: real SentryOptions are configured, PII off, no user.
        let dsn = "https://abc@o1.ingest.sentry.io/2"
        XCTAssertTrue(CrashReportingConfig.startIfConfigured(dsn: dsn, environment: "t", reporter: reporter))
        XCTAssertEqual(recorded, [SentryConfigurationSnapshot(dsn: dsn, environment: "t", sendDefaultPii: false, hasUser: false)])
        #else
        XCTFail("Sentry is not linked into the FrisFocus target")
        #endif
    }
}
