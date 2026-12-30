import FoundationModels
import Foundation
import GymCore

@Generable
nonisolated struct CoachReply {
    @Guide(description: "A short, friendly answer in plain language.")
    var message: String
    @Guide(description: "Only fill this in when the person asks for a new or changed plan. Otherwise leave it out.")
    var plan: GeneratedPlan?
}

@Generable
nonisolated struct GeneratedPlan {
    @Guide(description: "A plan name of two to four words.")
    var name: String
    @Guide(description: "One sentence on who the plan suits and why.")
    var summary: String
    @Guide(description: "How many weeks to follow it.", .range(4...12))
    var weeks: Int
    @Guide(description: "One entry per training day in a week.", .maximumCount(6))
    var days: [GeneratedDay]
}

@Generable
nonisolated struct GeneratedDay {
    @Guide(description: "A short name such as Upper Body.")
    var name: String
    @Guide(description: "Four to six exercises, hardest first.", .maximumCount(6))
    var exercises: [GeneratedExercise]
}

@Generable
nonisolated struct GeneratedExercise {
    @Guide(description: "An exercise id copied exactly from the list in the instructions.")
    var id: String
    @Guide(.range(1...5)) var sets: Int
    @Guide(description: "Lowest reps, or seconds for timed holds.") var lowReps: Int
    @Guide(description: "Highest reps, or seconds for timed holds.") var highReps: Int
    @Guide(description: "Rest between sets in seconds.", .range(30...240)) var restSeconds: Int
}

/// A conversation with Apple's on-device model. Nothing leaves the phone.
@Observable
final class Coach {
    struct Message: Identifiable {
        enum Author { case person, coach }
        let id = UUID()
        let author: Author
        let text: String
        var plan: Plan?
    }

    private(set) var messages: [Message] = []
    private(set) var isThinking = false
    @ObservationIgnored private var session: LanguageModelSession?

    /// Nil when the coach can be used, otherwise what to do about it.
    static var problem: String? {
        switch SystemLanguageModel.default.availability {
        case .available: nil
        case .unavailable(.deviceNotEligible): "The coach needs an iPhone that supports Apple Intelligence. Your adaptive plan and the programs work without it."
        case .unavailable(.appleIntelligenceNotEnabled): "Turn on Apple Intelligence in the Settings app to use the coach."
        case .unavailable(.modelNotReady): "Apple Intelligence is still downloading. Try again in a while."
        case .unavailable: "The coach is not available right now. Your adaptive plan and the programs still work."
        }
    }

    func send(_ text: String, data: AppData) async {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isThinking else { return }
        messages.append(Message(author: .person, text: text))
        isThinking = true
        defer { isThinking = false }
        do {
            let reply = try await respond(to: text, data: data)
            let plan = reply.plan.flatMap { $0.draft.plan(for: data.profile) }
            var message = reply.message
            if reply.plan != nil && plan == nil {
                message += "\n\nI could not make that plan work with your equipment. Try asking again with a bit more detail."
            }
            messages.append(Message(author: .coach, text: message, plan: plan))
        } catch LanguageModelSession.GenerationError.guardrailViolation {
            messages.append(Message(author: .coach, text: "I can't help with that one. Try asking about training, exercises or your plan."))
        } catch {
            session = nil
            messages.append(Message(author: .coach, text: "Something went wrong and I lost my train of thought. Please ask again."))
        }
    }

    private func respond(to text: String, data: AppData) async throws -> CoachReply {
        do {
            return try await current(data).respond(to: text, generating: CoachReply.self).content
        } catch LanguageModelSession.GenerationError.exceededContextWindowSize {
            // Long chats outgrow the small on-device model, so carry on with a clean one.
            session = nil
            return try await current(data).respond(to: text, generating: CoachReply.self).content
        }
    }

    private func current(_ data: AppData) -> LanguageModelSession {
        if let session { return session }
        let new = LanguageModelSession(instructions: CoachPrompt.instructions(data: data, now: .now))
        session = new
        return new
    }
}

private extension GeneratedPlan {
    var draft: CoachDraft {
        CoachDraft(name: name, summary: summary, weeks: weeks, days: days.map { day in
            .init(name: day.name, items: day.exercises.map {
                .init(exerciseID: $0.id, sets: $0.sets, low: $0.lowReps, high: $0.highReps, rest: $0.restSeconds)
            })
        })
    }
}
