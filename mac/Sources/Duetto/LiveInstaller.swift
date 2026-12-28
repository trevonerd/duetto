import AppKit
import Darwin
import SwiftUI

enum LiveInstaller {
    enum Outcome { case installed, identical }
    enum Failure: LocalizedError {
        case running, library, resource, conflict, write

        var errorDescription: String? {
            switch self {
            case .running: return "Quit Ableton Live completely before installing the Control Surface."
            case .library: return "Choose your existing Ableton User Library. Use a writable folder you own, without symbolic links."
            case .resource: return "The bundled Control Surface is incomplete. Use the complete Duetto app."
            case .conflict: return "A different Duetto installation or a link exists in Remote Scripts. Back it up and move it aside before retrying. Nothing was replaced."
            case .write: return "Could not install the script. Check free space and write access to your User Library."
            }
        }
    }

    static let files = ["__init__.py", "binding.py", "session.py", "wire.py"]
    static var defaultLibrary: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Music/Ableton/User Library", isDirectory: true)
    }

    @MainActor static func liveIsRunning() -> Bool {
        NSWorkspace.shared.runningApplications.contains { app in
            let identifier = app.bundleIdentifier?.lowercased() ?? ""
            let name = app.localizedName?.lowercased() ?? ""
            return identifier.hasPrefix("com.ableton.live") || name.hasPrefix("ableton live")
        }
    }

    // Open every component independently. Children are resolved against the pinned parent.
    private static let directoryFlags = O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC

    private static func openDirectory(_ url: URL, failure: Failure) throws -> Int32 {
        guard url.isFileURL, url.path.hasPrefix("/") else { throw failure }
        var fd = open("/", directoryFlags)
        guard fd >= 0 else { throw failure }
        // Foundation can shorten /private/var to /var even after resolving
        // symlinks. Spell Apple's fixed aliases out without following any link.
        var parts = url.pathComponents.dropFirst().map { $0 }
        if parts.first == "var" || parts.first == "tmp" { parts.insert("private", at: 0) }
        for part in parts {
            guard part != "..", part != ".", !part.contains("/") else {
                close(fd)
                throw failure
            }
            let child = openat(fd, part, directoryFlags)
            close(fd)
            guard child >= 0 else { throw failure }
            fd = child
        }
        return fd
    }

    private static func ownedDirectory(_ fd: Int32) -> Bool {
        var info = stat()
        return fstat(fd, &info) == 0 && info.st_uid == getuid() && (info.st_mode & 0o022) == 0
    }

    private static func readFile(_ dir: Int32, _ name: String, failure: Failure) throws -> Data {
        let fd = openat(dir, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw failure }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
              info.st_size > 0, info.st_size <= 256 * 1024 else { throw failure }
        var bytes = Data(count: Int(info.st_size))
        let count = bytes.withUnsafeMutableBytes { raw in Darwin.read(fd, raw.baseAddress, raw.count) }
        guard count == bytes.count else { throw failure }
        return bytes
    }

    private static func checkExisting(_ dir: Int32, expected: [String: Data]) throws {
        guard ownedDirectory(dir) else { throw Failure.conflict }
        // Reject unrelated files, but tolerate ordinary Python bytecode created by Live.
        let copy = dup(dir)
        guard copy >= 0 else { throw Failure.conflict }
        guard let stream = fdopendir(copy) else {
            close(copy)
            throw Failure.conflict
        }
        defer { closedir(stream) }
        while true {
            errno = 0
            guard let entry = readdir(stream) else {
                guard errno == 0 else { throw Failure.conflict }
                break
            }
            let name = withUnsafeBytes(of: entry.pointee.d_name) {
                String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self)
            }
            if name == "." || name == ".." { continue }
            if name == "__pycache__" {
                let cache = openat(dir, name, directoryFlags)
                guard cache >= 0 else { throw Failure.conflict }
                close(cache)
            } else if expected[name] == nil {
                throw Failure.conflict
            }
        }
        for (name, body) in expected {
            guard try readFile(dir, name, failure: .conflict) == body else { throw Failure.conflict }
        }
    }

    static func install(source: URL, library: URL, isRunning: () -> Bool) throws -> Outcome {
        guard !isRunning() else { throw Failure.running }
        let src = try openDirectory(source, failure: .resource)
        defer { close(src) }
        var payload: [String: Data] = [:]
        for name in files { payload[name] = try readFile(src, name, failure: .resource) }

        let root = try openDirectory(library, failure: .library)
        defer { close(root) }
        guard ownedDirectory(root) else { throw Failure.library }
        guard mkdirat(root, "Remote Scripts", 0o700) == 0 || errno == EEXIST else { throw Failure.write }
        let parent = openat(root, "Remote Scripts", directoryFlags)
        guard parent >= 0 else { throw Failure.conflict }
        defer { close(parent) }
        guard ownedDirectory(parent) else { throw Failure.library }
        let current = openat(parent, "Duetto", directoryFlags)
        if current >= 0 {
            defer { close(current) }
            try checkExisting(current, expected: payload)
            return .identical
        }
        guard errno == ENOENT else { throw Failure.conflict }

        let stage = ".Duetto-" + UUID().uuidString
        guard mkdirat(parent, stage, 0o700) == 0 else { throw Failure.write }
        let temporary = openat(parent, stage, directoryFlags)
        guard temporary >= 0 else { throw Failure.write }
        var published = false
        defer {
            if !published {
                for name in files { unlinkat(temporary, name, 0) }
                unlinkat(parent, stage, AT_REMOVEDIR)
            }
            close(temporary)
        }
        for (name, bytes) in payload {
            let fd = openat(temporary, name, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC | O_NOFOLLOW, 0o600)
            guard fd >= 0 else { throw Failure.write }
            let count = bytes.withUnsafeBytes { raw in Darwin.write(fd, raw.baseAddress, raw.count) }
            let result = close(fd)
            guard count == bytes.count, result == 0 else { throw Failure.write }
        }
        try checkExisting(temporary, expected: payload)
        guard !isRunning() else { throw Failure.running }
        guard renameatx_np(parent, stage, parent, "Duetto", UInt32(RENAME_EXCL)) == 0 else {
            throw errno == EEXIST ? Failure.conflict : Failure.write
        }
        published = true
        return .installed
    }
}

