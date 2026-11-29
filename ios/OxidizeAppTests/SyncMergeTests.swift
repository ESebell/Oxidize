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
}
