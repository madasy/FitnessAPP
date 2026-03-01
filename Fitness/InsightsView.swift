import SwiftUI
import SwiftData
import Charts

struct InsightsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WorkoutEntry.date) private var entries: [WorkoutEntry]

    var body: some View {
        NavigationStack {
            List {
                if !entries.isEmpty {
                    Section("Volume by Day") { volumeChart }
                    Section("Top Sets (Weight x Reps)") { topSetChart }
                } else {
                    Section { Text("Log workouts to see trends.").foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("Insights")
        }
    }

    private var volumeChart: some View {
        let daily = Dictionary(grouping: entries, by: { Calendar.current.startOfDay(for: $0.date) })
            .map { day, es in (day, es.reduce(0) { $0 + Int(($1.weight > 0 ? $1.weight : 0) * Double($1.reps * $1.sets)) }) }
            .sorted { $0.0 < $1.0 }
        return Chart(daily, id: \.0) { day, vol in
            BarMark(x: .value("Day", day), y: .value("Volume", vol))
                .foregroundStyle(.blue.gradient)
        }
        .frame(height: 180)
    }

    private var topSetChart: some View {
        let top = entries.map { ($0.date, Int(($0.weight > 0 ? $0.weight : 0) * Double($0.reps))) }
            .sorted { $0.1 > $1.1 }
            .prefix(10)
            .sorted { $0.0 < $1.0 }
        return Chart(top, id: \.0) { date, score in
            LineMark(x: .value("Date", date), y: .value("Score", score))
                .foregroundStyle(.red.gradient)
                .symbol(Circle())
                .interpolationMethod(.catmullRom)
        }
        .frame(height: 180)
    }
}

#Preview {
    InsightsView()
        .modelContainer(for: [WorkoutEntry.self], inMemory: true)
}
