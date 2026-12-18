import Foundation
import SwiftData

/// 기록 파일 자리 — 앱 그룹 폴더가 아니라 앱 자신의 Application Support.
///
/// 예전에는 SwiftData 가 앱 그룹 entitlement 를 보고 파일을 그룹 폴더에 두었다. 공유 폴더의 파일을
/// 잠근 채 앱이 잠들면 iOS 가 `0xdead10cc` 로 앱을 끈다. 위젯 · 워치는 이 파일을 열지 않으므로
/// (위젯은 그룹 UserDefaults 만 읽는다) 앱 폴더로 옮긴다.
///
/// 처음 한 번만 옛 파일을 새 자리로 **복사**한다. 옛 파일은 백업으로 남긴다.
/// 복사가 실패하면 새 자리에 생긴 조각을 지우고 이번 실행은 옛 자리를 연다 — 다음 실행에서 다시 시도한다.
/// 저장소를 열기 전에 메인 스레드에서 한 번 돈다. 보통 기록 파일은 수백 KB 라 금방이지만,
/// 기록이 아주 많으면(수십 MB) 첫 실행이 그만큼 늦어진다.
enum StoreLocation {
    static let appGroup = "group.com.Ysoup.CoolTime.shared"
    static let fileName = "default.store"
    static let movedKey = "storeMovedOutOfAppGroup"

    /// 옛 자리 — 앱 그룹 폴더의 저장 파일. 옮긴 뒤에도 지우지 않는다(`StoreRecovery` 가 읽는다).
    static let groupURL: URL? = FileManager.default
        .containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
        .appending(path: "Library/Application Support/\(fileName)")

    /// 이번 실행이 열 저장 파일. 필요하면 옛 파일을 먼저 옮겨 둔다.
    static let url: URL = resolve(old: groupURL, new: URL.applicationSupportDirectory.appending(path: fileName))

    /// 옛 자리(`old`)의 파일을 새 자리(`new`)로 한 번만 복사하고, 열 자리를 돌려준다.
    static func resolve(old: URL?, new: URL, defaults: UserDefaults = .standard,
                        fileManager fm: FileManager = .default) -> URL {
        let newDir = new.deletingLastPathComponent()
        try? fm.createDirectory(at: newDir, withIntermediateDirectories: true)   // 새 설치엔 폴더가 없다
        guard !defaults.bool(forKey: movedKey) else { return new }
        guard let old, old != new, fm.fileExists(atPath: old.path),
              !fm.fileExists(atPath: new.path) else {
            defaults.set(true, forKey: movedKey)
            return new
        }
        let oldDir = old.deletingLastPathComponent()
        let name = old.lastPathComponent
        let base = old.deletingPathExtension().lastPathComponent
        // 본 파일은 맨 끝에 옮긴다 — 본 파일이 새 자리에 있으면 옮기기가 끝난 것이다.
        let names = [name + "-wal", name + "-shm", ".\(base)_SUPPORT", ".\(name)_SUPPORT", "ckAssetFiles", name]
            .filter { fm.fileExists(atPath: oldDir.appending(path: $0).path) }
        // 같은 볼륨의 임시 폴더에 다 복사한 뒤 이름만 바꿔 넣는다(이름 바꾸기는 한 번에 끝난다).
        let staging = newDir.appending(path: ".storeMigration")
        do {
            try? fm.removeItem(at: staging)
            try fm.createDirectory(at: staging, withIntermediateDirectories: true)
            for item in names {
                try fm.copyItem(at: oldDir.appending(path: item), to: staging.appending(path: item))
            }
            for item in names {
                let target = newDir.appending(path: item)
                try? fm.removeItem(at: target)   // 끊긴 지난 시도가 남긴 조각
                try fm.moveItem(at: staging.appending(path: item), to: target)
            }
            try? fm.removeItem(at: staging)
            defaults.set(true, forKey: movedKey)
            return new
        } catch {
            print("⚠️ 기록 파일을 옮기지 못해 이번 실행은 옛 자리를 엽니다: \(error)")
            try? fm.removeItem(at: staging)
            for item in names { try? fm.removeItem(at: newDir.appending(path: item)) }
            return old
        }
    }
}

