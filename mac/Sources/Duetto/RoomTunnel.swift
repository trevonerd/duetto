import CryptoKit
import Darwin
import Foundation
import Network
import Security

/// Only canonical CGNAT IPv4 addresses from point-to-point tunnel interfaces.
/// Address detection is a routing hint. Authentication is independent of it.
enum PrivateNetwork {
    static func valid(_ ip: String) -> Bool {
        let parts = ip.split(separator: ".", omittingEmptySubsequences: false)
        let bytes = parts.compactMap { UInt8($0) }
        return bytes.count == 4 && bytes[0] == 100 && (64...127).contains(bytes[1])
            && bytes.map { String($0) }.joined(separator: ".") == ip
    }

    static func address() -> String? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let head else { return nil }
        defer { freeifaddrs(head) }
        var results = Set<String>()
        var cursor: UnsafeMutablePointer<ifaddrs>? = head
        while let ptr = cursor {
            let item = ptr.pointee
            cursor = item.ifa_next
            guard let addr = item.ifa_addr, addr.pointee.sa_family == AF_INET,
                  item.ifa_flags & UInt32(IFF_UP) != 0,
                  String(cString: item.ifa_name).hasPrefix("utun") else { continue }
            var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(addr, socklen_t(addr.pointee.sa_len), &buffer, socklen_t(buffer.count),
                              nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let ip = String(cString: buffer)
            if valid(ip) { results.insert(ip) }
        }
        return results.count == 1 ? results.first : nil
    }
}

struct RemoteInvite {
    let host: String
    let port: UInt16
    let secret: String
    var code: String { "duetto1:\(host):\(port):\(secret)" }

    init?(host: String, port: UInt16, secret: String) {
        guard PrivateNetwork.valid(host), port >= 1024, Wire.validToken(secret) else { return nil }
        self.host = host
        self.port = port
        self.secret = secret
    }

    init?(_ code: String) {
        guard code.utf8.count <= 128 else { return nil }
        let fields = code.trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: ":")
        guard fields.count == 4, fields[0] == "duetto1", let port = UInt16(fields[2]),
              String(port) == fields[2] else { return nil }
        self.init(host: fields[1], port: port, secret: fields[3])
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

/// The host accepts TLS on its VPN address only. The guest accepts plain TCP
/// only on loopback. Each local client gets a distinct authenticated TLS stream.
@MainActor
final class RoomTunnel {
    enum Direction {
        case host(rustPort: UInt16)
        case guest(host: String, port: UInt16)
    }
    private var listener: NWListener?
    private var pairs = [UUID: TunnelStream]()
    private var started = false

    static func parameters(secret: String? = nil) throws -> NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        guard let secret else { return NWParameters(tls: nil, tcp: tcp) }
        let tls = NWProtocolTLS.Options()
        let options = tls.securityProtocolOptions
        guard let suite = tls_ciphersuite_t(rawValue: 0x00A8) else { throw Wire.Failure.invalid }
        // TLS_PSK_WITH_AES_128_GCM_SHA256. The public PSK identity is constant.
        sec_protocol_options_set_min_tls_protocol_version(options, .TLSv12)
        sec_protocol_options_set_max_tls_protocol_version(options, .TLSv12)
        sec_protocol_options_append_tls_ciphersuite(options, suite)
        let key = RemoteInvite.derive(secret, "tls").withUnsafeBytes { DispatchData(bytes: $0) }
        let identity = Data("Duetto/1".utf8).withUnsafeBytes { DispatchData(bytes: $0) }
        sec_protocol_options_add_pre_shared_key(options, key as __DispatchData, identity as __DispatchData)
        return NWParameters(tls: tls, tcp: tcp)
    }

