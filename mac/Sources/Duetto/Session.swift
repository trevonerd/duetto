import AppKit
import Foundation
import Network
import SwiftUI

/// The panel is an endpoint, never the sequencer. All handlers run on the main queue.
@MainActor
final class Session: ObservableObject {
    enum Status { case offline, connecting, online }
    @Published private(set) var status = Status.offline
    @Published private(set) var role = Role.host
    @Published private(set) var snapshot: Wire.Snapshot?
    @Published private(set) var port: UInt16 = 0
    @Published private(set) var seq: UInt64 = 0
    @Published private(set) var value: UInt32 = 0
    @Published private(set) var author: Role?
    @Published private(set) var notice = ""
    @Published private(set) var grant: ProbeGrant?
    @Published private var readbacks: [String: UInt64] = [:]
    private var endpoint: NWConnection?
    private var host: LocalHost?
    private var token = ""
    private(set) var invitation = ""
    private var tunnel: RoomTunnel?
    @Published private(set) var connectingText = ""
    private var expectedEpoch: UInt64?
    private var counter: UInt64 = 0
    private var touch: UInt64?
    private var pendingValue: UInt32?
    private var nextUpdate: DispatchWorkItem?
    private var endIdle: DispatchWorkItem?
    private var sessionID = UUID()
    private var queued = 0
    private var lastMessage = ProcessInfo.processInfo.systemUptime
    private var watchdog: DispatchWorkItem?

    var liveHere: Bool { snapshot?.live(role) == true }
    var writable: Bool { status == .online && !liveHere && grant == nil }


    func readback(_ peer: Role) -> String {
        guard let state = snapshot, state.connected(peer) else { return "Offline" }
        let client = state.live(peer) ? "live" : "panel"
        let label = state.live(peer) ? "Live" : "Panel"
        if readbacks[peer.rawValue + client] == seq { return label + " confirmed" }
        return label + " connected"
    }

    /// Called only on explicit Host action. No network activity occurs during setup.
    func startInternet(hostURL: URL? = nil, linkURL: URL? = nil) {
        guard status == .offline else { return }
        let id = sessionID
        role = .host
        connectingText = "Starting the room engine…"
        status = .connecting
        notice = ""
        token = Wire.token()
        let key = Wire.token()
        let guest = InternetInvite.credential(key)
        let epoch = UInt64.random(in: 1..<(1 << 52))
        expectedEpoch = epoch
        let child = LocalHost()
        host = child
        scheduleStartupTimeout()
        do {
            try child.start(.init(host: token, guest: guest, epoch: epoch), helperURL: hostURL,
                            onReady: { [weak self] port in
                guard let self, self.sessionID == id else { return }
                guard let port, port > 0 else {
                    self.stop("The room engine could not start. Open a complete copy of Duetto.app.")
                    return
                }
                self.connectingText = "Preparing an encrypted invitation…"
                self.openLink(.host(port: port, key: key), helperURL: linkURL)
            }, onExit: { [weak self] in
                guard let self, self.sessionID == id else { return }
                self.stop("The room engine stopped. Start a new room.")
            })
        } catch {
            stop("Could not start duetto-host. Check the app bundle and its signature.")
        }
    }

    func joinInternet(invite: String, linkURL: URL? = nil) {
        guard status == .offline else { return }
        guard let remote = InternetInvite(invite) else {
            notice = "Paste the complete duetto2: invitation."
            return
        }
        role = .guest
        connectingText = "Finding the host and opening an encrypted connection…"
        status = .connecting
        notice = ""
        token = InternetInvite.credential(remote.key)
        scheduleStartupTimeout()
        openLink(.guest(remote), helperURL: linkURL)
    }

    private func scheduleStartupTimeout() {
        let id = sessionID
        let timeout = DispatchWorkItem { [weak self] in
            guard let self, self.sessionID == id, self.status == .connecting else { return }
            self.stop("Room setup timed out. Check internet access and try again. A relay may be unavailable.")
        }
        watchdog = timeout
        DispatchQueue.main.asyncAfter(deadline: .now()+35, execute: timeout)
    }

