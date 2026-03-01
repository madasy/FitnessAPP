import SwiftUI
import SwiftData

struct TodayWorkoutView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var profiles: [Profile]

    @State private var title: String = "Today's Workout"
    @State private var items: [DisplayItem] = []
    @State private var errorMessage: String?
    @State private var navigateToActiveSession: Bool = false
    @State private var startPlanned: [PlannedItem]? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    
                    // Quick Action Hero Widget
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Little time?")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                        
                        HStack {
                            VStack(alignment: .leading) {
                                Text("Heute schnell")
                                    .font(.title2).bold()
                                    .foregroundStyle(.white)
                                Text("A quick 15 min blast.")
                                    .font(.subheadline)
                                    .foregroundStyle(.white.opacity(0.8))
                            }
                            Spacer()
                            Button(action: generateQuickWorkout) {
                                Image(systemName: "bolt.fill")
                                    .font(.title)
                                    .foregroundColor(.yellow)
                                    .padding()
                                    .background(Color.white.opacity(0.2))
                                    .clipShape(Circle())
                            }
                        }
                    }
                    .padding()
                    .background(LinearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .padding(.horizontal)
                    
                    // Main Workout Plan
                    if items.isEmpty {
                        Text("No plan for today. Head to the Plan tab to create your timeline, or tap the generator above for a quick blast.")
                            .foregroundStyle(.secondary)
                            .padding()
                    } else {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text(title)
                                    .font(.title3).bold()
                                Spacer()
                                Button("Start", action: startWorkout)
                                    .buttonStyle(.borderedProminent)
                                    .tint(.green)
                            }
                            .padding(.horizontal)
                            
                            ForEach(items) { row in
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(row.exerciseName)
                                            .font(.headline)
                                        if let lt = row.lastTime {
                                            Text("Last: \(lt.sets)x\(lt.reps) @ \(Int(lt.weight))kg")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    Text("\(row.targetSets) × \(row.targetReps)")
                                        .font(.subheadline).bold()
                                        .padding(.vertical, 4)
                                        .padding(.horizontal, 8)
                                        .background(Color.blue.opacity(0.1))
                                        .foregroundStyle(.blue)
                                        .cornerRadius(8)
                                }
                                .padding()
                                .background(Color.gray.opacity(0.15))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .padding(.horizontal)
                            }
                        }
                    }
                }
                .padding(.vertical)
            }
            .background(Color.gray.opacity(0.05))
            .navigationTitle("Today")
            .toolbar { platformToolbar }
            .onAppear { generate() }
            .alert("Error", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
            #if os(iOS)
            .fullScreenCover(isPresented: Binding(get: { startPlanned != nil }, set: { if !$0 { startPlanned = nil } })) {
                ActiveSessionView(plannedItems: startPlanned ?? [])
            }
            #else
            .sheet(isPresented: Binding(get: { startPlanned != nil }, set: { if !$0 { startPlanned = nil } })) {
                ActiveSessionView(plannedItems: startPlanned ?? [])
            }
            #endif
        }
    }

    @ToolbarContentBuilder
    private var platformToolbar: some ToolbarContent {
        #if os(iOS)
        ToolbarItem(placement: .topBarLeading) { Button("Start", action: startWorkout) }
        #else
        ToolbarItem { Button("Start", action: startWorkout) }
        #endif
    }

    private func startWorkout() {
        startPlanned = items.map { PlannedItem(exerciseName: $0.exerciseName, targetSets: $0.targetSets, targetReps: $0.targetReps) }
    }

    private func generate() {
        let profile = profiles.first
        let weekday = Calendar.current.component(.weekday, from: Date())

        // Try weekly plan items for today first
        var todayItems: [(String, Int, Int)] = []
        do {
            let planDescriptor = FetchDescriptor<WorkoutPlan>(
                sortBy: [SortDescriptor<WorkoutPlan>(\WorkoutPlan.startDate, order: .reverse)]
            )
            let plans = try modelContext.fetch(planDescriptor)
            if let plan = plans.first {
                let weeksFromStart = Calendar.current.dateComponents([.weekOfYear], from: plan.startDate, to: .now).weekOfYear ?? 0
                let weekIndex = max(1, min(plan.cycleWeeks, weeksFromStart + 1))
                title = "\(plan.title) • Week \(weekIndex)"
                let matches = plan.items
                    .filter { $0.dayOfWeek == weekday }
                    .sorted { $0.order < $1.order }
                for it in matches {
                    if let ex = it.exercise {
                        let last = OptimizerService.lastTime(for: ex, in: modelContext)
                        let progressed = OptimizerService.progressedTargets(
                            baseSets: it.targetSets,
                            baseReps: it.targetReps,
                            baseWeight: last?.weight ?? 0.0,
                            week: weekIndex,
                            goal: profile?.goal,
                            lastTime: last
                        )
                        todayItems.append((ex.name, progressed.sets, progressed.reps))
                    }
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }

        // Fallbacks: weekly template suggestion, then deterministic next plan
        if todayItems.isEmpty {
            if let weekly = OptimizerService.weeklyTemplateSuggestion(context: modelContext, profile: profile) {
                title = weekly.title
                todayItems = weekly.items.map { ($0.exerciseName, $0.targetSets, $0.targetReps) }
            } else if let next = OptimizerService.suggestNextPlan(modelContext: modelContext) {
                title = next.title
                todayItems = next.items.map { ($0.exerciseName, $0.targetSets, $0.targetReps) }
            } else {
                title = "Today's Session"
            }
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
    
    private func generateQuickWorkout() {
        let profile = profiles.first
        let exercises = (try? modelContext.fetch(FetchDescriptor<Exercise>())) ?? []
        let plan = LocalMLService.shared.generateQuickWorkout(minutes: 15, profile: profile, availableExercises: exercises)
        
        title = plan.title
        var rows: [DisplayItem] = []
        for (name, sets, reps) in plan.items {
            let ex = try? modelContext.fetch(FetchDescriptor<Exercise>(predicate: #Predicate<Exercise> { $0.name == name })).first
            let last = ex.flatMap { OptimizerService.lastTime(for: $0, in: modelContext) }
            rows.append(DisplayItem(exerciseName: name, targetSets: sets, targetReps: reps, lastTime: last))
        }
        items = rows
        startWorkout() // Optionally auto-start
    }
}

private struct DisplayItem: Identifiable {
    let id = UUID()
    let exerciseName: String
    let targetSets: Int
    let targetReps: Int
    let lastTime: (sets: Int, reps: Int, weight: Double, rpe: Double?, rir: Double?)?
}

#Preview {
    TodayWorkoutView()
        .modelContainer(for: [Exercise.self, WorkoutEntry.self, WorkoutPlan.self, PlanItem.self, Profile.self], inMemory: true)
}
