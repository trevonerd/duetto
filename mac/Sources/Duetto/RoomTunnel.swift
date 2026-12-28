import CryptoKit
import Foundation

/// Deliberately no URLs, hostnames or user-supplied network addresses in invites.
struct InternetInvite {
    let id: String
    let relay: UInt8
    let key: String
    var code: String { "duetto2:\(id):\(relay):\(key)" }

    init?(id: String, relay: UInt8, key: String) {
        guard Wire.validToken(id), Wire.validToken(key), relay <= 3 else { return nil }
        self.id = id
        self.relay = relay
        self.key = key
    }

    init?(_ code: String) {
        guard code.utf8.count <= 144 else { return nil }
        let fields = code.components(separatedBy: ":")
        guard fields.count == 4, fields[0] == "duetto2",
              let relay = UInt8(fields[2]), String(relay) == fields[2] else { return nil }
        self.init(id: fields[1], relay: relay, key: fields[3])
    }

    static func derive(_ secret: String, _ purpose: String) -> Data {
        let key = HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: Data(secret.utf8)),
            info: Data(("Duetto/1/" + purpose).utf8), outputByteCount: 32)
        return key.withUnsafeBytes { Data($0) }
    }

    static func credential(_ secret: String) -> String {
        derive(secret, "guest").map { String(format: "%02x", $0) }.joined()
    }
}

/// One process per session. Startup uses a private pipe, never command-line arguments.
/// Keep stdin open until the session ends. The child can detect parent exit by EOF.
final class RoomTunnel {
    enum Direction {
        case host(port: UInt16, key: String)
        case guest(InternetInvite)
    }
    enum Ready {
        case host(InternetInvite)
        case guest(UInt16)
    }
    private struct Startup: Encodable {
        let role: Role
        let key: String
        let port: UInt16?
        let id: String?
        let relay: UInt8?
    }
    private struct Response: Decodable {
        let id: String?
        let relay: UInt8?
        let port: UInt16?
    }

    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()

    func start(_ direction: Direction, helperURL: URL?,
               onReady: @escaping (Ready?) -> Void, onExit: @escaping () -> Void) throws {
        let folder = Bundle.main.executableURL?.deletingLastPathComponent()
        guard let helper = helperURL ?? folder?.appendingPathComponent("duetto-link"),
              FileManager.default.isExecutableFile(atPath: helper.path) else {
            throw CocoaError(.fileNoSuchFile)
        }
        let settings: Startup
        switch direction {
        case .host(let port, let key):
            guard port > 0, Wire.validToken(key) else { throw Wire.Failure.invalid }
            settings = Startup(role: .host, key: key, port: port, id: nil, relay: nil)
        case .guest(let invite):
            settings = Startup(role: .guest, key: invite.key, port: nil, id: invite.id, relay: invite.relay)
        }
        let line = try JSONEncoder().encode(settings) + Data([10])
        process.executableURL = helper
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { _ in DispatchQueue.main.async { onExit() } }
        try process.run()
        try input.fileHandleForWriting.write(contentsOf: line)
        let reader = output.fileHandleForReading
        DispatchQueue.global(qos: .userInitiated).async {
            let ready = Self.readResponse(reader, direction)
            DispatchQueue.main.async { onReady(ready) }
        }
    }

    private static func readResponse(_ reader: FileHandle, _ direction: Direction) -> Ready? {
        var line = Data()
        while line.count < 512 {
            guard let byte = try? reader.read(upToCount: 1), !byte.isEmpty else { return nil }
            if byte.first != 10 { line.append(byte); continue }
            guard let response = try? JSONDecoder().decode(Response.self, from: line) else { return nil }
            switch direction {
            case .host(_, let key):
                guard response.port == nil, let id = response.id, let relay = response.relay,
                      let invite = InternetInvite(id: id, relay: relay, key: key) else { return nil }
                return .host(invite)
            case .guest:
                guard response.id == nil, response.relay == nil,
                      let port = response.port, port > 0 else { return nil }
                return .guest(port)
            }
        }
        return nil
    }

    func stop() {
        try? input.fileHandleForWriting.close()
        if process.isRunning { process.terminate() }
    }
}
