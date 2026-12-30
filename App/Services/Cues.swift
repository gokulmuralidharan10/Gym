import AVFoundation
import UIKit
import GymCore

/// Sound, speech and haptics. Every cue also has a visible equivalent on screen.
final class Cues {
    static let shared = Cues()

    enum Phase { case work, rest }

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let speech = AVSpeechSynthesizer()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var isSetUp = false
    private var inSession = false

    private var settings: AppSettings { AppModel.shared.data.settings }

    /// Keeps audio running for a whole routine so cues still play with the phone locked.
    /// Mixes with music instead of stopping it.
    func beginSession() {
        inSession = true
        startEngine()
    }

    func endSession() {
        inSession = false
        speech.stopSpeaking(at: .immediate)
        stopEngine()
    }

    private func startEngine() {
        if !isSetUp {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            isSetUp = true
        }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
        guard !engine.isRunning else { return }
        engine.prepare()
        try? engine.start()
        if engine.isRunning { player.play() }
    }

    private func stopEngine() {
        player.stop()
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Yields each time something such as a phone call takes over audio.
    static func interruptions() -> AsyncStream<Void> {
        AsyncStream { continuation in
            let task = Task {
                for await note in NotificationCenter.default.notifications(named: AVAudioSession.interruptionNotification).map({
                    $0.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                }) where note == AVAudioSession.InterruptionType.began.rawValue {
                    continuation.yield()
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: Cues

    func phase(_ phase: Phase, say text: String) {
        tone(phase == .work ? 1_046 : 587, 0.35)
        haptic(phase == .work ? .warning : .success)
        say(text)
    }

    func countdown() {
        tone(784, 0.1)
        guard settings.haptics else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func finished() {
        tone(784, 0.18); tone(988, 0.18); tone(1_318, 0.45)
        haptic(.success)
        say("Done. Great work.")
    }

    func restOver(next: String) {
        haptic(.warning)
        if UIAccessibility.isVoiceOverRunning {
            say("Rest over. Next, \(next).")
        }
        guard settings.sounds else { return }
        startEngine()
        tone(784, 0.15); tone(1_046, 0.35)
        Task {
            try? await Task.sleep(for: .seconds(1))
            if !inSession { stopEngine() }
        }
    }

    func haptic(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        guard settings.haptics else { return }
        UINotificationFeedbackGenerator().notificationOccurred(type)
    }

    /// Goes through VoiceOver when it is on, so two voices never talk over each other.
    func say(_ text: String) {
        if UIAccessibility.isVoiceOverRunning {
            var message = AttributedString(text)
            message.accessibilitySpeechAnnouncementPriority = .high
            AccessibilityNotification.Announcement(message).post()
        } else if settings.voice {
            speech.stopSpeaking(at: .immediate)
            let utterance = AVSpeechUtterance(string: text)
            utterance.prefersAssistiveTechnologySettings = true
            speech.speak(utterance)
        }
    }

    private func tone(_ frequency: Double, _ duration: Double) {
        guard settings.sounds else { return }
        if inSession && !engine.isRunning { startEngine() }
        guard engine.isRunning, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(duration * format.sampleRate)),
              let samples = buffer.floatChannelData?[0] else { return }
        buffer.frameLength = buffer.frameCapacity
        let count = Int(buffer.frameLength)
        for i in 0..<count {
            let time = Double(i) / format.sampleRate
            // Short fades remove the click at each end.
            let fade = min(1, min(time, duration - time) / 0.015)
            samples[i] = Float(sin(2 * .pi * frequency * time) * 0.35 * fade)
        }
        if !player.isPlaying { player.play() }
        player.scheduleBuffer(buffer, completionHandler: nil)
    }
}
