//
//  ContentView.swift
//  Fitness
//
//  Created by Anish Madassery on 16.02.2026.
//

import SwiftUI
import SwiftData

struct ContentView: View {
    var body: some View {
        TabView {
            TodayWorkoutView()
                .tabItem { Label("Today", systemImage: "sun.max") }
            PlanView()
                .tabItem { Label("Plan", systemImage: "list.bullet.rectangle") }
            ActiveSessionView()
                .tabItem { Label("Active", systemImage: "stopwatch") }
            ExerciseLibraryView()
                .tabItem { Label("Exercises", systemImage: "dumbbell.fill") }
            InsightsView()
                .tabItem { Label("Insights", systemImage: "chart.line.uptrend.xyaxis") }
            NavigationStack { ProfileView() }
                .tabItem { Label("Profile", systemImage: "person") }
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [Exercise.self, WorkoutEntry.self, WorkoutPlan.self, PlanItem.self, Profile.self, WorkoutSession.self, SetEntry.self], inMemory: true)
}
