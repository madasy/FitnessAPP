//
//  FitnessApp.swift
//  Fitness
//
//  Created by Anish Madassery on 16.02.2026.
//

import SwiftUI
import SwiftData

@main
struct FitnessApp: App {
    var body: some Scene {
        WindowGroup {
            SeededRoot()
        }
        .modelContainer(for: [Exercise.self, WorkoutEntry.self, WorkoutPlan.self, PlanItem.self, Profile.self, WorkoutSession.self, SetEntry.self])
    }
}
