import Foundation
import SwiftUI
import SwiftData

@MainActor
final class StartupSeeder: ObservableObject {
    static let shared = StartupSeeder()
    private init() {}

    func run(context: ModelContext) {
        Task {
            await ExerciseImportService.importFromBundleIfNeeded(context: context)
        }
    }
}
