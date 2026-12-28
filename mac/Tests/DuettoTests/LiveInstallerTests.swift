import Foundation
import XCTest
@testable import Duetto

final class LiveInstallerTests: XCTestCase {
    let fm = FileManager.default
    private var temp: URL!
    private var source: URL { temp.appendingPathComponent("Source") }
    private var library: URL { temp.appendingPathComponent("User Library") }
    private var parent: URL { library.appendingPathComponent("Remote Scripts") }
    private var installed: URL { parent.appendingPathComponent("Duetto") }

    override func setUpWithError() throws {
        temp = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        for directory in [source, library] {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true,
                                   attributes: [.posixPermissions: 0o700])
        }
        for file in LiveInstaller.files {
            try Data(file.utf8).write(to: source.appendingPathComponent(file))
        }
    }

    override func tearDownWithError() throws {
        if let temp { try fm.removeItem(at: temp) }
    }

    private func install() throws -> LiveInstaller.Outcome {
        try LiveInstaller.install(source: source, library: library, isRunning: { false })
    }

    func testFreshAndIdenticalWithPythonCache() throws {
        XCTAssertEqual(try install(), .installed)
        let cache = installed.appendingPathComponent("__pycache__")
        try fm.createDirectory(at: cache, withIntermediateDirectories: false)
        try Data([1]).write(to: cache.appendingPathComponent("binding.pyc"))
        XCTAssertEqual(try install(), .identical)
    }

    func testNeverReplaceModifiedFilesOrExtraContent() throws {
        _ = try install()
        let extra = installed.appendingPathComponent("other.py")
        try Data([1]).write(to: extra)
        XCTAssertThrowsError(try install())
        try fm.removeItem(at: extra)
        let changed = installed.appendingPathComponent("binding.py")
        try Data([2]).write(to: changed)
        XCTAssertThrowsError(try install())
        XCTAssertEqual(try Data(contentsOf: changed), Data([2]))
    }

    func testRunningLivePreventsChangesAndLateLaunchCancelsInstallation() throws {
        XCTAssertThrowsError(try LiveInstaller.install(source: source, library: library, isRunning: { true }))
        XCTAssertFalse(fm.fileExists(atPath: parent.path))
        var checks = 0
        XCTAssertThrowsError(try LiveInstaller.install(source: source, library: library) {
            checks += 1
            return checks > 1
        })
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: parent.path), [])
    }

    func testSymbolicLinksRejected() throws {
        try fm.createSymbolicLink(at: parent, withDestinationURL: source)
        XCTAssertThrowsError(try install())
        XCTAssertFalse(fm.fileExists(atPath: source.appendingPathComponent("Duetto").path))
        try fm.removeItem(at: parent)
        _ = try install()
        let target = installed.appendingPathComponent("session.py")
        try fm.removeItem(at: target)
        try fm.createSymbolicLink(at: target, withDestinationURL: source.appendingPathComponent("session.py"))
        XCTAssertThrowsError(try install())
    }
}
