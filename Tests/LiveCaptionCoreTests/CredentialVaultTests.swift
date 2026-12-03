import Foundation
import LiveCaptionCore

extension PipelineChecks {
    // 凭据加密落盘：不出现明文、权限 600/700、换机器密钥无法解密、空值删除
    func testCredentialVaultEncryptsAndIsolates() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("LiveCaption")
        let file = dir.appendingPathComponent("credentials.sealed")
        let vault = CredentialVault(fileURL:file,keyMaterial:Data("device-a".utf8))
        XCTAssertNil(vault.load("local.livecaption.google"))
        XCTAssertTrue(vault.save("  google-secret-value \n",for:"local.livecaption.google"))
        XCTAssertTrue(vault.save("bailian-secret-value",for:"local.livecaption.bailian"))
        XCTAssertEqual(vault.load("local.livecaption.google"),"google-secret-value")
        let raw = try Data(contentsOf:file)
        XCTAssertNil(raw.range(of:Data("google-secret-value".utf8)))
        XCTAssertNil(raw.range(of:Data("local.livecaption".utf8)))
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath:file.path)[.posixPermissions] as? Int,0o600)
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath:dir.path)[.posixPermissions] as? Int,0o700)
        // 新实例读同一文件（相当于重启或重新打包）仍可解密
        XCTAssertEqual(CredentialVault(fileURL:file,keyMaterial:Data("device-a".utf8)).load("local.livecaption.bailian"),"bailian-secret-value")
        // 另一台机器的密钥无法解密
        XCTAssertNil(CredentialVault(fileURL:file,keyMaterial:Data("device-b".utf8)).load("local.livecaption.bailian"))
        XCTAssertTrue(vault.save("",for:"local.livecaption.google"))
        XCTAssertNil(vault.load("local.livecaption.google"))
        XCTAssertEqual(vault.load("local.livecaption.bailian"),"bailian-secret-value")
    }
}
