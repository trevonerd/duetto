import Foundation
import XCTest
@testable import Duetto

final class OnboardingTests: XCTestCase {
    func testMissingBundleCannotStartARoom() {
        let missing = PackageCheck(executables: nil, resources: nil)
        XCTAssertFalse(missing.roomReady)
        XCTAssertFalse(missing.script)
    }

    func testPassiveInventorySeparatesRoomAndLiveRequirements() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let executables = root.appendingPathComponent("MacOS")
        let resources = root.appendingPathComponent("Resources")
        let scripts = resources.appendingPathComponent("Remote Scripts/Duetto")
        try fm.createDirectory(at: executables, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        try fm.createDirectory(at: scripts, withIntermediateDirectories: true)
        func inventory() -> PackageCheck {
            PackageCheck(executables: executables, resources: resources)
        }

        let host = executables.appendingPathComponent("duetto-host")
        let link = executables.appendingPathComponent("duetto-link")
        for file in [host, link] { try Data([1]).write(to: file) }
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: host.path)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: link.path)
        XCTAssertFalse(inventory().roomReady)
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: link.path)
        XCTAssertTrue(inventory().roomReady)
        XCTAssertFalse(inventory().script)
        for file in LiveInstaller.files {
            try Data([1]).write(to: scripts.appendingPathComponent(file))
        }
        XCTAssertTrue(inventory().script)
        try fm.removeItem(at: link)
        try fm.createSymbolicLink(at: link, withDestinationURL: host)
        XCTAssertFalse(inventory().roomReady)
    }
}
