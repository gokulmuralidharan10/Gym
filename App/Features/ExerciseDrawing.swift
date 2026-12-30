import SwiftUI
import GymCore

/// One moment of an exercise, drawn at any size.
struct ExerciseStill: View {
    let drawing: Drawing
    var moment: Double

    var body: some View {
        Canvas { context, size in
            let bounds = drawing.bounds
            let wide = bounds.max.x - bounds.min.x, tall = bounds.max.y - bounds.min.y
            let scale = min(size.width / wide, size.height / tall)
            // Centred, with the floor at the bottom.
            context.translateBy(x: (size.width - wide * scale) / 2 - bounds.min.x * scale, y: size.height - bounds.max.y * scale)
            context.scaleBy(x: scale, y: scale)
            for mark in drawing.marks(at: moment) {
                let points = mark.points.map { CGPoint(x: $0.x, y: $0.y) }
                if points.count == 1 {
                    let radius = mark.width / 2
                    context.fill(Path(ellipseIn: CGRect(x: points[0].x - radius, y: points[0].y - radius, width: mark.width, height: mark.width)), with: .color(color(mark.role)))
                } else {
                    var path = Path()
                    path.addLines(points)
                    context.stroke(path, with: .color(color(mark.role)), style: StrokeStyle(lineWidth: mark.width, lineCap: .round, lineJoin: .round))
                }
            }
        }
    }

    private func color(_ role: Drawing.Mark.Role) -> Color {
        switch role {
        case .gear: Palette.drawnGear
        case .far: Palette.drawnFar
        case .body: Palette.ink
        case .weight: Palette.accent
        }
    }
}

/// The exercise repeating at a steady pace, with a short stop at each end.
struct ExerciseLoop: View {
    let drawing: Drawing
    var isPaused = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: isPaused || drawing.isHold)) { context in
            ExerciseStill(drawing: drawing, moment: Self.moment(at: context.date.timeIntervalSinceReferenceDate))
        }
    }

    static func moment(at time: TimeInterval) -> Double {
        let move = 1.2, stop = 0.5
        let now = time.truncatingRemainder(dividingBy: 2 * (move + stop))
        let part = switch now {
        case ..<stop: 0.0
        case ..<(stop + move): (now - stop) / move
        case ..<(2 * stop + move): 1.0
        default: 1 - (now - 2 * stop - move) / move
        }
        return part * part * (3 - 2 * part)
    }
}

/// The large drawing in How to Do It. Plays on its own, or shows the start and finish side by side when paused or with Reduce Motion.
struct ExerciseDemo: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let exercise: Exercise
    let drawing: Drawing
    @State private var plays: Bool?

    var body: some View {
        let isPlaying = plays ?? !reduceMotion
        VStack(alignment: .leading, spacing: 14) {
            if drawing.isHold {
                ExerciseStill(drawing: drawing, moment: 1).frame(height: 190)
                    .accessibilityElement().accessibilityLabel("Drawing of the \(exercise.name) position").accessibilityAddTraits(.isImage)
            } else {
                Group {
                    if isPlaying {
                        ExerciseLoop(drawing: drawing)
                            .accessibilityElement().accessibilityLabel("Moving drawing of \(exercise.name)").accessibilityAddTraits(.isImage)
                    } else {
                        HStack(spacing: 16) {
                            still("Start", 0)
                            still("Finish", 1)
                        }
                    }
                }
                .frame(height: 190)
                Button(isPlaying ? "Show Start and Finish" : "Play", systemImage: isPlaying ? "pause.fill" : "play.fill") { plays = !isPlaying }
                    .buttonStyle(.soft)
            }
        }
        .card()
    }

    private func still(_ name: String, _ moment: Double) -> some View {
        VStack(spacing: 8) {
            ExerciseStill(drawing: drawing, moment: moment)
            Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.secondary).dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) position of \(exercise.name)").accessibilityAddTraits(.isImage)
    }
}
