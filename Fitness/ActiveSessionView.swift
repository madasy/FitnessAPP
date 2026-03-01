import SwiftUI
import SwiftData
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
import Combine

private func isUsableSessionImageURL(_ url: URL) -> Bool {
    if url.isFileURL { return FileManager.default.fileExists(atPath: url.path) }
    return true
}

private func flattenedSessionCandidatePath(from rawPath: String) -> String? {
    let cleaned = rawPath.replacingOccurrences(of: "\\", with: "/")
    guard let slash = cleaned.lastIndex(of: "/"), let dot = cleaned.lastIndex(of: "."), dot > slash else { return nil }
    let folder = cleaned[..<slash]
    let ext = cleaned[dot...]
    return "\(folder)\(ext)"
}

private func underscoredSessionCandidatePath(from rawPath: String) -> String {
    rawPath.replacingOccurrences(of: "\\", with: "/").replacingOccurrences(of: "/", with: "_")
}

private func sanitizeSessionNameCandidates(_ name: String) -> [String] {
    [
        name,
        name.replacingOccurrences(of: " ", with: "_"),
        name.replacingOccurrences(of: " ", with: "-"),
        name.replacingOccurrences(of: "/", with: "_"),
        name.replacingOccurrences(of: ":", with: ""),
        name.replacingOccurrences(of: "\\", with: "_")
    ]
}

