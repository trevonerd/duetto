import AppKit
import Combine
import SwiftUI

enum Ink {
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
    @AppStorage("duetto.internetSetupComplete") private var setupComplete = false
    @State private var inventory = PackageCheck()
    @State private var revisit = false
    @State private var inviteText = ""
    @State private var confirmProbe = false
    @State private var guide = false

    private var onboarding: Bool {
        session.status == .offline && (!setupComplete || revisit || !inventory.roomReady)
    }

    private var invite: String { inviteText.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Brand()
                Spacer()
                if session.status == .online {
                    Text(session.role.name + "  /  Encrypted")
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
                    Text(session.connectingText).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Cancel") { session.stop() }
                }.frame(height: 154)
            } else if onboarding {
                Onboarding(inventory: $inventory) {
                    setupComplete = true
                    revisit = false
                }
            } else {
                setup
            }
            if !session.notice.isEmpty && !onboarding {
                Text(session.notice).foregroundColor(Ink.cream).fixedSize(horizontal: false, vertical: true)
            }
            if !onboarding {
                Divider()
                HStack {
                    Text("One control  ·  No audio or Set transfer")
                        .font(.callout).foregroundColor(Ink.muted)
                    Spacer()
                    if session.status == .offline {
                        Button("Setup") {
                            inviteText = ""
                            inventory = PackageCheck()
                            revisit = true
                        }.buttonStyle(.link)
                    }
                    Button("Help") { guide = true }.buttonStyle(.link)
                }
            }
        }
        .padding(24)
        .frame(width: 546)
        .foregroundColor(Ink.cream)
        .background(Ink.base.ignoresSafeArea())
        .tint(Ink.lime)
        .preferredColorScheme(.dark)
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
            Text("Use the built-in connection to share a dial. Link Live separately when both producers are ready.")
                .foregroundColor(Ink.muted).fixedSize(horizontal: false, vertical: true)
            Picker("Room", selection: $join) {
                Text("Host").tag(false)
                Text("Join").tag(true)
            }
            .labelsHidden().pickerStyle(.segmented)
            .onChange(of: join) { _ in inviteText = "" }
            if join {
                SecureField("Paste the duetto2: invitation", text: $inviteText)
                    .accessibilityLabel("Your host’s private Duetto invitation")
                if !inviteText.isEmpty && InternetInvite(invite) == nil {
                    Text("Paste the entire invitation starting with duetto2:").foregroundColor(.orange)
                }
            } else {
                Text("Start a room, copy the invitation and send it privately to one trusted guest.")
                    .font(.headline).fixedSize(horizontal: false, vertical: true)
            }
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "lock.fill").foregroundColor(Ink.lime).accessibilityHidden(true)
                Text("Duetto uses encrypted QUIC and connects directly when possible. Public n0 relays help the Macs find each other and carry encrypted traffic when needed. Peers and relays can see network metadata such as IP addresses.")
                    .font(.callout).foregroundColor(Ink.muted).fixedSize(horizontal: false, vertical: true)
            }.padding(14).background(Ink.card, in: RoundedRectangle(cornerRadius: 10))
            if join {
                Button("Join room") {
                    let text = invite
                    inviteText = ""
                    session.joinInternet(invite: text)
                }
                .disabled(InternetInvite(invite) == nil)
                .buttonStyle(.borderedProminent).controlSize(.large)
            } else {
                Button("Start room") { session.startInternet() }
                    .buttonStyle(.borderedProminent).controlSize(.large)
            }
        }
    }

    private var workspace: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text("Auto Filter").font(.system(size: 26, weight: .bold))
                Spacer()
                if session.role == .host {
                    Button("Copy invitation") { session.copyInvite() }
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
                    Button("Enable Live probe…") { confirmProbe = true }.disabled(!inventory.script)
                }
            }
        }
    }

    private var help: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Test a shared cutoff").font(.title.bold())
            Text("1. Use the same Duetto release on both Macs. In Host, click Start room → Copy invitation. Send the full invitation privately. Anyone who receives it could try to join.")
            Text("2. On the other Mac choose Join. Paste the invitation and click Join room. Drag the dial on either Mac. If the connection fails, check internet access and try a fresh invitation.")
            Text("3. To use Live 12, finish Setup before joining. In a disposable Set select a track uniquely named DUETTO PROBE and its top-level stock Auto Filter. Leave Frequency unautomated, unmapped and unmodulated. Stop recording.")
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
