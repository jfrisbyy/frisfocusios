//
//  SpeechCaptureService.swift
//  FrisFocus
//
//  On-device speech-to-text for the season-setup conversation. Voice is
//  a pure UI layer: this service produces text that enters the same
//  pipeline as typed input — it never touches the AI contract.
//
//  The live engine wraps `SFSpeechRecognizer` + `AVAudioEngine` for live
//  partial transcripts and a normalized meter level (drives the waveform).
//  Recognition is requested on-device when supported so nothing leaves
//  the phone during dictation.
//

import AVFoundation
import Observation
import Speech

/// What the recognizer reports while a take is running.
enum SpeechRecognitionEvent: Equatable {
    /// The phrase so far (it may still change).
    case partial(String)
    /// The recognizer settled on this phrase.
    case final(String)
    /// The phrase ended without a final result (silence, a timeout).
    case ended
}

/// The microphone and the recognizer: the hardware boundary of voice
/// capture. The live engine wraps `SFSpeechRecognizer` + `AVAudioEngine`;
/// everything above it (which language, stitching phrases together, the
/// editable transcript) lives in `SpeechCaptureService`.
@MainActor
protocol SpeechRecognitionEngine: AnyObject {
    func requestPermission() async -> Bool
    /// Prepare a recognizer for `locale`, falling back if it has none
    /// here. Returns the locale actually used, or nil when voice can't run.
    func prepareRecognizer(for locale: Locale) -> Locale?
    /// Open the microphone. Returns a failure message, or nil once audio flows.
    func startAudio(onLevel: @escaping @MainActor (Double) -> Void) -> String?
    /// Start (or restart) recognition against the running audio.
    func startRecognition(onEvent: @escaping @MainActor (SpeechRecognitionEvent) -> Void)
    /// Drop the current recognition task, keeping audio running.
    func cancelRecognition()
    /// Close the microphone and end recognition.
    func stopAudio()
}

@MainActor
@Observable
final class SpeechCaptureService {
    /// True while the engine is running and partial results are flowing.
    private(set) var isListening: Bool = false

    /// The live transcript, updated as partial results arrive. The view
    /// hands this to an editable field on stop — mangled proper nouns get
    /// fixed before sending.
    private(set) var transcript: String = ""

    /// Normalized 0…1 input level for the waveform bars.
    private(set) var meterLevel: Double = 0

    /// Set when speech recognition can't run here (no permission, no
    /// recognizer, simulator without audio input). The UI falls back to
    /// the keyboard, which is always present anyway.
    private(set) var failureMessage: String?

    /// The language the current (or last) take is transcribed in: the
    /// app's chosen language (Settings → Language), not the phone's
    /// system language, read right before each capture so a change takes
    /// effect the next time the mic is tapped.
    private(set) var activeLocale: Locale?

    @ObservationIgnored private let engine: SpeechRecognitionEngine

    /// Text from phrases the recognizer has already finalized. The live
    /// `transcript` is this plus the current in-progress phrase, so a
    /// natural "final" mid-answer never drops what you already said.
    private var committedText: String = ""

    /// True while we want to keep capturing audio. A finalized phrase
    /// restarts recognition instead of ending the session.
    private var wantsToListen: Bool = false

    init(engine: SpeechRecognitionEngine? = nil) {
        self.engine = engine ?? LiveSpeechRecognitionEngine()
    }

    /// Ask for speech + microphone permission. Idempotent.
    func requestPermission() async -> Bool {
        await engine.requestPermission()
    }

    /// Begin live transcription. Clears the previous transcript.
    func start() async {
        failureMessage = nil
        guard await engine.requestPermission() else {
            failureMessage = "Voice needs microphone and speech permission — you can type instead."
            return
        }
        guard let locale = engine.prepareRecognizer(for: AppLanguageStore.shared.speechLocale) else {
            failureMessage = "Speech recognition isn't available right now — type your answer instead."
            return
        }
        activeLocale = locale

        engine.stopAudio()

        transcript = ""
        committedText = ""
        meterLevel = 0
        wantsToListen = true

        if let failure = engine.startAudio(onLevel: { [weak self] level in self?.meterLevel = level }) {
            wantsToListen = false
            failureMessage = failure
            return
        }

        isListening = true
        startRecognitionTask()
    }

    private func startRecognitionTask() {
        guard wantsToListen else { return }
        engine.startRecognition { [weak self] event in
            self?.handle(event)
        }
    }

    private func handle(_ event: SpeechRecognitionEvent) {
        switch event {
        case .partial(let phrase):
            transcript = stitched(phrase)
        case .final(let phrase):
            transcript = stitched(phrase)
            commitFinalizedPhrase(phrase)
        case .ended:
            // A phrase ended (silence/timeout). If the user still wants
            // to talk, keep what we have and listen again.
            if wantsToListen {
                commitFinalizedPhrase(nil)
            } else {
                engine.stopAudio()
                meterLevel = 0
                isListening = false
            }
        }
    }

