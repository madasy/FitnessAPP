import Foundation

struct OptimizedPlanSuggestion {
    let title: String
    let isGym: Bool
    let items: [(exerciseName: String, targetSets: Int, targetReps: Int)]
}

final class OptimizerService {
    init() {}

    func suggestNextPlan(isGym: Bool) throws -> OptimizedPlanSuggestion? {
        // Placeholder implementation: returns a fixed simple plan
        let exercises = isGym
            ? [("Bench Press", 3, 8), ("Squat", 3, 10), ("Deadlift", 2, 6)]
            : [("Push-ups", 3, 12), ("Bodyweight Squats", 3, 15), ("Plank", 3, 30)] // seconds

        let title = isGym ? "Next Gym Session" : "Next Home Session"
        return OptimizedPlanSuggestion(title: title, isGym: isGym, items: exercises)
    }
}
