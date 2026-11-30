import Foundation

@MainActor
@Observable
final class SyncService {
    static let shared = SyncService()

    private init() {}

    private var isSyncing = false

    func syncFromCloud() async {
        // Launch, pull-to-refresh and return-to-foreground can overlap; one sync at a time.
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        do {
            try await doSync()
            StorageService.shared.markSyncSuccess()
            print("Synced from Supabase")
        } catch {
            StorageService.shared.markSyncFailed()
            print("Sync failed: \(error)")
        }
    }

    private func doSync() async throws {
        guard let userId = SupabaseService.shared.currentUserId else {
            print("SYNC ABORTED: not logged in")
            return
        }
        print("SYNC START - User: \(userId)")

        // Upload workouts that failed to reach the cloud earlier.
        await uploadPendingSessions(userId: userId)

        // If the sessions fetch fails we abort and keep the local cache untouched.
        let cloudSessions = try await SupabaseService.shared.fetchSessions()
        let local = StorageService.shared.loadData()
        let cloudWeights = try? await SupabaseService.shared.fetchLastWeights()
        let cloudBw = try? await SupabaseService.shared.fetchBodyweight()
        let cloudDisplayName = await SupabaseService.shared.fetchDisplayName()

        // Save display name if fetched
        if let name = cloudDisplayName {
            StorageService.shared.saveDisplayName(name)
            if var session = StorageService.shared.loadAuthSession() {
                session.user.displayName = name
                StorageService.shared.saveAuthSession(session)
            }
        }

        print("CLOUD: \(cloudSessions.count) sessions")

        // Cloud-first, but anything still waiting in the upload queue is kept.
        let pending = StorageService.shared.loadPendingSessions()
            .filter { $0.userId == userId }
            .map(\.session)
        var db = Database()
        db.lastWeights = cloudWeights ?? local.lastWeights
        db.bodyweight = cloudBw?.0 ?? local.bodyweight
        db.bodyweightHistory = cloudBw?.1 ?? local.bodyweightHistory
        for session in Self.pendingNotInCloud(cloud: cloudSessions, pending: pending) {
            db.addSession(session) // also restores last weights from the pending workout
        }
        db.sessions = Self.merge(cloud: cloudSessions, pending: pending)

        StorageService.shared.saveData(db)

        print("SYNC COMPLETE: \(db.sessions.count) sessions")
    }

    /// Cloud sessions plus queued sessions the cloud does not have yet, newest first.
    nonisolated static func merge(cloud: [Session], pending: [Session]) -> [Session] {
        (cloud + pendingNotInCloud(cloud: cloud, pending: pending))
            .sorted { $0.timestamp > $1.timestamp }
    }

    nonisolated static func pendingNotInCloud(cloud: [Session], pending: [Session]) -> [Session] {
        let cloudIds = Set(cloud.map(\.id))
        return pending.filter { !cloudIds.contains($0.id) }.sorted { $0.timestamp < $1.timestamp }
    }

    /// Retries every queued workout for this user. Entries stay queued until confirmed.
    func uploadPendingSessions(userId: String) async {
        for entry in StorageService.shared.loadPendingSessions() where entry.userId == userId {
            if await SupabaseService.shared.saveSessionToCloud(entry.session, attempts: 1) {
                StorageService.shared.removePendingSession(id: entry.session.id)
                for ex in entry.session.exercises {
                    if let lastSet = ex.sets.last {
                        await SupabaseService.shared.saveWeightToCloud(
                            exerciseName: ex.name, weight: lastSet.weight, reps: lastSet.reps
                        )
                    }
                }
                print("Uploaded queued session \(entry.session.id)")
            }
        }
    }
}
