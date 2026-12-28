import Foundation

enum Role: String, Codable, CaseIterable {
    case host, guest
    var name: String { rawValue.capitalized }
    var other: Role { self == .host ? .guest : .host }
}

enum Wire {
    enum Failure: Error { case size, invalid }
    static let maxLength = 16_384

    static func frame<T: Encodable>(_ message: T) throws -> Data {
        let body = try JSONEncoder().encode(message)
        guard (1...maxLength).contains(body.count) else { throw Failure.size }
        var n = UInt32(body.count).bigEndian
        return withUnsafeBytes(of: &n) { Data($0) } + body
    }

    static func length(_ header: Data) throws -> Int {
        guard header.count == 4 else { throw Failure.size }
        let size = header.reduce(0) { ($0 << 8) | Int($1) }
        guard (1...maxLength).contains(size) else { throw Failure.size }
        return size
    }

    static func validToken(_ token: String) -> Bool {
        token.utf8.count == 64 && token.utf8.allSatisfy {
            (48...57).contains($0) || (97...102).contains($0)
        }
    }

    static func token() -> String {
        var random = SystemRandomNumberGenerator()
        return (0..<32).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max, using: &random)) }.joined()
    }

    struct Hello: Encodable {
        let type = "hello"
        let v = 1
        let role: Role
        let token: String
        let client = "panel"
    }

    struct Ack: Encodable {
        let type = "ack"
        let seq: UInt64
        let value: UInt32
    }

    enum Phase: String, Codable { case begin, update, end }

    struct Gesture: Codable {
        let v: Int
        let epoch: UInt64
        let target: UInt64
        let generation: UInt64
        let counter: UInt64
        let touch: UInt64
        let phase: Phase
        let value: UInt32

        init(epoch: UInt64, counter: UInt64, touch: UInt64, phase: Phase, value: UInt32) {
            v = 1
            target = 10
            generation = 1
            self.epoch = epoch
            self.counter = counter
            self.touch = touch
            self.phase = phase
            self.value = value
        }
    }

    struct Snapshot: Decodable {
        let seq: UInt64
        let epoch: UInt64
        let value: UInt32
        let host, guest, host_live, guest_live: Bool
        let host_counter, guest_counter: UInt64

        func counter(_ role: Role) -> UInt64 { role == .host ? host_counter : guest_counter }
        func connected(_ role: Role) -> Bool { role == .host ? host : guest }
        func live(_ role: Role) -> Bool { role == .host ? host_live : guest_live }
    }

    struct Commit: Decodable {
        let seq: UInt64
        let author: Role
        let op: Gesture
    }

    struct Reject: Decodable {
        let seq, counter: UInt64
        let reason: String
        let value: UInt32
    }

    struct Readback: Decodable {
        let role: Role
        let client: String
        let seq: UInt64
        let value: UInt32
    }

    enum Message {
        case state(Snapshot)
        case commit(Commit)
        case reject(Reject)
        case ack(Readback)

        private struct Header: Decodable { let type: String }

        init(_ body: Data) throws {
            let decoder = JSONDecoder()
            switch try decoder.decode(Header.self, from: body).type {
            case "state":
                let state = try decoder.decode(Snapshot.self, from: body)
                guard state.value <= 1_000_000 else { throw Failure.invalid }
                self = .state(state)
            case "commit":
                let commit = try decoder.decode(Commit.self, from: body)
                let op = commit.op
                guard op.v == 1, op.target == 10, op.generation == 1, op.value <= 1_000_000,
                      op.touch > 0, op.counter >= op.touch else { throw Failure.invalid }
                self = .commit(commit)
            case "reject":
                let reject = try decoder.decode(Reject.self, from: body)
                guard reject.value <= 1_000_000 else { throw Failure.invalid }
                self = .reject(reject)
            case "ack":
                let readback = try decoder.decode(Readback.self, from: body)
                guard ["panel", "live"].contains(readback.client), readback.value <= 1_000_000 else {
                    throw Failure.invalid
                }
                self = .ack(readback)
            default:
                throw Failure.invalid
            }
        }
    }
}
