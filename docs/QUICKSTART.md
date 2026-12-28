# Duetto · Parameter Lab 0.1.0

Developer preview for macOS 13 or later. Two instances of the Mac app share a normalized parameter over an authenticated loopback connection. Each can optionally attach one selected Auto Filter in Live 12. The room starts at 50%. The project, audio, track layout and other controls stay untouched by the protocol. Closing the host ends the room. Expect no saved session, relay or automatic reconnection.

This developer build uses ad-hoc code signing. It has no Developer ID signature or Apple notarization. Verify your source and archive before use. If macOS blocks a downloaded build, prefer building locally from the reviewed source. Do not disable Gatekeeper or change global security settings.

## First run without Ableton

1. Open Duetto.app. Select **Host** and **Start room**. Note the port at the top. Click **Copy guest token**. Share that token only with the intended guest over a private channel. The token can be reused for this room until it ends.
2. On the same Mac, a second instance can be started from Terminal with `open -n /path/to/Duetto.app`. Choose **Join** and enter the host's local port and guest token. This tests the panels without requiring Live. Only one Live grant can be active per OS user.
3. On a second Mac, use the tunnel instructions below instead. Drag up or down. Wait for the other panel to confirm the same commit, then repeat in the opposite direction. Try simultaneous touches. The first accepted gesture holds the control temporarily.
4. An acknowledgement from a panel is only a network check. A Live acknowledgement reports a read-back through the Python adapter. Neither proves how the Set sounds.

## Two Macs over an existing trusted SSH connection

The host listens on 127.0.0.1 only. The guest needs an existing authorized SSH route to the host, for example through a private network. Use an account already provisioned for restricted forwarding. A Duetto token does not provide SSH access. Do not share your Mac password or private key. Do not allow arbitrary logins, disable host verification or expose the Duetto port publicly.

On the guest Mac, replace HOST_PORT and TRUSTED_HOST_ALIAS with the number displayed in the host panel and an existing SSH configuration alias whose host key you have verified. Pick a free guest port such as 49180.

```sh
ssh -N -o ExitOnForwardFailure=yes -o ServerAliveInterval=15 -o ServerAliveCountMax=2 -L 127.0.0.1:49180:127.0.0.1:HOST_PORT TRUSTED_HOST_ALIAS
```

Keep the terminal open. Use **Join** with local port 49180 and the private guest token. A new room has new credentials and may use a different host port. Stop forwarding after leaving with Control-C. There is no built-in internet rendezvous yet. Both Macs must trust local processes and the SSH endpoints. The room checks clients using a bearer token. It does not authenticate the server independently or encrypt local frames.

## Optional Ableton hardware test

Read LIVE_PROBE.md before enabling. Use a disposable saved Set with no active recording, no automation and no valuable work. Use the same stock filter version on both Macs. Do not turn this on with a production Set. Connecting applies the room's current value immediately. The panel becomes read-only on a role that has a Live connection. Move the control in Live. A percentage is normalized across the parameter's range and is not a frequency in Hz.

Disable the probe on both sides before changing Sets or closing Live. If a crash leaves a session file, close both apps and the tunnel, verify that no other room is running, and remove only the stale ~/.duetto/session.json file. Never send that file in a bug report. End a room to revoke an invitation. No project upload or audio capture is required.

## When something fails

- No host port appears. Check the bundle contains Contents/MacOS/duetto-host and verify the code signature.
- Join closes. Confirm port, token, tunnel and that the guest role is free. Never paste secrets into a public issue.
- Waiting for Live. Recheck the selected device and named test track. Disable and re-enable once the fixture is ready. Stop if the target is ambiguous.
- Edits disagree. Stop editing, disable the probe and keep the disposable copies for inspection. Note the commit numbers, versions and timing without media or credentials.
