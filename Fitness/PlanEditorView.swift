import SwiftUI
import SwiftData

struct PlanEditorView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Exercise.name) private var exercises: [Exercise]

    @State private var isGym: Bool = true
    @State private var selectedWeekday: Int = Calendar.current.component(.weekday, from: Date())
    @State private var plan: WorkoutPlan?
    @State private var rows: [DraftItem] = []
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section("Mode & Day") {
                Picker("Location", selection: $isGym) {
                    Text("Gym").tag(true)
                    Text("Home").tag(false)
                }
                .pickerStyle(.segmented)
                Picker("Day", selection: $selectedWeekday) {
                    ForEach(1...7, id: \.self) { Text(weekdayName($0)).tag($0) }
                }
            }

            Section("Exercises") {
                if rows.isEmpty {
                    Text("Add items for this day.").foregroundStyle(.secondary)
                }
                ForEach($rows) { $row in
                    HStack {
                        Picker("Exercise", selection: Binding(get: { row.exercise }, set: { row.exercise = $0 })) {
                            Text("Select").tag(Optional<Exercise>.none)
                            ForEach(exercises) { ex in
                                if isGym || ex.isHomeFriendly {
                                    Text(ex.name).tag(Optional(ex))
                                }
                            }
                        }
                        .pickerStyle(.menu)
                        Spacer()
                        Stepper("Sets: \(row.sets)", value: $row.sets, in: 1...10)
                        Stepper("Reps: \(row.reps)", value: $row.reps, in: 1...30)
                    }
                }
                .onMove { indices, newOffset in rows.move(fromOffsets: indices, toOffset: newOffset) }
                .onDelete { rows.remove(atOffsets: $0) }
                Button("Add Item") {
                    rows.append(DraftItem(order: rows.count + 1, exercise: nil, sets: 3, reps: 10))
                }
            }

            Button("Save", action: save)
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .navigationTitle("Plan Editor")
        #if os(iOS)
        .toolbar { EditButton() }
        #endif
        .onAppear(perform: load)
        .onChange(of: isGym) { _, _ in load() }
        .onChange(of: selectedWeekday) { _, _ in loadRowsForDay() }
        .alert("Error", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }

    private func weekdayName(_ w: Int) -> String {
        let names = Calendar.current.weekdaySymbols
        let idx = max(1, min(7, w)) - 1
        return names[idx]
    }

    private func load() {
        do {
            let descriptor = FetchDescriptor<WorkoutPlan>(predicate: #Predicate<WorkoutPlan> { $0.isGym == isGym })
            plan = try modelContext.fetch(descriptor).first
            if plan == nil {
                let newPlan = WorkoutPlan(title: isGym ? "Gym Plan" : "Home Plan", isGym: isGym)
                modelContext.insert(newPlan)
                try modelContext.save()
                plan = newPlan
            }
            loadRowsForDay()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadRowsForDay() {
        rows = []
        guard let plan else { return }
        let todays = plan.items.filter { $0.dayOfWeek == selectedWeekday }.sorted { $0.order < $1.order }
        for it in todays {
            rows.append(DraftItem(order: it.order, exercise: it.exercise, sets: it.targetSets, reps: it.targetReps))
        }
    }

    private func save() {
        guard let plan else { return }
        // Remove existing items for the selected day
        plan.items.removeAll { $0.dayOfWeek == selectedWeekday }
        // Insert new items in the chosen order
        for (idx, row) in rows.enumerated() {
            let item = PlanItem(exercise: row.exercise, targetSets: row.sets, targetReps: row.reps, dayOfWeek: selectedWeekday, order: idx + 1)
            plan.items.append(item)
        }
        do {
            try modelContext.save()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct DraftItem: Identifiable, Hashable {
    let id = UUID()
    var order: Int
    var exercise: Exercise?
    var sets: Int
    var reps: Int
}

#Preview {
    NavigationStack { PlanEditorView() }
        .modelContainer(for: [Exercise.self, WorkoutPlan.self, PlanItem.self], inMemory: true)
}
