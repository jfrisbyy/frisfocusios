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
import AVFoundation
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

    // MARK: Day / week / note cards

    /// A store with two real completions worth distinctive points.
    private func dayStore() -> Store {
        let store = Store()
        var season = Store.seedSeason()
        season.name = "Album Season"
        store.currentSeason = season
        store.logEntries = []
        let lift = FFTask(title: "Lift", category: .fitness, pointValue: 37, pinSchedule: .daily)
        let read = FFTask(title: "Read", category: .fitness, pointValue: 41, pinSchedule: .daily)
        store.tasks = [lift, read]
        store.completeTask(lift)
        store.completeTask(read)
        return store
    }

    private let layerChoices: [ShareOverlayOptions] = (0..<8).map { bits in
        var o = ShareOverlayOptions()
        o.showSeasonName = bits & 1 != 0
        o.showTasks = bits & 2 != 0
        o.showNumbers = bits & 4 != 0
        return o
    }

    // MARK: REQ-238

    func testLayersNeverPoints() {
        let store = dayStore()
        let day = store.dayShareContext()
        let week = store.weekShareContext()
        XCTAssertEqual(day.chips.map(\.label), ["Lift", "Read"])
        XCTAssertTrue(week.chips.isEmpty, "a week is a shape, not a checklist")
        if case .week(let ratios) = week.sun { XCTAssertEqual(ratios.count, 7) } else { XCTFail("week context carries seven suns") }

        for (name, context) in [("day", day), ("week", week)] {
            for options in layerChoices {
                for mode in allModes {
                    let parts = context.cardParts(options: options, mode: mode, username: username)
                    let texts = parts.compactMap(\.text)

                    XCTAssertTrue(parts.contains { if case .sun = $0 { return true } else { return false } },
                                  "\(name): the sun has no toggle")
                    XCTAssertEqual(texts.contains("Album Season"), options.showSeasonName, "\(name) season name vs \(options)")
                    XCTAssertEqual(texts.contains("Lift") && texts.contains("Read"),
                                   options.showTasks && name == "day", "\(name) tasks vs \(options)")
                    // Numbers: a percent, only when asked, never a bare points figure.
                    let percents = parts.compactMap { part -> String? in
                        if case .percent(let t) = part { return t } else { return nil }
                    }
                    XCTAssertEqual(percents, options.showNumbers ? ["\(context.percent)%"] : [], "\(name) numbers vs \(options)")
                    for text in texts where !percents.contains(text) {
                        XCTAssertFalse(text.contains("37") || text.contains("41") || text.contains("78"), "\(name) shows a point value: \(text)")
                    }
                    for text in texts {
                        XCTAssertFalse(text.uppercased().contains("PTS") || text.uppercased().contains("POINT"), text)
                    }
                }
            }
        }

        // Numbers are off by default, and nothing in the options can hold points.
        XCTAssertFalse(ShareOverlayOptions().showNumbers)
        let optionFields = Mirror(reflecting: ShareOverlayOptions()).children.compactMap(\.label)
        XCTAssertFalse(optionFields.contains { $0.lowercased().contains("point") }, "\(optionFields)")

        // A milestone card (the third subject) never carries points either; the
        // note card has no layers at all: its words are fixed.
        let milestone = ShareCardComposition.milestone(context(landed: false, points: 437), MilestoneShareOptions())
        for mode in allModes {
            for text in milestone.cardTexts(mode: mode, username: username) {
                XCTAssertFalse(text.contains("437") || text.uppercased().contains("PTS"), text)
            }
        }
        let note = ShareNoteContext(date: Date(timeIntervalSince1970: 1_780_000_000), seasonName: "Album Season")
        XCTAssertEqual(ShareCardComposition.note(note).cardTexts(mode: .render(attributed: false), username: username),
                       [note.dateText, "Album Season"])

        // Turning a layer off changes the pixels; the toggles reach the export.
        let size = CGSize(width: 360, height: 640)
        var on = ShareOverlayOptions(); on.showNumbers = true
        let withNumbers = ShareCardRenderer.overlayImage(composition: .day(day, on), username: username, attributed: false, layer: .all, pixelSize: size)
        let without = ShareCardRenderer.overlayImage(composition: .day(day, ShareOverlayOptions()), username: username, attributed: false, layer: .all, pixelSize: size)
        XCTAssertNotNil(withNumbers)
        XCTAssertNotEqual(withNumbers?.pngData(), without?.pngData(), "the percent layer is drawn into the export")
    }

    // MARK: REQ-239

    func testExternalAttribution() {
        let store = dayStore()
        let expected = "@JORDAN · FRISFOCUS"
        let size = CGSize(width: 360, height: 640)
        let compositions: [(String, ShareCardComposition)] = [
            ("blank", .blank),
            ("day", .day(store.dayShareContext(), ShareOverlayOptions())),
            ("week", .day(store.weekShareContext(), ShareOverlayOptions())),
            ("milestone", .milestone(context(landed: false), MilestoneShareOptions())),
            ("note", .note(ShareNoteContext(date: Date(), seasonName: "Album Season"))),
        ]
        for (name, composition) in compositions {
            let outside = composition.cardTexts(mode: ShareDestination.outside.overlayMode, username: username)
            XCTAssertEqual(outside.filter { $0.contains("FRISFOCUS") }, [expected], "\(name): outside carries the line once")
            XCTAssertEqual(outside.last, expected, "\(name): it closes the card")
            let inApp = composition.cardTexts(mode: ShareDestination.inApp.overlayMode, username: username)
            XCTAssertFalse(inApp.contains { $0.contains("FRISFOCUS") || $0.contains("@") }, "\(name): in-app cards stay clean")
            XCTAssertEqual(Array(outside.dropLast()), inApp, "\(name): differ only by the line")

            let drawnOutside = ShareCardRenderer.overlayImage(composition: composition, username: username,
                                                              attributed: ShareDestination.outside.carriesAttribution,
                                                              layer: .all, pixelSize: size)
            let drawnInApp = ShareCardRenderer.overlayImage(composition: composition, username: username,
                                                            attributed: ShareDestination.inApp.carriesAttribution,
                                                            layer: .all, pixelSize: size)
            XCTAssertNotEqual(drawnOutside?.pngData(), drawnInApp?.pngData(), "\(name): the line is drawn into the export")
        }

        // A photo exported outside differs from the clean in-app one, and
        // the clean one does not depend on the username.
        let photo = HarnessMedia.still(size: CGSize(width: 360, height: 640))
        let composition = ShareCardComposition.day(store.dayShareContext(), ShareOverlayOptions())
        let outsidePhoto = ShareCardRenderer.compositePhoto(photo, composition: composition, username: username, attributed: true)
        let cleanPhoto = ShareCardRenderer.compositePhoto(photo, composition: composition, username: username, attributed: false)
        let cleanOther = ShareCardRenderer.compositePhoto(photo, composition: composition, username: "someoneelse", attributed: false)
        XCTAssertNotEqual(outsidePhoto?.pngData(), cleanPhoto?.pngData())
        XCTAssertEqual(cleanPhoto?.pngData(), cleanOther?.pngData(), "an in-app card has no name on it")
    }

    // MARK: REQ-240

    func testReduceMotionStatic() async throws {
        // The mark's pose: animated rises from low and faint; static is in place on every frame.
        let start = ShareCardRenderer.markPose(at: 0, animated: true)
        XCTAssertEqual(start.remainingRise, 1, accuracy: 0.001)
        XCTAssertEqual(start.alpha, 0, accuracy: 0.001)
        let end = ShareCardRenderer.markPose(at: ShareCardRenderer.riseDuration, animated: true)
        XCTAssertEqual(end.remainingRise, 0, accuracy: 0.001)
        XCTAssertEqual(end.alpha, 1, accuracy: 0.001)
        for t in stride(from: 0.0, through: 3.0, by: 0.1) {
            let still = ShareCardRenderer.markPose(at: t, animated: false)
            XCTAssertEqual(still.remainingRise, 0, "static at t=\(t)")
            XCTAssertEqual(still.alpha, 1, "static at t=\(t)")
        }

        // And in a real rendered clip: the first frame equals a later one only when static.
        let source = try makeClip()
        defer { try? FileManager.default.removeItem(at: source) }
        let composition = ShareCardComposition.day(dayStore().dayShareContext(), ShareOverlayOptions())
        let stillOut = await ShareCardRenderer.compositeVideo(
            at: source, composition: composition, username: username, attributed: false, animated: false)
        let movingOut = await ShareCardRenderer.compositeVideo(
            at: source, composition: composition, username: username, attributed: false, animated: true)
        let still = try XCTUnwrap(stillOut)
        let moving = try XCTUnwrap(movingOut)
        defer {
            try? FileManager.default.removeItem(at: still)
            try? FileManager.default.removeItem(at: moving)
        }

        let stillDiff = try await frameDifference(still, 0.0, 1.8)
        let movingDiff = try await frameDifference(moving, 0.0, 1.8)
        XCTAssertLessThan(stillDiff, 1.0, "under Reduce Motion the mark does not move (\(stillDiff))")
        XCTAssertGreaterThan(movingDiff, max(3.0, stillDiff * 3), "without it the mark rises over the first moments (\(movingDiff) vs \(stillDiff))")
    }

    /// A 2-second flat-colour clip, 180x320.
    private func makeClip() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("share-test-\(UUID().uuidString).mov")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 180, AVVideoHeightKey: 320,
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: 180, kCVPixelBufferHeightKey as String: 320,
        ])
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<60 {
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, 180, 320, kCVPixelFormatType_32BGRA, nil, &buffer)
            let pixels = try XCTUnwrap(buffer)
            CVPixelBufferLockBaseAddress(pixels, [])
            if let base = CVPixelBufferGetBaseAddress(pixels) {
                memset(base, 0x40, CVPixelBufferGetDataSize(pixels))
            }
            CVPixelBufferUnlockBaseAddress(pixels, [])
            while !input.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.01) }
            adaptor.append(pixels, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 30))
        }
        input.markAsFinished()
        let done = expectation(description: "clip written")
        writer.finishWriting { done.fulfill() }
        wait(for: [done], timeout: 20)
        XCTAssertEqual(writer.status, .completed, "\(String(describing: writer.error))")
        return url
    }

    /// Mean absolute per-byte difference between two frames of a clip,
    /// over the lower-left of the frame where the mark and its cluster sit.
    private func frameDifference(_ url: URL, _ a: Double, _ b: Double) async throws -> Double {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        generator.appliesPreferredTrackTransform = true
        func bytes(_ t: Double) async throws -> [UInt8] {
            let (image, _) = try await generator.image(at: CMTime(seconds: t, preferredTimescale: 600))
            let width = 90, height = 160
            var data = [UInt8](repeating: 0, count: width * height * 4)
            let ctx = CGContext(data: &data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return data
        }
        let first = try await bytes(a), second = try await bytes(b)
        var total = 0, count = 0
        for y in Int(Double(160) * 0.6)..<160 {
            for x in 0..<Int(Double(90) * 0.7) {
                for c in 0..<3 {
                    let i = (y * 90 + x) * 4 + c
                    total += abs(Int(first[i]) - Int(second[i]))
                    count += 1
                }
            }
        }
        return Double(total) / Double(count)
    }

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
