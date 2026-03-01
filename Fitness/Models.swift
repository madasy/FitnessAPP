import Foundation
import SwiftData

@Model
final class Exercise {
    @Attribute(.unique) var id: UUID
    var name: String
    var isHomeFriendly: Bool
    var defaultSets: Int
    var defaultReps: Int
    var primaryMuscles: [String]
    var secondaryMuscles: [String] = []
    var equipmentTags: [String]
    var force: String?
    var level: String?
    var mechanic: String?
    var category: String?
    var imagePaths: [String] = []
    var cues: String?
    var mistakesToAvoid: String?
    var videoURL: URL?
    var imageURL: URL?

    init(
        id: UUID = UUID(),
        name: String,
        isHomeFriendly: Bool,
        defaultSets: Int = 3,
        defaultReps: Int = 10,
        primaryMuscles: [String] = [],
        secondaryMuscles: [String] = [],
        equipmentTags: [String] = [],
        force: String? = nil,
        level: String? = nil,
        mechanic: String? = nil,
        category: String? = nil,
        imagePaths: [String] = [],
        cues: String? = nil,
        mistakesToAvoid: String? = nil,
        videoURL: URL? = nil,
        imageURL: URL? = nil
    ) {
        self.id = id
        self.name = name
        self.isHomeFriendly = isHomeFriendly
        self.defaultSets = defaultSets
        self.defaultReps = defaultReps
        self.primaryMuscles = primaryMuscles
        self.secondaryMuscles = secondaryMuscles
        self.equipmentTags = equipmentTags
        self.force = force
        self.level = level
        self.mechanic = mechanic
        self.category = category
        self.imagePaths = imagePaths
        self.cues = cues
        self.mistakesToAvoid = mistakesToAvoid
        self.videoURL = videoURL
        self.imageURL = imageURL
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
    var splitType: String = "Full Body"
    var cycleWeeks: Int = 4
    var startDate: Date = Date()
    var items: [PlanItem]

    init(id: UUID = UUID(), title: String, isGym: Bool, splitType: String = "Full Body", cycleWeeks: Int = 4, startDate: Date = .now, items: [PlanItem] = []) {
        self.id = id
        self.title = title
        self.isGym = isGym
        self.splitType = splitType
        self.cycleWeeks = cycleWeeks
        self.startDate = startDate
        self.items = items
    }
}

@Model
final class PlanItem {
    @Attribute(.unique) var id: UUID
    var exercise: Exercise?
    var targetSets: Int
    var targetReps: Int
    var dayOfWeek: Int?
    var order: Int

    init(id: UUID = UUID(), exercise: Exercise? = nil, targetSets: Int, targetReps: Int, dayOfWeek: Int? = nil, order: Int = 0) {
        self.id = id
        self.exercise = exercise
        self.targetSets = targetSets
        self.targetReps = targetReps
        self.dayOfWeek = dayOfWeek
        self.order = order
    }
}
@Model
final class WorkoutSession {
    @Attribute(.unique) var id: UUID
    var date: Date
    var isGym: Bool
    var entries: [SetEntry]
    var notes: String?

    init(id: UUID = UUID(), date: Date = .now, isGym: Bool, entries: [SetEntry] = [], notes: String? = nil) {
        self.id = id
        self.date = date
        self.isGym = isGym
        self.entries = entries
        self.notes = notes
    }
}

@Model
final class SetEntry {
    @Attribute(.unique) var id: UUID
    var exercise: Exercise?
    var setIndex: Int
    var reps: Int
    var weight: Double
    var rpe: Double?
    var rir: Double? // Reps in Reserve
    var restSeconds: Int?
    var notes: String?
    var session: WorkoutSession?

    init(
        id: UUID = UUID(),
        exercise: Exercise? = nil,
        setIndex: Int,
        reps: Int,
        weight: Double,
        rpe: Double? = nil,
        rir: Double? = nil,
        restSeconds: Int? = nil,
        notes: String? = nil,
        session: WorkoutSession? = nil
    ) {
        self.id = id
        self.exercise = exercise
        self.setIndex = setIndex
        self.reps = reps
        self.weight = weight
        self.rpe = rpe
        self.rir = rir
        self.restSeconds = restSeconds
        self.notes = notes
        self.session = session
    }
}

@Model
final class Profile {
    @Attribute(.unique) var id: UUID
    var age: Int?
    var weight: Double? // kg
    var height: Double? // cm
    var activityLevel: String? // e.g., "Sedentary", "Active", "Very Active"
    var goal: String       // e.g., "Hypertrophy", "Strength", "Endurance", "Weight Loss"
    var experienceLevel: String // e.g., "Beginner", "Intermediate", "Advanced"
    var availableEquipment: [String]
    var injuries: String?
    var sessionsPerWeek: Int
    var sessionDurationMinutes: Int
    var nutritionMode: String? // "Protein Only", "Rough Calories", "Exact"

    init(
        id: UUID = UUID(),
        age: Int? = nil,
        weight: Double? = nil,
        height: Double? = nil,
        activityLevel: String? = nil,
        goal: String = "Hypertrophy",
        experienceLevel: String = "Beginner",
        availableEquipment: [String] = [],
        injuries: String? = nil,
        sessionsPerWeek: Int = 3,
        sessionDurationMinutes: Int = 60,
        nutritionMode: String? = nil
    ) {
        self.id = id
        self.age = age
        self.weight = weight
        self.height = height
        self.activityLevel = activityLevel
        self.goal = goal
        self.experienceLevel = experienceLevel
        self.availableEquipment = availableEquipment
        self.injuries = injuries
        self.sessionsPerWeek = sessionsPerWeek
        self.sessionDurationMinutes = sessionDurationMinutes
        self.nutritionMode = nutritionMode
    }
}

// MARK: - Smart Goal Tracking

@Model
final class UserGoal {
    @Attribute(.unique) var id: UUID
    var type: String // e.g., "Workouts/Week", "Steps/Day", "Mobility/Week"
    var targetValue: Double
    var currentStreak: Int
    var isAdaptive: Bool
    
    init(id: UUID = UUID(), type: String, targetValue: Double, currentStreak: Int = 0, isAdaptive: Bool = true) {
        self.id = id
        self.type = type
        self.targetValue = targetValue
        self.currentStreak = currentStreak
        self.isAdaptive = isAdaptive
    }
}
