import Foundation

@MainActor
@Observable
final class RoutineBuilderViewModel {
    var routineId: String?
    var routineName = ""
    var routineFocus = ""
    var passes: [Pass] = []
    var isLoading = false
    var isSaving = false
    var selectedPassIdx = 0
    var searchQuery = ""
    var searchResults: [LibraryExercise] = []
    var searchMessage: String?
    var isSearching = false
    var showExerciseSearch = false
    var addingToFinishers = false
    var showSupersetPicker = false
    var supersetExerciseIdx: Int?
    var showDeleteConfirm = false
    var saveError: String?

    // AI Wizard
    var showAIWizard = false
    var aiStep = 1
    var aiPassCount = 3
    var aiFocus = "Styrka"
    var aiDescription = ""
    var aiAreas = ""
    var aiStyle = "Tunga lyft, få reps"
    var aiEquipment = "Fullt gym"
    var aiDuration = "Normala (45-60 min)"
    var aiSupersets = true
    var aiFinishers = true
    var aiGenerating = false
    var aiError: String?

    func loadRoutine(id: String?) async {
        guard let id else {
            // New routine — start with one empty pass
            passes = [Pass(name: "Pass A", description: "", exercises: [], finishers: [])]
            return
        }

        routineId = id
        isLoading = true

        let routines = (try? await SupabaseService.shared.fetchRoutines()) ?? []
        if let existing = routines.first(where: { $0.id == id }) {
            routineName = existing.name
            routineFocus = existing.focus
            passes = existing.passes
        }

        isLoading = false
    }

    // MARK: - Pass management

    func addPass() {
        let names = ["Pass A", "Pass B", "Pass C", "Pass D", "Pass E"]
        let name = passes.count < names.count ? names[passes.count] : "Pass \(passes.count + 1)"
        passes.append(Pass(name: name, description: "", exercises: [], finishers: []))
        selectedPassIdx = passes.count - 1
    }

    func removePass(at index: Int) {
        guard passes.count > 1 else { return }
        passes.remove(at: index)
        if selectedPassIdx >= passes.count {
            selectedPassIdx = passes.count - 1
        }
    }

    // MARK: - Exercise management

    func addExercise(from item: LibraryExercise) {
        let exercise = Exercise.fromLibrary(item, sets: 3, reps: "8-12")

        if addingToFinishers {
            var modified = exercise
            modified.isBodyweight = true
            passes[selectedPassIdx].finishers.append(modified)
        } else {
            passes[selectedPassIdx].exercises.append(exercise)
        }
        showExerciseSearch = false
    }

    func removeExercise(passIdx: Int, exerciseIdx: Int, isFinisher: Bool) {
        guard passes.indices.contains(passIdx) else { return }
        if isFinisher {
            guard passes[passIdx].finishers.indices.contains(exerciseIdx) else { return }
            passes[passIdx].finishers.remove(at: exerciseIdx)
        } else {
            guard passes[passIdx].exercises.indices.contains(exerciseIdx) else { return }
            let name = passes[passIdx].exercises[exerciseIdx].name
            // Unlink superset partner if exists
            for i in passes[passIdx].exercises.indices {
                if passes[passIdx].exercises[i].supersetWith == name {
                    passes[passIdx].exercises[i].isSuperset = false
                    passes[passIdx].exercises[i].supersetWith = nil
                    passes[passIdx].exercises[i].supersetName = nil
                }
            }
            passes[passIdx].exercises.remove(at: exerciseIdx)
        }
    }

    func linkSuperset(exerciseIdx: Int, partnerIdx: Int) {
        guard passes.indices.contains(selectedPassIdx), exerciseIdx != partnerIdx,
              passes[selectedPassIdx].exercises.indices.contains(exerciseIdx),
              passes[selectedPassIdx].exercises.indices.contains(partnerIdx) else {
            showSupersetPicker = false
            return
        }
        let name1 = passes[selectedPassIdx].exercises[exerciseIdx].name
        let name2 = passes[selectedPassIdx].exercises[partnerIdx].name

        passes[selectedPassIdx].exercises[exerciseIdx].isSuperset = true
        passes[selectedPassIdx].exercises[exerciseIdx].supersetWith = name2

        passes[selectedPassIdx].exercises[partnerIdx].isSuperset = true
        passes[selectedPassIdx].exercises[partnerIdx].supersetWith = name1

        showSupersetPicker = false
    }

