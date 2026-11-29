import XCTest
@testable import OxidizeApp

final class SyncMergeTests: XCTestCase {
    private func session(_ id: String, at timestamp: Int64, rpe: Int? = nil) -> Session {
        Session(id: id, routine: "Pass A", timestamp: timestamp, durationSecs: 60,
                exercises: [], totalVolume: 0, rpe: rpe)
    }

    func testPendingSessionSurvivesWhenCloudLacksIt() {
        let merged = SyncService.merge(
            cloud: [session("a", at: 100)],
            pending: [session("b", at: 200)]
        )
        XCTAssertEqual(merged.map(\.id), ["b", "a"])
    }

    func testPendingSessionAlreadyInCloudIsNotDuplicated() {
        let merged = SyncService.merge(
            cloud: [session("a", at: 100), session("b", at: 200)],
            pending: [session("b", at: 200)]
        )
        XCTAssertEqual(merged.map(\.id), ["b", "a"])
    }

    func testEmptyCloudKeepsPendingSessions() {
        let merged = SyncService.merge(cloud: [], pending: [session("a", at: 100)])
        XCTAssertEqual(merged.map(\.id), ["a"])
    }

    func testSessionWithoutRPEStillDecodes() throws {
        let legacy = #"{"id":"x","routine":"Pass A","timestamp":1,"duration_secs":2,"exercises":[],"total_volume":3}"#
        let decoded = try JSONDecoder().decode(Session.self, from: Data(legacy.utf8))
        XCTAssertNil(decoded.rpe)
    }

    func testPendingSessionRoundTripsWithRPE() throws {
        let pending = PendingSession(userId: "u", session: session("a", at: 1, rpe: 7))
        let data = try JSONEncoder().encode([pending])
        XCTAssertEqual(try JSONDecoder().decode([PendingSession].self, from: data), [pending])
    }

    @MainActor
    func testAuthErrorsAreShownInSwedish() {
        struct Fake: LocalizedError { var errorDescription: String? { "Invalid login credentials" } }
        XCTAssertEqual(AuthViewModel.message(for: Fake()), "Fel e-post eller lösenord")
        XCTAssertEqual(
            AuthViewModel.message(for: URLError(.notConnectedToInternet)),
            "Ingen kontakt med servern. Kontrollera uppkopplingen och försök igen."
        )
    }
}

final class ExerciseLibraryTests: XCTestCase {
    func testLibraryLoads() {
        XCTAssertGreaterThan(ExerciseLibrary.all.count, 700)
    }

    func testSwedishSearchFindsBasicLifts() {
        XCTAssertEqual(ExerciseLibrary.search("marklyft").first?.name, "Deadlift")
        XCTAssertEqual(ExerciseLibrary.search("Bänkpress").first?.name, "Bench Press")
        XCTAssertEqual(ExerciseLibrary.search("knäböj").first?.name, "Squats")
        XCTAssertFalse(ExerciseLibrary.search("hantelpress").isEmpty)
        XCTAssertFalse(ExerciseLibrary.search("lutande hantelpress").isEmpty)
    }

    func testEnglishSearchAndPlural() {
        XCTAssertEqual(ExerciseLibrary.search("deadlifts").first?.name, "Deadlift")
        XCTAssertTrue(ExerciseLibrary.search("hip thrust").contains { $0.name == "Barbell Hip Thrust" })
        XCTAssertTrue(ExerciseLibrary.search("xyzzy").isEmpty)
        XCTAssertFalse(ExerciseLibrary.search("row").contains { $0.name.contains("Throw") })
        XCTAssertTrue(ExerciseLibrary.search("chinup").contains { $0.name == "Chin-Up" })
        XCTAssertTrue(ExerciseLibrary.search("pushup").contains { $0.name == "Pushups" })
    }

    func testBigFourNamesExistWithMusclesAndImages() {
        for name in BIG_FOUR {
            let item = ExerciseLibrary.find(name: name)
            XCTAssertNotNil(item, name)
            XCTAssertFalse(item?.primary.isEmpty ?? true, name)
            XCTAssertEqual(item?.imageURLs.count, 2, name)
        }
    }

    func testEveryMuscleIsKnownToStatistics() {
        let muscles = Set(ExerciseLibrary.all.flatMap { $0.primary + $0.secondary })
        for muscle in muscles {
            XCTAssertNotNil(StatsEngine.parseMuscleGroup(muscle), muscle)
        }
    }