    private func openLink(_ direction: RoomTunnel.Direction, helperURL: URL?) {
        let id = sessionID
        let link = RoomTunnel()
        tunnel = link
        do {
            try link.start(direction, helperURL: helperURL, onReady: { [weak self] response in
                guard let self, self.sessionID == id else { return }
                switch (direction, response) {
                case let (.host(port, _), .some(.host(invite))):
                    self.invitation = invite.code
                    self.connect(port)
                case let (.guest(_), .some(.guest(port))):
                    self.connect(port)
                default:
                    self.stop("Could not open the room link. Check your connection and relay availability.")
                }
            }, onExit: { [weak self] in
                guard let self, self.sessionID == id else { return }
                self.stop("The room link stopped. Check internet access, the invitation and relay availability.")
            })
        } catch {
            stop("Could not start duetto-link. Check the app bundle and its signature.")
        }
    }

    func join(port: UInt16, token: String) {
        guard status == .offline, port > 0, Wire.validToken(token) else { return }
        status = .connecting
        role = .guest
        notice = ""
        self.token = token
        connect(port)
    }

    func copyInvite() {
        guard status == .online, role == .host, !invitation.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        guard pasteboard.setString(invitation, forType: .string) else {
            notice = "Could not copy the invitation."
            return
        }
        let change = pasteboard.changeCount
        notice = "Invitation copied. Send it privately. Clipboard clears in 60 seconds."
        DispatchQueue.main.asyncAfter(deadline: .now()+60) {
            if NSPasteboard.general.changeCount == change { NSPasteboard.general.clearContents() }
        }
    }

    func enableProbe() {
        guard status == .online, grant == nil, !liveHere else { return }
        finishGesture()
        do {
            grant = try ProbeGrant(settings: .init(port: port, token: token, role: role))
            notice = ""
        } catch {
            notice = "Check ~/.duetto permissions (0700) or an existing session.json. No file was replaced."
        }
    }

    func disableProbe() {
        if let grant, !grant.revoke() {
            notice = "Could not remove the Live grant. Check ~/.duetto/session.json before continuing."
        } else {
            grant = nil
            notice = ""
        }
    }

    func stop(_ message: String = "") {
        sessionID = UUID()
        cancelGesture()
        watchdog?.cancel()
        watchdog = nil
        endpoint?.cancel()
        endpoint = nil
        tunnel?.stop()
        tunnel = nil
        connectingText = ""
        host?.stop()
        host = nil
        status = .offline
        snapshot = nil
        expectedEpoch = nil
        readbacks.removeAll()
        token = ""
        invitation = ""
        port = 0
        value = 0
        seq = 0
        counter = 0
        queued = 0
        author = nil
        disableProbe()
        if grant == nil { notice = message }
    }

    private func connect(_ number: UInt16) {
        guard let tcpPort = NWEndpoint.Port(rawValue: number) else {
            stop("Invalid local port.")
            return
        }
        watchdog?.cancel()
        scheduleWatchdog()
        connectingText = "Checking the room and reading the current value…"
        port = number
        let options = NWProtocolTCP.Options()
        options.noDelay = true
        let socket = NWConnection(host: "127.0.0.1", port: tcpPort,
                                  using: NWParameters(tls: nil, tcp: options))
        endpoint = socket
        socket.stateUpdateHandler = { [weak self, weak socket] state in
            DispatchQueue.main.async {
                guard let self, let socket, self.endpoint === socket else { return }
                switch state {
                case .ready:
                    self.send(Wire.Hello(role: self.role, token: self.token))
                    self.receive(count: 4, header: true)
                case .failed, .cancelled, .waiting:
                    self.stop("Connection lost. Check the host and your internet connection.")
                default: break
                }
            }
        }
        socket.start(queue: .main)
    }

    private func scheduleWatchdog() {
        lastMessage = ProcessInfo.processInfo.systemUptime
        armWatchdog()
    }

    private func armWatchdog() {
        guard status != .offline else { return }
        let id = sessionID
        let check = DispatchWorkItem { [weak self] in
            guard let self, self.sessionID == id else { return }
            if ProcessInfo.processInfo.systemUptime - self.lastMessage >= 12 {
                self.stop("No room response. Check internet access and ask for a fresh invitation.")
                return
            }
            if self.status == .online { self.send(["type": "sync"]) }
            self.armWatchdog()
        }
        watchdog = check
        DispatchQueue.main.asyncAfter(deadline: .now()+5, execute: check)
    }

    private func send<T: Encodable>(_ payload: T) {
        guard let socket = endpoint else { return }
        guard queued < 64, let data = try? Wire.frame(payload) else {
            stop("The connection is too slow. Rejoin to recover the current value.")
            return
        }
        queued += 1
        socket.send(content: data, completion: .contentProcessed { [weak self, weak socket] error in
            DispatchQueue.main.async {
                guard let self, let socket, self.endpoint === socket else { return }
                self.queued -= 1
                if error != nil { self.stop("The room stopped accepting changes.") }
            }
        })
    }

