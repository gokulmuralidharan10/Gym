import SwiftUI
import GymCore

struct CoachView: View {
    @Environment(AppModel.self) private var model
    @State private var coach = Coach()
    @State private var text = ""
    @State private var preview: Plan?
    @FocusState private var isTyping: Bool

    private let ideas = ["Make me a 3 day plan with 30 minute workouts", "I want bigger shoulders. Build a plan around that", "How should I warm up before squats?"]

    var body: some View {
        Group {
            if let problem = Coach.problem {
                ContentUnavailableView("Coach is not available", systemImage: "bubble.left.and.exclamationmark.bubble.right", description: Text(problem))
            } else {
                chat
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .page()
        .navigationTitle("Coach").navigationBarTitleDisplayMode(.inline)
        .sheet(item: $preview) { PlanPreview(plan: $0) }
    }

    private var chat: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if coach.messages.isEmpty {
                    Text("What do you want to work on?").font(.display(.largeTitle, .black)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
                    Text("The coach knows your goal, equipment and recent workouts. It can make mistakes, so check a plan before you follow it.")
                        .foregroundStyle(Palette.secondary)
                    ForEach(ideas, id: \.self) { idea in
                        Button(idea) { send(idea) }.buttonStyle(.soft).multilineTextAlignment(.leading)
                    }
                }
                ForEach(coach.messages) { bubble($0) }
                if coach.isThinking {
                    HStack(spacing: 10) { ProgressView(); Text("Thinking").foregroundStyle(Palette.secondary) }
                        .accessibilityElement(children: .combine)
                }
            }
            .padding(20)
            .readableWidth()
        }
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaBar(edge: .bottom) {
            HStack(alignment: .bottom, spacing: 10) {
                TextField("Ask your coach", text: $text, axis: .vertical).lineLimit(1...5)
                    .focused($isTyping)
                    .padding(.horizontal, 18).padding(.vertical, 13)
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 24))
                Button("Send", systemImage: "arrow.up") { send(text) }
                    .labelStyle(.iconOnly).font(.title3.bold())
                    .foregroundStyle(Palette.onAction).frame(width: 48, height: 48).background(Palette.action, in: .circle)
                    .disabled(coach.isThinking || text.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.horizontal, 16).padding(.bottom, 8)
        }
    }

    private func bubble(_ message: Coach.Message) -> some View {
        let mine = message.author == .person
        return VStack(alignment: .leading, spacing: 12) {
            Text(message.text).foregroundStyle(mine ? Palette.onLime : Palette.ink).textSelection(.enabled)
                .accessibilityLabel("\(mine ? "You" : "Coach"): \(message.text)")
            if let plan = message.plan {
                Button("Review \(plan.name)", systemImage: "calendar") { preview = plan }.buttonStyle(.primary)
            }
        }
        .padding(16)
        .background(mine ? Palette.lime : Palette.surface, in: .rect(cornerRadius: 22, style: .continuous))
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
    }

    private func send(_ message: String) {
        text = ""
        isTyping = false
        Task {
            await coach.send(message, data: model.data)
            if let last = coach.messages.last, last.author == .coach {
                AccessibilityNotification.Announcement("Coach: \(last.text)").post()
            }
        }
    }
}