/// 앱 그룹 시절의 기록을 한 번 되찾는다.
///
/// 위젯 전 판을 쓰던 사람은 앱 폴더에 `default.store` 가 이미 있어서, `StoreLocation` 이 앱 그룹의 파일을
/// 복사하지 않고 앱 폴더 것을 열었다. 앱 그룹 시절에 쌓은 기록은 그룹 파일에만 남아 안 보였다.
/// 그 파일을 읽어 지금 저장소에 **없는 id 만** 더한다 — iCloud 로 이미 메워진 사람에게는 아무것도 더하지 않는다.
///
/// 그룹 파일은 건드리지 않는다. 임시 폴더에 복사해 그 사본을 연다(옛 스키마면 사본만 고쳐진다).
/// 복사 · 저장이 실패하면 열쇠를 남기지 않아 다음 실행에서 다시 한다. 사본을 열 수 없으면(못 읽는 스키마) 그만둔다.
enum StoreRecovery {
    static let doneKey = "recoveredAppGroupStore.v1"

    /// 되찾아 더한 행 수. 할 일이 없었거나 이미 했으면 0.
    @discardableResult
    static func run(into container: ModelContainer, opened: URL, group: URL?,
                    defaults: UserDefaults = .standard, fileManager fm: FileManager = .default) -> Int {
        guard !defaults.bool(forKey: doneKey) else { return 0 }
        guard let group, fm.fileExists(atPath: group.path) else {
            defaults.set(true, forKey: doneKey)   // 그룹 파일이 없다 — 되찾을 것이 없다
            return 0
        }
        // 이번 실행이 그룹 파일을 바로 열었다(옮기기가 실패) — 기록은 보인다. 옮긴 뒤에 다시 본다.
        guard group.standardizedFileURL != opened.standardizedFileURL else { return 0 }

        let scratch = fm.temporaryDirectory.appending(path: "StoreRecovery-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: scratch) }
        let copy: URL
        do {
            copy = try copyStore(group, to: scratch, fileManager: fm)
        } catch {
            print("⚠️ 앱 그룹 기록을 복사하지 못해 다음에 다시 봅니다: \(error)")
            return 0
        }

        let source: ModelContainer
        do {
            source = try ModelContainer(
                for: container.schema,
                configurations: ModelConfiguration(schema: container.schema, url: copy, cloudKitDatabase: .none)
            )
        } catch {
            print("⚠️ 앱 그룹 기록을 열 수 없어 되찾기를 그만둡니다: \(error)")
            defaults.set(true, forKey: doneKey)
            return 0
        }

        do {
            let added = try merge(from: ModelContext(source), into: ModelContext(container))
            defaults.set(true, forKey: doneKey)
            return added
        } catch {
            print("⚠️ 앱 그룹 기록을 옮기지 못해 다음에 다시 봅니다: \(error)")
            return 0
        }
    }

    /// 지금 저장소에 없는 id 의 쿨타임만 더한다.
    static func merge(from source: ModelContext, into target: ModelContext) throws -> Int {
        let ids = Set(try target.fetch(FetchDescriptor<CooldownItem>()).map(\.id))
        var added = 0
        for old in try source.fetch(FetchDescriptor<CooldownItem>()) where !ids.contains(old.id) {
            let item = CooldownItem(name: old.name, emoji: old.emoji, cooldownDuration: old.cooldownDuration,
                                    estimatedCost: old.estimatedCost, category: old.category)
            item.id = old.id
            item.lastUsedDate = old.lastUsedDate
            item.isActive = old.isActive
            item.createdAt = old.createdAt
            item.totalUseCount = old.totalUseCount
            item.breakCount = old.breakCount
            item.usageHistory = old.usageHistory
            target.insert(item)
            added += 1
        }
        if target.hasChanges { try target.save() }
        return added
    }

    /// 저장 파일과 곁 파일(-wal · -shm · 외부 저장 폴더)을 `folder` 에 복사하고 사본의 주소를 돌려준다.
    private static func copyStore(_ store: URL, to folder: URL, fileManager fm: FileManager) throws -> URL {
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let dir = store.deletingLastPathComponent()
        let name = store.lastPathComponent
        let base = store.deletingPathExtension().lastPathComponent
        for item in [name, name + "-wal", name + "-shm", ".\(base)_SUPPORT", ".\(name)_SUPPORT"]
        where fm.fileExists(atPath: dir.appending(path: item).path) {
            try fm.copyItem(at: dir.appending(path: item), to: folder.appending(path: item))
        }
        return folder.appending(path: name)
    }
}
