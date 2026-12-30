import Testing
@testable import GymCore

struct DrawingTests {
    @Test func everyBuiltInExerciseHasADrawing() {
        #expect(ExerciseLibrary.all.filter { $0.drawing == nil }.map(\.id) == [])
        #expect(Set(DrawingLibrary.all.keys).subtracting(ExerciseLibrary.all.map(\.id)) == [])
    }

    @Test func holdsStayStillAndEverythingElseMoves() {
        for exercise in ExerciseLibrary.all {
            #expect(exercise.drawing?.isHold == ["plank", "side-plank", "hollow-hold"].contains(exercise.id), "\(exercise.id)")
        }
    }

    /// A limb that flips over or a hand that jumps would show as a glitch in the animation.
    @Test func movementIsSmoothAndStaysInTheFrame() throws {
        for exercise in ExerciseLibrary.all {
            let drawing = try #require(exercise.drawing), bounds = drawing.bounds
            var last = drawing.marks(at: 0)
            for step in 1...100 {
                let marks = drawing.marks(at: Double(step) / 100)
                try #require(marks.count == last.count)
                for (mark, old) in zip(marks, last) {
                    for (point, before) in zip(mark.points, old.points) {
                        #expect((point - before).length < 4, "\(exercise.id) jumps \((point - before).length) at \(step)%")
                        #expect(point.x > bounds.min.x - 1 && point.x < bounds.max.x + 1 && point.y > bounds.min.y - 1 && point.y < bounds.max.y + 1, "\(exercise.id) leaves the frame")
                    }
                }
                last = marks
            }
        }
    }

    @Test func anExerciseYouAddHasNoDrawing() {
        #expect(Exercise(name: "Landmine Press", muscle: .chest, measure: .weightReps, perSide: false, tip: "").drawing == nil)
    }
}