private func resolveSessionExerciseImageURL(_ exercise: Exercise) -> URL? {
    if let existing = exercise.imageURL, isUsableSessionImageURL(existing) { return existing }
    guard let base = Bundle.main.resourceURL else { return nil }
    if let first = exercise.imagePaths.first {
        let cleaned = first.replacingOccurrences(of: "\\", with: "/")
        let flattened = flattenedSessionCandidatePath(from: cleaned)
        let underscored = underscoredSessionCandidatePath(from: cleaned)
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
    for baseName in sanitizeSessionNameCandidates(exercise.name) {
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

struct ActiveSessionView: View {
    var plannedItems: [PlannedItem] = []

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Exercise.name) private var exercises: [Exercise]

    @State private var selectedExercise: Exercise?
    @State private var sets: [SetRow] = []
    @State private var guidedOrder: [PlannedItem] = []
    @State private var guidedIndex: Int = 0
    @State private var restRemaining: Int = 0
    @State private var timerActive: Bool = false
    @State private var saveMessage: String?
    @State private var saveError: String?
    
    @State private var showingOverview = false
    @State private var showingDescription = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if guidedOrder.isEmpty {
                    freestyleView
                } else {
                    guidedView
                }
            }
            .navigationTitle(guidedOrder.isEmpty ? "Active Session" : "Workout")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                #if os(iOS)
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                #else
                ToolbarItem {
                    Button("Cancel") { dismiss() }
                }
                #endif
                if !guidedOrder.isEmpty {
                    #if os(iOS)
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(action: { showingOverview = true }) {
                            Image(systemName: "list.bullet")
                        }
                    }
                    #else
                    ToolbarItem {
                        Button("Overview") { showingOverview = true }
                    }
                    #endif
                }
            }
            .onAppear { prefillFromPlan() }
            .sheet(isPresented: $showingOverview) {
                NavigationStack {
                    List {
                        ForEach(Array(guidedOrder.enumerated()), id: \.offset) { idx, item in
                            HStack {
                                Text(item.exerciseName)
                                Spacer()
                                if idx < guidedIndex {
                                    Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                                } else if idx == guidedIndex {
                                    Text("Current").font(.caption).bold().foregroundColor(.blue)
                                } else {
                                    Text("\(item.targetSets) sets").font(.caption).foregroundColor(.secondary)
                                }
                            }
                        }
                    }
                    .navigationTitle("Workout Overview")
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showingOverview = false }
                        }
                    }
                }
                .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showingDescription) {
                if let ex = currentExercise {
                    NavigationStack {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 16) {
                                Text(ex.name).font(.title.bold())
                                if let c = ex.cues, !c.isEmpty {
                                    Text("Form Cues:").font(.headline)
                                    Text(c)
                                } else {
                                    Text("No specific description available for this exercise.").foregroundColor(.secondary)
                                }
                            }
                            .padding()
                        }
                        .navigationTitle("Description")
                        #if os(iOS)
                        .navigationBarTitleDisplayMode(.inline)
                        #endif
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Close") { showingDescription = false }
                            }
                        }
                    }
                    .presentationDetents([.medium, .large])
                }
            }
            .alert("Session Saved", isPresented: Binding(get: { saveMessage != nil }, set: { if !$0 { saveMessage = nil } })) {
                Button("OK") { 
                    saveMessage = nil
                    dismiss()
                }
            } message: { Text(saveMessage ?? "") }
            .alert("Error", isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
                Button("OK") { saveError = nil }
            } message: { Text(saveError ?? "") }
            .overlay(alignment: .bottom) {
                if restRemaining > 0 {
                    RestTimerOverlay(remaining: $restRemaining, isActive: $timerActive, totalRest: 90)
                        .padding(.bottom, 20)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: restRemaining > 0)
                }
            }
        }
        .onReceive(timer.autoconnect()) { _ in tick() }
    }
    
    private var freestyleView: some View {
        List {
            Section("Exercise") {
                Picker("Exercise", selection: $selectedExercise) {
                    Text("Select exercise").tag(Optional<Exercise>.none)
                    ForEach(exercises) { ex in Text(ex.name).tag(Optional(ex)) }
                }
                Button("Add Set") { addSet() }.disabled(selectedExercise == nil)
                if let ex = currentExercise, let image = resolveSessionExerciseImageURL(ex) {
                    SessionExerciseImage(url: image)
                        .frame(height: 140)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                if let cues = currentExercise?.cues, !cues.isEmpty {
                    Text(cues).font(.caption).foregroundStyle(.secondary).lineLimit(5)
                }
            }
            
            if !displayedSetIndices.isEmpty {
                Section("Sets") {
                    ForEach(displayedSetIndices, id: \.self) { idx in setRowView(idx: idx) }
                }
                Section {
                    Button(action: saveSession) {
                        Text("Save Session").font(.headline).frame(maxWidth: .infinity).padding().background(Color.blue).foregroundColor(.white).cornerRadius(12)
                    }
                }
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
    }
    
    private var guidedView: some View {
        VStack(spacing: 0) {
            // Header
            if let ex = currentExercise {
                VStack(spacing: 12) {
                    Text(ex.name)
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                    
                    if let imageURL = resolveSessionExerciseImageURL(ex) {
                        SessionExerciseImage(url: imageURL)
                            .frame(height: 180)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .padding(.horizontal)
                    }
                    
                    Button("Read Description") { showingDescription = true }
                        .font(.subheadline.bold())
                        .foregroundColor(.blue)
                }
                .padding(.vertical)
            }
            
            // Sets
            List {
                Section("Sets") {
                    ForEach(displayedSetIndices, id: \.self) { idx in
                        setRowView(idx: idx)
                    }
                }
            }
            #if os(iOS)
            .listStyle(.insetGrouped)
            #endif
            
            // Bottom Action Area
            VStack(spacing: 12) {
                let currentSets = currentExerciseSetIndices
                let allLogged = !currentSets.isEmpty && currentSets.allSatisfy { sets[$0].logged }
                
                if allLogged || currentSets.isEmpty {
                    Button(action: nextExerciseOrFinish) {
                        Text(guidedIndex == guidedOrder.count - 1 ? "Finish Workout" : "Next Exercise")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.green)
                            .foregroundColor(.white)
                            .cornerRadius(12)
                    }
                } else {
                    Button(action: skipExercise) {
                        Text("Skip Exercise")
                            .font(.subheadline)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.red.opacity(0.1))
                            .foregroundColor(.red)
                            .cornerRadius(12)
                    }
                }
            }
            .padding()
            .background(Color.gray.opacity(0.05))
        }
    }
    
    private func setRowView(idx: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Set \(sets[idx].index)")
                    .font(.headline)
                    .foregroundStyle(.primary)
                Spacer()
                Toggle("", isOn: $sets[idx].logged)
                    .labelsHidden()
                    .tint(.blue)
                    .onChange(of: sets[idx].logged) { _, newValue in
                        if newValue {
                            startRestTimer()
                        }
                    }
            }
            
            HStack(spacing: 20) {
                VStack(alignment: .leading) {
                    Text("Reps")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Stepper("\(sets[idx].reps)", value: $sets[idx].reps, in: 1...30)
                }
                VStack(alignment: .leading) {
                    Text("Weight (kg)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Stepper("\(Int(sets[idx].weight))", value: $sets[idx].weight, in: 0...400, step: 2.5)
                }
            }
            
            if sets[idx].logged {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("RPE (Exertion)")
                            .font(.caption)
                        Spacer()
                        Text(String(format: "%.1f", sets[idx].rpe ?? 8.0))
                            .font(.caption).bold()
                    }
                    Slider(value: Binding(get: {
                        sets[idx].rpe ?? 8.0
                    }, set: { newVal in
                        sets[idx].rpe = newVal
                        sets[idx].rir = max(0, 10 - newVal)
                    }), in: 1...10, step: 0.5)
                    .tint(rpeColor(for: sets[idx].rpe ?? 8.0))
                }
                .padding(.top, 8)
                .transition(.opacity.combined(with: .scale))
            }
        }
        .padding()
        .background(Color.gray.opacity(0.15), in: RoundedRectangle(cornerRadius: 16))
        #if os(iOS)
        .listRowSeparator(.hidden)
        #endif
        .listRowBackground(Color.clear)
        .padding(.vertical, 2)
    }
    
    // UI Helper for RPE Color
    private func rpeColor(for rpe: Double) -> Color {
        switch rpe {
        case ..<6: return .green
        case 6..<8: return .yellow
        case 8..<9.5: return .orange
        default: return .red
        }
    }

    private var timer: Timer.TimerPublisher {
        Timer.publish(every: 1, on: .main, in: .common)
    }

    private var currentPlannedItem: PlannedItem? {
        guard guidedIndex >= 0, guidedIndex < guidedOrder.count else { return nil }
        return guidedOrder[guidedIndex]
    }

    private var currentExercise: Exercise? { selectedExercise }
    private var currentExerciseSetIndices: [Int] {
        guard let ex = currentExercise else { return [] }
        return sets.indices.filter { sets[$0].exercise.id == ex.id }
    }
    private var displayedSetIndices: [Int] {
        currentExercise == nil ? Array(sets.indices) : currentExerciseSetIndices
    }

    private func addSet() {
        guard let ex = selectedExercise else { return }
        let idx = (sets.last?.index ?? 0) + 1
        sets.append(SetRow(index: idx, exercise: ex, reps: ex.defaultReps, weight: 0, logged: false))
    }

    private func moveGuide(_ step: Int) {
        let newIndex = max(0, min(guidedOrder.count - 1, guidedIndex + step))
        guard newIndex != guidedIndex else { return }
        guidedIndex = newIndex
        loadCurrentGuidedExercise()
    }

    private func loadCurrentGuidedExercise() {
        guard let item = currentPlannedItem else { return }
        if let ex = try? modelContext.fetch(FetchDescriptor<Exercise>()).first(where: { $0.name == item.exerciseName }) {
            selectedExercise = ex
            let existingCount = sets.filter { $0.exercise.id == ex.id }.count
            if existingCount == 0 {
                for _ in 1...item.targetSets {
                    sets.append(SetRow(index: (sets.last?.index ?? 0) + 1, exercise: ex, reps: item.targetReps, weight: 0, logged: false))
                }
            }
        }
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

    private func nextExerciseOrFinish() {
        if guidedIndex < guidedOrder.count - 1 {
            moveGuide(1)
        } else {
            saveSession()
        }
    }
    
    private func skipExercise() {
        if guidedIndex < guidedOrder.count - 1 {
            moveGuide(1)
        } else {
            saveSession() // If last exercise is skipped, just finish workout early
        }
    }

    private func completeCurrentAndMoveNext() {
        guard !currentExerciseSetIndices.isEmpty else { return }
        for idx in currentExerciseSetIndices {
            sets[idx].logged = true
        }
        startRestTimer()
        if guidedIndex < guidedOrder.count - 1 {
            moveGuide(1)
        }
    }

    private func saveSession() {
        let rowsToSave = sets.contains(where: { $0.logged }) ? sets.filter(\.logged) : sets
        guard !rowsToSave.isEmpty else {
            saveError = "No sets to save."
            return
        }

        do {
            let session = WorkoutSession(isGym: true) // Legacy compatibility
            modelContext.insert(session)

            for row in rowsToSave {
                let entry = SetEntry(
                    exercise: row.exercise,
                    setIndex: row.index,
                    reps: row.reps,
                    weight: row.weight,
                    rpe: row.rpe,
                    rir: row.rir,
                    session: session
                )
                modelContext.insert(entry)
            }

            // Persist summary workout entries so Today/Insights progression can use these logs.
            let grouped = Dictionary(grouping: rowsToSave, by: { $0.exercise.id })
            for (_, exRows) in grouped {
                guard let ex = exRows.first?.exercise else { continue }
                let avgReps = Int(Double(exRows.reduce(0) { $0 + $1.reps }) / Double(exRows.count))
                let avgWeight = exRows.reduce(0.0) { $0 + $1.weight } / Double(exRows.count)
                let summary = WorkoutEntry(exercise: ex, sets: exRows.count, reps: avgReps, weight: avgWeight, isGym: true)
                modelContext.insert(summary)
            }

            try modelContext.save()
            let loggedCount = rowsToSave.count
            sets.removeAll()
            saveMessage = "Saved \(loggedCount) sets."
        } catch {
            saveError = error.localizedDescription
        }
    }

    private func prefillFromPlan() {
        guard sets.isEmpty, !plannedItems.isEmpty else { return }
        guidedOrder = plannedItems
        guidedIndex = 0
        loadCurrentGuidedExercise()
    }
}

