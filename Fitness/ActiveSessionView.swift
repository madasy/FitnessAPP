import SwiftUI
import SwiftData

struct ActiveSessionView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Exercise.name) private var exercises: [Exercise]

    @State private var isGym: Bool = true
    @State private var selectedExercise: Exercise?
    @State private var sets: [SetRow] = []
    @State private var restRemaining: Int = 0
    @State private var timerActive: Bool = false

    var body: some View {
        NavigationStack {
            List {
                Section("Mode") {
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
                    Button("Add Set") { addSet() }
                        .disabled(selectedExercise == nil)
                }
                if !sets.isEmpty {
                    Section("Sets") {
                        ForEach($sets) { $row in
                            HStack {
                                Text("#\(row.index)")
                                Stepper("Reps: \(row.reps)", value: $row.reps, in: 1...30)
                                Stepper("Weight: \(Int(row.weight))kg", value: $row.weight, in: 0...400)
                                Toggle("Logged", isOn: $row.logged)
                                    .onChange(of: row.logged) { _, newValue in
                                        if newValue {
                                            startRestTimer()
                                        }
                                    }
                            }
                        }
                        Button("Save Session") { saveSession() }
                    }
                }
                if restRemaining > 0 {
                    Section("Rest") {
                        Text("Rest: \(restRemaining)s")
                            .font(.headline)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
            }
            .navigationTitle("Active Session")
        }
        .onReceive(timer) { _ in tick() }
    }

    private var timer: Timer.TimerPublisher {
        Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    }

    private func addSet() {
        guard let ex = selectedExercise else { return }
        let idx = (sets.last?.index ?? 0) + 1
        sets.append(SetRow(index: idx, exercise: ex, reps: ex.defaultReps, weight: 0, logged: false))
    }

    private func startRestTimer() {
        restRemaining = 90
        timerActive = true
    }

    private func tick() {
        guard timerActive, restRemaining > 0 else { return }
        restRemaining -= 1
        if restRemaining == 0 {
            timerActive = false
        }
    }

    private func saveSession() {
        let session = WorkoutSession(isGym: isGym)
        modelContext.insert(session)
        for row in sets where row.logged {
            let entry = SetEntry(exercise: row.exercise, setIndex: row.index, reps: row.reps, weight: row.weight, session: session)
            modelContext.insert(entry)
        }
        try? modelContext.save()
        sets.removeAll()
    }
}

struct SetRow: Identifiable, Hashable {
    let id = UUID()
    var index: Int
    var exercise: Exercise
    var reps: Int
    var weight: Double
    var logged: Bool
}

#Preview {
    ActiveSessionView()
        .modelContainer(for: [Exercise.self, WorkoutSession.self, SetEntry.self], inMemory: true)
}
