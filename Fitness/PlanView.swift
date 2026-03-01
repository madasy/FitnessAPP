import SwiftUI
import SwiftData

struct PlanView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var isGym: Bool = true
    @State private var suggestion: OptimizedPlanSuggestion?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section("Mode") {
                    Picker("Location", selection: $isGym) {
                        Text("Gym").tag(true)
                        Text("Home").tag(false)
                    }.pickerStyle(.segmented)
                }

                if let suggestion {
                    Section(suggestion.title) {
                        ForEach(Array(suggestion.items.enumerated()), id: \.offset) { _, item in
                            HStack {
                                Text(item.exercise.name)
                                Spacer()
                                Text("\(item.targetSets)x\(item.targetReps)")
                            }
                        }
                    }
                } else {
                    Section {
                        Text("No suggestion yet. Try seeding exercises or logging a workout.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Plan")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Suggest", action: generateSuggestion) }
                ToolbarItem(placement: .topBarLeading) { Button("Seed", action: seedExercises) }
            }
            .alert("Error", isPresented: .constant(errorMessage != nil), actions: {
                Button("OK") { errorMessage = nil }
            }, message: {
                Text(errorMessage ?? "")
            })
        }
    }

    private func generateSuggestion() {
        let optimizer = OptimizerService(modelContext: modelContext)
        do {
            suggestion = try optimizer.suggestNextPlan(isGym: isGym)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func seedExercises() {
        let defaults: [(String, Bool)] = [
            ("Push-up", true), ("Squat", true), ("Pull-up", true), ("Dumbbell Bench Press", false), ("Barbell Deadlift", false)
        ]
        for (name, home) in defaults {
            let exists = try? modelContext.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.name == name }))
            if (exists ?? []).isEmpty {
                modelContext.insert(Exercise(name: name, isHomeFriendly: home))
            }
        }
        try? modelContext.save()
    }
}

#Preview {
    PlanView()
        .modelContainer(for: [Exercise.self, WorkoutEntry.self, WorkoutPlan.self, PlanItem.self], inMemory: true)
}
