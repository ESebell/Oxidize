import Foundation

@MainActor
@Observable
final class DashboardViewModel {
    var isLoading = true
    var activeRoutine: SavedRoutine?
    var totalStats = TotalStats()
    var recentSessions: [Session] = []
    var pausedWorkout: PausedWorkout?
    var displayName: String = ""
    var showConfirmDialog = false
    var pendingPassName = ""
    var syncStatus = "pending"

    private var isRunning = false

    func loadData() async {
        // Launch, pull-to-refresh and return-to-foreground can overlap.
        guard !isRunning else { return }
        isRunning = true
        defer { isRunning = false }
        isLoading = true
        syncStatus = "pending"

        // Start sync
        StorageService.shared.resetSyncStatus()
        await SyncService.shared.syncFromCloud()
        syncStatus = StorageService.shared.getSyncStatus()

        // HealthKit: only prompts when a needed type has never been asked for.
        await HealthKitService.shared.requestAuthorizationIfNeeded()
        if let hkData = await HealthKitService.shared.fetchLatestBodyweight() {
            var db = StorageService.shared.loadData()
            let localTimestamp = db.bodyweightHistory.map(\.timestamp).max() ?? 0
            let hkTimestamp = Int64(hkData.date.timeIntervalSince1970)
            if hkTimestamp > localTimestamp {
                db.setBodyweight(hkData.weight)
                StorageService.shared.saveData(db)
            }
        }

        // Load local data
        let db = StorageService.shared.loadData()
        totalStats = db.getTotalStats()
        recentSessions = db.getRecentSessions(limit: 5)
        pausedWorkout = StorageService.shared.loadPausedWorkout()
        displayName = StorageService.shared.loadDisplayName() ?? ""

        // Load active routine — always refresh from cloud, fall back to cache
        if let routine = try? await SupabaseService.shared.getActiveRoutine() {
            activeRoutine = routine
            StorageService.shared.saveActiveRoutine(routine)
        } else if let routine = StorageService.shared.loadActiveRoutine() {
            activeRoutine = routine
        } else {
            activeRoutine = nil
        }

        isLoading = false
    }

    func startWorkout(passName: String) -> String? {
        if pausedWorkout != nil && pausedWorkout?.routineName != passName {
            pendingPassName = passName
            showConfirmDialog = true
            return nil
        }
        return passName
    }

    func confirmStartNew() -> String {
        StorageService.shared.clearPausedWorkout()
        pausedWorkout = nil
        showConfirmDialog = false
        return pendingPassName
    }

    func resumeWorkout() -> String? {
        pausedWorkout?.routineName
    }
}
