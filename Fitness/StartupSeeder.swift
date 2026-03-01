import Foundation
import SwiftUI
import SwiftData

@MainActor
final class StartupSeeder {
    static let shared = StartupSeeder()
    private init() {}

    func run(context: ModelContext) {
        Task {
            do {
                let beforeCount = try context.fetchCount(FetchDescriptor<Exercise>())
                let imported = try await ExerciseImportService.importFromBundleIfNeeded(context: context)
                let sync = try await ExerciseImportService.syncFromBundle(context: context, deleteMissing: false)
                let afterCount = try context.fetchCount(FetchDescriptor<Exercise>())

                // Fallback: if nothing is present after sync, attempt direct bundle import once.
                if afterCount == 0 {
                    _ = try await ExerciseImportService.importFromBundle(context: context)
                }

            #if DEBUG
                let finalCount = (try? context.fetchCount(FetchDescriptor<Exercise>())) ?? afterCount
                print("[StartupSeeder] before: \(beforeCount), importedIfNeeded: \(imported), sync(inserted: \(sync.inserted), updated: \(sync.updated), deleted: \(sync.deleted)), final: \(finalCount)")
            #endif
            } catch {
                #if DEBUG
                print("[StartupSeeder] error: \(error.localizedDescription)")
                #endif
            }
        }
    }
}
