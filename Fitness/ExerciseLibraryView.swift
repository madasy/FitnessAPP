import SwiftUI
import SwiftData
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

private func isUsableImageURL(_ url: URL) -> Bool {
    if url.isFileURL { return FileManager.default.fileExists(atPath: url.path) }
    return true
}

private func flattenedCandidatePath(from rawPath: String) -> String? {
    let cleaned = rawPath.replacingOccurrences(of: "\\", with: "/")
    guard let slash = cleaned.lastIndex(of: "/"), let dot = cleaned.lastIndex(of: "."), dot > slash else { return nil }
    let folder = cleaned[..<slash]
    let ext = cleaned[dot...]
    return "\(folder)\(ext)"
}

private func underscoredCandidatePath(from rawPath: String) -> String {
    rawPath.replacingOccurrences(of: "\\", with: "/").replacingOccurrences(of: "/", with: "_")
}

private func sanitizeNameCandidates(_ name: String) -> [String] {
    [
        name,
        name.replacingOccurrences(of: " ", with: "_"),
        name.replacingOccurrences(of: " ", with: "-"),
        name.replacingOccurrences(of: "/", with: "_"),
        name.replacingOccurrences(of: ":", with: ""),
        name.replacingOccurrences(of: "\\", with: "_")
    ]
}

private func resolveExerciseImageURL(_ exercise: Exercise) -> URL? {
    if let existing = exercise.imageURL, isUsableImageURL(existing) { return existing }
    guard let base = Bundle.main.resourceURL else { return nil }
    if let first = exercise.imagePaths.first {
        let cleaned = first.replacingOccurrences(of: "\\", with: "/")
        let flattened = flattenedCandidatePath(from: cleaned)
        let underscored = underscoredCandidatePath(from: cleaned)
        let candidates: [URL?] = [
            base.appendingPathComponent("free-exercise-db-main/exercises").appendingPathComponent(cleaned),
            base.appendingPathComponent("exercises").appendingPathComponent(cleaned),
            base.appendingPathComponent(cleaned),
            base.appendingPathComponent(URL(fileURLWithPath: cleaned).lastPathComponent),
            base.appendingPathComponent("free-exercise-db-main/exercises").appendingPathComponent(cleaned.replacingOccurrences(of: "/0.", with: ".")),
            base.appendingPathComponent("exercises").appendingPathComponent(cleaned.replacingOccurrences(of: "/0.", with: ".")),
            base.appendingPathComponent(cleaned.replacingOccurrences(of: "/0.", with: ".")),
            base.appendingPathComponent(URL(fileURLWithPath: cleaned.replacingOccurrences(of: "/0.", with: ".")).lastPathComponent),
            base.appendingPathComponent("free-exercise-db-main/exercises").appendingPathComponent(underscored),
            base.appendingPathComponent("exercises").appendingPathComponent(underscored),
            base.appendingPathComponent(underscored),
            flattened.map { base.appendingPathComponent("free-exercise-db-main/exercises").appendingPathComponent($0) },
            flattened.map { base.appendingPathComponent("exercises").appendingPathComponent($0) },
            flattened.map { base.appendingPathComponent($0) }
        ]
        if let found = candidates.compactMap({ $0 }).first(where: { FileManager.default.fileExists(atPath: $0.path) }) {
            return found
        }
    }

    let exts = ["jpg", "jpeg", "png", "gif", "webp"]
    for baseName in sanitizeNameCandidates(exercise.name) {
        for ext in exts {
            let p1 = base.appendingPathComponent("free-exercise-db-main/exercises").appendingPathComponent("\(baseName).\(ext)")
            if FileManager.default.fileExists(atPath: p1.path) { return p1 }
            let p2 = base.appendingPathComponent("exercises").appendingPathComponent("\(baseName).\(ext)")
            if FileManager.default.fileExists(atPath: p2.path) { return p2 }
            let p3 = base.appendingPathComponent("\(baseName).\(ext)")
            if FileManager.default.fileExists(atPath: p3.path) { return p3 }
        }
    }
    return nil
}

