import Foundation
import SwiftData
import SwiftUI
import Translation

struct ExternalExercise: Codable {
    let name: String
    let id: String?
    let force: String?
    let level: String?
    let mechanic: String?
    let isHomeFriendly: Bool?
    let primaryMuscles: [String]?
    let secondaryMuscles: [String]?
    let equipmentTags: [String]?
    let equipment: String?
    let category: String?
    let cues: String?
    let instructions: [String]?
    let mistakesToAvoid: String?
    let videoURL: String?
    let imageName: String?
    let images: [String]?
}

struct ExerciseImportService {
    private static func bundleDatasetBases() -> [URL] {
        guard let resourceBase = Bundle.main.resourceURL else { return [] }
        // Support both layouts:
        // 1) <Resources>/free-exercise-db-main/...
        // 2) <Resources>/... (flattened copy where dist/ and exercises/ are at root)
        return [
            resourceBase.appendingPathComponent("free-exercise-db-main"),
            resourceBase
        ]
    }

    // MARK: - Background helpers
    private static func readData(_ url: URL) async throws -> Data {
        try await Task.detached(priority: .utility) { try Data(contentsOf: url) }.value
    }

    private static func listDirectory(_ url: URL) async throws -> [URL] {
        try await Task.detached(priority: .utility) {
            try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
        }.value
    }

    private static func sanitizeCandidates(from name: String) -> [String] {
        [
            name,
            name.replacingOccurrences(of: " ", with: "_"),
            name.replacingOccurrences(of: " ", with: "-"),
            name.replacingOccurrences(of: "/", with: "_"),
            name.replacingOccurrences(of: ":", with: ""),
            name.replacingOccurrences(of: "\\", with: "_")
        ]
    }

    private static func effectiveEquipmentTags(for ext: ExternalExercise) -> [String] {
        if let tags = ext.equipmentTags, !tags.isEmpty { return tags }
        if let equipment = ext.equipment, !equipment.isEmpty { return [equipment] }
        return []
    }

    private static func effectiveCues(for ext: ExternalExercise) -> String? {
        if let cues = ext.cues, !cues.isEmpty { return cues }
        if let instructions = ext.instructions, !instructions.isEmpty {
            return instructions.joined(separator: "\n\n")
        }
        return nil
    }

    private static func effectiveImageName(for ext: ExternalExercise) -> String? {
        if let imageName = ext.imageName, !imageName.isEmpty { return imageName }
        if let images = ext.images, let first = images.first, !first.isEmpty { return first }
        return nil
    }

