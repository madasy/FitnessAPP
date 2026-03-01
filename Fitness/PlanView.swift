import SwiftUI
import SwiftData

private struct ProgramPreviewDay: Identifiable {
    let id = UUID()
    let dayOfWeek: Int
    let focus: String
    let items: [(exercise: Exercise, sets: Int, reps: Int)]
}

struct PlanView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var profiles: [Profile]

    @State private var splitType: String = "Full Body"
    @State private var sessionsPerWeek: Int = 3
    @State private var useOnDeviceAI: Bool = false
    @State private var previewDays: [ProgramPreviewDay] = []
    @State private var message: String?
    @State private var errorMessage: String?

    private let splitOptions = ["Full Body", "Upper/Lower", "Push/Pull/Legs"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    settingsSection
                    
                    if previewDays.isEmpty {
                        Text("Generate a 4-week plan preview to see your roadmap.")
                            .foregroundStyle(.secondary)
                            .padding(.top, 40)
                    } else {
                        explanationSection
                        timelineSection
                    }
                    
                    actionSection
                        .padding(.top)
                }
                .padding(.vertical)
            }
            .background(Color.gray.opacity(0.05))
            .navigationTitle("Training Plan")
            .toolbar {
                #if os(iOS)
                ToolbarItem(placement: .topBarLeading) { NavigationLink("Edit Plan") { PlanEditorView() } }
                #else
                ToolbarItem { NavigationLink("Edit Plan") { PlanEditorView() } }
                #endif
            }
            .onAppear(perform: loadDefaults)
            .alert("Planner", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK") { message = nil }
            } message: {
                Text(message ?? "")
            }
            .alert("Error", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private var settingsSection: some View {
        VStack(spacing: 16) {
            HStack {
                Text("Split")
                Spacer()
                Picker("Split", selection: $splitType) {
                    ForEach(splitOptions, id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.menu)
            }
            .padding()
            .background(Color.gray.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))

            HStack {
                Text("Sessions/week")
                Spacer()
                Stepper("\(sessionsPerWeek)", value: $sessionsPerWeek, in: 2...6)
                    .labelsHidden()
            }
            .padding()
            .background(Color.gray.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))

            Toggle("Use on-device AI (beta)", isOn: $useOnDeviceAI)
                .padding()
                .background(Color.gray.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))

            if let profile = profiles.first {
                Text("Level: \(profile.experienceLevel) • Goal: \(profile.goal)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal)
    }

    private var explanationSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Warum dieser Plan?")
                .font(.headline)
            Text(explanationText(for: splitType))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal)
    }

    private var timelineSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(previewDays.enumerated()), id: \.offset) { index, day in
                HStack(alignment: .top, spacing: 16) {
                    // Timeline indicator
                    VStack {
                        Circle()
                            .fill(Color.blue)
                            .frame(width: 12, height: 12)
                            .padding(.top, 4)
                        if index < previewDays.count - 1 {
                            Rectangle()
                                .fill(Color.blue.opacity(0.3))
                                .frame(width: 2)
                        }
                    }
                    
                    // Day Card
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(weekdayName(day.dayOfWeek))
                                .font(.headline)
                            Spacer()
                            Text(day.focus)
                                .font(.subheadline).bold()
                                .foregroundStyle(.blue)
                        }
                        
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(day.items.enumerated()), id: \.offset) { _, item in
                                HStack {
                                    Text(item.exercise.name)
                                        .font(.subheadline)
                                    Spacer()
                                    Text("\(item.sets)x\(item.reps)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .padding()
                    .background(Color.gray.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
                    .padding(.bottom, index < previewDays.count - 1 ? 16 : 0)
                }
                .padding(.horizontal)
            }
        }
    }

    private var actionSection: some View {
        VStack(spacing: 12) {
            Button(action: generatePreview) {
                Text("Generate 4-Week Plan")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.blue)
                    .foregroundColor(.white)
                    .cornerRadius(12)
            }
            
            Button(action: saveProgram) {
                Text("Save to Dashboard")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(previewDays.isEmpty ? Color.gray : Color.green)
                    .foregroundColor(.white)
                    .cornerRadius(12)
            }
            .disabled(previewDays.isEmpty)
        }
        .padding(.horizontal)
    }
    
    private func explanationText(for split: String) -> String {
        switch split {
        case "Upper/Lower": return "Ein Ober-/Unterkörper-Split ermöglicht es dir, jeden Muskel zweimal pro Woche mit ausreichend Regeneration zu trainieren. Perfekt für Muskelaufbau."
        case "Push/Pull/Legs": return "Dieser Split trennt nach Bewegungsart. Er erlaubt hohes Volumen pro Muskelgruppe und ist optimal für Fortgeschrittene bei 3-6 Tagen/Woche."
        default: return "Ganzkörpertraining schüttet hormonelle Wachstumsreize im gesamten Körper aus und ist extrem effektiv, wenn du 2-3 Tage pro Woche trainierst."
        }
    }

    private func loadDefaults() {
        if let profile = profiles.first {
            sessionsPerWeek = max(2, min(6, profile.sessionsPerWeek))
        }
    }

    private func baseTargets(level: String?, goal: String?) -> (sets: Int, reps: Int) {
        switch goal {
        case "Strength":
            switch level {
            case "Advanced": return (5, 5)
            case "Intermediate": return (4, 5)
            default: return (3, 6)
            }
        case "Endurance":
            switch level {
            case "Advanced": return (4, 16)
            case "Intermediate": return (3, 14)
            default: return (2, 12)
            }
        default: // Hypertrophy
            switch level {
            case "Advanced": return (5, 10)
            case "Intermediate": return (4, 10)
            default: return (3, 10)
            }
        }
    }

    private func generatePreview() {
        do {
            if useOnDeviceAI && !OptimizerService.supportsOnDeviceAI() {
                message = "On-device AI planner is not available yet on this build, using deterministic planner."
            }

            let templates = OptimizerService.splitTemplates(splitType: splitType, sessionsPerWeek: sessionsPerWeek)
            let descriptor = FetchDescriptor<Exercise>(
                predicate: #Predicate<Exercise> { _ in true },
                sortBy: [SortDescriptor<Exercise>(\Exercise.name)]
            )
            let allExercises = try modelContext.fetch(descriptor)
            let profile = profiles.first
            let homeEquipment = Set((profile?.availableEquipment ?? []).map { normalizeEquipmentToken($0) })
            // Combine all logic into a single method that considers both machine logic and user-owned equipment
            let modeFiltered = allExercises.filter { isExerciseAllowed($0, homeEquipment: homeEquipment) }
            let prioritized = prioritizeForMode(modeFiltered, homeEquipment: homeEquipment)
            let allExercisesForPlan = prioritized.isEmpty ? modeFiltered : prioritized

            let aiSuggestion = useOnDeviceAI ? OptimizerService.aiSuggestedPlan(context: modelContext, profile: profile) : nil
            if let aiSuggestion {
                let names = aiSuggestion.items.map { $0.exerciseName }
                var aiItems: [(Exercise, Int, Int)] = []
                for name in names {
                    if let ex = allExercisesForPlan.first(where: { $0.name == name }) {
                        if let targets = aiSuggestion.items.first(where: { $0.exerciseName == name }) {
                            aiItems.append((ex, targets.targetSets, targets.targetReps))
                        }
                    }
                }
                if !aiItems.isEmpty {
                    previewDays = [ProgramPreviewDay(dayOfWeek: templates.first?.dayOfWeek ?? 2, focus: "AI Suggested", items: aiItems.map { ($0.0, $0.1, $0.2) })]
                    return
                }
            }

            guard !allExercisesForPlan.isEmpty else {
                errorMessage = "No exercises found for this mode."
                return
            }

            let target = baseTargets(level: profile?.experienceLevel, goal: profile?.goal)
            var usedExerciseIds: Set<UUID> = []
            var days: [ProgramPreviewDay] = []

            for template in templates {
                let filtered = allExercisesForPlan.filter { ex in
                    let tags = (ex.primaryMuscles + ex.secondaryMuscles).map { $0.lowercased() }
                    return template.muscleHints.contains(where: { hint in tags.contains(where: { $0.contains(hint) }) })
                }

                let pool = filtered.isEmpty ? allExercisesForPlan : filtered
                let picked = pickExercisesForDay(
                    pool: pool,
                    all: allExercisesForPlan,
                    splitType: splitType,
                    usedExerciseIds: usedExerciseIds,
                    desiredCount: 5
                )

                for ex in picked { usedExerciseIds.insert(ex.id) }
                let dayItems = picked.map { (exercise: $0, sets: target.sets, reps: target.reps) }
                days.append(ProgramPreviewDay(dayOfWeek: template.dayOfWeek, focus: template.focus, items: dayItems))
            }

            previewDays = days
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func normalizeEquipmentToken(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
    }

    private func isExerciseAllowed(_ ex: Exercise, homeEquipment: Set<String>) -> Bool {
        let tags = Set(ex.equipmentTags.map(normalizeEquipmentToken))
        if tags.isEmpty { return true }
        if homeEquipment.contains("gym") || homeEquipment.contains("machine") || homeEquipment.contains("cable") { return true }
        let bodyWeightCategories: Set<String> = ["body only", "bodyweight", "none"]
        if !tags.isDisjoint(with: bodyWeightCategories) { return true }
        if homeEquipment.contains("none") || homeEquipment.isEmpty { return false }
        return !homeEquipment.isDisjoint(with: tags)
    }

    private func prioritizeForMode(_ exercises: [Exercise], homeEquipment: Set<String>) -> [Exercise] {
        exercises.sorted { a, b in
            scoreExercise(a, homeEquipment: homeEquipment) > scoreExercise(b, homeEquipment: homeEquipment)
        }
    }

    private func scoreExercise(_ ex: Exercise, homeEquipment: Set<String>) -> Int {
        let tags = Set(ex.equipmentTags.map(normalizeEquipmentToken))
        var score = 0
        let hasGym = homeEquipment.contains("gym") || homeEquipment.contains("machine") || homeEquipment.contains("cable")
        if hasGym {
            if tags.contains("machine") { score += 5 }
            if tags.contains("cable") { score += 4 }
            if tags.contains("barbell") || tags.contains("dumbbell") { score += 2 }
            if tags.contains("body only") { score -= 2 }
        } else {
            if tags.contains("body only") || tags.contains("bodyweight") || tags.contains("none") { score += 5 }
            if tags.contains("kettlebells") || tags.contains("kettlebell") { score += 3 }
            if tags.contains("machine") { score -= 4 }
        }
        return score
    }

    private func pickExercisesForDay(
        pool: [Exercise],
        all: [Exercise],
        splitType: String,
        usedExerciseIds: Set<UUID>,
        desiredCount: Int
    ) -> [Exercise] {
        var picked: [Exercise] = []
        var used = usedExerciseIds

        func pickMatching(_ hints: [String]) {
            if let ex = pool.first(where: { ex in
                guard !used.contains(ex.id), !picked.contains(where: { $0.id == ex.id }) else { return false }
                let muscles = (ex.primaryMuscles + ex.secondaryMuscles).map { $0.lowercased() }
                return hints.contains(where: { h in muscles.contains(where: { $0.contains(h) }) })
            }) {
                picked.append(ex)
                used.insert(ex.id)
            }
        }

        if splitType == "Full Body" {
            pickMatching(["chest", "shoulders", "triceps"])
            pickMatching(["back", "lats", "biceps", "traps"])
            pickMatching(["quadriceps", "hamstrings", "glutes", "calves"])
            pickMatching(["abdominals", "core"])
        }

        for ex in pool where picked.count < desiredCount {
            guard !used.contains(ex.id), !picked.contains(where: { $0.id == ex.id }) else { continue }
            picked.append(ex)
            used.insert(ex.id)
        }

        if picked.count < desiredCount {
            for ex in all where picked.count < desiredCount {
                guard !picked.contains(where: { $0.id == ex.id }) else { continue }
                picked.append(ex)
            }
        }

        return picked
    }

    private func saveProgram() {
        do {
            guard !previewDays.isEmpty else { return }

            // Keep one active program
            let existing = try modelContext.fetch(FetchDescriptor<WorkoutPlan>())
            for plan in existing {
                modelContext.delete(plan)
            }

            let plan = WorkoutPlan(
                title: "4-Week \(splitType)",
                isGym: true, // Legacy compatibility, will be removed from Model when migrated
                splitType: splitType,
                cycleWeeks: 4,
                startDate: .now
            )
            modelContext.insert(plan)

            var order = 1
            for day in previewDays {
                for item in day.items {
                    let planItem = PlanItem(exercise: item.exercise, targetSets: item.sets, targetReps: item.reps, dayOfWeek: day.dayOfWeek, order: order)
                    plan.items.append(planItem)
                    modelContext.insert(planItem)
                    order += 1
                }
            }

            try modelContext.save()
            message = "Saved 4-week plan with \(previewDays.count) training days/week."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func weekdayName(_ day: Int) -> String {
        let calendar = Calendar.current
        let idx = max(1, min(7, day)) - 1
        return calendar.weekdaySymbols[idx]
    }
}

#Preview {
    PlanView()
        .modelContainer(for: [Exercise.self, WorkoutEntry.self, WorkoutPlan.self, PlanItem.self, Profile.self], inMemory: true)
}
