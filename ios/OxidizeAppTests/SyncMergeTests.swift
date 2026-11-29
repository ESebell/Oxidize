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

final class WgerSearchTests: XCTestCase {
    func testSwedishTermsAreTranslated() {
        XCTAssertEqual(WgerService.englishSearchTerm(for: " Marklyft "), "deadlift")
        XCTAssertEqual(WgerService.englishSearchTerm(for: "Bench Press"), "Bench Press")
    }

    func testExerciseInfoDecodes() throws {
        let json = #"{"results":[{"id":184,"translations":[{"name":"Kreuzheben","language":1},{"name":"Deadlifts","language":2}],"muscles":[{"id":12,"name":"Latissimus dorsi"}],"muscles_secondary":[{"id":8,"name":"Gluteus maximus"}],"equipment":[{"name":"Barbell"}],"images":[{"image":"https://example.com/a.jpg"}],"extra":1}]}"#
        let page = try JSONDecoder().decode(WgerExerciseInfoPage.self, from: Data(json.utf8))
        XCTAssertEqual(page.results.first?.englishName, "Deadlifts")
        XCTAssertEqual(page.results.first?.musclesSecondary.first?.id, 8)
    }

    /// Hits the live Wger API: fails if they change the endpoint again.
    func testLiveSearchFindsDeadlift() async throws {
        let results = try await WgerService.searchExercises(query: "marklyft")
        XCTAssertTrue(results.contains { $0.name == "Deadlifts" })
    }
}
