import Foundation
import SwiftUI

/// A passive inventory. Never launch either helper or open a socket during setup.
struct PackageCheck {
    let host: Bool
    let link: Bool
    let script: Bool
    var roomReady: Bool { host && link }

    init(executables: URL? = Bundle.main.executableURL?.deletingLastPathComponent(),
         resources: URL? = Bundle.main.resourceURL) {
        let fm = FileManager.default
        func present(_ url: URL?, executable: Bool) -> Bool {
            guard let url,
                  let attrs = try? fm.attributesOfItem(atPath: url.path),
                  attrs[.type] as? FileAttributeType == .typeRegular,
                  let size = attrs[.size] as? NSNumber, size.intValue > 0 else { return false }
            return executable ? fm.isExecutableFile(atPath: url.path) : fm.isReadableFile(atPath: url.path)
        }
        host = present(executables?.appendingPathComponent("duetto-host"), executable: true)
        link = present(executables?.appendingPathComponent("duetto-link"), executable: true)
        let source = resources?.appendingPathComponent("Remote Scripts/Duetto")
        script = LiveInstaller.files.allSatisfy {
            present(source?.appendingPathComponent($0), executable: false)
        }
    }
}

@MainActor
struct Onboarding: View {
    @Binding var inventory: PackageCheck
    let complete: () -> Void
    @State private var installed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Welcome to Duetto").font(.system(size: 32, weight: .bold)).tracking(-1)
            Text("Share one Auto Filter cutoff across two Macs. Try the dials first or connect Live 12 on each Mac.")
                .font(.title3).foregroundColor(Ink.muted)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("01   Check this Mac").font(.headline)
                    Spacer()
                    Button("Check again") { inventory = PackageCheck() }.buttonStyle(.link)
                }
                HStack(spacing: 16) {
                    check("Host engine", inventory.host)
                    check("Room link", inventory.link)
                    check("Live script", inventory.script)
                }
                if !inventory.roomReady || !inventory.script {
                    Text(inventory.roomReady
                         ? "Live files are missing. Use panels only, or open a complete copy of Duetto.app."
                         : "A room helper is missing or cannot run. Open the complete Duetto.app and check again.")
                        .foregroundColor(.orange)
                }
            }
            .padding(14).background(Ink.card, in: RoundedRectangle(cornerRadius: 12))
            HStack {
                Text("02   Connect Ableton Live").font(.headline)
                Spacer()
                LiveInstallButton { installed = true }.disabled(!inventory.script)
            }
            if installed {
                Label("Script installed. Open Live to finish setup.", systemImage: "checkmark.circle.fill")
                    .foregroundColor(Ink.lime)
            } else {
                Text("Quit Live before installation. If Duetto is already installed, go straight to step 3.")
                    .foregroundColor(Ink.muted)
            }
            Text("03   Select Duetto once in Live").font(.headline)
            Text("Open Settings → Link, Tempo & MIDI. In a free Control Surface row choose Duetto. Leave Input and Output set to None.")
                .foregroundColor(Ink.muted)
            Divider()
            Text("Setup stays offline. A connection starts only when you start or join a room. Live control needs separate approval.")
                .font(.callout).foregroundColor(Ink.muted)
            HStack {
                if !installed && inventory.script {
                    Button("Use panels only", action: complete).buttonStyle(.link)
                }
                Spacer()
                Button(inventory.script ? "Continue to rooms" : "Use panels only", action: complete)
                    .buttonStyle(.borderedProminent).controlSize(.large)
            }.disabled(!inventory.roomReady)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func check(_ name: String, _ present: Bool) -> some View {
        Label(name, systemImage: present ? "checkmark.circle.fill" : "exclamationmark.triangle")
            .font(.callout).foregroundColor(present ? Ink.lime : .orange)
            .accessibilityLabel(name + (present ? " included" : " unavailable"))
    }
}
