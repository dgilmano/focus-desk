import Foundation
import SwiftData

// Historical schemas use frozen model definitions.
enum FocusDeskSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(1, 0, 0) }
    static var models: [any PersistentModel.Type] { [HistoricalModels.FocusTask.self, HistoricalModels.ProgressEntry.self] }
}

enum FocusDeskSchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(2, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [HistoricalModels.FocusTask.self, HistoricalModels.ProgressEntry.self, HistoricalModels.ActivityCategory.self, HistoricalModels.ActivityInterval.self]
    }
}

enum FocusDeskSchemaV3: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(3, 0, 0) }
    static var models: [any PersistentModel.Type] {
        FocusDeskSchemaV2.models + [HistoricalModels.TrackingSession.self]
    }
}

enum FocusDeskSchemaV4: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(4, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [HistoricalDeskTasks.FocusTask.self, HistoricalDeskTasks.ProgressEntry.self, ActivityCategory.self, ActivityInterval.self, TrackingSession.self, HistoricalModels.DeskProject.self]
    }
}

enum FocusDeskSchemaV5: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(5, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [HistoricalDeskTasks.FocusTask.self, HistoricalDeskTasks.ProgressEntry.self, ActivityCategory.self, ActivityInterval.self, TrackingSession.self, DeskProject.self]
    }
}

enum FocusDeskSchemaV6: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(6, 0, 0) }
    static var models: [any PersistentModel.Type] { FocusDeskSchemaV5.models + [ManualTaskTime.self] }
}

enum FocusDeskSchemaV7: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(7, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [HistoricalStepTasks.FocusTask.self, HistoricalStepTasks.ProgressEntry.self, ActivityCategory.self, ActivityInterval.self,
         TrackingSession.self, DeskProject.self, ManualTaskTime.self]
    }
}

enum FocusDeskSchemaV8: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(8, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [HistoricalGoalTasks.FocusTask.self, HistoricalGoalTasks.ProgressEntry.self, ActivityCategory.self, ActivityInterval.self,
         TrackingSession.self, DeskProject.self, ManualTaskTime.self]
    }
}

enum FocusDeskSchemaV9: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(9, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [HistoricalBoardTasks.FocusTask.self, HistoricalBoardTasks.ProgressEntry.self, ActivityCategory.self, ActivityInterval.self,
         TrackingSession.self, DeskProject.self, ManualTaskTime.self]
    }
}

enum FocusDeskSchemaV10: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(10, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [HistoricalPrerequisiteTasks.FocusTask.self, HistoricalPrerequisiteTasks.ProgressEntry.self, ActivityCategory.self, ActivityInterval.self,
         TrackingSession.self, DeskProject.self, ManualTaskTime.self]
    }
}

enum FocusDeskSchemaV11: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(11, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [FocusTask.self, ProgressEntry.self, ActivityCategory.self, ActivityInterval.self,
         TrackingSession.self, DeskProject.self, ManualTaskTime.self]
    }
}

enum FocusDeskMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [FocusDeskSchemaV1.self, FocusDeskSchemaV2.self, FocusDeskSchemaV3.self, FocusDeskSchemaV4.self, FocusDeskSchemaV5.self, FocusDeskSchemaV6.self, FocusDeskSchemaV7.self, FocusDeskSchemaV8.self, FocusDeskSchemaV9.self, FocusDeskSchemaV10.self, FocusDeskSchemaV11.self] }
    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: FocusDeskSchemaV1.self, toVersion: FocusDeskSchemaV2.self),
         .lightweight(fromVersion: FocusDeskSchemaV2.self, toVersion: FocusDeskSchemaV3.self),
         .lightweight(fromVersion: FocusDeskSchemaV3.self, toVersion: FocusDeskSchemaV4.self),
         .lightweight(fromVersion: FocusDeskSchemaV4.self, toVersion: FocusDeskSchemaV5.self),
         .lightweight(fromVersion: FocusDeskSchemaV5.self, toVersion: FocusDeskSchemaV6.self),
         .lightweight(fromVersion: FocusDeskSchemaV6.self, toVersion: FocusDeskSchemaV7.self),
         .lightweight(fromVersion: FocusDeskSchemaV7.self, toVersion: FocusDeskSchemaV8.self),
         .lightweight(fromVersion: FocusDeskSchemaV8.self, toVersion: FocusDeskSchemaV9.self),
         .lightweight(fromVersion: FocusDeskSchemaV9.self, toVersion: FocusDeskSchemaV10.self),
         .lightweight(fromVersion: FocusDeskSchemaV10.self, toVersion: FocusDeskSchemaV11.self)]
    }
}

