import Foundation
import LiveCaptionCore

extension PipelineChecks {
    // 单一设置文件：Key 不落盘、未知字段保留、旧修订不覆盖、旧版配置可直接读取、越界外观收回
    func testSettingsStoreSingleFileContract() throws {
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:dir) }
        let url=dir.appendingPathComponent("settings.json")
        let store=SettingsStore(url:url)
        XCTAssertNil(try store.read())
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        try Data(#"{"_说明":"手写备注","pipeline":"translate","apiKey":"plain-google","bailianAPIKey":"plain-bailian","translateProvider":"bailian"}"#.utf8).write(to:url)
        var snapshot=try store.read()!
        XCTAssertEqual(snapshot.configuration.pipeline,.translate)
        XCTAssertEqual(snapshot.configuration.apiKey,"")
        XCTAssertEqual(snapshot.configuration.bailianAPIKey,"")
        snapshot.configuration.apiKey="runtime-key";snapshot.configuration.bailianTransport = .websocket
        snapshot.interface.fontSize=33;snapshot.aiSummary.enabled=true
        let accepted=try store.write(snapshot,revision:2)
        XCTAssertTrue(accepted)
        let text=try String(contentsOf:url)
        XCTAssertFalse(text.contains("plain-google") || text.contains("plain-bailian") || text.contains("runtime-key") || text.contains("\"apiKey\""))
        XCTAssertTrue(text.contains("手写备注"))
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath:url.path)[.posixPermissions] as? Int,0o600)
        let reread=try store.read()!
        XCTAssertEqual(reread.configuration.bailianTransport,.websocket)
        XCTAssertEqual(reread.interface.fontSize,33)
        XCTAssertTrue(reread.aiSummary.enabled)
        var stale=reread;stale.interface.fontSize=18
        let staleAccepted=try store.write(stale,revision:1)
        XCTAssertFalse(staleAccepted)
        XCTAssertEqual(try store.read()!.interface.fontSize,33)
        // 旧版配置文件（没有界面分组）与手写越界值
        let legacy=try SettingsStore.decode(Data(#"{"pipeline":"transcribe","transcribeProvider":"whisperKit","interface":{"fontSize":99,"opacity":0.1}}"#.utf8))
        XCTAssertEqual(legacy.configuration.provider,.whisperKit)
        XCTAssertEqual(legacy.interface.fontSize,44)
        XCTAssertEqual(legacy.interface.opacity,0.45)
        XCTAssertEqual(legacy.interface.volume,0.7)
        // 无法解析的文件改名保留，不被覆盖
        try Data("{ broken".utf8).write(to:url)
        var failed=false
        do { _ = try store.read() } catch { failed=true }
        XCTAssertTrue(failed)
        let backup=store.setAsideUnreadableFile()
        XCTAssertNotNil(backup)
        XCTAssertEqual(backup.flatMap { try? String(contentsOf:$0) },"{ broken")
        XCTAssertFalse(FileManager.default.fileExists(atPath:url.path))
    }
}
