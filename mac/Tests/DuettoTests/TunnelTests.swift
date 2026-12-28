import Foundation
import XCTest
@testable import Duetto

final class TunnelTests: XCTestCase {
    func testInviteBoundaries() throws {
        let secret = Wire.token()
        let invite = try XCTUnwrap(RemoteInvite(host: "100.64.0.1", port: 51111, secret: secret))
        XCTAssertEqual(RemoteInvite(" " + invite.code + "\n")?.code, invite.code)
        XCTAssertNotEqual(RemoteInvite.credential(secret), secret)
        XCTAssertNotEqual(RemoteInvite.derive(secret, "tls"), RemoteInvite.derive(secret, "guest"))
        for ip in ["100.63.255.255", "100.128.0.1", "127.0.0.1", "192.168.1.1", "1.1.1.1",
                   "100.65.0.256", "100.065.0.1", "100.65.0.1.", "example.org", "::1"] {
            XCTAssertNil(RemoteInvite("duetto1:\(ip):49180:\(secret)"))
        }
        XCTAssertNil(RemoteInvite("duetto1:100.64.0.1:22:\(secret)"))
        XCTAssertNil(RemoteInvite(invite.code + ":extra"))
        XCTAssertNil(RemoteInvite(invite.code + "a"))
    }

    @MainActor
    private func waitFor(_ check: () -> Bool) async throws {
        for _ in 0..<600 {
            if check() { return }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        throw NSError(domain: "TunnelTests.timeout", code: 1)
    }

    @MainActor
    private func start(_ tunnel: RoomTunnel, _ direction: RoomTunnel.Direction, _ key: String) async throws -> UInt16 {
        var port: UInt16?
        var failed = false
        try tunnel.start(direction, localIP: "127.0.0.1", secret: key,
                         onReady: { port = $0 }, onFailure: { failed = true })
        try await waitFor { failed || port != nil }
        return try XCTUnwrap(port)
    }

    @MainActor
    func testBothDirectionsWithTLSAndWrongKey() async throws {
        guard let path = ProcessInfo.processInfo.environment["DUETTO_HOST_BINARY"] else {
            throw XCTSkip("Set DUETTO_HOST_BINARY to enable the real server.")
        }
        let process = LocalHost()
        let guest = Session()
        let sender = RoomTunnel(), receiver = RoomTunnel(), wrong = RoomTunnel()
        defer {
            guest.stop(); wrong.stop(); receiver.stop(); sender.stop(); process.stop()
        }
        let secret = Wire.token(), hostSecret = Wire.token()
        let credentials = RemoteInvite.credential(secret)
        var ready: UInt16?
        try process.start(.init(host: hostSecret, guest: credentials, epoch: 11),
                          helperURL: URL(fileURLWithPath: path), onReady: { ready = $0 }, onExit: {})
        try await waitFor { ready != nil }
        let rustPort = try XCTUnwrap(ready)
        let vpnPort = try await start(sender, .host(rustPort: rustPort), secret)
        let route = RoomTunnel.Direction.guest(host: "127.0.0.1", port: vpnPort)
        let badPort = try await start(wrong, route, Wire.token())
        guest.join(port: badPort, token: credentials)
        try await waitFor { guest.status != .connecting }
        XCTAssertEqual(guest.status, .offline)
        wrong.stop()
        let forwardedPort = try await start(receiver, route, secret)
        guest.join(port: forwardedPort, token: credentials)
        try await waitFor { guest.status != .connecting }
        XCTAssertEqual(guest.status, .online, guest.notice)
        guard guest.status == .online else { return }
        guest.adjust(to: 600_000)
        guest.finishGesture()
        try await waitFor { guest.seq == 2 && guest.readback(.guest) == "Panel confirmed" }
        XCTAssertEqual(guest.value, 600_000)
        let probe = Process()
        let input = Pipe()
        probe.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        probe.arguments = ["python3", root.appendingPathComponent("scripts/tunnel_probe.py").path]
        probe.standardInput = input
        let config: [String: Any] = [
            "host": ["port": rustPort, "token": hostSecret] as [String: Any],
            "guest": ["port": forwardedPort, "token": credentials] as [String: Any]
        ]
        try probe.run()
        defer { if probe.isRunning { probe.terminate() } }
        try input.fileHandleForWriting.write(contentsOf: JSONSerialization.data(withJSONObject: config))
        try input.fileHandleForWriting.close()
        try await waitFor { !probe.isRunning }
        XCTAssertEqual(probe.terminationStatus, 0)
        try await waitFor { guest.seq == 6 }
        XCTAssertEqual(guest.value, 170_000)
        sender.stop()
        try await waitFor { guest.status == .offline }
    }
}