@MainActor
struct LiveInstallButton: View {
    private let onInstalled: () -> Void

    init(onInstalled: @escaping () -> Void = {}) {
        self.onInstalled = onInstalled
    }

    @State private var showing = false
    @State private var library = LiveInstaller.defaultLibrary
    @State private var result: LiveInstaller.Outcome?
    @State private var problem: String?

    var body: some View {
        Button("Install Live script…") {
            result = nil
            problem = nil
            showing = true
        }
        .sheet(isPresented: $showing, onDismiss: {
            if result != nil { onInstalled() }
        }) {
            VStack(alignment: .leading, spacing: 16) {
                Text(result == nil ? "Install the Live 12 Control Surface" : "Control Surface ready")
                    .font(.title2.bold())
                if let result {
                    Text(result == .installed ? "Duetto was installed in your User Library." : "An identical copy is already installed.")
                    Text("Open Live → Settings → Link, Tempo & MIDI. Select Duetto as a Control Surface with no MIDI ports. The probe stays off until you enable it.")
                } else {
                    Text("Quit Live first. Duetto will add four Python files to Remote Scripts/Duetto in the User Library below. Your Sets stay untouched.")
                    Button("Choose User Library…") {
                        let picker = NSOpenPanel()
                        picker.title = "Choose your Ableton User Library"
                        picker.prompt = "Choose library"
                        picker.canChooseFiles = false
                        picker.canChooseDirectories = true
                        picker.canCreateDirectories = false
                        picker.allowsMultipleSelection = false
                        picker.resolvesAliases = false
                        if picker.runModal() == .OK, let selected = picker.url {
                            library = selected
                            problem = nil
                        }
                    }
                }
                Text(library.path).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                if let problem { Text(problem).foregroundColor(.orange) }
                HStack {
                    Spacer()
                    Button(result == nil ? "Cancel" : "Done") { showing = false }
                        .keyboardShortcut(.cancelAction)
                    if result == nil {
                        Button("Install") { install() }.keyboardShortcut(.defaultAction)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: 432).padding(24)
        }
    }

    private func install() {
        do {
            guard let resources = Bundle.main.resourceURL else { throw LiveInstaller.Failure.resource }
            result = try LiveInstaller.install(
                source: resources.appendingPathComponent("Remote Scripts/Duetto"),
                library: library,
                isRunning: { LiveInstaller.liveIsRunning() }
            )
            problem = nil
        } catch { problem = error.localizedDescription }
    }
}
