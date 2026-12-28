# Duetto 0.3.0 · One app on each Mac

You can start in different cities. Each Mac needs macOS 13 or later and internet access. This developer preview shares one dial with one invited guest. Live 12 is optional for the panel test. Each producer keeps their own Set and monitors their own audio.

## Install once

1. Open Duetto-0.3.0.dmg, drag Duetto into Applications, eject the disk image and launch Duetto. Both helpers and the Live integration are bundled. Duetto needs no VPN, secondary account, Terminal command, router change or separate software download.
2. This build has an ad-hoc signature. Apple has not notarized it. If macOS blocks launch, verify the source and build checksum before deciding to trust it. Use the app-specific Open Anyway option under System Settings → Privacy & Security if available. On managed machines consult your administrator. Never disable Gatekeeper.
3. Welcome to Duetto checks the bundled files offline. To try the shared dial immediately, choose Use panels only. To connect Live, quit Live completely, click Install Live script… and select Install. Choose your existing User Library if it lives elsewhere. No project files are changed by setup.
4. In Live open Settings → Link, Tempo & MIDI. In a free Control Surface row choose Duetto and leave Input and Output set to None. This one-time choice belongs to Live. In Duetto choose Continue to rooms. The next launch opens the room controls. You can reopen Setup while offline.

## Connect from different networks

- Host — Select Host → Start room. Wait for the room to open. Click Copy invitation. Send the entire private invitation directly to your collaborator.
- Guest — Select Join. Paste the invitation starting with duetto2: and click Join room. There is only one invitation for this room. Use matching app versions.
- Both — Drag the dial up or down. Wait for Panel confirmed on both sides. Take turns. This is a remote test and needs no local rehearsal. The first accepted gesture holds the dial until release or timeout.
- Finish — Disconnect any Live probes first. Host selects End room to invalidate the invitation. Leaving as a guest does not revoke the invitation.

The invitation is a secret that grants guest access until the host ends the room. Clipboard clearing after 60 seconds does not expire it. Send only to someone you trust. Duetto uses public n0 relays for initial contact and, when needed, encrypted traffic forwarding. Direct connections are attempted automatically. Network metadata such as IP addresses and timing can be visible to peers and relay operators. No screen, audio, project files or track names are sent.

## Optional test with Live 12

Read LIVE_PROBE before enabling. Prepare disposable Sets on both Macs. On a uniquely named DUETTO PROBE track select its stock Auto Filter. Stop playback and recording, lower monitoring, and remove automation and mappings. Choose Enable Live probe… on both sides. This immediately sets Frequency to the current room value, initially 50% of its native range. The corresponding panel becomes read-only. Move Frequency in Live and look for Live confirmed on each panel. Hardware verification remains open.

## Troubleshooting

- Missing component. Launch the entire app from Applications. Replace an incomplete copy from a verified disk image. Click Check again.
- Could not start or join. Allow network access for Duetto if macOS asks. Check internet access, local firewall policy, matching versions and that the host is still running. A relay outage or restrictive network can prevent startup. Keep your firewall enabled. Try a fresh room. Invitations from older builds do not work.
- Dial stops. Release and start a fresh drag. A long delay can expire a gesture. After disconnecting, disable the probe and create a new room. There is no automatic replay.
- Waiting for Live. Recheck the selected device, named track and Control Surface. Disable and re-enable once the fixture is ready. Stop if the target is ambiguous. A stale grant after a crash can block enabling. Close Live and Duetto, verify no other room is running, then remove only the stale ~/.duetto/session.json file. Never send that file in a report.
- Upgrading from 0.2. If you shared a machine in Tailscale just for Duetto, revoke that share in the Tailscale admin console. Duetto cannot revoke existing external permissions.