    func start(_ direction: Direction, localIP: String, secret: String,
               onReady: @escaping (UInt16) -> Void, onFailure: @escaping () -> Void) throws {
        guard listener == nil, Wire.validToken(secret) else { throw Wire.Failure.invalid }
        let hostMode: Bool
        switch direction {
        case .host: hostMode = true
        case .guest: hostMode = false
        }
        let settings = try Self.parameters(secret: hostMode ? secret : nil)
        settings.requiredLocalEndpoint = .hostPort(host: NWEndpoint.Host(hostMode ? localIP : "127.0.0.1"),
                                                   port: .any)
        let server = try NWListener(using: settings)
        listener = server
        server.stateUpdateHandler = { [weak self, weak server] state in
            DispatchQueue.main.async { [weak self, weak server] in
                guard let self, let server, self.listener === server else { return }
                switch state {
                case .ready:
                    guard !self.started else { return }
                    guard let port = server.port?.rawValue, port > 0 else { onFailure(); return }
                    self.started = true
                    onReady(port)
                case .waiting, .failed, .cancelled: onFailure()
                default: break
                }
            }
        }
        server.newConnectionHandler = { [weak self, weak server] incoming in
            DispatchQueue.main.async { [weak self, weak server] in
                guard let self, let server, self.listener === server, self.pairs.count < 6,
                      case .hostPort(let peer, _) = incoming.endpoint,
                      case .ipv4(let address) = peer else { incoming.cancel(); return }
                let ip = address.rawValue.map { String($0) }.joined(separator: ".")
                guard (hostMode && localIP != "127.0.0.1") ? PrivateNetwork.valid(ip) : ip == "127.0.0.1"
                else { incoming.cancel(); return }
                let id = UUID()
                let pair = TunnelStream(incoming) { [weak self] in self?.pairs[id] = nil }
                self.pairs[id] = pair
                pair.open {
                    let destination: String
                    let number: UInt16
                    let config: NWParameters
                    switch direction {
                    case .host(let port):
                        destination = "127.0.0.1"
                        number = port
                        config = try Self.parameters()
                    case .guest(let host, let port):
                        destination = host
                        number = port
                        config = try Self.parameters(secret: secret)
                        config.requiredLocalEndpoint = .hostPort(host: NWEndpoint.Host(localIP), port: .any)
                    }
                    guard let port = NWEndpoint.Port(rawValue: number) else { throw Wire.Failure.invalid }
                    return NWConnection(host: NWEndpoint.Host(destination), port: port, using: config)
                }
            }
        }
        server.start(queue: .main)
        DispatchQueue.main.asyncAfter(deadline: .now()+8) { [weak self, weak server] in
            guard let self, let server, self.listener === server, !self.started else { return }
            onFailure()
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        started = false
        for pair in Array(pairs.values) { pair.close() }
        pairs.removeAll()
    }
}

@MainActor
private final class TunnelStream {
    private let source: NWConnection
    private var destination: NWConnection?
    private var closed = false
    private var connected = false
    private let ended: () -> Void

    init(_ source: NWConnection, ended: @escaping () -> Void) {
        self.source = source
        self.ended = ended
    }

    func open(makeDestination: @escaping () throws -> NWConnection) {
        DispatchQueue.main.asyncAfter(deadline: .now()+9) { [weak self] in
            if self?.connected == false { self?.close() }
        }
        source.stateUpdateHandler = { [weak self] state in
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.closed else { return }
                switch state {
                case .ready:
                    guard self.destination == nil else { return }
                    // Wait for inbound TLS authentication before opening a Rust socket.
                    guard let remote = try? makeDestination() else { self.close(); return }
                    self.destination = remote
                    remote.stateUpdateHandler = { [weak self] state in
                        DispatchQueue.main.async { [weak self] in
                            guard let self, !self.closed, let dest = self.destination else { return }
                            switch state {
                            case .ready:
                                guard !self.connected else { return }
                                self.connected = true
                                self.pump(self.source, dest)
                                self.pump(dest, self.source)
                            case .failed, .cancelled: self.close()
                            default: break
                            }
                        }
                    }
                    remote.start(queue: .main)
                case .failed, .cancelled: self.close()
                default: break
                }
            }
        }
        source.start(queue: .main)
    }

    // One bounded read per direction. Resume only after the send completes.
    private func pump(_ from: NWConnection, _ to: NWConnection) {
        guard !closed else { return }
        from.receive(minimumIncompleteLength: 1, maximumLength: 16384) {
            [weak self] bytes, _, complete, error in
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.closed else { return }
                guard error == nil, let bytes, !bytes.isEmpty else { self.close(); return }
                to.send(content: bytes, completion: .contentProcessed { [weak self] error in
                    DispatchQueue.main.async { [weak self] in
                        guard let self else { return }
                        if error != nil || complete { self.close() }
                        else { self.pump(from, to) }
                    }
                })
            }
        }
    }

    func close() {
        guard !closed else { return }
        closed = true
        source.cancel()
        destination?.cancel()
        ended()
    }
}
