import SwiftUI
import SwiftData

struct WorkoutLoggerView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WorkoutEntry.date, order: .reverse) private var entries: [WorkoutEntry]
    @Query private var exercises: [Exercise]

    @State private var isGym: Bool = true
    @State private var selectedExercise: Exercise?
    @State private var sets: Int = 3
    @State private var reps: Int = 10
    @State private var weight: Double = 0

    var body: some View {
        NavigationStack {
            Form {
                Section("Session Type") {
                    Picker("Location", selection: $isGym) {
                        Text("Gym").tag(true)
                        Text("Home").tag(false)
                    }
                    .pickerStyle(.segmented)
                }

                Section("Exercise") {
                    Picker("Exercise", selection: $selectedExercise) {
                        Text("Select exercise").tag(Optional<Exercise>.none)
                        ForEach(exercises) { ex in
                            if isGym || ex.isHomeFriendly {
                                Text(ex.name).tag(Optional(ex))
                            }
                        }
                    }
                }

                Section("Details") {
                    Stepper("Sets: \(sets)", value: $sets, in: 1...10)
                    Stepper("Reps: \(reps)", value: $reps, in: 1...30)
                    HStack {
                        Text("Weight (kg)")
                        Spacer()
                        TextField("0", value: $weight, format: .number)
                            .applyDecimalPadIfAvailable()
                            .multilineTextAlignment(.trailing)
                    }
                }

                Button("Log Set") {
                    addEntry()
                }
                .disabled(selectedExercise == nil)
            }
            .navigationTitle("Log Workout")
            .toolbar {
                #if os(iOS)
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink("History") {
                        historyList
                    }
                }
                #else
                ToolbarItem {
                    NavigationLink("History") {
                        historyList
                    }
                }
                #endif
            }
        }
    }

    private var historyList: some View {
        List(entries) { entry in
            HStack {
                VStack(alignment: .leading) {
                    Text(entry.exercise?.name ?? "Unknown")
                    Text(entry.date, style: .date)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(entry.isGym ? "Gym" : "Home")
                    .font(.caption)
                Text("\(entry.sets)x\(entry.reps)")
                if entry.weight > 0 {
                    Text("@ \(Int(entry.weight))kg")
                }
            }
        }
        .navigationTitle("History")
    }

    private func addEntry() {
        guard let ex = selectedExercise else { return }
        let entry = WorkoutEntry(exercise: ex, sets: sets, reps: reps, weight: weight, isGym: isGym)
        modelContext.insert(entry)
        try? modelContext.save()
    }
}

private extension View {
    @ViewBuilder
    func applyDecimalPadIfAvailable() -> some View {
        #if os(iOS)
        self.keyboardType(.decimalPad)
        #else
        self
        #endif
    }
}

#Preview {
    WorkoutLoggerView()
        .modelContainer(for: [Exercise.self, WorkoutEntry.self, WorkoutPlan.self, PlanItem.self], inMemory: true)
}
