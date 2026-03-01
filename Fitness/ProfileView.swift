import SwiftUI
import SwiftData

struct ProfileView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var profiles: [Profile]

    @State private var goal: String = "Hypertrophy"
    @State private var level: String = "Beginner"
    @State private var equipmentInput: String = ""
    @State private var injuries: String = ""
    @State private var sessionsPerWeek: Int = 3
    @State private var duration: Int = 60

    var body: some View {
        Form {
            Section("Goal") {
                Picker("Goal", selection: $goal) {
                    ForEach(["Hypertrophy","Strength","Endurance"], id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            Section("Experience") {
                Picker("Level", selection: $level) {
                    ForEach(["Beginner","Intermediate","Advanced"], id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            Section("Equipment") {
                TextField("Comma-separated (e.g. Barbell,Dumbbells,Bands)", text: $equipmentInput)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
            }
            Section("Injuries/Notes") {
                TextField("Optional", text: $injuries)
                    .autocapitalization(.sentences)
            }
            Section("Schedule") {
                Stepper("Sessions per week: \(sessionsPerWeek)", value: $sessionsPerWeek, in: 1...7)
                Stepper("Session duration: \(duration) min", value: $duration, in: 20...180)
            }
            Button("Save", action: save)
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .navigationTitle("Profile")
        .onAppear(perform: load)
    }

    private func load() {
        if let p = profiles.first {
            goal = p.goal
            level = p.experienceLevel
            equipmentInput = p.availableEquipment.joined(separator: ",")
            injuries = p.injuries ?? ""
            sessionsPerWeek = p.sessionsPerWeek
            duration = p.sessionDurationMinutes
        }
    }

    private func save() {
        let equipments = equipmentInput.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        if let p = profiles.first {
            p.goal = goal
            p.experienceLevel = level
            p.availableEquipment = equipments
            p.injuries = injuries.isEmpty ? nil : injuries
            p.sessionsPerWeek = sessionsPerWeek
            p.sessionDurationMinutes = duration
        } else {
            let p = Profile(goal: goal, experienceLevel: level, availableEquipment: equipments, injuries: injuries.isEmpty ? nil : injuries, sessionsPerWeek: sessionsPerWeek, sessionDurationMinutes: duration)
            modelContext.insert(p)
        }
        try? modelContext.save()
    }
}

#Preview {
    NavigationStack { ProfileView() }
        .modelContainer(for: [Profile.self], inMemory: true)
}
