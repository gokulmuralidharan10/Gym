import SwiftUI
import UIKit
import GymCore

/// Runs one core routine: watches the clock, gives cues at each change and keeps the Lock Screen up to date.
@Observable
final class CoreSession: Identifiable {
    let id = UUID()
    let startedAt = Date.now
    private(set) var timer: IntervalTimer
    private(set) var isFinished = false

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var lastIndex = -1
    @ObservationIgnored private var lastSecond = -1
    @ObservationIgnored private var interruption: Task<Void, Never>?

    init(routine: CoreRoutine, settings: AppSettings) {
        self.settings = settings
        timer = IntervalTimer(routine: routine)
    }

    var routine: CoreRoutine { timer.routine }
    var isRunning: Bool { timer.isRunning }

    func begin() {
        UIApplication.shared.isIdleTimerDisabled = settings.keepAwake
        Cues.shared.beginSession()
        interruption = Task { [weak self] in
            // A phone call or alarm takes over audio, so hold the routine until the person is back.
            for await _ in Cues.interruptions() { self?.pause() }
        }
        resume()
    }

    func togglePause() { isRunning ? pause() : resume() }

    func pause() {
        guard isRunning else { return }
        timer.pause(at: .now)
        loop?.cancel()
        refreshLockScreen()
    }

    func resume() {
        guard !isFinished else { return }
        Cues.shared.beginSession()
        timer.resume(at: .now)
        refreshLockScreen()
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(for: .milliseconds(80))
            }
        }
    }

    func skipForward() { timer.skipForward(at: .now); tick() }
    func skipBack() { timer.skipBack(at: .now); lastIndex = -1; tick() }

    /// Stops everything and returns what was done.
    func end() -> Workout? {
        loop?.cancel()
        interruption?.cancel()
        UIApplication.shared.isIdleTimerDisabled = false
        Cues.shared.endSession()
        LiveTimer.endAll()
        return timer.workout(startedAt: startedAt, now: .now)
    }

    private func tick() {
        guard !isFinished else { return }
        guard let position = timer.position(at: .now) else {
            isFinished = true
            loop?.cancel()
            Cues.shared.finished()
            LiveTimer.endAll()
            return
        }
        if position.index != lastIndex {
            lastIndex = position.index
            lastSecond = position.display
            announce(position.segment)
            refreshLockScreen()
        } else if position.display != lastSecond {
            lastSecond = position.display
            if position.display <= 3 { Cues.shared.countdown() }
            // Someone holding a side needs to know when to change over.
            if position.segment.kind == .work, position.segment.exercise?.perSide == true,
               position.display == position.segment.seconds / 2 {
                Cues.shared.say("Switch sides")
            }
        }
    }

    private func announce(_ segment: IntervalTimer.Segment) {
        let name = segment.exercise?.name ?? "Next exercise"
        switch segment.kind {
        case .ready: Cues.shared.phase(.rest, say: "Get ready. First up, \(name).")
        case .work: Cues.shared.phase(.work, say: "\(name). \(segment.seconds) seconds.")
        case .rest: Cues.shared.phase(.rest, say: "Rest. Next, \(name).")
        }
    }

    private func refreshLockScreen() {
        let now = Date.now
        guard let position = timer.position(at: now) else { return }
        let phase: TimerActivity.Phase = switch position.segment.kind { case .ready: .ready; case .work: .work; case .rest: .rest }
        LiveTimer.show(title: routine.name, .init(
            phase: phase, exercise: position.segment.exercise?.name ?? "",
            start: now.addingTimeInterval(-position.elapsed), end: now.addingTimeInterval(position.remaining),
            pausedSeconds: isRunning ? nil : position.display, isCore: true))
    }
}
