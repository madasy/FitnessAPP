import Foundation
import SwiftData
import SwiftUI

struct ExternalExercise: Codable {
    let name: String
    let isHomeFriendly: Bool?
    let primaryMuscles: [String]?
    let equipmentTags: [String]?
    let cues: String?
    let mistakesToAvoid: String?
    let videoURL: String?
    let imageName: String?
}

@MainActor
struct ExerciseImportService {
    static func importFromBundle(context: ModelContext) async throws -> Int {
        // Expect the resource folder 'free-exercise-db-main' to be added to the app bundle with "Copy Bundle Resources"
        guard let folderURL = Bundle.main.url(forResource: "free-exercise-db-main", withExtension: nil) else {
            throw NSError(domain: "Import", code: 1, userInfo: [NSLocalizedDescriptionKey: "Folder 'free-exercise-db-main' not found in bundle."])
        }

        let fm = FileManager.default
        let exercisesURL = folderURL.appendingPathComponent("exercises.json")
        let data = try Data(contentsOf: exercisesURL)
        let decoder = JSONDecoder()
        let list = try decoder.decode([ExternalExercise].self, from: data)

        var imported = 0
        for ext in list {
            // Skip if exists by name
            let exists = try context.fetch(FetchDescriptor<Exercise>(predicate: #Predicate<Exercise> { $0.name == ext.name }))
            if !exists.isEmpty { continue }

            // Try to load per-exercise JSON if exists (overrides top-level properties if present)
            let exerciseFolderURL = folderURL.appendingPathComponent("exercises").appendingPathComponent(ext.name)
            var detailedExercise = ext
            if fm.fileExists(atPath: exerciseFolderURL.path) {
                let detailJSONURL = exerciseFolderURL.appendingPathComponent("exercise.json")
                if fm.fileExists(atPath: detailJSONURL.path) {
                    let detailData = try Data(contentsOf: detailJSONURL)
                    detailedExercise = try decoder.decode(ExternalExercise.self, from: detailData)
                }
            }

            // Image lookup: first try detailed exercise folder, then top-level
            let imgURL: URL? = {
                if let imageName = detailedExercise.imageName {
                    let detailImageURL = folderURL.appendingPathComponent("exercises").appendingPathComponent(detailedExercise.name).appendingPathComponent(imageName)
                    if fm.fileExists(atPath: detailImageURL.path) { return detailImageURL }
                    let topLevelImageURL = folderURL.appendingPathComponent("exercises").appendingPathComponent(imageName)
                    if fm.fileExists(atPath: topLevelImageURL.path) { return topLevelImageURL }
                }
                return nil
            }()

            let exercise = Exercise(
                name: detailedExercise.name,
                isHomeFriendly: detailedExercise.isHomeFriendly ?? true,
                defaultSets: 3,
                defaultReps: 10,
                primaryMuscles: detailedExercise.primaryMuscles ?? [],
                equipmentTags: detailedExercise.equipmentTags ?? [],
                cues: detailedExercise.cues,
                mistakesToAvoid: detailedExercise.mistakesToAvoid,
                videoURL: detailedExercise.videoURL.flatMap { URL(string: $0) },
                imageURL: imgURL
            )
            context.insert(exercise)
            imported += 1
        }

        try context.save()
        return imported
    }
}
