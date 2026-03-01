import Foundation
import SwiftData

struct OptimizedPlanSuggestion {
    let title: String
    let items: [(exerciseName: String, targetSets: Int, targetReps: Int)]
}

struct SplitDayTemplate {
    let dayOfWeek: Int
    let focus: String
    let muscleHints: [String]
}

@MainActor
struct OptimizerService {
    static func supportsOnDeviceAI() -> Bool {
        // Placeholder capability check. Hook real Foundation Models integration here when enabled.
        if #available(iOS 18.0, macOS 15.0, *) {
            return false
        }
        return false
    }

    static func suggestNextPlan(modelContext: ModelContext) -> OptimizedPlanSuggestion? {
        do {
            let descriptor = FetchDescriptor<WorkoutEntry>(
                sortBy: [SortDescriptor<WorkoutEntry>(\WorkoutEntry.date, order: .reverse)]
            )
            let entries = try modelContext.fetch(descriptor)
            
            if let ai = aiSuggestedPlan(context: modelContext, profile: nil) { return ai }

            var latestByExercise: [UUID: WorkoutEntry] = [:]
            for entry in entries {
                guard let ex = entry.exercise else { continue }
                if latestByExercise[ex.id] == nil { latestByExercise[ex.id] = entry }
            }

            var items: [(String, Int, Int)] = []
            for (_, entry) in latestByExercise {
                guard let ex = entry.exercise else { continue }
                var sets = entry.sets
                var reps = entry.reps
                var weight = entry.weight

                if let lastItem = OptimizerService.lastTime(for: ex, in: modelContext) {
                    let progressed = OptimizerService.progressedTargets(
                        baseSets: ex.defaultSets,
                        baseReps: ex.defaultReps,
                        baseWeight: weight,
                        week: 1, // Fallback for simple suggest
                        goal: nil,
                        lastTime: (sets: lastItem.sets, reps: lastItem.reps, weight: lastItem.weight, rpe: lastItem.rpe, rir: lastItem.rir)
                    )
                    sets = progressed.sets
                    reps = progressed.reps
                    weight = progressed.weight
                } else {
                    if reps < 12 {
                        reps += 1
                    } else {
                        sets = min(sets + 1, 5)
                    }
                }
                
                items.append((ex.name, sets, reps))
            }

            if items.isEmpty {
                let exDescriptor = FetchDescriptor<Exercise>()
                let exercises = try modelContext.fetch(exDescriptor).prefix(5)
                for ex in exercises { items.append((ex.name, ex.defaultSets, ex.defaultReps)) }
            }

            guard !items.isEmpty else { return nil }
            return OptimizedPlanSuggestion(title: "Next Session", items: items)
        } catch {
            return nil
        }
    }

    static func aiSuggestedPlan(context: ModelContext, profile: Profile?) -> OptimizedPlanSuggestion? {
        // Placeholder for on-device AI integration. Return nil for now to fall back to deterministic logic.
        return nil
    }

    static func lastTime(for exercise: Exercise, in context: ModelContext) -> (sets: Int, reps: Int, weight: Double, rpe: Double?, rir: Double?)? {
        do {
            // First fetch entries that have any exercise, then filter in memory by id to avoid optional key path comparisons in the predicate.
            let descriptor = FetchDescriptor<WorkoutEntry>(
                predicate: #Predicate<WorkoutEntry> { $0.exercise != nil },
                sortBy: [SortDescriptor<WorkoutEntry>(\WorkoutEntry.date, order: .reverse)]
            )
            let all = try context.fetch(descriptor)
            if let last = all.first(where: { $0.exercise?.id == exercise.id }) {
                // To get RPE/RIR, we avoid complex optional predicates and handle it safely in memory:
                let rpeDescriptor = FetchDescriptor<SetEntry>(
                    predicate: #Predicate<SetEntry> { $0.exercise != nil }
                )
                let allSets = try context.fetch(rpeDescriptor)
                let sets = allSets.filter { $0.exercise?.id == exercise.id }
                                  .sorted { ($0.session?.date ?? .distantPast) > ($1.session?.date ?? .distantPast) }
                
                let lastRPE = sets.first?.rpe
                let lastRIR = sets.first?.rir
                
                return (last.sets, last.reps, last.weight, lastRPE, lastRIR)
            }
        } catch {}
        return nil
    }
    static func weeklyTemplateSuggestion(context: ModelContext, profile: Profile?) -> OptimizedPlanSuggestion? {
        // Very simple template demo: Pick up to 6 exercises filtered by equipment/home flag and spread across 3 days.
        do {
            let exDescriptor = FetchDescriptor<Exercise>(
                sortBy: [SortDescriptor<Exercise>(\Exercise.name)]
            )
            let exercises = try context.fetch(exDescriptor)
            guard !exercises.isEmpty else { return nil }
            var items: [(String, Int, Int)] = []
            for ex in exercises.prefix(6) {
                let baseSets = profile?.goal == "Strength" ? 5 : 3
                let baseReps = profile?.goal == "Strength" ? 5 : 10
                items.append((ex.name, baseSets, baseReps))
            }
            return OptimizedPlanSuggestion(title: "Weekly Template", items: items)
        } catch {
            return nil
        }
    }

    static func progressedTargets(
        baseSets: Int,
        baseReps: Int,
        baseWeight: Double,
        week: Int,
        goal: String?,
        lastTime: (sets: Int, reps: Int, weight: Double, rpe: Double?, rir: Double?)?
    ) -> (sets: Int, reps: Int, weight: Double) {
        var sets = baseSets
        var reps = baseReps
        var weight = baseWeight
        let clampedWeek = max(1, min(week, 4))

        // Programmed 4-week progression based on goal.
        switch goal {
        case "Strength":
            sets = min(6, baseSets + ((clampedWeek - 1) / 2))
            reps = max(3, baseReps - ((clampedWeek - 1) / 2))
        case "Endurance":
            sets = baseSets
            reps = min(20, baseReps + (clampedWeek - 1) * 2)
        default: // Hypertrophy / fallback
            sets = min(5, baseSets + ((clampedWeek - 1) / 2))
            reps = min(15, baseReps + (clampedWeek - 1))
        }

        // Adaptive Overload / Deload Logic based on last performance.
        if let lastTime {
            weight = lastTime.weight // baseline is what they did last time
            
            // 1. Deload condition: Hard failure or extreme exertion
            if (lastTime.rpe ?? 0) >= 9.5 || lastTime.reps < max(1, reps - 2) {
                // Deload: Drop weight by ~5% or reduce reps
                weight = max(0, weight * 0.95)
                reps = max(4, reps - 1)
            } 
            // 2. Overload condition: Easy sets, RIR > 2 or RPE < 7
            else if lastTime.sets >= sets && lastTime.reps >= reps {
                if let rir = lastTime.rir, rir >= 2.0 {
                    // If they had 2+ reps in reserve, increase weight
                    weight += (weight > 20 ? 2.5 : 1.0)
                } else if let rpe = lastTime.rpe, rpe <= 7.0 {
                    weight += (weight > 20 ? 2.5 : 1.0)
                } else {
                    // Default progression: Increase volume slightly
                    reps = min(20, reps + 1)
                }
            }
        }
        
        return (sets, reps, weight)
    }

    static func splitTemplates(splitType: String, sessionsPerWeek: Int) -> [SplitDayTemplate] {
        let days = spacedTrainingDays(sessionsPerWeek)
        let count = min(sessionsPerWeek, days.count)
        switch splitType {
        case "Upper/Lower":
            let seq = [
                ("Upper Body", ["chest", "back", "shoulders", "biceps", "triceps"]),
                ("Lower Body", ["quadriceps", "hamstrings", "glutes", "calves", "adductors"])
            ]
            return (0..<count).map { idx in
                let s = seq[idx % seq.count]
                return SplitDayTemplate(dayOfWeek: days[idx], focus: s.0, muscleHints: s.1)
            }
        case "Push/Pull/Legs":
            let seq = [
                ("Push", ["chest", "shoulders", "triceps"]),
                ("Pull", ["back", "lats", "biceps", "traps"]),
                ("Legs", ["quadriceps", "hamstrings", "glutes", "calves"])
            ]
            return (0..<count).map { idx in
                let s = seq[idx % seq.count]
                return SplitDayTemplate(dayOfWeek: days[idx], focus: s.0, muscleHints: s.1)
            }
        default:
            return (0..<count).map { idx in
                SplitDayTemplate(dayOfWeek: days[idx], focus: "Full Body", muscleHints: ["chest", "back", "quadriceps", "hamstrings", "shoulders", "core"])
            }
        }
    }

    private static func spacedTrainingDays(_ sessionsPerWeek: Int) -> [Int] {
        // Calendar weekday values: 1=Sun ... 7=Sat
        switch max(1, min(7, sessionsPerWeek)) {
        case 2: return [2, 5]            // Mon, Thu
        case 3: return [2, 4, 6]         // Mon, Wed, Fri
        case 4: return [2, 3, 5, 6]      // Mon, Wed, Fri, Sat
        case 5: return [2, 3, 4, 6, 7]   // Mon, Tue, Wed, Fri, Sat
        case 6: return [2, 3, 4, 5, 6, 7]
        default: return [2]
        }
    }
}
