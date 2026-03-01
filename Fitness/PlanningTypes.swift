import Foundation

struct PlannedItem: Identifiable, Hashable {
    let id = UUID()
    let exerciseName: String
    let targetSets: Int
    let targetReps: Int
}
