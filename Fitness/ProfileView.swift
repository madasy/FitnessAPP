import SwiftUI
import SwiftData
import Translation

struct ProfileView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var profiles: [Profile]

    @State private var goal: String = "Hypertrophy"
    @State private var level: String = "Beginner"
    @State private var equipmentInput: String = ""
    @State private var injuries: String = ""
    @State private var sessionsPerWeek: Int = 3
    @State private var duration: Int = 60
    @State private var resyncMessage: String? = nil
    @State private var isTranslating: Bool = false
    @State private var translateConfiguration: TranslationSession.Configuration?

    @State private var currentStep = 0
    @State private var ageStr: String = ""
    @State private var weightStr: String = ""
    @State private var heightStr: String = ""
    @State private var activityLevel: String = "Active"
    @State private var nutritionMode: String = "Rough Calories"
    
    let steps = ["Basics", "Goals", "Logistics", "Health & Diet"]

    var body: some View {
        VStack(spacing: 0) {
            // Header Progress
            HStack {
                ForEach(0..<steps.count, id: \.self) { index in
                    VStack {
                        Circle()
                            .fill(index <= currentStep ? Color.blue : Color.gray.opacity(0.3))
                            .frame(width: 8, height: 8)
                    }
                    if index < steps.count - 1 {
                        Rectangle()
                            .fill(index < currentStep ? Color.blue : Color.gray.opacity(0.3))
                            .frame(height: 2)
                    }
                }
            }
            .padding()
            
            Text(steps[currentStep])
                .font(.largeTitle).bold()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal)
            
            // Content Form
            Form {
                if currentStep == 0 {
                    Section("Physical Basics") {
                        TextField("Age", text: $ageStr)
                            #if os(iOS)
                            .keyboardType(.numberPad)
                            #endif
                        TextField("Weight (kg)", text: $weightStr)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                        TextField("Height (cm)", text: $heightStr)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                        Picker("Activity Level", selection: $activityLevel) {
                            ForEach(["Sedentary", "Active", "Very Active"], id: \.self) { Text($0).tag($0) }
                        }
                    }
                } else if currentStep == 1 {
                    Section("Primary Goal") {
                        Picker("Goal", selection: $goal) {
                            ForEach(["Hypertrophy","Strength","Endurance", "Weight Loss"], id: \.self) { Text($0).tag($0) }
                        }
                        .pickerStyle(.inline)
                    }
                    Section("Experience Level") {
                        Picker("Level", selection: $level) {
                            ForEach(["Beginner","Intermediate","Advanced"], id: \.self) { Text($0).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                } else if currentStep == 2 {
                    Section("Available Equipment") {
                        TextField("E.g. Barbell,Dumbbells,None", text: $equipmentInput)
                            #if os(iOS)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            #endif
                    }
                    Section("Weekly Plan") {
                        Stepper("Sessions per week: \(sessionsPerWeek)", value: $sessionsPerWeek, in: 1...7)
                        Stepper("Session duration: \(duration) min", value: $duration, in: 20...180, step: 10)
                    }
                } else if currentStep == 3 {
                    Section("Nutrition Tracking") {
                        Picker("Mode", selection: $nutritionMode) {
                            ForEach(["Protein Only", "Rough Calories", "Exact", "None"], id: \.self) { Text($0).tag($0) }
                        }
                    }
                    Section("Injuries or Limitations") {
                        TextField("Optional (e.g. Bad knees)", text: $injuries)
                            #if os(iOS)
                            .autocapitalization(.sentences)
                            #endif
                    }
                    Section("System") {
                        Button("Resync Exercise Library") { Task { await resync(deleteMissing: false) } }
                        
                        if #available(iOS 18.0, macOS 15.0, *) {
                            Button(isTranslating ? "Translating..." : "Translate Database to German") {
                                translateConfiguration = TranslationSession.Configuration(target: Locale.Language(identifier: "de"))
                            }
                            .disabled(isTranslating)
                            .translationTask(translateConfiguration) { session in
                                isTranslating = true
                                do {
                                    let count = try await ExerciseImportService.translateDatabase(context: modelContext, session: session)
                                    resyncMessage = "Successfully translated \(count) exercises to German."
                                } catch {
                                    resyncMessage = "Translation failed: \(error.localizedDescription)"
                                }
                                isTranslating = false
                                translateConfiguration = nil
                            }
                        }
                    }
                }
            }
            .animation(.default, value: currentStep)
            
            // Footer Navigation
            HStack {
                if currentStep > 0 {
                    Button("Back") { currentStep -= 1 }
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(Color.gray.opacity(0.2))
                        .cornerRadius(12)
                }
                
                if currentStep < steps.count - 1 {
                    Button("Next") { currentStep += 1 }
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(Color.blue)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                } else {
                    Button("Finish & Save") {
                        save()
                        // Optional: trigger some success animation here
                    }
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(Color.green)
                    .foregroundColor(.white)
                    .cornerRadius(12)
                }
            }
            .padding()
        }
        .navigationTitle("Profile Setup")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onAppear(perform: load)
        .alert("Resync", isPresented: Binding(get: { resyncMessage != nil }, set: { if !$0 { resyncMessage = nil } })) {
            Button("OK") { resyncMessage = nil }
        } message: {
            Text(resyncMessage ?? "")
        }
    }

    private func load() {
        if let p = profiles.first {
            goal = p.goal
            level = p.experienceLevel
            equipmentInput = p.availableEquipment.joined(separator: ",")
            injuries = p.injuries ?? ""
            sessionsPerWeek = p.sessionsPerWeek
            duration = p.sessionDurationMinutes
            
            if let a = p.age { ageStr = "\(a)" }
            if let w = p.weight { weightStr = "\(w)" }
            if let h = p.height { heightStr = "\(h)" }
            if let act = p.activityLevel { activityLevel = act }
            if let nutr = p.nutritionMode { nutritionMode = nutr }
        }
    }

    private func save() {
        let equipments = equipmentInput.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        let a = Int(ageStr)
        let w = Double(weightStr.replacingOccurrences(of: ",", with: "."))
        let h = Double(heightStr.replacingOccurrences(of: ",", with: "."))
        
        if let p = profiles.first {
            p.goal = goal
            p.experienceLevel = level
            p.availableEquipment = equipments
            p.injuries = injuries.isEmpty ? nil : injuries
            p.sessionsPerWeek = sessionsPerWeek
            p.sessionDurationMinutes = duration
            p.age = a
            p.weight = w
            p.height = h
            p.activityLevel = activityLevel
            p.nutritionMode = nutritionMode
        } else {
            let p = Profile(
                age: a,
                weight: w,
                height: h,
                activityLevel: activityLevel,
                goal: goal, 
                experienceLevel: level, 
                availableEquipment: equipments, 
                injuries: injuries.isEmpty ? nil : injuries, 
                sessionsPerWeek: sessionsPerWeek, 
                sessionDurationMinutes: duration,
                nutritionMode: nutritionMode
            )
            modelContext.insert(p)
        }
        try? modelContext.save()
    }

    private func resync(deleteMissing: Bool) async {
        do {
            let result = try await ExerciseImportService.syncFromBundle(context: modelContext, deleteMissing: deleteMissing)
            resyncMessage = "Inserted: \(result.inserted), Updated: \(result.updated)\(deleteMissing ? ", Deleted: \(result.deleted)" : "")"
        } catch {
            resyncMessage = error.localizedDescription
        }
    }
}

#Preview {
    NavigationStack { ProfileView() }
        .modelContainer(for: [Profile.self], inMemory: true)
}