    func testOlderRoutineNamesStillFindPhotos() {
        let expected = [
            "Deadlifts": "Deadlift",
            "Hammercurls": "Hammer Curls",
            "Seated Cable Row": "Seated Cable Rows",
            "Utfallssteg": "Dumbbell Lunges",
            "Sidolyft": "Side Lateral Raise",
            "Latsdrag": "Wide-Grip Lat Pulldown",
            "Stående vadpress": "Standing Calf Raises",
            "Dips": "Dips - Triceps Version",
        ] as [String: String?]
        for (old, name) in expected {
            let match = ExerciseLibrary.bestMatch(name: old)
            XCTAssertNotNil(match, old)
            if let name { XCTAssertEqual(match?.name, name, old) }
            print("MATCH \(old) -> \(match?.name ?? "-")")
        }
        XCTAssertNil(ExerciseLibrary.bestMatch(name: "Xyzzy"))
    }

    func testEveryMuscleHasARegionOnTheMuscleMap() {
        let mapped = Set((MusclePaths.parsedFront + MusclePaths.parsedBack).flatMap(\.muscles))
        let muscles = Set(ExerciseLibrary.all.flatMap { $0.primary + $0.secondary })
        for muscle in muscles {
            XCTAssertTrue(mapped.contains(muscle.lowercased()), muscle)
        }
    }

    func testCompoundLiftsCountTowardsTheRightMuscles() {
        func primary(_ name: String) -> [String] { ExerciseLibrary.find(name: name)?.primary ?? [] }
        func secondary(_ name: String) -> [String] { ExerciseLibrary.find(name: name)?.secondary ?? [] }

        XCTAssertEqual(primary("Deadlift"), ["Erector spinae", "Gluteus maximus"])
        XCTAssertEqual(primary("Squats"), ["Quadriceps femoris", "Gluteus maximus"])
        XCTAssertEqual(primary("Romanian Deadlift"), ["Biceps femoris", "Gluteus maximus"])
        XCTAssertEqual(primary("Bent Over Barbell Row"), ["Latissimus dorsi"])
        XCTAssertEqual(primary("Seated Calf Raise"), ["Soleus"])
        XCTAssertTrue(primary("Russian Twist").contains("Obliquus externus abdominis"))
        XCTAssertFalse(secondary("Squats").contains("Gastrocnemius"))
        XCTAssertFalse(secondary("Leg Press").contains("Gastrocnemius"))
    }

    func testWeightHintsFollowEquipment() {
        XCTAssertTrue(Exercise.fromLibrary(ExerciseLibrary.find(name: "Hammer Curls")!, sets: 3, reps: "10").usesTwoDumbbells)
        XCTAssertTrue(Exercise(name: "Sidolyft").usesTwoDumbbells)
        XCTAssertFalse(Exercise.fromLibrary(ExerciseLibrary.find(name: "Bench Press")!, sets: 3, reps: "5").usesTwoDumbbells)
        XCTAssertFalse(Exercise.fromLibrary(ExerciseLibrary.find(name: "One-Arm Dumbbell Row")!, sets: 3, reps: "10").usesTwoDumbbells)
        XCTAssertTrue(Exercise(name: "Utfallssteg").countsBothSides)
        XCTAssertFalse(Exercise(name: "Bench Press").countsBothSides)
    }

    @MainActor
    func testSupersetLinkingSurvivesStaleIndices() {
        let vm = RoutineBuilderViewModel()
        let a = Exercise.fromLibrary(ExerciseLibrary.find(name: "Deadlift")!, sets: 3, reps: "5")
        let b = Exercise.fromLibrary(ExerciseLibrary.find(name: "Bench Press")!, sets: 3, reps: "5")
        vm.passes = [Pass(name: "Pass A", description: "", exercises: [a, b], finishers: [])]

        vm.linkSuperset(exerciseIdx: 0, partnerIdx: 1)
        XCTAssertEqual(vm.passes[0].exercises[0].supersetWith, "Bench Press")
        XCTAssertEqual(vm.passes[0].exercises[1].supersetWith, "Deadlift")

        vm.removeExercise(passIdx: 0, exerciseIdx: 1, isFinisher: false)
        XCTAssertFalse(vm.passes[0].exercises[0].isSuperset)

        // Indices left over from a row that no longer exists must not crash.
        vm.linkSuperset(exerciseIdx: 0, partnerIdx: 1)
        vm.unlinkSuperset(exerciseIdx: 5)
        vm.removeExercise(passIdx: 0, exerciseIdx: 5, isFinisher: false)
        XCTAssertEqual(vm.passes[0].exercises.count, 1)
    }
}