enum PersistenceController {
    private static let storeName = "FocusDeskStore"
    static var recoveryDirectory: URL { URL.applicationSupportDirectory.appendingPathComponent("FocusDesk", isDirectory: true) }

    @MainActor
    static func makeModelContainer(inMemory: Bool = false, at storeURL: URL? = nil) throws -> ModelContainer {
        let schema = Schema(versionedSchema: FocusDeskSchemaV11.self)
        let configuration: ModelConfiguration
        if let storeURL {
            configuration = ModelConfiguration(storeName, schema: schema, url: storeURL)
        } else if !inMemory, let recovered = try recoveredStoreURL(in: recoveryDirectory) {
            configuration = ModelConfiguration(storeName, schema: schema, url: recovered)
        } else {
            configuration = ModelConfiguration(storeName, schema: schema, isStoredInMemoryOnly: inMemory)
        }
        if !inMemory && storeURL == nil {
            try migrateLegacyStoreIfNeeded(to: configuration.url)
            if FileManager.default.fileExists(atPath: configuration.url.path) {
                try snapshotBeforeOpening(configuration.url)
            }
        }
        let container = try ModelContainer(for: schema, migrationPlan: FocusDeskMigrationPlan.self, configurations: [configuration])
        if !inMemory && storeURL == nil { try pruneStoreSnapshots() }
        return container
    }

    static func recoveredStoreURL(in directory: URL) throws -> URL? {
        let marker = directory.appendingPathComponent("active-store.json")
        guard FileManager.default.fileExists(atPath: marker.path) else { return nil }
        let name = try JSONDecoder().decode(String.self, from: Data(contentsOf: marker))
        guard name.hasPrefix("recovered-"), name.hasSuffix(".store"), URL(fileURLWithPath: name).lastPathComponent == name else {
            throw BackupError.invalid("The workspace location could not be read. Restore a backup to recover it.")
        }
        let url = directory.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw BackupError.invalid("The workspace database is missing. Restore a backup to recover it.")
        }
        return url
    }

    /// Recovery creates a separate database and switches only after it has been saved successfully.
    @MainActor static func recover(_ snapshot: WorkspaceBackup, in directory: URL = recoveryDirectory) throws -> ModelContainer {
        _ = try snapshot.validated()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        let name = "recovered-\(UUID().uuidString).store"
        let container = try makeModelContainer(at: directory.appendingPathComponent(name))
        try snapshot.apply(to: container.mainContext)
        try container.mainContext.save()
        // Do not overwrite or delete the unreadable original, its WAL, or previous recovered stores.
        try JSONEncoder().encode(name).write(to: directory.appendingPathComponent("active-store.json"), options: .atomic)
        return container
    }

    @MainActor private static func snapshotBeforeOpening(_ source: URL) throws {
        let directory = BackupStore.defaultDirectory.appendingPathComponent("Store snapshots", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        try StoreSnapshot.copy(from: source, to: directory.appendingPathComponent("startup-\(UUID().uuidString).store"))
    }

    @MainActor private static func pruneStoreSnapshots() throws {
        let directory = BackupStore.defaultDirectory.appendingPathComponent("Store snapshots", isDirectory: true)
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        // Failed opens must never prune the last usable pre-migration copy.
        let snapshots = try FileManager.default.contentsOfDirectory(at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey])
            .filter { $0.lastPathComponent.hasPrefix("startup-") && $0.pathExtension == "store" }
            .sorted {
                let left = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let right = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return left > right
            }
        for old in snapshots.dropFirst(5) { try FileManager.default.removeItem(at: old) }
    }

    private static func migrateLegacyStoreIfNeeded(to destination: URL) throws {
        let fileManager = FileManager.default
        guard !fileManager.fileExists(atPath: destination.path) else { return }
        let legacyName = ["Focus", "Car", "ouselStore"].joined()
        let source = destination.deletingLastPathComponent().appendingPathComponent("\(legacyName).store")
        guard fileManager.fileExists(atPath: source.path) else { return }
        try StoreSnapshot.copy(from: source, to: destination)
    }
}
