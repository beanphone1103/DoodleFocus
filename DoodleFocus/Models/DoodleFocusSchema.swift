import Foundation
import SwiftData
import os

// MARK: - Versioned Schemas
//
// ⚠️ 已知技術債（出貨前必補）：
// 下列 VersionedSchema 直接引用「目前 live 的 @Model 型別」(TodoTask.self 等)，
// 而非各版本的「定義快照」。這代表只要任何 @Model 改了欄位，
// V1 / V1_1 的定義也會被『回溯改寫』——版本識別碼沒變、實際 schema 卻變了，
// 舊裝置升級時就可能再次撞到 store 不相容而開不起來。
//
// 正確做法（出貨前重構）：把每個版本的 model 定義「複製」成巢狀型別，例如
//   enum DoodleFocusSchemaV1_1 { @Model final class TodoTask { ... 當時的欄位 ... } }
// 讓每一版都是凍結的快照，再用 .custom / .lightweight stage 串接。
// 在此之前，下方的 DoodleFocusStore 提供執行期防護網，確保即使遇到不相容
// 也不會 fatalError 崩潰，而是備份舊 store 後以新 store 開啟。

enum DoodleFocusSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            TodoTask.self,
            SubTask.self,
            DailyMission.self,
            PetStatus.self,
            TaskTag.self
        ]
    }
}

enum DoodleFocusSchemaV1_1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 1, 0) }

    static var models: [any PersistentModel.Type] {
        [
            TodoTask.self,
            SubTask.self,
            DailyMission.self,
            PetStatus.self,
            TaskTag.self,
            FocusSessionLog.self
        ]
    }
}

enum DoodleFocusMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [DoodleFocusSchemaV1.self, DoodleFocusSchemaV1_1.self]
    }

    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: DoodleFocusSchemaV1.self, toVersion: DoodleFocusSchemaV1_1.self)
        ]
    }
}

enum DoodleFocusSchema {
    /// 目前使用中的版本化 schema（單一事實來源）。
    static var current: any VersionedSchema.Type { DoodleFocusSchemaV1_1.self }

    static var currentModels: [any PersistentModel.Type] {
        DoodleFocusSchemaV1_1.models
    }
}

// MARK: - Resilient Store

/// ModelContainer 建立的統一入口，帶升級失敗防護網。
///
/// 設計目標：**升級舊資料時即使 migration 失敗，也絕不讓 App 直接崩潰**。
/// 失敗時的退場順序：
///   1. 正常建立（套用 migrationPlan，成功即保留使用者資料）。
///   2. 失敗 → 把現有 store 檔備份到 Application Support/CorruptedStores/<時間戳>/
///      （是「搬移」不是刪除，資料仍可事後人工救回），再以全新 store 重建。
///   3. 連全新 store 都失敗 → 退到 in-memory store，確保至少能開起來。
enum DoodleFocusStore {

    private static let logger = Logger(subsystem: "name.ben.DoodleFocus", category: "SwiftDataStore")

    /// 建立正式（落地）的 ModelContainer，含三段式防護。
    static func makeContainer(
        schema: Schema,
        migrationPlan: SchemaMigrationPlan.Type
    ) throws -> ModelContainer {
        do {
            return try ModelContainer(for: schema, migrationPlan: migrationPlan)
        } catch {
            logger.error("ModelContainer 首次建立失敗（疑似 schema 不相容 / migration 無法推斷）：\(String(describing: error), privacy: .public)")
            backupExistingStore()
            do {
                let container = try ModelContainer(for: schema, migrationPlan: migrationPlan)
                logger.notice("已備份舊 store 並以全新 store 重建成功。")
                return container
            } catch {
                logger.fault("全新 store 仍建立失敗，退回 in-memory：\(String(describing: error), privacy: .public)")
                let memory = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
                return try ModelContainer(for: schema, migrationPlan: migrationPlan, configurations: memory)
            }
        }
    }

    /// 把目前的預設 store 檔（default.store 及其 -wal / -shm）搬到備份資料夾。
    /// 搬移而非刪除，保留事後人工救援的可能。
    private static func backupExistingStore() {
        let fm = FileManager.default
        guard let appSupport = try? fm.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: false
        ) else {
            logger.error("找不到 Application Support 目錄，無法備份舊 store。")
            return
        }

        let stamp = ISO8601DateFormatter().string(from: Date())
            .replacingOccurrences(of: ":", with: "-")
        let backupDir = appSupport
            .appendingPathComponent("CorruptedStores", isDirectory: true)
            .appendingPathComponent(stamp, isDirectory: true)

        var movedAny = false
        for suffix in ["", "-wal", "-shm"] {
            let src = appSupport.appendingPathComponent("default.store\(suffix)")
            guard fm.fileExists(atPath: src.path) else { continue }
            do {
                if !fm.fileExists(atPath: backupDir.path) {
                    try fm.createDirectory(at: backupDir, withIntermediateDirectories: true)
                }
                try fm.moveItem(at: src, to: backupDir.appendingPathComponent("default.store\(suffix)"))
                movedAny = true
            } catch {
                logger.error("備份 store 檔 default.store\(suffix, privacy: .public) 失敗：\(String(describing: error), privacy: .public)")
            }
        }
        if movedAny {
            logger.notice("舊 store 已備份至：\(backupDir.path, privacy: .public)")
        }
    }
}