    func unlinkSuperset(exerciseIdx: Int) {
        guard passes.indices.contains(selectedPassIdx),
              passes[selectedPassIdx].exercises.indices.contains(exerciseIdx) else { return }
        let partnerName = passes[selectedPassIdx].exercises[exerciseIdx].supersetWith

        passes[selectedPassIdx].exercises[exerciseIdx].isSuperset = false
        passes[selectedPassIdx].exercises[exerciseIdx].supersetWith = nil
        passes[selectedPassIdx].exercises[exerciseIdx].supersetName = nil

        if let partnerName {
            if let partnerIdx = passes[selectedPassIdx].exercises.firstIndex(where: { $0.name == partnerName }) {
                passes[selectedPassIdx].exercises[partnerIdx].isSuperset = false
                passes[selectedPassIdx].exercises[partnerIdx].supersetWith = nil
                passes[selectedPassIdx].exercises[partnerIdx].supersetName = nil
            }
        }
    }

    // MARK: - Search

    /// Instant: the exercise database is bundled with the app.
    func searchExercises() {
        let query = searchQuery.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { searchResults = []; searchMessage = nil; return }
        searchResults = ExerciseLibrary.search(query)
        searchMessage = searchResults.isEmpty ? "Inga övningar hittades. Prova ett annat ord eller det engelska namnet." : nil
    }

    // MARK: - Save / Delete

    /// Returns false, with `saveError` set, when the cloud did not accept the routine.
    @discardableResult
    func saveRoutine() async -> Bool {
        isSaving = true
        defer { isSaving = false }

        let id = routineId ?? "routine_\(currentTimestamp())"
        let routine = SavedRoutine(
            id: id,
            userId: SupabaseService.shared.currentUserId,
            name: routineName,
            focus: routineFocus,
            passes: passes,
            isActive: true,
            createdAt: currentTimestamp()
        )

        do {
            // Save first: if this fails the previously active routine is untouched.
            try await SupabaseService.shared.saveRoutine(routine)
            routineId = id
            try await SupabaseService.shared.setActiveRoutine(id)
            StorageService.shared.saveActiveRoutine(routine)
            return true
        } catch {
            print("Save routine failed: \(error)")
            saveError = "Rutinen kunde inte sparas. Kontrollera nätet och försök igen."
            return false
        }
    }

    @discardableResult
    func deleteRoutine() async -> Bool {
        guard let id = routineId else { return true }

        do {
            try await SupabaseService.shared.deleteRoutine(id)
            StorageService.shared.clearActiveRoutine()
            return true
        } catch {
            print("Delete routine failed: \(error)")
            saveError = "Rutinen kunde inte raderas. Kontrollera nätet och försök igen."
            return false
        }
    }

    // MARK: - AI Wizard

    func generateWithAI() async {
        aiGenerating = true
        aiError = nil

        let db = StorageService.shared.loadData()
        let bw = db.bodyweight

        do {
            let (name, focus, generatedPasses) = try await RoutineAIService.generateRoutine(
                passCount: aiPassCount,
                goal: aiFocus,
                description: aiDescription,
                targetAreas: aiAreas,
                style: aiStyle,
                equipment: aiEquipment,
                duration: aiDuration,
                supersets: aiSupersets,
                finishers: aiFinishers,
                bodyweight: bw
            )

            // Use the bundled database's muscles when the AI's exercise name matches exactly.
            var enrichedPasses = generatedPasses
            for pi in enrichedPasses.indices {
                for ei in enrichedPasses[pi].exercises.indices {
                    if let item = ExerciseLibrary.find(name: enrichedPasses[pi].exercises[ei].name), !item.primary.isEmpty {
                        enrichedPasses[pi].exercises[ei].primaryMuscles = item.primary
                        enrichedPasses[pi].exercises[ei].secondaryMuscles = item.secondary
                    }
                }
                for ei in enrichedPasses[pi].finishers.indices {
                    if let item = ExerciseLibrary.find(name: enrichedPasses[pi].finishers[ei].name), !item.primary.isEmpty {
                        enrichedPasses[pi].finishers[ei].primaryMuscles = item.primary
                        enrichedPasses[pi].finishers[ei].secondaryMuscles = item.secondary
                    }
                }
            }

            routineName = name
            routineFocus = focus
            passes = enrichedPasses
            showAIWizard = false
        } catch {
            print("[AI Wizard] Error: \(error)")
            if let oxError = error as? OxidizeError {
                aiError = oxError.localizedDescription
            } else {
                aiError = "Fel: \(error.localizedDescription)"
            }
        }

        aiGenerating = false
    }
}
