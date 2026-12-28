import Foundation
import XCTest
@testable import Duetto

final class SessionTests: XCTestCase {
    func testFramesAndToken() throws {
        let token = Wire.token()
        XCTAssertTrue(Wire.validToken(token))
        XCTAssertFalse(Wire.validToken(token + "0"))
        XCTAssertFalse(Wire.validToken(String(repeating: "g", count: 64)))
        let hello = try Wire.frame(Wire.Hello(role: .guest, token: token))
        XCTAssertEqual(try Wire.length(hello.prefix(4)), hello.count - 4)
        XCTAssertThrowsError(try Wire.length(Data([0, 0, 0, 0])))
        XCTAssertThrowsError(try Wire.length(Data([0, 0, 64, 1])))
        XCTAssertThrowsError(try Wire.Message(Data("{}".utf8)))
    }

    func testPrivateGrantAndNoOverwrite() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let settings = ProbeGrant.Settings(port: 41000, token: Wire.token(), role: .guest)
        let grant = try ProbeGrant(settings: settings, home: root)
        let file = root.appendingPathComponent(".duetto/session.json")
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        XCTAssertEqual(attributes[.posixPermissions] as? Int, 0o600)
        XCTAssertThrowsError(try ProbeGrant(settings: settings, home: root))
        XCTAssertTrue(grant.revoke())
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    @MainActor
    func testGuestAgainstRustHost() async throws {
        guard let path = ProcessInfo.processInfo.environment["DUETTO_HOST_BINARY"] else {
            throw XCTSkip("Set DUETTO_HOST_BINARY to the absolute path of the Rust executable.")
        }
        let child = LocalHost()
        let panel = Session()
        defer { panel.stop(); child.stop() }
        let token = Wire.token()
        let port = try await withCheckedThrowingContinuation { (reply: CheckedContinuation<UInt16, Error>) in
            do {
                try child.start(.init(host: Wire.token(), guest: token, epoch: 7),
                                helperURL: URL(fileURLWithPath: path), onReady: { result in
                    guard let result else {
                        reply.resume(throwing: Wire.Failure.invalid)
                        return
                    }
                    reply.resume(returning: result)
                }, onExit: {})
            } catch { reply.resume(throwing: error) }
        }
        panel.join(port: port, token: token)
        for _ in 0..<200 {
            if panel.status != .connecting { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertEqual(panel.status, .online, panel.notice)
        XCTAssertEqual(panel.value, 500_000)
        panel.adjust(to: 670_000)
        panel.finishGesture()
        for _ in 0..<200 {
            if panel.seq == 2 && panel.readback(.guest) == "Panel confirmed" { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertEqual(panel.seq, 2, panel.notice)
        XCTAssertEqual(panel.value, 670_000)
        XCTAssertEqual(panel.readback(.guest), "Panel confirmed")
    }
}
