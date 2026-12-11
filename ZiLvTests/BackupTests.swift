import XCTest
import SwiftData
@testable import ZiLv

final class BackupTests: XCTestCase {
    func testArchiveRoundTripAndCorruption() throws {
        let entries: [(String, Data)] = [("zilv-backup.json", Data("{}".utf8)), ("store/default.store", Data((0..<5000).map { UInt8($0 % 251) })),
                                         ("photos/中文.jpg", Data([0xFF, 0xD8, 0xFF]))]
        let zip = BackupArchive.write(entries)
        let back = try BackupArchive.read(zip)
        XCTAssertEqual(back.map(\.0), entries.map(\.0))
        XCTAssertEqual(back.map(\.1), entries.map(\.1))
        XCTAssertEqual(BackupArchive.crc32(Data("123456789".utf8)), 0xCBF43926, "标准 CRC-32 校验值")
        var bad = zip
        bad[zip.count / 2] ^= 0xFF   // 改坏数据中间的一个字节
        XCTAssertThrowsError(try BackupArchive.read(bad))
        XCTAssertThrowsError(try BackupArchive.read(Data("not a zip".utf8)))
    }

    func testStageRejectsNonBackup() throws {
        let u = FileManager.default.temporaryDirectory.appending(path: "x.zip")
        try BackupArchive.write([("hello.txt", Data("hi".utf8))]).write(to: u)
        XCTAssertThrowsError(try BackupService.stageRestore(from: u))
    }

    func testCSVEscaping() {
        XCTAssertEqual(BackupService.csv([["a", "b,c", "say \"hi\""], ["1", "2", "3"]]), "a,\"b,c\",\"say \"\"hi\"\"\"\n1,2,3")
    }
}

@MainActor
final class BackupRoundTripTests: XCTestCase {
    func testBackupAndRestoreIntoNewStore() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let schema = Schema([UserProfile.self, FoodEntry.self, WorkoutRecord.self, WeightRecord.self])
        let src = dir.appending(path: "a.store")
        do {
            let c = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: src))
            c.mainContext.insert(WeightRecord(date: Date(timeIntervalSince1970: 1_800_000_000), weightKg: 72.5))
            c.mainContext.insert(FoodEntry(meal: .lunch, name: "测试午餐", grams: 300, calories: 650, protein: 35, carbs: 70, fat: 20, source: .database))
            let zip = try BackupService.makeBackup(container: c)
            _ = try BackupService.stageRestore(from: zip)
        }
        XCTAssertTrue(BackupService.hasPendingRestore)
        let dst = dir.appending(path: "b.store")
        BackupService.applyPendingRestoreIfNeeded(store: dst)
        XCTAssertFalse(BackupService.hasPendingRestore, "恢复后清理待恢复目录")
        let c2 = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: dst))
        let weights = try c2.mainContext.fetch(FetchDescriptor<WeightRecord>())
        let foods = try c2.mainContext.fetch(FetchDescriptor<FoodEntry>())
        XCTAssertEqual(weights.first?.weightKg, 72.5)
        XCTAssertEqual(foods.first?.name, "测试午餐")
        try? FileManager.default.removeItem(at: dir)
    }
}
