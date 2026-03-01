import Foundation
import SwiftData

@Model
final class Exercise {
    @Attribute(.unique) var id: UUID
    var name: String
    var isHomeFriendly: Bool
    var defaultSets: Int
    var defaultReps: Int

    init(id: UUID = UUID(), name: String, isHomeFriendly: Bool, defaultSets: Int = 3, defaultReps: Int = 10) {
        self.id = id
        self.name = name
        self.isHomeFriendly = isHomeFriendly
        self.defaultSets = defaultSets
        self.defaultReps = defaultReps
    }
}

@Model
final class WorkoutEntry {
    @Attribute(.unique) var id: UUID
    var exercise: Exercise?
    var date: Date
    var sets: Int
    var reps: Int
    var weight: Double // kg; 0 for bodyweight
    var isGym: Bool

    init(id: UUID = UUID(), exercise: Exercise? = nil, date: Date = .now, sets: Int, reps: Int, weight: Double, isGym: Bool) {
        self.id = id
        self.exercise = exercise
        self.date = date
        self.sets = sets
        self.reps = reps
        self.weight = weight
        self.isGym = isGym
    }
}

@Model
final class WorkoutPlan {
    @Attribute(.unique) var id: UUID
    var title: String
    var isGym: Bool
    var items: [PlanItem]

    init(id: UUID = UUID(), title: String, isGym: Bool, items: [PlanItem] = []) {
        self.id = id
        self.title = title
        self.isGym = isGym
        self.items = items
    }
}

@Model
final class PlanItem {
    @Attribute(.unique) var id: UUID
    var exercise: Exercise?
    var targetSets: Int
    var targetReps: Int

    init(id: UUID = UUID(), exercise: Exercise? = nil, targetSets: Int, targetReps: Int) {
        self.id = id
        self.exercise = exercise
        self.targetSets = targetSets
        self.targetReps = targetReps
    }
}
