import AppKit
import Combine
import SwiftUI

private enum Ink {
    static let lime = Color(red: 0.757, green: 0.98, blue: 0.325)
    static let cream = Color(red: 0.965, green: 0.945, blue: 0.875)
    static let base = Color(red: 0.082, green: 0.086, blue: 0.075)
    static let card = Color(red: 0.133, green: 0.137, blue: 0.122)
    static let muted = Color(red: 0.706, green: 0.706, blue: 0.66)
}

private struct Brand: View {
    private static let image = NSImage(data: Data(#"""
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 580 88" width="580" height="88"><path fill-rule="evenodd" transform="translate(0 0)" fill="#C1FA53" d="M78 0H105.58L76.25 62.9A40 40 0 1 1 55.7 9.21L60 0Z M36.2 42.6A5.5 5.5 0 1 0 46.16 47.25L57.1 23.8L47.14 19.15Z"/><path fill-rule="evenodd" transform="translate(95 0)" fill="#F6F1DF" d="M78 0H105.58L76.25 62.9A40 40 0 1 1 55.7 9.21L60 0Z M36.2 42.6A5.5 5.5 0 1 0 46.16 47.25L57.1 23.8L47.14 19.15Z"/><g transform="translate(230 0)"><g fill="#F6F1DF" fill-rule="evenodd">
 <path d="M66 0V84H47V78C43 83 36 86 28 86C11 86 0 72 0 54S12 22 29 22Q40 22 46 29V0ZM20 54C20 74 47 74 47 54S20 34 20 54Z"/>
 <path d="M72 24H92V58C92 72 113 72 113 57V24H133V84H114V77Q108 86 95 86Q72 86 72 61Z"/>
 <path d="M201 59H158C159 72 176 74 181 65H201Q194 86 170 86C127 86 127 22 170 22Q203 22 201 59ZM158 47H182C181 33 160 33 158 47Z"/>
 <path d="M209 8H229V24H249V8H269V24H282V40H269V61Q269 68 276 68H282V84H270Q249 84 249 64V40H229V61Q229 68 236 68H242V84H230Q209 84 209 64V40H202V24H209Z"/>
 <path d="M316 22C360 22 360 86 316 86S272 22 316 22ZM316 39C298 39 298 69 316 69S334 39 316 39Z"/></g></g></svg>
"""#.utf8))

    var body: some View {
        Group {
            if let image = Self.image {
                Image(nsImage: image).resizable().frame(width: 149, height: 23)
            } else {
                Text("duetto").font(.title.bold())
            }
        }
        .accessibilityLabel("Duetto")
    }
}

@main
struct DuettoApp: App {
    @StateObject private var session = Session()
    var body: some Scene {
        Window("Duetto", id: "session") {
            Panel(session: session)
                .onDisappear { session.stop() }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    session.stop()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
    }
}

private struct Panel: View {
    @ObservedObject var session: Session
    @State private var join = false
    @State private var remote = true
    @State private var vpn = PrivateNetwork.address()
    @State private var inviteText = ""
    private let refresh = Timer.publish(every: 3, on: .main, in: .common).autoconnect()
    @State private var port = ""
    @State private var token = ""
    @State private var confirmProbe = false
    @State private var guide = false

    private var cleanToken: String { token.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var ready: Bool { (UInt16(port) ?? 0) > 0 && Wire.validToken(cleanToken) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Brand()
                Spacer()
                if session.status == .online {
                    Text(session.role.name + "  /  " + (session.vpnAddress == nil ? String(session.port) : "Private VPN"))
                        .font(.system(.body, design: .monospaced))
                    Button(session.role == .host ? "End room" : "Leave") { session.stop() }
                } else {
                    Text("PARAMETER LAB").font(.system(.caption, design: .monospaced))
                        .foregroundColor(Ink.muted)
                }
            }
            Divider()
            if session.status == .online {
                workspace
            } else if session.status == .connecting {
                HStack {
                    ProgressView().controlSize(.small)
                    Text(remote ? "Connecting to the private room…" : "Connecting locally…")
                    Spacer()
                    Button("Cancel") { session.stop() }
                }.frame(height: 154)
            } else {
                setup
            }
            if !session.notice.isEmpty {
                Text(session.notice).foregroundColor(Ink.cream).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                LiveInstallButton()
                Text("One parameter only")
                    .font(.callout).foregroundColor(Ink.muted)
                Spacer()
                Button("Setup help") { guide = true }.buttonStyle(.link)
            }
        }
        .padding(24)
        .frame(width: 546)
        .foregroundColor(Ink.cream)
        .background(Ink.base.ignoresSafeArea())
        .tint(Ink.lime)
        .preferredColorScheme(.dark)
        .onReceive(refresh) { _ in
            if session.status == .offline { vpn = PrivateNetwork.address() }
        }
        .sheet(isPresented: $guide) { help }
        .alert("Allow remote filter changes?", isPresented: $confirmProbe) {
            Button("Cancel", role: .cancel) {}
            Button("Enable probe", role: .destructive) { session.enableProbe() }
        } message: {
            Text("Use a disposable Set. Connecting immediately overwrites the test cutoff with the room value. Both producers can then change it. Disabling the probe normally keeps the last value.")
        }
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("One dial. Two studios.").font(.system(size: 34, weight: .bold)).tracking(-1)
            HStack {
                Picker("Connection", selection: $remote) {
                    Text("Remote · Tailscale").tag(true)
                    Text("Local / SSH").tag(false)
                }.labelsHidden().frame(width: 184)
                Spacer()
                if remote {
                    Circle().fill(vpn == nil ? Color.orange : Ink.lime).frame(width: 7, height: 7)
                    Text(vpn ?? "VPN not detected").monospacedDigit()
                }
            }
            if remote {
                VStack(alignment: .leading, spacing: 9) {
                    Text("Connect both Macs to Tailscale. Share the host Mac once with your guest. Check the VPN address above in Tailscale.")
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 18) {
                        Link("Get Tailscale ↗", destination: URL(string: "https://tailscale.com/download/mac")!)
                        Link("Share host Mac ↗", destination: URL(string: "https://login.tailscale.com/admin/machines")!)
                        Spacer()
                        Button("Refresh") { vpn = PrivateNetwork.address() }
                    }
                }.padding(14).background(Ink.card, in: RoundedRectangle(cornerRadius: 10))
            }
            Picker("Room", selection: $join) {
                Text("Host").tag(false)
                Text("Join").tag(true)
            }.labelsHidden().pickerStyle(.segmented)
            if remote && join {
                SecureField("Private Duetto invitation", text: $inviteText)
                    .accessibilityLabel("Paste your host’s Duetto invitation")
                if !inviteText.isEmpty && RemoteInvite(inviteText) == nil {
                    Text("Paste the full invitation beginning with duetto1:").foregroundColor(.orange)
                }
                Button("Join room") {
                    if let vpn, let invite = RemoteInvite(inviteText) {
                        session.joinRemote(invite, localIP: vpn)
                        inviteText = ""
                    }
                }
                .disabled(vpn == nil || RemoteInvite(inviteText) == nil)
                .buttonStyle(.borderedProminent).controlSize(.large)
            } else if remote {
                Text("Start a room and send one private invitation to your guest.")
                    .foregroundColor(Ink.muted)
                Button("Start remote room") {
                    if let vpn { session.startHosting(remoteIP: vpn) }
                }.disabled(vpn == nil).buttonStyle(.borderedProminent).controlSize(.large)
            } else if join {
                Text("Use a trusted local endpoint or your own SSH tunnel.")
                TextField("Local port", text: $port).accessibilityLabel("Local TCP port")
                SecureField("Guest token", text: $token).accessibilityLabel("Guest token")
                Button("Join room") {
                    if let local = UInt16(port) {
                        session.join(port: local, token: cleanToken)
                        token = ""
                    }
                }
                .disabled(!ready)
                .buttonStyle(.borderedProminent).controlSize(.large)
            } else {
                Text("Starts a private loopback endpoint. Send the guest token and port separately to a trusted collaborator.")
                    .foregroundColor(Ink.muted).fixedSize(horizontal: false, vertical: true)
                Button("Start room") {
                    token = ""
                    session.startHosting()
                }.buttonStyle(.borderedProminent).controlSize(.large)
            }
        }
    }

    private var workspace: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text("Auto Filter").font(.system(size: 26, weight: .bold))
                Spacer()
                if session.role == .host {
                    Button(session.vpnAddress == nil ? "Copy guest token" : "Copy invitation") { session.copyInvite() }
                }
            }
            HStack(spacing: 10) {
                ForEach(Role.allCases, id: \.self) { role in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(role.name + (session.role == role ? "  ·  You" : ""))
                            .fontWeight(.semibold)
                            .foregroundColor(role == .host ? Ink.lime : Ink.cream)
                        Text(session.readback(role)).foregroundColor(Ink.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(13)
                    .background(Ink.card, in: RoundedRectangle(cornerRadius: 10))
                }
            }
            HStack {
                Spacer()
                Dial(session: session)
                Spacer()
            }
            HStack {
                Text(session.author.map { "Last change by " + $0.name } ?? "Room snapshot")
                Spacer()
                Text("Commit " + String(session.seq)).monospacedDigit()
            }.foregroundColor(Ink.muted)
            if session.grant != nil {
                HStack {
                    Text(session.liveHere ? "Edit the cutoff in Live." : "Waiting for Live. Check the test track.")
                    Spacer()
                    Button("Disable probe") { session.disableProbe() }
                }
            } else if session.liveHere {
                Text("Live is connected for your role. This panel is read-only.")
            } else {
                HStack {
                    Text("Panel only. Drag up or down.").foregroundColor(Ink.muted)
                    Spacer()
                    Button("Enable Live probe…") { confirmProbe = true }
                }
            }
        }
    }

    private var help: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Test a shared cutoff").font(.title.bold())
            Text("1. Install Tailscale on both Macs. In Machines, share only the host Mac with your collaborator. Accept the share and leave incoming connections enabled on the host. Check the displayed IP matches Tailscale.")
            Text("2. Host → Start remote room → Copy invitation. Send privately. On the other Mac choose Join, paste it and join. Try dragging the dial in both directions. For Live, first quit Live and click Install Live script… on both Macs.")
            Text("3. With the Duetto Control Surface installed, create a disposable Set. Use a uniquely named MIDI or audio track called DUETTO PROBE with one top-level stock Auto Filter. Select that track and device. Leave Frequency unautomated, unmapped and unmodulated. Stop recording.")
            Text("4. Enable the probe on each panel. The cutoff takes the room value. Edit in Live while its probe is connected. A panel confirmation only verifies the panel value.")
            Text("5. Disable the probe and leave the room before closing Live. Ending a hosted room disconnects both sides.")
            Button("Done") { guide = false }.keyboardShortcut(.defaultAction)
        }
        .fixedSize(horizontal: false, vertical: true).frame(width: 418).padding(24)
    }
}

private struct Dial: View {
    @ObservedObject var session: Session
    @State private var baseline: Double?
    @FocusState private var focused: Bool
    private var fraction: Double { Double(session.value) / 1_000_000 }
    private var percent: String { String(format: "%.1f%%", fraction * 100) }
    private var tint: Color { session.role == .host ? Ink.lime : Ink.cream }

    var body: some View {
        ZStack {
            ForEach(0..<61, id: \.self) { n in
                Capsule().fill(Double(n) / 60 <= fraction ? tint : Color.gray.opacity(0.55))
                    .frame(width: 2, height: n % 5 == 0 ? 10 : 5)
                    .offset(y: -96)
                    .rotationEffect(.degrees(-135 + Double(n) * 4.5))
            }
            Circle().fill(Ink.card).frame(width: 164, height: 164)
                .overlay(Circle().stroke(focused ? tint : Color.gray.opacity(0.5), lineWidth: 1))
            Capsule().fill(tint).frame(width: 5, height: 18).offset(y: -66)
                .rotationEffect(.degrees(-135 + fraction * 270))
            Text(percent).font(.system(size: 29, weight: .bold)).monospacedDigit().foregroundColor(tint)
            Text("FREQUENCY").font(.system(.caption, design: .monospaced))
                .foregroundColor(Ink.muted).offset(y: 94)
        }
        .frame(width: 212, height: 212)
        .contentShape(Rectangle())
        .focusable(session.writable).focused($focused)
        .onMoveCommand { direction in
            if direction == .up || direction == .right { step(0.01) }
            if direction == .down || direction == .left { step(-0.01) }
        }
        .gesture(DragGesture(minimumDistance: 1).onChanged { event in
            guard session.writable else { return }
            if baseline == nil { baseline = fraction }
            focused = true
            set((baseline ?? fraction) - Double(event.translation.height) / 220)
        }.onEnded { _ in
            session.finishGesture()
            baseline = nil
        })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Normalized filter frequency")
        .accessibilityValue(percent)
        .accessibilityAdjustableAction { direction in step(direction == .increment ? 0.01 : -0.01) }
        .disabled(!session.writable)
    }

    private func step(_ delta: Double) { set(fraction + delta) }
    private func set(_ value: Double) {
        session.adjust(to: UInt32((min(1.0, max(0.0, value))*1_000_000).rounded()))
    }
}
