//
//  HarnessMedia.swift
//  FrisFocus
//
//  DEBUG ONLY. The simulator has no camera, its microphone belongs to the
//  Mac, and the system photo picker runs out of process. Under the UI
//  harness these launch flags put a stand-in at the hardware boundary
//  only, so the app's own capture code runs unchanged behind it:
//
//      -FFStubCamera       the camera is a still/clip source behind
//                          `CaptureSource` (the shutter, the editor and
//                          the post run as on a phone)
//      -FFStubMicrophone   a recording writes a short real audio file
//                          (AudioRecorderService keeps its own state)
//      -FFStubPhotos       "Attach photos" hands the note a picked image
//                          through the same import path the picker uses
//
//  Production keeps AVFoundation / PhotosPicker; none of this file exists
//  in a Release build.
//

#if DEBUG
import AVFoundation
import UIKit

enum HarnessMedia {
    static var stubCamera: Bool { TestHarness.isUITest && TestHarness.arguments.contains("-FFStubCamera") }
    static var stubMicrophone: Bool { TestHarness.isUITest && TestHarness.arguments.contains("-FFStubMicrophone") }
    static var stubPhotos: Bool { TestHarness.isUITest && TestHarness.arguments.contains("-FFStubPhotos") }

    /// A recognizable still: a dusk gradient with a pale sun.
    static func still(size: CGSize = CGSize(width: 1080, height: 1920)) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let colors = [UIColor(red: 0.18, green: 0.2, blue: 0.42, alpha: 1).cgColor,
                          UIColor(red: 0.93, green: 0.6, blue: 0.4, alpha: 1).cgColor] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
            ctx.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            UIColor(white: 1, alpha: 0.85).setFill()
            ctx.cgContext.fillEllipse(in: CGRect(x: size.width * 0.35, y: size.height * 0.55,
                                                 width: size.width * 0.3, height: size.width * 0.3))
        }
    }

    /// Writes `seconds` of quiet AAC audio, a real file the player and
    /// the sync upload can read.
    static func writeAudio(to url: URL, seconds: Double) throws {
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings)
        let frames = AVAudioFrameCount(seconds * format.sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return }
        buffer.frameLength = frames
        if let samples = buffer.floatChannelData?[0] {
            for i in 0..<Int(frames) { samples[i] = 0.02 * sinf(Float(i) * 0.05) }
        }
        try file.write(from: buffer)
    }
}

/// The camera on a simulator: always ready, a tap returns the still.
/// Clips are not produced here (a hold reports that the clip couldn't
/// be saved), which the editor test does not need.
@MainActor
final class HarnessCameraSource: CaptureSource {
    static let shared = HarnessCameraSource()
    var isReady: Bool { true }
    private(set) var lastRecordingFailure: String?

    func capturePhoto() async -> UIImage? { HarnessMedia.still() }

    func startRecording() -> Bool { true }

    func stopRecording(completion: @escaping (URL?) -> Void) {
        lastRecordingFailure = "That clip couldn't be saved."
        completion(nil)
    }
}
#endif