    // MARK: - Primary import from exercises.json (root or dist)
    static func importFromBundle(context: ModelContext) async throws -> Int {
        let fm = FileManager.default
        let candidates = bundleDatasetBases()

        var resolved: (jsonURL: URL, imagesDir: URL)?
        for base in candidates {
            let rootJSON = base.appendingPathComponent("exercises.json")
            let distJSON = base.appendingPathComponent("dist/exercises.json")
            if fm.fileExists(atPath: distJSON.path) {
                let distImages = base.appendingPathComponent("dist/exercises")
                let rootImages = base.appendingPathComponent("exercises")
                resolved = (distJSON, fm.fileExists(atPath: distImages.path) ? distImages : rootImages)
                break
            }
            if fm.fileExists(atPath: rootJSON.path) {
                resolved = (rootJSON, base.appendingPathComponent("exercises"))
                break
            }
        }

        guard let resolved else {
            throw NSError(domain: "Import", code: 2, userInfo: [NSLocalizedDescriptionKey: "exercises.json not found in root or dist folder."])
        }

        let data = try await readData(resolved.jsonURL)
        let list = try JSONDecoder().decode([ExternalExercise].self, from: data)

        var imported = 0
        let allowed = ["png","jpg","jpeg","gif","webp"]

        for ext in list {
            let existsCount: Int = try await MainActor.run {
                try context.fetchCount(FetchDescriptor<Exercise>(predicate: #Predicate<Exercise> { $0.name == ext.name }))
            }
            if existsCount > 0 { continue }

            // Resolve image
            var imgURL: URL? = nil
            if let imageName = effectiveImageName(for: ext) {
                let p1 = resolved.imagesDir.appendingPathComponent(imageName)
                if fm.fileExists(atPath: p1.path) { imgURL = p1 }
            }
            if imgURL == nil {
                for base in sanitizeCandidates(from: ext.id ?? ext.name) + sanitizeCandidates(from: ext.name) {
                    var isDir: ObjCBool = false
                    let folder = resolved.imagesDir.appendingPathComponent(base)
                    if fm.fileExists(atPath: folder.path, isDirectory: &isDir), isDir.boolValue {
                        if let files = try? await listDirectory(folder) {
                            if let firstImg = files.first(where: { allowed.contains($0.pathExtension.lowercased()) }) { imgURL = firstImg; break }
                        }
                    }
                    if imgURL == nil {
                        for extn in allowed {
                            let candidate = resolved.imagesDir.appendingPathComponent(base + "." + extn)
                            if fm.fileExists(atPath: candidate.path) { imgURL = candidate; break }
                        }
                    }
                    if imgURL != nil { break }
                }
            }

            let exercise = Exercise(
                name: ext.name,
                isHomeFriendly: ext.isHomeFriendly ?? true,
                defaultSets: 3,
                defaultReps: 10,
                primaryMuscles: ext.primaryMuscles ?? [],
                secondaryMuscles: ext.secondaryMuscles ?? [],
                equipmentTags: effectiveEquipmentTags(for: ext),
                force: ext.force,
                level: ext.level,
                mechanic: ext.mechanic,
                category: ext.category,
                imagePaths: ext.images ?? (ext.imageName.map { [$0] } ?? []),
                cues: effectiveCues(for: ext),
                mistakesToAvoid: ext.mistakesToAvoid,
                videoURL: ext.videoURL.flatMap { URL(string: $0) },
                imageURL: imgURL
            )
            await MainActor.run { context.insert(exercise) }
            imported += 1
        }

        try await MainActor.run { try context.save() }
        return imported
    }

    // MARK: - Import from per-exercise JSONs in exercises/ (root or dist)
    static func importFromExercisesFolder(context: ModelContext, folderURL: URL) async throws -> Int {
        let fm = FileManager.default
        let exercisesDir = folderURL.appendingPathComponent("exercises")
        guard fm.fileExists(atPath: exercisesDir.path) else { return 0 }

        let contents = try await listDirectory(exercisesDir)
        let jsonFiles = contents.filter { $0.pathExtension.lowercased() == "json" }
        let allowed = ["png","jpg","jpeg","gif","webp"]

        var imported = 0
        for jsonURL in jsonFiles {
            guard let data = try? await readData(jsonURL) else { continue }
            guard let ext = try? JSONDecoder().decode(ExternalExercise.self, from: data) else { continue }
            let name = ext.name.isEmpty ? jsonURL.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ") : ext.name

            let existsCount: Int = try await MainActor.run {
                try context.fetchCount(FetchDescriptor<Exercise>(predicate: #Predicate<Exercise> { $0.name == name }))
            }
            if existsCount > 0 { continue }

            // Resolve image (imageName, sibling file, or subfolder)
            var imgURL: URL? = nil
            if let imageName = effectiveImageName(for: ext) {
                let candidate = exercisesDir.appendingPathComponent(imageName)
                if fm.fileExists(atPath: candidate.path) { imgURL = candidate }
            }
            if imgURL == nil {
                let base = jsonURL.deletingPathExtension().lastPathComponent
                for extn in allowed {
                    let candidate = exercisesDir.appendingPathComponent(base + "." + extn)
                    if fm.fileExists(atPath: candidate.path) { imgURL = candidate; break }
                }
                if imgURL == nil {
                    var isDir: ObjCBool = false
                    let folder = exercisesDir.appendingPathComponent(base)
                    if fm.fileExists(atPath: folder.path, isDirectory: &isDir), isDir.boolValue {
                        if let files = try? await listDirectory(folder) {
                            imgURL = files.first(where: { allowed.contains($0.pathExtension.lowercased()) })
                        }
                    }
                }
            }

            let exercise = Exercise(
                name: name,
                isHomeFriendly: ext.isHomeFriendly ?? true,
                defaultSets: 3,
                defaultReps: 10,
                primaryMuscles: ext.primaryMuscles ?? [],
                secondaryMuscles: ext.secondaryMuscles ?? [],
                equipmentTags: effectiveEquipmentTags(for: ext),
                force: ext.force,
                level: ext.level,
                mechanic: ext.mechanic,
                category: ext.category,
                imagePaths: ext.images ?? (ext.imageName.map { [$0] } ?? []),
                cues: effectiveCues(for: ext),
                mistakesToAvoid: ext.mistakesToAvoid,
                videoURL: ext.videoURL.flatMap { URL(string: $0) },
                imageURL: imgURL
            )
            await MainActor.run { context.insert(exercise) }
            imported += 1
        }

        try await MainActor.run { try context.save() }
        return imported
    }

    // MARK: - Import if empty, else scan per-exercise folders
    static func importFromBundleIfNeeded(context: ModelContext) async throws -> Int {
        let existingCount: Int = try await MainActor.run { try context.fetchCount(FetchDescriptor<Exercise>()) }
        guard existingCount == 0 else { return 0 }

        for base in bundleDatasetBases() {
            let distBase = base.appendingPathComponent("dist")
            let distCount = (try? await importFromExercisesFolder(context: context, folderURL: distBase)) ?? 0
            if distCount > 0 { return distCount }

            let rootCount = (try? await importFromExercisesFolder(context: context, folderURL: base)) ?? 0
            if rootCount > 0 { return rootCount }
        }
        if let count = try? await importFromBundle(context: context), count > 0 {
            return count
        }
        return 0
    }

    // MARK: - Translation to German (iOS 18+)
    @available(iOS 18.0, macOS 15.0, *)
    @MainActor
    static func translateDatabase(context: ModelContext, session: TranslationSession) async throws -> Int {
        let existing = try context.fetch(FetchDescriptor<Exercise>())
        guard !existing.isEmpty else { return 0 }

        var translatedCount = 0
        for ex in existing {
            var modified = false
            
            // Translate Name
            if let tr = try? await session.translate(ex.name) {
                ex.name = tr.targetText
                modified = true
            }
            
            // Translate Category
            if let cat = ex.category, let tr = try? await session.translate(cat) {
                ex.category = tr.targetText
                modified = true
            }
            
            // Translate Cues
            if let cues = ex.cues, !cues.isEmpty {
                // Split by newline to preserve paragraph structure if possible, though a bulk string might be fine.
                if let tr = try? await session.translate(cues) {
                    ex.cues = tr.targetText
                    modified = true
                }
            }
            
            // Translate Muscles
            var newPrimary = [String]()
            for m in ex.primaryMuscles {
                if let tr = try? await session.translate(m) {
                    newPrimary.append(tr.targetText)
                    modified = true
                } else {
                    newPrimary.append(m)
                }
            }
            ex.primaryMuscles = newPrimary

            var newSecondary = [String]()
            for m in ex.secondaryMuscles {
                if let tr = try? await session.translate(m) {
                    newSecondary.append(tr.targetText)
                    modified = true
                } else {
                    newSecondary.append(m)
                }
            }
            ex.secondaryMuscles = newSecondary
            
            if modified {
                translatedCount += 1
            }
        }
        
        try context.save()
        
        return translatedCount
    }

    // MARK: - Resync (update existing, insert new, optionally delete missing)
    static func syncFromBundle(context: ModelContext, deleteMissing: Bool = false) async throws -> (inserted: Int, updated: Int, deleted: Int) {
        struct Resolved {
            let name: String
            let isHomeFriendly: Bool?
            let primaryMuscles: [String]?
            let secondaryMuscles: [String]?
            let equipmentTags: [String]?
            let force: String?
            let level: String?
            let mechanic: String?
            let category: String?
            let imagePaths: [String]?
            let cues: String?
            let mistakesToAvoid: String?
            let videoURL: URL?
            let imageURL: URL?
        }

        func resolveImagesDirAndJSON(_ folderURL: URL) -> (jsonURL: URL?, imagesDir: URL?) {
            let fm = FileManager.default
            let rootJSON = folderURL.appendingPathComponent("exercises.json")
            let distFolder = folderURL.appendingPathComponent("dist")
            let distJSON = distFolder.appendingPathComponent("exercises.json")
            if fm.fileExists(atPath: distJSON.path) {
                let distImages = distFolder.appendingPathComponent("exercises")
                let rootImages = folderURL.appendingPathComponent("exercises")
                return (distJSON, fm.fileExists(atPath: distImages.path) ? distImages : rootImages)
            } else if fm.fileExists(atPath: rootJSON.path) {
                return (rootJSON, folderURL.appendingPathComponent("exercises"))
            } else {
                return (nil, nil)
            }
        }

        func resolveImageURL(for name: String, imageName: String?, in imagesDir: URL?) async -> URL? {
            let fm = FileManager.default
            let allowed = ["png","jpg","jpeg","gif","webp"]
            guard let imagesDir else { return nil }
            if let imageName {
                let p = imagesDir.appendingPathComponent(imageName)
                if fm.fileExists(atPath: p.path) { return p }
            }
            for base in sanitizeCandidates(from: name) {
                var isDir: ObjCBool = false
                let folder = imagesDir.appendingPathComponent(base)
                if fm.fileExists(atPath: folder.path, isDirectory: &isDir), isDir.boolValue {
                    if let files = try? await listDirectory(folder) {
                        if let firstImg = files.first(where: { allowed.contains($0.pathExtension.lowercased()) }) { return firstImg }
                    }
                }
                for extn in allowed {
                    let candidate = imagesDir.appendingPathComponent(base + "." + extn)
                    if fm.fileExists(atPath: candidate.path) { return candidate }
                }
            }
            return nil
        }

        func loadExternalList(from folderURL: URL) async -> [Resolved] {
            var results: [Resolved] = []
            let fm = FileManager.default
            let (jsonURL, imagesDir) = resolveImagesDirAndJSON(folderURL)
            if let jsonURL {
                if let data = try? await readData(jsonURL), let list = try? JSONDecoder().decode([ExternalExercise].self, from: data) {
                    for ext in list {
                        let img = await resolveImageURL(for: ext.name, imageName: effectiveImageName(for: ext), in: imagesDir)
                        results.append(Resolved(name: ext.name, isHomeFriendly: ext.isHomeFriendly, primaryMuscles: ext.primaryMuscles, secondaryMuscles: ext.secondaryMuscles, equipmentTags: effectiveEquipmentTags(for: ext), force: ext.force, level: ext.level, mechanic: ext.mechanic, category: ext.category, imagePaths: ext.images ?? (ext.imageName.map { [$0] }), cues: effectiveCues(for: ext), mistakesToAvoid: ext.mistakesToAvoid, videoURL: ext.videoURL.flatMap { URL(string: $0) }, imageURL: img))
                    }
                }
            }
            // Per-exercise JSONs under dist/exercises and root/exercises
            let candidates = [folderURL.appendingPathComponent("dist"), folderURL]
            for baseFolder in candidates {
                let exercisesDir = baseFolder.appendingPathComponent("exercises")
                if fm.fileExists(atPath: exercisesDir.path) {
                    if let contents = try? await listDirectory(exercisesDir) {
                        let jsons = contents.filter { $0.pathExtension.lowercased() == "json" }
                        for jsonURL in jsons {
                            if let data = try? await readData(jsonURL), let ext = try? JSONDecoder().decode(ExternalExercise.self, from: data) {
                                let baseName = ext.name.isEmpty ? jsonURL.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ") : ext.name
                                var img: URL? = nil
                                if let imageName = effectiveImageName(for: ext) {
                                    let candidate = exercisesDir.appendingPathComponent(imageName)
                                    if fm.fileExists(atPath: candidate.path) { img = candidate }
                                }
                                if img == nil {
                                    let allowed = ["png","jpg","jpeg","gif","webp"]
                                    let base = jsonURL.deletingPathExtension().lastPathComponent
                                    for extn in allowed {
                                        let candidate = exercisesDir.appendingPathComponent(base + "." + extn)
                                        if fm.fileExists(atPath: candidate.path) { img = candidate; break }
                                    }
                                    if img == nil {
                                        var isDir: ObjCBool = false
                                        let folder = exercisesDir.appendingPathComponent(base)
                                        if fm.fileExists(atPath: folder.path, isDirectory: &isDir), isDir.boolValue {
                                            if let files = try? await listDirectory(folder) {
                                                img = files.first(where: { allowed.contains($0.pathExtension.lowercased()) })
                                            }
                                        }
                                    }
                                }
                                results.append(Resolved(name: baseName, isHomeFriendly: ext.isHomeFriendly, primaryMuscles: ext.primaryMuscles, secondaryMuscles: ext.secondaryMuscles, equipmentTags: effectiveEquipmentTags(for: ext), force: ext.force, level: ext.level, mechanic: ext.mechanic, category: ext.category, imagePaths: ext.images ?? (ext.imageName.map { [$0] }), cues: effectiveCues(for: ext), mistakesToAvoid: ext.mistakesToAvoid, videoURL: ext.videoURL.flatMap { URL(string: $0) }, imageURL: img))
                            }
                        }
                    }
                }
            }
            return results
        }

        func merged(_ old: Resolved, _ new: Resolved) -> Resolved {
            Resolved(
                name: old.name,
                isHomeFriendly: new.isHomeFriendly ?? old.isHomeFriendly,
                primaryMuscles: (new.primaryMuscles?.isEmpty == false) ? new.primaryMuscles : old.primaryMuscles,
                secondaryMuscles: (new.secondaryMuscles?.isEmpty == false) ? new.secondaryMuscles : old.secondaryMuscles,
                equipmentTags: (new.equipmentTags?.isEmpty == false) ? new.equipmentTags : old.equipmentTags,
                force: (new.force?.isEmpty == false) ? new.force : old.force,
                level: (new.level?.isEmpty == false) ? new.level : old.level,
                mechanic: (new.mechanic?.isEmpty == false) ? new.mechanic : old.mechanic,
                category: (new.category?.isEmpty == false) ? new.category : old.category,
                imagePaths: (new.imagePaths?.isEmpty == false) ? new.imagePaths : old.imagePaths,
                cues: (new.cues?.isEmpty == false) ? new.cues : old.cues,
                mistakesToAvoid: (new.mistakesToAvoid?.isEmpty == false) ? new.mistakesToAvoid : old.mistakesToAvoid,
                videoURL: new.videoURL ?? old.videoURL,
                imageURL: new.imageURL ?? old.imageURL
            )
        }

        var incomingMap: [String: Resolved] = [:]
        for base in bundleDatasetBases() {
            for r in await loadExternalList(from: base) {
                if let old = incomingMap[r.name] {
                    incomingMap[r.name] = merged(old, r)
                } else {
                    incomingMap[r.name] = r
                }
            }
        }
        if incomingMap.isEmpty { return (0,0,0) }

        let (inserted, updated, deleted): (Int, Int, Int) = try await MainActor.run {
            let existing = try context.fetch(FetchDescriptor<Exercise>())
            var existingMap: [String: Exercise] = [:]
            for ex in existing { existingMap[ex.name] = ex }

            var inserted = 0, updated = 0
            for (name, r) in incomingMap {
                if let ex = existingMap[name] {
                    if let v = r.isHomeFriendly { ex.isHomeFriendly = v }
                    if let v = r.primaryMuscles { ex.primaryMuscles = v }
                    if let v = r.secondaryMuscles { ex.secondaryMuscles = v }
                    if let v = r.equipmentTags { ex.equipmentTags = v }
                    if let v = r.force { ex.force = v }
                    if let v = r.level { ex.level = v }
                    if let v = r.mechanic { ex.mechanic = v }
                    if let v = r.category { ex.category = v }
                    if let v = r.imagePaths { ex.imagePaths = v }
                    if let v = r.cues { ex.cues = v }
                    if let v = r.mistakesToAvoid { ex.mistakesToAvoid = v }
                    if let v = r.videoURL { ex.videoURL = v }
                    if let v = r.imageURL { ex.imageURL = v }
                    updated += 1
                } else {
                    let ex = Exercise(name: name, isHomeFriendly: r.isHomeFriendly ?? true, defaultSets: 3, defaultReps: 10, primaryMuscles: r.primaryMuscles ?? [], secondaryMuscles: r.secondaryMuscles ?? [], equipmentTags: r.equipmentTags ?? [], force: r.force, level: r.level, mechanic: r.mechanic, category: r.category, imagePaths: r.imagePaths ?? [], cues: r.cues, mistakesToAvoid: r.mistakesToAvoid, videoURL: r.videoURL, imageURL: r.imageURL)
                    context.insert(ex)
                    inserted += 1
                }
            }

            var deleted = 0
            if deleteMissing {
                let incomingNames = Set(incomingMap.keys)
                for ex in existing where !incomingNames.contains(ex.name) {
                    context.delete(ex)
                    deleted += 1
                }
            }

            try context.save()
            return (inserted, updated, deleted)
        }
        #if DEBUG
        print("[Sync] inserted: \(inserted), updated: \(updated), deleted: \(deleted)")
        #endif
        return (inserted, updated, deleted)
    }
}