private func resolveExerciseImageURLs(_ exercise: Exercise) -> [URL] {
    var urls: [URL] = []
    if let existing = exercise.imageURL, isUsableImageURL(existing) { urls.append(existing) }
    guard let base = Bundle.main.resourceURL else { return urls }

    let pathCandidates = exercise.imagePaths.flatMap { p in
        let cleaned = p.replacingOccurrences(of: "\\", with: "/")
        var variants = [cleaned, cleaned.replacingOccurrences(of: "/0.", with: "."), underscoredCandidatePath(from: cleaned)]
        if let flat = flattenedCandidatePath(from: cleaned) { variants.append(flat) }
        return variants
    }

    for path in pathCandidates {
        let cleaned = path.replacingOccurrences(of: "\\", with: "/")
        let candidates = [
            base.appendingPathComponent("free-exercise-db-main/exercises").appendingPathComponent(cleaned),
            base.appendingPathComponent("exercises").appendingPathComponent(cleaned),
            base.appendingPathComponent(cleaned),
            base.appendingPathComponent(URL(fileURLWithPath: cleaned).lastPathComponent)
        ]
        for c in candidates where FileManager.default.fileExists(atPath: c.path) {
            urls.append(c)
        }
    }

    var deduped: [URL] = []
    var seen: Set<String> = []
    for u in urls where !seen.contains(u.path) {
        deduped.append(u)
        seen.insert(u.path)
    }
    return deduped
}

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
                    VStack(alignment: .leading, spacing: 6) {
                        if let url = resolveExerciseImageURL(ex) {
                            ExerciseImage(url: url)
                                .frame(height: 120)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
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
            Menu("Actions") {
                Button("Import from Bundle", action: importFromBundle)
                Button("Clear Filters") { selectedMuscle = ""; selectedEquipment = "" }
            }
        }
        #else
        ToolbarItem { Button("Clear Filters") { selectedMuscle = ""; selectedEquipment = "" } }
        #endif
    }

    private var allMuscles: [String] { Array(Set(exercises.flatMap { $0.primaryMuscles })).sorted() }
    private var allEquipment: [String] { Array(Set(exercises.flatMap { $0.equipmentTags })).sorted() }

    @MainActor
    private func importFromBundle() {
        Task {
            _ = try? await ExerciseImportService.importFromBundle(context: modelContext)
            // Optionally show a toast/alert; silent for now.
        }
    }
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

private struct ExerciseImage: View {
    let url: URL
    var body: some View {
        if url.isFileURL {
            if let data = try? Data(contentsOf: url) {
                #if os(iOS)
                if let ui = UIImage(data: data) {
                    Image(uiImage: ui).resizable().scaledToFill()
                } else {
                    Color.gray.opacity(0.2)
                }
                #else
                if let ns = NSImage(data: data) {
                    Image(nsImage: ns).resizable().scaledToFill()
                } else {
                    Color.gray.opacity(0.2)
                }
                #endif
            } else {
                Color.gray.opacity(0.2)
            }
        } else {
            // Remote URL fallback
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let img): img.resizable().scaledToFill()
                case .failure(_): Color.gray.opacity(0.2)
                case .empty: ProgressView()
                @unknown default: Color.gray.opacity(0.2)
                }
            }
        }
    }
}

struct ExerciseDetailView: View {
    let exercise: Exercise

    private var resolvedImageURL: URL? { resolveExerciseImageURL(exercise) }
    private var resolvedImageURLs: [URL] { resolveExerciseImageURLs(exercise) }

    var body: some View {
        Form {
            if !resolvedImageURLs.isEmpty {
                Section {
                    TabView {
                        ForEach(Array(resolvedImageURLs.enumerated()), id: \.offset) { _, url in
                            ExerciseImage(url: url)
                                .frame(height: 220)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                    .frame(height: 230)
                    #if os(iOS)
                    .tabViewStyle(.page(indexDisplayMode: .automatic))
                    #endif
                }
            } else if let imageURL = resolvedImageURL {
                Section {
                    ExerciseImage(url: imageURL)
                        .frame(height: 220)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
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
            if !exercise.primaryMuscles.isEmpty || !exercise.secondaryMuscles.isEmpty || !exercise.equipmentTags.isEmpty || (exercise.force?.isEmpty == false) || (exercise.level?.isEmpty == false) || (exercise.mechanic?.isEmpty == false) || (exercise.category?.isEmpty == false) {
                Section("Tags") {
                    if !exercise.primaryMuscles.isEmpty { LabeledContent("Muscles", value: exercise.primaryMuscles.joined(separator: ", ")) }
                    if !exercise.secondaryMuscles.isEmpty { LabeledContent("Secondary", value: exercise.secondaryMuscles.joined(separator: ", ")) }
                    if !exercise.equipmentTags.isEmpty { LabeledContent("Equipment", value: exercise.equipmentTags.joined(separator: ", ")) }
                    if let force = exercise.force, !force.isEmpty { LabeledContent("Force", value: force.capitalized) }
                    if let level = exercise.level, !level.isEmpty { LabeledContent("Level", value: level.capitalized) }
                    if let mechanic = exercise.mechanic, !mechanic.isEmpty { LabeledContent("Mechanic", value: mechanic.capitalized) }
                    if let category = exercise.category, !category.isEmpty { LabeledContent("Category", value: category.capitalized) }
                    if !exercise.imagePaths.isEmpty { LabeledContent("Images", value: "\(exercise.imagePaths.count)") }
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
