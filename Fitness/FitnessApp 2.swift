import SwiftUI
import SwiftData

struct SeededRoot: View {
    @Environment(\.modelContext) private var modelContext
    var body: some View {
        ContentView()
            .onAppear { StartupSeeder.shared.run(context: modelContext) }
    }
}

// Helper wrapper that provides the SwiftData model container for use in previews or as a drop-in root view.
struct FitnessAppRoot: View {
    var body: some View {
        SeededRoot()
            .modelContainer(for: [Exercise.self, WorkoutEntry.self, WorkoutPlan.self, PlanItem.self, Profile.self, WorkoutSession.self, SetEntry.self])
    }
}
#Preview("App Root") {
    FitnessAppRoot()
}

