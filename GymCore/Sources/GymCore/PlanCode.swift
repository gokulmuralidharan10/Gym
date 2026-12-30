import Foundation

/// A plan as text, so it can be sent to someone or moved to another phone. Holds no workout history.
public enum PlanCode {
    static let prefix = "GYMAI1-"

    public enum Problem: Error { case notACode, empty }

    private struct Body: Codable {
        struct Day: Codable { var n: String; var x: [Int] }
        struct Own: Codable { var i: String; var n: String; var m: MuscleGroup; var w: Measure; var p: Bool; var t: String }
        var n: String
        /// Each different exercise setup once, as "id/sets/low/high/rest/superset/alternates".
        var s: [String]
        var d: [Day]
        var c: [Own]
    }

    public static func make(_ plan: Plan) -> String {
        var slots: [String] = [], own: [String: Body.Own] = [:]
        let days = plan.days.map { day in
            var groups: [UUID: Int] = [:]
            let items = day.exercises.enumerated().map { index, item -> Int in
                var group = 0
                if day.isInSuperset(index), let id = item.superset {
                    group = groups[id] ?? groups.count + 1
                    groups[id] = group
                }
                for exercise in item.options.compactMap({ ExerciseLibrary[$0] }) where exercise.isCustom {
                    own[exercise.id] = .init(i: exercise.id, n: exercise.name, m: exercise.primary, w: exercise.measure, p: exercise.perSide, t: exercise.cues.first ?? "")
                }
                let text = ([item.exerciseID] + [item.sets, item.low, item.high, item.rest, group].map(String.init)
                    + [item.options.dropFirst().joined(separator: "+")]).joined(separator: "/")
                if let known = slots.firstIndex(of: text) { return known }
                slots.append(text)
                return slots.count - 1
            }
            return Body.Day(n: day.name, x: items)
        }
        let body = Body(n: plan.name, s: slots, d: days, c: own.values.sorted { $0.i < $1.i })
        let data = (try? DataStore.encoder.encode(body)) ?? Data()
        // The URL-safe alphabet survives messages and notes unchanged.
        return prefix + data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    /// Reads a code. It may come from anyone, so everything in it is checked and limited.
    /// - Returns: the plan, and any added exercises it uses.
    public static func read(_ text: String) throws(Problem) -> (plan: Plan, exercises: [Exercise]) {
        let text = String(text.filter { !$0.isWhitespace })
        guard text.count < 60_000, let start = text.range(of: prefix, options: .backwards) else { throw .notACode }
        var encoded = text[start.upperBound...].prefix { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
            .replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        encoded += String(repeating: "=", count: (4 - encoded.count % 4) % 4)
        guard let data = Data(base64Encoded: encoded), let body = try? DataStore.decoder.decode(Body.self, from: data) else { throw .notACode }

        let own = body.c.prefix(100).filter { $0.i.hasPrefix("custom-") && !clean($0.n, 60).isEmpty }.map {
            Exercise(customID: $0.i, name: clean($0.n, 60), muscle: $0.m, measure: $0.w, perSide: $0.p, tip: String($0.t.prefix(300)))
        }
        let known = Set(own.map(\.id))
        func exists(_ id: String) -> Bool { known.contains(id) || ExerciseLibrary[id] != nil }

        let slots = body.s.prefix(300).map { text -> (item: PlannedExercise, group: Int)? in
            let parts = text.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
            let numbers = parts.dropFirst().prefix(5).compactMap { Int($0) }
            guard parts.count == 7, numbers.count == 5, exists(parts[0]) else { return nil }
            let others = parts[6].split(separator: "+").map(String.init).filter { exists($0) && $0 != parts[0] }.prefix(10)
            return (PlannedExercise(exerciseID: parts[0], sets: numbers[0].clamped(to: 1...10), low: numbers[1].clamped(to: 1...300),
                                    high: numbers[2].clamped(to: 1...300), rest: numbers[3].clamped(to: 0...600),
                                    alternates: others.isEmpty ? nil : Array(others)), numbers[4])
        }
        let days = body.d.prefix(14).enumerated().map { index, day in
            var groups: [Int: UUID] = [:]
            let items = day.x.prefix(30).compactMap { position -> PlannedExercise? in
                guard slots.indices.contains(position), let slot = slots[position] else { return nil }
                var item = slot.item
                item.id = UUID()
                if slot.group > 0 {
                    let id = groups[slot.group] ?? UUID()
                    groups[slot.group] = id
                    item.superset = id
                }
                return item
            }
            let name = clean(day.n, 40)
            return PlanDay(name: name.isEmpty ? "Day \(index + 1)" : name, exercises: items)
        }
        guard days.contains(where: { !$0.exercises.isEmpty }) else { throw .empty }
        let name = clean(body.n, 40)
        return (Plan(name: name.isEmpty ? "My Plan" : name, detail: "Your own plan. Weights and reps adjust to what you log.",
                     source: .custom, weeks: 0, days: days, adapts: true), own)
    }

    private static func clean(_ text: String, _ limit: Int) -> String {
        String(text.components(separatedBy: .controlCharacters).joined(separator: " ").trimmingCharacters(in: .whitespaces).prefix(limit))
    }
}
