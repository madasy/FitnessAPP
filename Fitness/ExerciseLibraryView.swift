import SwiftUI
import SwiftData

struct ExerciseLibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Exercise.name) private var exercises: [Exercise]

    @State private var search: String = ""
    @State private var selectedMuscle: String = ""
    @State private var selectedEquipment: String = ""

    private var filtered: [Exercise] {
        exercises.filter { ex in
            (search.isEmpty || ex.name.localizedCaseInsensitiveContains(search)) &&
            (selectedMuscle.isEmpty || ex.primaryMuscles.contains(where: { $0.caseInsensitiveCompare(selectedMuscle) == .orderedSame })) &&
            (selectedEquipment.isEmpty || ex.equipmentTags.contains(where: { $0.caseInsensitiveCompare(selectedEquipment) == .orderedSame }))
        }
    }

    var body: some View {
        NavigationStack {
            List(filtered) { ex in
                NavigationLink(value: ex) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(ex.name).font(.headline)
                        HStack(spacing: 8) {
                            ForEach(ex.primaryMuscles, id: \.self) { m in TagCapsule(text: m) }
                            ForEach(ex.equipmentTags, id: \.self) { e in TagCapsule(text: e) }
                        }.font(.caption)
                    }
                }
            }
            .navigationDestination(for: Exercise.self) { ex in ExerciseDetailView(exercise: ex) }
            .searchable(text: $search)
            .toolbar { platformToolbar }
            .navigationTitle("Exercises")
        }
    }

    @ToolbarContentBuilder
    private var platformToolbar: some ToolbarContent {
        #if os(iOS)
        ToolbarItem(placement: .topBarTrailing) {
            Menu("Filter") {
                Picker("Muscle", selection: $selectedMuscle) {
                    Text("Any").tag("")
                    ForEach(allMuscles, id: \.self) { Text($0).tag($0) }
                }
                Picker("Equipment", selection: $selectedEquipment) {
                    Text("Any").tag("")
                    ForEach(allEquipment, id: \.self) { Text($0).tag($0) }
                }
                Button("Clear") { selectedMuscle = ""; selectedEquipment = "" }
            }
        }
        #else
        ToolbarItem { Button("Clear Filters") { selectedMuscle = ""; selectedEquipment = "" } }
        #endif
    }

    private var allMuscles: [String] { Array(Set(exercises.flatMap { $0.primaryMuscles })).sorted() }
    private var allEquipment: [String] { Array(Set(exercises.flatMap { $0.equipmentTags })).sorted() }
}

private struct TagCapsule: View {
    let text: String
    var body: some View {
        Text(text)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.thinMaterial, in: Capsule())
    }
}

struct ExerciseDetailView: View {
    let exercise: Exercise
    var body: some View {
        Form {
            Section("Overview") {
                Text(exercise.name).font(.headline)
                if let cues = exercise.cues, !cues.isEmpty {
                    NavigationLink(destination: CuesDetailView(cues: cues)) {
                        LabeledContent("Cues", value: cues)
                    }
                }
                if let mistakes = exercise.mistakesToAvoid, !mistakes.isEmpty {
                    LabeledContent("Avoid", value: mistakes)
                }
            }
            if !exercise.primaryMuscles.isEmpty || !exercise.equipmentTags.isEmpty {
                Section("Tags") {
                    if !exercise.primaryMuscles.isEmpty { LabeledContent("Muscles", value: exercise.primaryMuscles.joined(separator: ", ")) }
                    if !exercise.equipmentTags.isEmpty { LabeledContent("Equipment", value: exercise.equipmentTags.joined(separator: ", ")) }
                }
            }
        }
        .navigationTitle(exercise.name)
    }
}

struct CuesDetailView: View {
    let cues: String
    var body: some View {
        ScrollView {
            Text(cues)
                .padding()
        }
        .navigationTitle("Cues")
    }
}

#Preview {
    ExerciseLibraryView()
        .modelContainer(for: [Exercise.self], inMemory: true)
}