private struct SessionExerciseImage: View {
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

// MARK: - Premium Rest Timer Overlay
struct RestTimerOverlay: View {
    @Binding var remaining: Int
    @Binding var isActive: Bool
    let totalRest: Int
    
    var progress: Double {
        1.0 - (Double(remaining) / Double(totalRest))
    }
    
    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.2), lineWidth: 4)
                Circle()
                    .trim(from: 0, to: CGFloat(progress))
                    .stroke(Color.white, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 1.0), value: progress)
                
                Text("\(remaining)")
                    .font(.system(.headline, design: .rounded).bold())
                    .foregroundStyle(.white)
            }
            .frame(width: 44, height: 44)
            
            VStack(alignment: .leading) {
                Text("Resting")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
                Text("Next set coming up")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.6))
            }
            
            Spacer()
            
            Button(action: { isActive.toggle() }) {
                Image(systemName: isActive ? "pause.fill" : "play.fill")
                    .font(.title2)
                    .foregroundColor(.white)
            }
            
            Button(action: { remaining = 0; isActive = false }) {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .foregroundColor(.white.opacity(0.8))
            }
        }
        .padding()
        .background(.ultraThinMaterial)
        .background(Color.blue.opacity(0.8))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.2), radius: 10, y: 5)
        .padding(.horizontal)
    }
}

struct SetRow: Identifiable, Hashable {
    let id = UUID()
    var index: Int
    var exercise: Exercise
    var reps: Int
    var weight: Double
    var logged: Bool
    var rpe: Double? = nil
    var rir: Double? = nil
}

#Preview {
    ActiveSessionView()
        .modelContainer(for: [Exercise.self, WorkoutSession.self, SetEntry.self], inMemory: true)
}
