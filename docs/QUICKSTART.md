# Duetto 0.2.0 · Two Macs, two studios

Both of you can start from different networks. Use the same build on macOS 13 or later. Each person controls a single shared dial. You can try it before opening Live. Audio, clips and Sets stay on their original Macs. There is no screen sharing.

## Once on each Mac

1. Open Duetto-0.2.0.dmg, drag Duetto to Applications, eject the disk image and open Duetto from Applications. If using the developer ZIP, drag Duetto.app out of the extracted folder instead.
2. This preview is ad-hoc signed. Apple has not notarized it. If macOS blocks launch, check the source and build checksum first. For a build you trust, use the app-specific Open Anyway option under System Settings → Privacy & Security if available. On a managed Mac ask your administrator. Never disable Gatekeeper.
3. Follow Get Tailscale in Duetto, or open https://tailscale.com/download/mac. Install the Mac app from Tailscale, sign in with your own account, approve its VPN configuration and connect. Keep it running on both Macs. Duetto uses an existing VPN and never needs your Tailscale password.

## Give the guest access once

Skip this step if your Macs already have access to one another on the same Tailscale network.

- Host — In Duetto click Share host Mac. In the Tailscale Machines page, open the menu for your Mac → Share. Invite the guest privately. Only share a Mac with a trusted collaborator. Machine sharing can grant access to OTHER services on that Mac. Review sharing permissions first. Keep unnecessary services disabled.
- Guest — Accept the Tailscale invitation in your own account. Connect Tailscale on the Mac that will run Duetto. Sharing is directional. The guest connects to the host.
- Both — Compare the address displayed in Duetto with your own Tailscale IPv4. An address match is a setup check. Duetto cannot confirm your network policy. Use Refresh after connecting. If an address differs, stop. A second VPN can interfere.

## Each remote session

1. Host selects Remote · Tailscale → Host → Start remote room. Allow Duetto incoming connections if macOS asks. Choose Copy invitation and send it directly to the guest using a private channel. Clipboard clearing after 60 seconds does not expire the invitation.
2. Guest selects Remote · Tailscale → Join, pastes the whole Duetto invitation and clicks Join room. Do not paste the Tailscale machine-sharing link here. Never publish either invitation.
3. Drag the dial up or down. Wait until both panels report Panel confirmed, then switch roles and try the other direction. The first accepted gesture holds the dial until release or timeout. This check is between your two Macs and needs no copy of Live.
4. To finish, disable both Live probes first. Host selects End room. This revokes Duetto access. Revoke the Tailscale machine share separately when you no longer want it.

## Connect Live 12 on both Macs

Quit Live. Click Install Live script… → Install. If necessary, choose your existing User Library folder. Open Live → Settings → Link, Tempo & MIDI → Control Surface. Choose Duetto with MIDI input and output set to None.

Read LIVE_PROBE before enabling. Use disposable Sets with equivalent stock Auto Filters, a uniquely named DUETTO PROBE track, and no recording, automation or mappings. Turn down monitoring and stop playback. Select that track and its Auto Filter on each Mac. Choose Enable Live probe… on both sides. The room immediately sets Frequency to its current value, initially 50% of the native parameter range. The corresponding panel becomes read-only. Move Frequency in Live and look for Live confirmed on each panel. This experimental integration still needs real Live verification.

## Troubleshooting

- VPN not detected. Check Tailscale is connected on this Mac, then click Refresh. Duetto needs a single IPv4 address in 100.64.0.0/10 on a macOS utun interface. Disconnect other conflicting VPNs only if your network policy allows it.
- Join fails. Check the guest accepted the machine share, the host allows incoming traffic from that device, both addresses match Tailscale, and the room is still open. Check macOS network permissions. Private network rules must permit the room's high TCP port. Keep firewalls enabled. Never open a router port. A fresh room needs a fresh invitation.
- A dial stops responding. Release it and start a fresh drag. A long delay can expire a gesture. After a network change, disable the probe and start a new room. There is no automatic replay.
- Waiting for Live. Recheck the device, selected track and Control Surface. Disable and re-enable once the fixture is ready. Stop if the target is ambiguous. A stale grant after a crash can block enabling. Close Live and Duetto, verify no other room is running, then remove only the stale ~/.duetto/session.json file. Never send that file in a report.
- Advanced fallback. Local / SSH preserves the original loopback transport. It requires a separately authenticated forward for remote use. The normal Remote option needs no SSH, Terminal or public port.
