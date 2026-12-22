//
//  CaptureDraftTests.swift
//  FrisFocusTests
//
//  REQ-122: one capture draft. Closing the camera on an unfinished
//  capture keeps one draft, the camera offers it next time, and a newer
//  draft replaces the older one rather than piling up beside it.
//

import XCTest
import PencilKit
@testable import FrisFocus

@MainActor
final class CaptureDraftTests: XCTestCase {

    override func setUp() {
        super.setUp()
        CaptureDraftStore.clear()
    }

    override func tearDown() {
        CaptureDraftStore.clear()
        super.tearDown()
    }

    private func still(_ color: UIColor) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 60, height: 90)).image { ctx in
            color.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 60, height: 90))
        }
    }

    private func stroke() -> PKDrawing {
        let points = [CGPoint(x: 5, y: 5), CGPoint(x: 40, y: 60)].map {
            PKStrokePoint(location: $0, timeOffset: 0, size: CGSize(width: 4, height: 4),
                          opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }
        return PKDrawing(strokes: [PKStroke(ink: PKInk(.pen, color: .red), path: PKStrokePath(controlPoints: points, creationDate: Date()))])
    }

    private var draftFolder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CaptureDraft", isDirectory: true)
    }

    func testSingleDraft() throws {
        XCTAssertFalse(CaptureDraftStore.hasDraft, "nothing is offered before anything was kept")
        XCTAssertNil(CaptureDraftStore.load())

        // An unfinished photo: a filter, a caption, a drawing, a task sticker.
        let taskId = UUID()
        let sticker = TaskStickerBlock(title: "Morning walk", isChecked: false, isTask: true,
                                       sourceTaskId: taskId, position: CGPoint(x: 0.3, y: 0.7))
        XCTAssertTrue(CaptureDraftStore.save(
            result: .photo(still(.blue)), filter: .warm,
            captions: [CaptionBlock(text: "first light", position: CGPoint(x: 0.4, y: 0.2), style: .bold)],
            stickers: [sticker], drawing: stroke()
        ))

        // Next time the camera opens, that draft is offered whole.
        XCTAssertTrue(CaptureDraftStore.hasDraft)
        XCTAssertNotNil(CaptureDraftStore.thumbnail(), "the camera's Draft chip has a picture")
        let first = try XCTUnwrap(CaptureDraftStore.load())
        guard case .photo = first.result else { return XCTFail("the photo comes back") }
        XCTAssertEqual(first.filter, .warm)
        XCTAssertEqual(first.captions.map(\.text), ["first light"])
        XCTAssertEqual(first.captions.first?.style, .bold)
        XCTAssertEqual(first.captions.first?.position, CGPoint(x: 0.4, y: 0.2))
        XCTAssertEqual(first.drawing.strokes.count, 1)
        XCTAssertEqual(first.stickers.map(\.title), ["Morning walk"])
        XCTAssertEqual(first.stickers.first?.sourceTaskId, taskId, "the sticker still points at its task")
        XCTAssertEqual(first.stickers.first?.isChecked, false)

        // A newer unfinished capture (a clip this time) replaces it.
        let clip = FileManager.default.temporaryDirectory.appendingPathComponent("draft-clip-\(UUID()).mov")
        try Data("not really a movie".utf8).write(to: clip)
        XCTAssertTrue(CaptureDraftStore.save(
            result: .video(url: clip, thumbnail: still(.green), duration: 7),
            filter: .cool, captions: [CaptionBlock(text: "second take")], stickers: [], drawing: PKDrawing()
        ))

        let second = try XCTUnwrap(CaptureDraftStore.load())
        guard case .video(_, _, let duration) = second.result else { return XCTFail("the newer clip is the draft") }
        XCTAssertEqual(duration, 7)
        XCTAssertEqual(second.filter, .cool)
        XCTAssertEqual(second.captions.map(\.text), ["second take"])
        XCTAssertTrue(second.stickers.isEmpty)
        XCTAssertTrue(second.drawing.strokes.isEmpty)

        // Only one draft exists: one manifest, and the older photo is gone.
        let files = try FileManager.default.contentsOfDirectory(atPath: draftFolder.path)
        XCTAssertEqual(files.filter { $0.hasSuffix(".json") }, ["draft.json"])
        XCTAssertFalse(files.contains("media.jpg"), "the older draft's photo was replaced, not kept")

        // Posting or discarding clears it, and nothing is offered after.
        CaptureDraftStore.clear()
        XCTAssertFalse(CaptureDraftStore.hasDraft)
        XCTAssertNil(CaptureDraftStore.load())
    }
}