    private func receive(count: Int, header: Bool) {
        guard let socket = endpoint else { return }
        socket.receive(minimumIncompleteLength: count, maximumLength: count) {
            [weak self, weak socket] data, _, _, error in
            DispatchQueue.main.async {
                guard let self, let socket, self.endpoint === socket else { return }
                guard error == nil, let data, data.count == count else {
                    self.stop("Disconnected. Check the invitation, your internet connection and whether the room is full.")
                    return
                }
                do {
                    if header {
                        self.receive(count: try Wire.length(data), header: false)
                    } else {
                        try self.apply(Wire.Message(data))
                        self.lastMessage = ProcessInfo.processInfo.systemUptime
                        self.receive(count: 4, header: true)
                    }
                } catch {
                    self.stop("Unexpected room data. Rejoin with a matching Duetto version.")
                }
            }
        }
    }

    private func apply(_ message: Wire.Message) throws {
        switch message {
        case .state(let state):
            guard expectedEpoch == nil || state.epoch == expectedEpoch,
                  state.seq >= seq, state.connected(role) else { throw Wire.Failure.invalid }
            expectedEpoch = state.epoch
            if state.seq != seq || state.host != snapshot?.host || state.guest != snapshot?.guest ||
                state.host_live != snapshot?.host_live || state.guest_live != snapshot?.guest_live {
                readbacks.removeAll()
            }
            if state.live(role) || state.seq != seq { cancelGesture() }
            if state.seq != seq { author = nil }
            snapshot = state
            seq = state.seq
            value = state.value
            counter = max(counter, state.counter(role))
            status = .online
            acknowledge()
        case .commit(let change):
            guard status == .online, change.op.epoch == expectedEpoch, seq < UInt64.max,
                  change.seq == seq + 1 else { throw Wire.Failure.invalid }
            seq = change.seq
            value = change.op.value
            author = change.author
            if change.author == role { counter = max(counter, change.op.counter) }
            readbacks.removeAll()
            acknowledge()
        case .reject(let rejection):
            guard status == .online, rejection.seq == seq, rejection.value == value else {
                throw Wire.Failure.invalid
            }
            cancelGesture()
            counter = max(counter, rejection.counter)
            notice = rejection.reason.lowercased() == "busy"
                ? "The other producer has this dial. Try again after release."
                : "The room declined this gesture. Start a new drag."
        case .ack(let ack):
            let tolerance = ack.client == "live" ? 2 : 0
            if ack.seq == seq, abs(Int(ack.value) - Int(value)) <= tolerance { readbacks[ack.role.rawValue + ack.client] = seq }
        }
    }

    private func acknowledge() {
        send(Wire.Ack(seq: seq, value: value))
    }

    /// Keep the visible value authoritative. Coalesce before incrementing counters.
    func adjust(to newValue: UInt32) {
        guard writable, newValue <= 1_000_000 else { return }
        notice = ""
        pendingValue = newValue
        if touch == nil {
            propose(.begin, newValue)
        } else if nextUpdate == nil {
            let item = DispatchWorkItem { [weak self] in
                guard let self, let units = self.pendingValue, self.touch != nil else { return }
                self.nextUpdate = nil
                self.propose(.update, units)
            }
            nextUpdate = item
            DispatchQueue.main.asyncAfter(deadline: .now()+0.034, execute: item)
        }
        endIdle?.cancel()
        let idle = DispatchWorkItem { [weak self] in self?.finishGesture() }
        endIdle = idle
        DispatchQueue.main.asyncAfter(deadline: .now()+0.12, execute: idle)
    }

    func finishGesture() {
        if let units = pendingValue, touch != nil { propose(.end, units) }
        cancelGesture()
    }

    private func cancelGesture() {
        nextUpdate?.cancel()
        nextUpdate = nil
        endIdle?.cancel()
        endIdle = nil
        pendingValue = nil
        touch = nil
    }

    private func propose(_ phase: Wire.Phase, _ units: UInt32) {
        guard let epoch = expectedEpoch, writable else { return }
        guard counter < UInt64.max else { stop("The room needs a new session."); return }
        counter += 1
        if phase == .begin { touch = counter }
        guard let touch else { return }
        send(Wire.Gesture(epoch: epoch, counter: counter, touch: touch, phase: phase, value: units))
    }
}
