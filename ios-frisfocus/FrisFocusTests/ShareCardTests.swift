//
//  ShareCardTests.swift
//  FrisFocusTests
//
//  The milestone share card (VISION §11, §22): what the overlay draws
//  for each toggle, where the attribution line appears, and that a
//  milestone card never carries points.
//

import XCTest
import UIKit
@testable import FrisFocus

@MainActor
final class ShareCardTests: XCTestCase {

    private let username = "jordan"

    private func thumb() -> MilestoneJourneyThumb {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { ctx in
            UIColor.orange.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
        return MilestoneJourneyThumb(id: UUID(), image: image)
    }

    /// A store holding one real milestone worth `points`, three of five
    /// steps done (or landed), with two journey photos.
    private func context(landed: Bool, points: Int = 437) -> ShareMilestoneContext {
        let store = Store()
        var season = Store.seedSeason()
        season.name = "Album Season"
        season.milestones = []
        store.currentSeason = season
        let milestone = store.addMilestone(
            title: "Finish the record",
            targetDate: Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 12)),
            pointValue: points
        )
        for i in 0..<5 { store.addMilestoneStep(to: milestone.id, title: "Track \(i + 1)") }
        for step in store.milestone(by: milestone.id)!.sortedSteps.prefix(3) {
            store.toggleMilestoneStep(step, in: milestone.id)
        }
        if landed { store.completeMilestone(store.milestone(by: milestone.id)!) }
        return store.milestoneShareContext(for: store.milestone(by: milestone.id)!, journeyThumbs: [thumb(), thumb()])
    }

    /// Every on/off combination of the card's four toggles.
    private var allOptions: [MilestoneShareOptions] {
        (0..<16).map { bits in
            var o = MilestoneShareOptions()
            o.showJourneyStrip = bits & 1 != 0
            o.showProgress = bits & 2 != 0
            o.showSeasonName = bits & 4 != 0
            o.showTimeline = bits & 8 != 0
            return o
        }
    }

    private let allModes: [ShareOverlayMode] = [
        .composing,
        ShareDestination.inApp.overlayMode,
        ShareDestination.outside.overlayMode,
    ]

    // MARK: REQ-129

    func testMilestoneAttribution() {
        XCTAssertTrue(ShareDestination.outside.carriesAttribution)
        XCTAssertFalse(ShareDestination.inApp.carriesAttribution)

        for landed in [false, true] {
            let ctx = context(landed: landed)
            for options in allOptions {
                let outside = ctx.cardParts(options: options, mode: ShareDestination.outside.overlayMode, username: username)
                XCTAssertEqual(outside.filter { $0.kind == .attribution }.map(\.text), ["@JORDAN · FRISFOCUS"],
                               "an outside share must always carry the attribution (options \(options))")
                XCTAssertEqual(outside.last?.kind, .attribution, "attribution closes the card")

                let inApp = ctx.cardParts(options: options, mode: ShareDestination.inApp.overlayMode, username: username)
                XCTAssertFalse(inApp.contains { $0.kind == .attribution }, "an in-app share carries no attribution")
                XCTAssertFalse(inApp.contains { ($0.text ?? "").contains("FRISFOCUS") })
                XCTAssertEqual(outside.filter { $0.kind != .attribution }, inApp,
                               "outside and in-app cards differ only by the attribution line")
            }
        }

        // The line is really drawn into the exported pixels.
        let composition = ShareCardComposition.milestone(context(landed: true), MilestoneShareOptions())
        let size = CGSize(width: 360, height: 640)
        let withLine = ShareCardRenderer.overlayImage(composition: composition, username: username,
                                                      attributed: ShareDestination.outside.carriesAttribution,
                                                      layer: .all, pixelSize: size)
        let without = ShareCardRenderer.overlayImage(composition: composition, username: username,
                                                     attributed: ShareDestination.inApp.carriesAttribution,
                                                     layer: .all, pixelSize: size)
        XCTAssertNotNil(withLine)
        XCTAssertNotNil(without)
        XCTAssertNotEqual(withLine?.pngData(), without?.pngData(), "the outside render must draw the attribution line")
    }

    // MARK: REQ-338

    func testMilestoneOverlayToggles() {
        // The card's only toggles: journey strip, steps/LANDED, season name, timeline.
        let toggles = Mirror(reflecting: MilestoneShareOptions()).children.compactMap(\.label).sorted()
        XCTAssertEqual(toggles, ["showJourneyStrip", "showProgress", "showSeasonName", "showTimeline"])

        for landed in [false, true] {
            let ctx = context(landed: landed)
            for options in allOptions {
                let parts = ctx.cardParts(options: options, mode: ShareDestination.inApp.overlayMode, username: username)
                var expected: [MilestoneCardPart.Kind] = []
                if options.showJourneyStrip { expected.append(.journeyStrip) }
                expected += [.flag, .eyebrow, .title]
                if options.showProgress { expected.append(landed ? .landedStamp : .progress) }
                if options.showSeasonName { expected.append(.seasonName) }
                if options.showTimeline { expected.append(.timeline) }
                XCTAssertEqual(parts.map(\.kind), expected, "landed \(landed), options \(options)")

                XCTAssertEqual(parts.first { $0.kind == .title }?.text, "Finish the record")
                if options.showJourneyStrip {
                    XCTAssertEqual(parts.first { $0.kind == .journeyStrip }, .journeyStrip(count: 2))
                }
                if options.showProgress {
                    XCTAssertEqual(parts.first { $0.kind == (landed ? .landedStamp : .progress) }?.text,
                                   landed ? "LANDED" : "3 OF 5 STEPS")
                }
                if options.showSeasonName {
                    XCTAssertEqual(parts.first { $0.kind == .seasonName }?.text, "Album Season")
                }
                if options.showTimeline {
                    let line = parts.first { $0.kind == .timeline }?.text ?? ""
                    XCTAssertTrue(landed ? line.contains("LANDED") : line == "AIMED AT OCT 12", line)
                    XCTAssertFalse(line.contains("WEEK"), "milestones use a target date, not a target week")
                }
                for part in parts {
                    XCTAssertFalse((part.text ?? "").contains("437"))
                    XCTAssertFalse((part.text ?? "").uppercased().contains("PTS"))
                }
            }
        }

        // Without journey photos there is no strip, even when it's on.
        var noThumbs = context(landed: false)
        noThumbs.journeyThumbs = []
        XCTAssertFalse(noThumbs.cardParts(options: MilestoneShareOptions(), mode: .composing, username: username)
            .contains { $0.kind == .journeyStrip })
    }

    // MARK: REQ-387

    func testMilestoneCardHasNoPoints() {
        // Nothing on the card's data or its options can hold or reveal points.
        let contextFields = Mirror(reflecting: context(landed: true)).children.compactMap(\.label)
        XCTAssertFalse(contextFields.contains { $0.lowercased().contains("point") }, "\(contextFields)")
        let optionFields = Mirror(reflecting: MilestoneShareOptions()).children.compactMap(\.label)
        XCTAssertFalse(optionFields.contains { $0.lowercased().contains("point") }, "\(optionFields)")

        // An old saved choice that still says "show points" turns nothing on.
        let legacy = #"{"showProgress":true,"showPoints":true,"showSeasonName":true,"showTimeline":true,"showJourneyStrip":true}"#
        let decoded = try? JSONDecoder().decode(MilestoneShareOptions.self, from: Data(legacy.utf8))
        XCTAssertEqual(decoded, MilestoneShareOptions())

        for points in [437, 1200, 9977] {
            for landed in [false, true] {
                let ctx = context(landed: landed, points: points)
                for options in allOptions {
                    for mode in allModes {
                        for part in ctx.cardParts(options: options, mode: mode, username: username) {
                            let text = (part.text ?? "").uppercased()
                            XCTAssertFalse(text.contains(String(points)), "\(part) shows the point value")
                            XCTAssertFalse(text.contains("PTS") || text.contains("POINT"), "\(part) mentions points")
                        }
                    }
                }
            }
        }
    }
}
