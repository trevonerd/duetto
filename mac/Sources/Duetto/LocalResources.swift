import Darwin
import Foundation

/// A staging file with mode 0600 is linked into place without replacing another session.
struct ProbeGrant {
    struct Settings: Encodable {
        let port: UInt16
        let token: String
        let role: Role
    }
    enum Failure: Error { case folder, create, write, publish }
    private let file: URL
    private let inode: ino_t
    private let device: dev_t

    init(settings: Settings, home: URL = FileManager.default.homeDirectoryForCurrentUser) throws {
        let dir = home.appendingPathComponent(".duetto", isDirectory: true)
        let data = try JSONEncoder().encode(settings)
        guard mkdir(dir.path, 0o700) == 0 || errno == EEXIST else { throw Failure.folder }
        var info = stat()
        guard lstat(dir.path, &info) == 0, (info.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR),
              info.st_uid == getuid(), (info.st_mode & 0o777) == 0o700 else { throw Failure.folder }
        let staging = dir.appendingPathComponent(".grant-" + UUID().uuidString)
        let fd = open(staging.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw Failure.create }
        defer {
            close(fd)
            unlink(staging.path)
        }
        guard fchmod(fd, 0o600) == 0, fstat(fd, &info) == 0 else { throw Failure.create }
        inode = info.st_ino
        device = info.st_dev
        let count = data.withUnsafeBytes { bytes in
            Darwin.write(fd, bytes.baseAddress, bytes.count)
        }
        guard count == data.count else { throw Failure.write }
        file = dir.appendingPathComponent("session.json")
        guard link(staging.path, file.path) == 0 else { throw Failure.publish }
    }

    @discardableResult
    func revoke() -> Bool {
        var info = stat()
        guard lstat(file.path, &info) == 0 else { return errno == ENOENT }
        guard info.st_ino == inode, info.st_dev == device else { return false }
        return unlink(file.path) == 0 || errno == ENOENT
    }
}

/// Keep the configuration off the process command line, environment, disk and logs.
final class LocalHost {
    struct Startup: Encodable {
        let host, guest: String
        let epoch: UInt64
    }
    private struct Ready: Decodable { let port: UInt16 }
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()

    func start(_ settings: Startup, helperURL: URL? = nil, onReady: @escaping (UInt16?) -> Void,
               onExit: @escaping () -> Void) throws {
        let folder = Bundle.main.executableURL?.deletingLastPathComponent()
        guard let helper = helperURL ?? folder?.appendingPathComponent("duetto-host"),
              FileManager.default.isExecutableFile(atPath: helper.path) else {
            throw CocoaError(.fileNoSuchFile)
        }
        process.executableURL = helper
        process.arguments = ["--port", "0"]
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { _ in DispatchQueue.main.async { onExit() } }
        let line = try JSONEncoder().encode(settings) + Data([10])
        try process.run()
        try input.fileHandleForWriting.write(contentsOf: line)
        let reader = output.fileHandleForReading
        DispatchQueue.global(qos: .userInitiated).async {
            let port = Self.readPort(reader)
            DispatchQueue.main.async { onReady(port) }
        }
    }

    private static func readPort(_ handle: FileHandle) -> UInt16? {
        var line = Data()
        while line.count < 256 {
            guard let byte = try? handle.read(upToCount: 1), !byte.isEmpty else { return nil }
            if byte.first == 10 { return try? JSONDecoder().decode(Ready.self, from: line).port }
            line.append(byte)
        }
        return nil
    }

    func stop() {
        try? input.fileHandleForWriting.close()
        if process.isRunning { process.terminate() }
    }
}
