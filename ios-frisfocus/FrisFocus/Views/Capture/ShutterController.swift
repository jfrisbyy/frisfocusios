//
//  ShutterController.swift
//  FrisFocus
//
//  The shutter's state machine, shared by every camera (proof, story,
//  clip): a tap takes a photo, a hold past a short beat records video,
//  and a recording stops by itself at 30 seconds. A release after the
//  cap closes that recording; it never fires a photo over the clip.
//
//  The camera hardware sits behind `CaptureSource`. Production feeds it
//  `CameraService` (AVFoundation); tests and the UI harness feed it a
//  still/clip source so the same logic runs on a simulator with no
//  camera.
//

import SwiftUI
import UIKit

/// What the shutter needs from a camera.
@MainActor
protocol CaptureSource: AnyObject {
    var isReady: Bool { get }
    var lastRecordingFailure: String? { get }
    func capturePhoto() async -> UIImage?
    /// Whether a recording actually started.
    func startRecording() -> Bool
    /// Ends the recording; the completion gets the clip, or nil.
    func stopRecording(completion: @escaping (URL?) -> Void)
}

extension CameraService: CaptureSource {}

@MainActor
@Observable
final class ShutterController {
    /// The longest a held recording runs.
    static let maxRecordSeconds: Double = 30
    /// How long a press must last before it becomes a recording.
    static let holdDelay: Duration = .milliseconds(220)

    enum Outcome {
        case photo(UIImage)
        /// `elapsed` is the polled length, a fallback when the file
        /// can't say.
        case video(URL, elapsed: Double)
        case failure(String)
    }

    private(set) var isRecording = false
    /// A recording that continues with no finger on the shutter.
    private(set) var isLocked = false
    private(set) var recordElapsed: Double = 0
    /// 0…1 travel toward the lock, for the affordance above the shutter.
    var lockProgress: CGFloat = 0

    @ObservationIgnored var source: CaptureSource
    @ObservationIgnored var now: () -> Date
    @ObservationIgnored var onOutcome: (Outcome) -> Void = { _ in }
    /// A photo is being taken (the view flashes).
    @ObservationIgnored var onShutter: () -> Void = {}
    @ObservationIgnored var onRecordingStarted: () -> Void = {}
    @ObservationIgnored var onRecordingStopped: () -> Void = {}

    @ObservationIgnored private var recordStart: Date?
    @ObservationIgnored private var pressTask: Task<Void, Never>?
    /// The finger is still down after the recording already ended (the
    /// cap fired, or the recording ended on its own). That release is the
    /// end of the recording, not a photo.
    @ObservationIgnored private var suppressPhotoOnRelease = false

    init(source: CaptureSource, now: @escaping () -> Date = Date.init) {
        self.source = source
        self.now = now
    }

    var progress: Double { isRecording ? recordElapsed / Self.maxRecordSeconds : 0 }

    // MARK: Press

    /// Finger down on the shutter (called repeatedly while it moves).
    func pressBegan() {
        guard !isRecording, pressTask == nil, source.isReady else { return }
        pressTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: Self.holdDelay)
            guard let self, !Task.isCancelled else { return }
            // Clear the slot from inside too, so a gesture that never
            // ends cleanly can't leave hold-to-record dead.
            self.pressTask = nil
            self.startRecording()
        }
    }

    /// Finger up.
    func pressEnded() {
        pressTask?.cancel()
        pressTask = nil
        lockProgress = 0
        // A locked recording outlives the finger.
        if isLocked { return }
        if isRecording {
            stopRecording()
        } else if suppressPhotoOnRelease {
            suppressPhotoOnRelease = false
        } else {
            takePhoto()
        }
    }

    /// The finger slid up `rise` points while recording.
    func dragged(rise: CGFloat, lockTravel: CGFloat) {
        guard isRecording, !isLocked else { return }
        lockProgress = max(0, min(1, rise / lockTravel))
        if rise >= lockTravel { lock() }
    }

    func lock() {
        guard isRecording, !isLocked else { return }
        isLocked = true
        lockProgress = 1
    }

    // MARK: Clock

    /// Called on the view's timer while recording.
    func tick() {
        guard isRecording, let start = recordStart else { return }
        let elapsed = now().timeIntervalSince(start)
        recordElapsed = min(elapsed, Self.maxRecordSeconds)
        if elapsed >= Self.maxRecordSeconds {
            // The finger may still be down: its release ends THIS clip.
            suppressPhotoOnRelease = !isLocked
            stopRecording()
        }
    }

    // MARK: Actions

    func takePhoto() {
        guard source.isReady else { return }
        onShutter()
        Task { @MainActor [weak self] in
            guard let self else { return }
            if let image = await self.source.capturePhoto() {
                self.onOutcome(.photo(image))
            }
        }
    }

    func startRecording() {
        guard source.isReady, !isRecording else { return }
        // Only show a recording for one the camera accepted.
        guard source.startRecording() else {
            onOutcome(.failure(source.lastRecordingFailure ?? "Couldn't start recording."))
            return
        }
        recordElapsed = 0
        recordStart = now()
        isRecording = true
        onRecordingStarted()
    }

    func stopRecording() {
        guard isRecording else { return }
        isRecording = false
        isLocked = false
        lockProgress = 0
        recordStart = nil
        let polled = recordElapsed
        onRecordingStopped()
        source.stopRecording { [weak self] url in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let url {
                    self.onOutcome(.video(url, elapsed: polled))
                } else {
                    self.onOutcome(.failure(self.source.lastRecordingFailure ?? "That clip couldn't be saved."))
                }
            }
        }
    }

    /// The camera ended the recording without being asked (a call, an
    /// interruption). The view only needs to stand down.
    func recordingEndedExternally() {
        guard isRecording else { return }
        isRecording = false
        isLocked = false
        lockProgress = 0
        recordStart = nil
        recordElapsed = 0
        suppressPhotoOnRelease = true
    }

    func cancelPress() {
        pressTask?.cancel()
        pressTask = nil
    }
}