    /// Combine already-finalized text with the current in-progress phrase.
    private func stitched(_ phrase: String) -> String {
        if committedText.isEmpty { return phrase }
        if phrase.isEmpty { return committedText }
        return committedText + " " + phrase
    }

    /// Fold a finalized phrase into `committedText` and, if the user is
    /// still holding the session open, spin up a fresh recognition task
    /// so dictation continues seamlessly.
    private func commitFinalizedPhrase(_ phrase: String?) {
        if let phrase {
            let cleaned = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleaned.isEmpty {
                committedText = committedText.isEmpty ? cleaned : committedText + " " + cleaned
            }
        }
        transcript = committedText
        engine.cancelRecognition()
        guard wantsToListen else {
            engine.stopAudio()
            meterLevel = 0
            isListening = false
            return
        }
        startRecognitionTask()
    }

    /// Stop listening, keeping the transcript for the editable bubble.
    func stop() {
        wantsToListen = false
        engine.stopAudio()
        meterLevel = 0
        isListening = false
    }

    /// Stop and throw the transcript away.
    func cancel() {
        stop()
        transcript = ""
        committedText = ""
        meterLevel = 0
    }

    /// The view takes ownership of the transcript (it moves into the
    /// editable bubble); clear our copy so a new take starts clean.
    func consumeTranscript() -> String {
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        transcript = ""
        committedText = ""
        meterLevel = 0
        return text
    }
}

/// The phone's own recognizer and microphone.
@MainActor
final class LiveSpeechRecognitionEngine: SpeechRecognitionEngine {
    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    /// Made on first use. Touching an engine's input node creates the
    /// audio unit, and tearing that unit down when the microphone was
    /// never opened aborts the process (an RPC timeout in AudioToolbox,
    /// seen on the simulator every time setup was closed). So the engine
    /// and its tap exist only once audio has actually been asked for.
    private var audioEngine: AVAudioEngine?
    private var tapInstalled = false

    func requestPermission() async -> Bool {
        let speechStatus: SFSpeechRecognizerAuthorizationStatus = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
        guard speechStatus == .authorized else { return false }

        switch AVAudioApplication.shared.recordPermission {
        case .granted:
            return true
        case .denied:
            return false
        case .undetermined:
            return await AVAudioApplication.requestRecordPermission()
        @unknown default:
            return false
        }
    }

    /// The chosen language, falling back to English and then the device
    /// default so voice always works even if the chosen language isn't
    /// supported on this device.
    func prepareRecognizer(for locale: Locale) -> Locale? {
        if let r = SFSpeechRecognizer(locale: locale), r.isAvailable {
            recognizer = r
        } else if let english = SFSpeechRecognizer(locale: AppLanguage.default.locale), english.isAvailable {
            recognizer = english
        } else {
            recognizer = SFSpeechRecognizer()
        }
        guard let recognizer, recognizer.isAvailable else { return nil }
        return recognizer.locale
    }

    func startAudio(onLevel: @escaping @MainActor (Double) -> Void) -> String? {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetooth])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            return "Couldn't open the microphone — type your answer instead."
        }

        let audioEngine = self.audioEngine ?? AVAudioEngine()
        self.audioEngine = audioEngine
        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0 else {
            return "No audio input is available here — type your answer instead."
        }

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.request?.append(buffer)
            // Compute a quick RMS for the waveform.
            guard let channel = buffer.floatChannelData?[0] else { return }
            let frames = Int(buffer.frameLength)
            guard frames > 0 else { return }
            var sum: Float = 0
            for i in 0..<frames { sum += channel[i] * channel[i] }
            let rms = sqrt(sum / Float(frames))
            let level = Double(min(1, max(0, rms * 14)))
            Task { @MainActor in onLevel(level) }
        }
        tapInstalled = true

        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            inputNode.removeTap(onBus: 0)
            tapInstalled = false
            return "Couldn't start listening — type your answer instead."
        }
        return nil
    }

    /// Higher-accuracy server recognition is used when available;
    /// on-device is the graceful fallback.
    func startRecognition(onEvent: @escaping @MainActor (SpeechRecognitionEvent) -> Void) {
        guard let recognizer else { return }
        let recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        recognitionRequest.shouldReportPartialResults = true
        recognitionRequest.requiresOnDeviceRecognition = !recognizer.isAvailable && recognizer.supportsOnDeviceRecognition
        request = recognitionRequest

        task = recognizer.recognitionTask(with: recognitionRequest) { result, error in
            let phrase = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let failed = error != nil
            Task { @MainActor in
                if let phrase {
                    if isFinal {
                        onEvent(.final(phrase))
                        return
                    }
                    onEvent(.partial(phrase))
                }
                if failed { onEvent(.ended) }
            }
        }
    }

    func cancelRecognition() {
        task?.cancel()
        task = nil
        request = nil
    }

    func stopAudio() {
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
        guard let audioEngine else { return }
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        if tapInstalled {
            audioEngine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
    }
}
