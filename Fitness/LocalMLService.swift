import Foundation
import CoreML
import NaturalLanguage

@MainActor
class LocalMLService {
    static let shared = LocalMLService()
    
    private init() {}
    
    // MARK: - Intent & RIR Classification (Using NaturalLanguage)
    
    /// Evaluates user feedback text (e.g., "Das war viel zu leicht!" or "Ich konnte kaum noch") 
    /// and estimates the Reps in Reserve (RIR) using basic NLP intent heuristics.
    /// In a production environment, this could be backed by an `NLClassifier` trained on fitness datasets.
    func estimateRIR(from feedback: String) -> Double? {
        let text = feedback.lowercased()
        
        let hardKeywords = ["schwer", "hart", "kaum", "versagt", "failure", "too hard", "max"]
        let mediumKeywords = ["ok", "gut", "ging so", "passte", "medium"]
        let easyKeywords = ["leicht", "easy", "noch viel drin", "zu wenig", "langweilig"]
        
        // Simple heuristic fallback if model is not trained:
        if hardKeywords.contains(where: text.contains) {
            return 0.0 // 0 RIR - basically failure
        } else if easyKeywords.contains(where: text.contains) {
            return 3.0 // 3+ RIR - quite easy
        } else if mediumKeywords.contains(where: text.contains) {
            return 1.5 // 1-2 RIR
        }
        
        return nil
    }
    
    // MARK: - "Heute schnell" Local Generator
    
    /// Generates a fast 10-20 minute workout on the fly based on current profile and available minutes.
    func generateQuickWorkout(minutes: Int, profile: Profile?, availableExercises: [Exercise]) -> OptimizedPlanSuggestion {
        let isHome = (profile?.availableEquipment ?? []).isEmpty || (profile?.availableEquipment.contains("None") == true)
        
        // Filter exercises
        let candidates = availableExercises.filter { ex in
            isHome ? ex.isHomeFriendly : true
        }.shuffled()
        
        // Pick exercises based on time
        let numExercises = max(2, min(minutes / 4, 6))
        let selected = Array(candidates.prefix(numExercises))
        
        let items = selected.map { (exerciseName: $0.name, targetSets: 3, targetReps: $0.defaultReps) }
        return OptimizedPlanSuggestion(title: "Quick \(minutes)m Blast", items: items)
    }
    
    // MARK: - Form Check Text Generation 
    
    /// Returns 2-3 essential cues + 1 warning based on the exercise.
    /// This is where an on-device LLM (Apple Intelligence / WriteTools) could be integrated.
    func generateFormCheckCues(for exerciseName: String) -> String {
        // Fallback programmatic generation:
        switch exerciseName.lowercased() {
        case let x where x.contains("squat") || x.contains("kniebeuge"):
            return "🎯 Brust raus!\n🎯 Knie in Richtung der Zehenspitzen drücken.\n⚠️ Warnung: Der untere Rücken darf nicht einrunden (Butt Wink)."
        case let x where x.contains("deadlift") || x.contains("kreuzheben"):
            return "🎯 Hantel eng am Schienbein führen.\n🎯 Schulterblätter nach hinten-unten ziehen.\n⚠️ Warnung: Heb nicht aus dem unteren Rücken, sondern drück den Boden weg."
        case let x where x.contains("bench") || x.contains("bankdrücken"):
            return "🎯 Füße fest auf den Boden pressen.\n🎯 Stange bis auf die Brust ablassen.\n⚠️ Warnung: Ellbogen nicht im 90-Grad-Winkel ausstellen, besser 45 Grad."
        default:
            return "🎯 Achte auf einen stabilen Rumpf.\n🎯 Führe die Bewegung kontrolliert aus.\n⚠️ Warnung: Vermeide Schwungholen – arbeite aus dem Zielmuskel!"
        }
    }
}
