//
//  CaptureTests.swift
//  FrisFocusTests
//
//  REQ-334: the proof, story and clip cameras all run one shutter
//  (`ShutterController`, used by `CaptureView` for every `CaptureMode`).
//  A tap takes a photo; a hold records video and stops by itself at
//  30 seconds, and the release that follows does not fire a photo.
//
//  The simulator has no camera, so the camera hardware is a still/clip
//  source behind `CaptureSource` (production: `CameraService`) and the
//  clock is a value the test moves.
//

import XCTest
@testable import FrisFocus

@MainActor
private final class StillAndClipSource: CaptureSource {
    var isReady = true
    var lastRecordingFailure: String?
    var photosTaken = 0
    var recordingsStarted = 0
    var recordingsStopped = 0
    let clip = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("held.mov")

    func capturePhoto() async -> UIImage? {
        photosTaken += 1
        return UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { _ in }
    }

    func startRecording() -> Bool {
        recordingsStarted += 1
        return true
    }

    func stopRecording(completion: @escaping (URL?) -> Void) {
        recordingsStopped += 1
        completion(clip)
    }
}

@MainActor
final class CaptureTests: XCTestCase {

    private var clock = Date(timeIntervalSince1970: 1_000_000)

    private func waitUntil(_ condition: () -> Bool, timeout: TimeInterval = 2) async {
        let end = Date().addingTimeInterval(timeout)
        while !condition(), Date() < end { try? await Task.sleep(for: .milliseconds(20)) }
    }

    func testHoldCapsAt30Seconds() async {
        let source = StillAndClipSource()
        let shutter = ShutterController(source: source, now: { [unowned self] in self.clock })
        var outcomes: [ShutterController.Outcome] = []
        shutter.onOutcome = { outcomes.append($0) }

        // Tap: down and straight up takes a photo, records nothing.
        shutter.pressBegan()
        shutter.pressEnded()
        await waitUntil { source.photosTaken == 1 }
        XCTAssertEqual(source.photosTaken, 1)
        XCTAssertEqual(source.recordingsStarted, 0)
        XCTAssertFalse(shutter.isRecording)
        guard case .photo = outcomes.last else { return XCTFail("a tap gives a photo") }

        // Hold: past the short beat, a recording starts.
        shutter.pressBegan()
        await waitUntil { shutter.isRecording }
        XCTAssertTrue(shutter.isRecording, "holding records video")
        XCTAssertEqual(source.recordingsStarted, 1)

        // Still held at 29.9 s: still recording.
        clock.addTimeInterval(29.9)
        shutter.tick()
        XCTAssertTrue(shutter.isRecording)
        XCTAssertEqual(shutter.recordElapsed, 29.9, accuracy: 0.001)
        XCTAssertEqual(source.recordingsStopped, 0)

        // At 30 s it stops by itself, finger still down.
        clock.addTimeInterval(0.1)
        shutter.tick()
        XCTAssertFalse(shutter.isRecording, "the recording stops itself at 30 s")
        XCTAssertEqual(source.recordingsStopped, 1)
        await waitUntil { outcomes.count == 2 }
        guard case .video(let url, let elapsed) = outcomes.last else { return XCTFail("the held clip is delivered") }
        XCTAssertEqual(url, source.clip)
        XCTAssertEqual(elapsed, 30, accuracy: 0.001)

        // Letting go afterwards ends that hold: no photo over the clip,
        // no second stop.
        shutter.pressEnded()
        try? await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(source.photosTaken, 1, "the release after the cap is not a photo")
        XCTAssertEqual(source.recordingsStopped, 1)
        XCTAssertEqual(outcomes.count, 2)

        // A late timer (the app was busy) never reports more than 30 s.
        shutter.pressBegan()
        await waitUntil { shutter.isRecording }
        clock.addTimeInterval(42)
        shutter.tick()
        XCTAssertFalse(shutter.isRecording)
        await waitUntil { outcomes.count == 3 }
        guard case .video(_, let late) = outcomes.last else { return XCTFail("the late-capped clip is delivered") }
        XCTAssertEqual(late, 30, accuracy: 0.001)
        shutter.pressEnded()

        // A hold slid up to the lock keeps going with no finger, and the
        // cap still ends it; the next tap is a photo again.
        shutter.pressBegan()
        await waitUntil { shutter.isRecording }
        shutter.dragged(rise: 120, lockTravel: 90)
        XCTAssertTrue(shutter.isLocked)
        shutter.pressEnded()
        XCTAssertTrue(shutter.isRecording, "a locked recording outlives the finger")
        clock.addTimeInterval(30)
        shutter.tick()
        XCTAssertFalse(shutter.isRecording)
        XCTAssertEqual(source.recordingsStopped, 3)
        shutter.pressBegan()
        shutter.pressEnded()
        await waitUntil { source.photosTaken == 2 }
        XCTAssertEqual(source.photosTaken, 2, "after a locked clip hits the cap, a tap is a photo")

        // A camera that isn't ready does nothing on a tap or a hold.
        source.isReady = false
        shutter.pressBegan()
        shutter.pressEnded()
        try? await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(source.photosTaken, 2)
        XCTAssertEqual(source.recordingsStarted, 3)

        XCTAssertEqual(ShutterController.maxRecordSeconds, 30)
    }
}
