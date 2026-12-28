# Live 12 probe • one stock Auto Filter

**Experimental. Hardware verification is BLOCKED until tested on a disposable Live 12 installation on macOS.** The automated rehearsal uses Python objects as substitutes for Live. No Mac audio or Live performance result follows from that run.

This probe binds one stock Auto Filter Frequency control. Enabling it authorizes the room to set that parameter immediately, including the initial room value. A new room starts at the midpoint of the internal parameter range. This may sound different from the midpoint in Hz. Turn down monitoring and stop playback first. This prototype does not synchronise Sets, samples, notes, automation, routing or private presets.

## Prepare a disposable fixture

1. Find the User Library under Settings → Library. Quit Live and select Install Live script… → Install inside Duetto. Choose your existing User Library if it is in a custom location. For manual installation instead, copy only `Remote Scripts/Duetto` from the developer kit (or `bridge/Duetto` from the source checkout) into `<User Library>/Remote Scripts/` as `Duetto`. The resulting path ends in `Remote Scripts/Duetto/__init__.py`. Keep the other .py files beside it. Omit __pycache__. Do not replace an existing script without keeping a backup. No packages need to be installed in Live.
2. Restart Live and choose **Duetto** under Settings → Link, Tempo & MIDI → Control Surface. Leave MIDI input and output set to None. Do not select multiple Duetto instances. If the script does not appear, record the exact Live build and the first relevant import error from Live's Log.txt. Keep paths and unrelated logs private.
3. Save a new 124 BPM Set in a fresh directory. Create two ordinary MIDI tracks, each with exactly one top-level stock Auto Filter, and an empty audio track. Name exactly one track **DUETTO PROBE**, the other **DUETTO PROBE B**. Keep the second cutoff at a deliberately different value to expose mistaken writes. No plug-ins or third-party media are needed. Save a clean copy elsewhere.
4. Select the track named exactly **DUETTO PROBE**, then select its stock Auto Filter by clicking the device title. Use an enabled filter whose Frequency parameter is active, continuous, unmapped, unmodulated and unautomated. Clear MIDI and key mappings manually. Stop recording and turn off Session Automation Record. Keep the project open during the test.
5. Start or join the room in the Mac app and enable its Live probe only when this fixture is ready. Both producers must use equivalent device versions, ranges and configurations. This prototype has no cross-computer device fingerprint check. Never expose the Rust port directly to a network.

## Hardware procedure

- Record Live edition/build, CPU, OS, sample rate, buffer size, script revision and the two original cutoff values. On enable, confirm **only** the intended parameter moves to the room value. Check the Mac panel for a connected Live client and check Live's log for the capability lines below.
- Drag Frequency slowly and release it. Confirm the peer sees the value and the originating Mac does not snap back or repeat the gesture. The local panel yields control to the script. Repeat in the other direction. Compare the normalized read-back with the applied value. Leave both idle for at least ten seconds. Require no sustained edit feedback.
- Test the original-value restoration option below separately. Disable, enable again and restart Live with the grant disabled. Verify one callback per change and no growing listener count. Repeat after changing selection once connected. The probe stays attached to the original object. It never follows the new selection.
- Repeat on a fresh fixture with an active envelope and an overridden envelope. Both should block writes. Then duplicate the target track under the exact same name, delete the original filter and switch to another Set one test at a time. Require a pause or teardown, never a write to the other filter. Re-enable explicitly after fixing the fixture.
- On abrupt disconnect, the probe closes rather than retrying the same grant. Disable and re-enable after verifying the room and fixture. If the app crashed, quit Live and the companion before removing any stale `~/.duetto/session.json` owned by this user. Do not copy the grant into a report.
- Uninstall by disabling the probe and selecting None for the surface, then closing Live and removing only the manually installed Duetto folder.

### Optional restore-on-disable test

Normal disable preserves the last edit. For a test that restores the exact original native value, create an empty, private marker file **before** enabling the probe. The user must own the real directory and marker. Run this only on a test account with no prior marker.

```sh
mkdir -m 700 -p "$HOME/.duetto"
(umask 077 && set -C && : > "$HOME/.duetto/restore-on-disable")
```

Record the starting value, enable the probe, allow the room to set a different value and disable via the app while the original object is safe. Confirm the original value returns and the untouched filter stays unchanged. Remove the marker after the test. The marker applies to subsequent sessions until removed. Restore is skipped on invalid identity, unsafe state, script unload or transport failure. Removing the grant can trigger restore while Live is running.

## Protocol and guards

The Control Surface connects only to loopback TCP. Remote mode forwards guest connections through the Duetto TLS tunnel on the private network. The Mac app creates an owner-only grant at `~/.duetto/session.json` (0700 directory and 0600 regular file). The grant contains a role, port and 64-character hexadecimal bearer token. The control surface authenticates as client **live**. This assumes a trusted local machine and a genuine running host. It does not authenticate a replacement server occupying a stale port, protect against another process running as the same user, or encrypt the local app-to-script hop. Disable the grant before opening another project.

The selected object must remain in a uniquely named top-level track. The adapter checks device class, parameter identity, stable bounds, active state, automation state, quantisation, enabled state, frozen track and recording flags on script ticks. Mappings reported through is_mapped are rejected, as are macro-controlled or otherwise disabled parameters. Live may not expose every MIDI or key mapping. The user must verify an unmapped fixture. Unknown attributes, localized or unexpected parameter names, and different device classes may prevent binding. Do not guess by index or broadly enable arbitrary parameters to work around an unsupported build.

The listener records pending values only. Live's update_display callback polls a nonblocking socket and validates bounded frames. Outgoing changes coalesce before counter assignment. Only one edit is in flight, with a five-second response deadline and an explicit end after a quiet period. The script sends a read-back ACK after application and checks again on every idle tick where no newer local gesture has occurred. Clock rate depends on Live. A 30 Hz cap is not a guaranteed update rate. A mismatched read-back, missed commit sequence, invalid binding or broken connection pauses the session. A new grant is required to resume.

[DeviceParameter reference](https://docs.cycling74.com/apiref/lom/deviceparameter/) describes the public object model. The exact Python API, _Framework imports, names and callbacks must be validated on the target Live build.

## Evidence template

Expected capability messages include `Duetto: selected=True writable=True listener=True` and `Duetto: connected=True readback=True`. They do not prove an audio result. Keep an anonymised run record with each direction, observed read-back, actual callback rate, disconnect and restore outcome, unexpected writes, OS/Live versions and CPU/buffer context. Do not store tokens, paths, real projects or audio. A failed hardware probe leaves M2 unverified.
