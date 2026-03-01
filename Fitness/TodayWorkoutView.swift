import SwiftUI
import SwiftData

struct TodayWorkoutView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var profiles: [Profile]

    @State private var isGym: Bool = true
    @State private var title: String = "Today's Workout"
    @State private var items: [DisplayItem] = []
    @State private var errorMessage: String?
    @State private var navigateToActiveSession: Bool = false

    var body: some View {
        NavigationStack {
            List {
                Section("Mode") {
                    Picker("Location", selection: $isGym) {
                        Text("Gym").tag(true)
                        Text("Home").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: isGym) { _, _ in generate() }
                }

                if items.isEmpty {
                    Section { Text("No suggestion yet. Tap Suggest to generate today's plan.").foregroundStyle(.secondary) }
                } else {
                    Section(title) {
                        ForEach(items) { row in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(row.exerciseName)
                                    Spacer()
                                    Text("\(row.targetSets)x\(row.targetReps)")
                                        .font(.callout)
                                        .foregroundStyle(.secondary)
                                }
                                if let lt = row.lastTime {
                                    Text("Last time: \(lt.sets)x\(lt.reps) @ \(Int(lt.weight))kg")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Today")
            .toolbar { platformToolbar }
            .onAppear { generate() }
            .alert("Error", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
            .background(
                NavigationLink(
                    destination: ActiveSessionView(),
                    isActive: $navigateToActiveSession,
                    label: { EmptyView() }
                )
                .opacity(0)
            )
        }
    }

    @ToolbarContentBuilder
    private var platformToolbar: some ToolbarContent {
        #if os(iOS)
        ToolbarItem(placement: .topBarTrailing) { Button("Suggest", action: generate) }
        ToolbarItem(placement: .topBarLeading) { Button("Start", action: startWorkout) }
        #else
        ToolbarItem { Button("Suggest", action: generate) }
        ToolbarItem { Button("Start", action: startWorkout) }
        #endif
    }

    private func startWorkout() {
        navigateToActiveSession = true
    }

    private func generate() {
        let profile = profiles.first
        let weekday = Calendar.current.component(.weekday, from: Date())

        // Try weekly plan items for today first
        var todayItems: [(String, Int, Int)] = []
        do {
            let planDescriptor = FetchDescriptor<WorkoutPlan>(
                predicate: #Predicate<WorkoutPlan> { $0.isGym == isGym }
            )
            let plans = try modelContext.fetch(planDescriptor)
            for plan in plans {
                let matches = plan.items.filter { $0.dayOfWeek == weekday }
                for it in matches {
                    if let name = it.exercise?.name {
                        todayItems.append((name, it.targetSets, it.targetReps))
                    }
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }

        // Fallbacks: weekly template suggestion, then deterministic next plan
        if todayItems.isEmpty {
            if let weekly = OptimizerService.weeklyTemplateSuggestion(context: modelContext, profile: profile, isGym: isGym) {
                title = weekly.title
                todayItems = weekly.items.map { ($0.exerciseName, $0.targetSets, $0.targetReps) }
            } else if let next = OptimizerService.suggestNextPlan(modelContext: modelContext, isGym: isGym) {
                title = next.title
                todayItems = next.items.map { ($0.exerciseName, $0.targetSets, $0.targetReps) }
            } else {
                title = isGym ? "Gym Session" : "Home Session"
            }
        } else {
            title = isGym ? "Today's Gym" : "Today's Home"
        }

        // Build display rows with Last time info
        var rows: [DisplayItem] = []
        for (name, sets, reps) in todayItems {
            let ex = try? modelContext.fetch(FetchDescriptor<Exercise>(predicate: #Predicate<Exercise> { $0.name == name })).first
            let last = ex.flatMap { OptimizerService.lastTime(for: $0, in: modelContext) }
            rows.append(DisplayItem(exerciseName: name, targetSets: sets, targetReps: reps, lastTime: last))
        }
        items = rows
    }
}

private struct DisplayItem: Identifiable {
    let id = UUID()
    let exerciseName: String
    let targetSets: Int
    let targetReps: Int
    let lastTime: (sets: Int, reps: Int, weight: Double)?
}

#Preview {
    TodayWorkoutView()
        .modelContainer(for: [Exercise.self, WorkoutEntry.self, WorkoutPlan.self, PlanItem.self, Profile.self], inMemory: true)
}
