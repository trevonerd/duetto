import Foundation
import XCTest
@testable import Duetto

final class TunnelTests: XCTestCase {
    private let hostID = String(repeating: "a7", count: 32)
    private let secret = String(repeating: "b2", count: 32)

    func testInviteBoundaries() throws {
        for relay in UInt8(0)...3 {
            let code = "duetto2:\(hostID):\(relay):\(secret)"
            let parsed = try XCTUnwrap(InternetInvite(code))
            XCTAssertEqual(parsed.code, code)
            XCTAssertEqual(parsed.id, hostID)
            XCTAssertEqual(parsed.key, secret)
            XCTAssertEqual(parsed.relay, relay)
        }
        let credential = InternetInvite.credential(secret)
        XCTAssertTrue(Wire.validToken(credential))
        XCTAssertNotEqual(credential, secret)
        XCTAssertEqual(credential, InternetInvite.credential(secret))
        XCTAssertNotEqual(credential, InternetInvite.credential(hostID))
        XCTAssertNotEqual(InternetInvite.derive(secret, "guest"), InternetInvite.derive(secret, "other"))
    }

    func testRejectsMalformedInvites() {
        for relay in ["01", "00", "4", "-1", "255", "+1", " 1", "", "1.0", "9999999999999"] {
            XCTAssertNil(InternetInvite("duetto2:\(hostID):\(relay):\(secret)"))
        }
        for field in [hostID.uppercased(), "127.0.0.1", "example.org", "", String(hostID.dropFirst()),
                      hostID + "a", String(repeating: "x", count: 64), String(repeating: "é", count: 32)] {
            XCTAssertNil(InternetInvite("duetto2:\(field):1:\(secret)"))
            XCTAssertNil(InternetInvite("duetto2:\(hostID):1:\(field)"))
        }
        let code = "duetto2:\(hostID):1:\(secret)"
        XCTAssertNil(InternetInvite(code + ":extra"))
        XCTAssertNil(InternetInvite(code + "\n"))
        XCTAssertNil(InternetInvite("duetto1:\(hostID):1:\(secret)"))
        XCTAssertNil(InternetInvite("DUETTO2:\(hostID):1:\(secret)"))
        XCTAssertNil(InternetInvite(String(repeating: "A", count: 145)))
    }

    @MainActor
    func testStartupErrorsStayOfflineAndClearCredentials() async {
        let session = Session()
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        session.startInternet(hostURL: missing, linkURL: missing)
        XCTAssertEqual(session.status, .offline)
        XCTAssertTrue(session.invitation.isEmpty)
        XCTAssertTrue(session.notice.contains("duetto-host"))
        session.joinInternet(invite: "invalid", linkURL: missing)
        XCTAssertEqual(session.status, .offline)
        XCTAssertTrue(session.notice.contains("invitation"))
        session.joinInternet(invite: "duetto2:\(hostID):1:\(secret)", linkURL: missing)
        XCTAssertEqual(session.status, .offline)
        XCTAssertTrue(session.notice.contains("duetto-link"))
        XCTAssertFalse(session.notice.contains(secret))
        session.stop()
        XCTAssertTrue(session.connectingText.isEmpty)
    }

    @MainActor
    private func waitFor(_ check: () -> Bool) async throws {
        for _ in 0..<1200 {
            if check() { return }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        throw NSError(domain: "TunnelTests.timeout", code: 1)
    }

    /// Setting both variables opts in to a real network test using public n0 relays.
    @MainActor
    func testInternetHostAndGuest() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let hostPath = env["DUETTO_HOST_BINARY"], let linkPath = env["DUETTO_LINK_BINARY"] else {
            throw XCTSkip("Set DUETTO_HOST_BINARY and DUETTO_LINK_BINARY to opt into the network rehearsal.")
        }
        let hostURL = URL(fileURLWithPath: hostPath)
        let linkURL = URL(fileURLWithPath: linkPath)
        let host = Session()
        let guest = Session()
        defer { guest.stop(); host.stop() }
        host.startInternet(hostURL: hostURL, linkURL: linkURL)
        try await waitFor { host.status != .connecting }
        XCTAssertEqual(host.status, .online, host.notice)
        guard host.status == .online else { return }
        XCTAssertTrue(InternetInvite(host.invitation) != nil)
        guest.joinInternet(invite: host.invitation, linkURL: linkURL)
        try await waitFor { guest.status != .connecting }
        XCTAssertEqual(guest.status, .online, guest.notice)
        guard guest.status == .online else { return }
        host.adjust(to: 640_000)
        host.finishGesture()
        try await waitFor { host.seq == 2 && guest.seq == 2 && host.readback(.guest) == "Panel confirmed" }
        XCTAssertEqual(guest.value, 640_000)
        guest.adjust(to: 320_000)
        guest.finishGesture()
        try await waitFor { host.seq == 4 && guest.seq == 4 && guest.readback(.host) == "Panel confirmed" }
        XCTAssertEqual(host.value, 320_000)
        host.stop()
        XCTAssertTrue(host.invitation.isEmpty)
        try await waitFor { guest.status == .offline }
    }
}
