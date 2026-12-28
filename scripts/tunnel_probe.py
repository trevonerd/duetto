"""Called from TunnelTests with an ephemeral configuration piped over stdin."""
import contextlib
import json
from pathlib import Path
import tempfile
import time
import sys

import rehearsal  # Adds the checked-out bridge and synthetic Live fixtures to sys.path.
from bridge.Duetto.session import Session
from test_surface_binding import fixture


def run(settings):
    with tempfile.TemporaryDirectory() as temp, contextlib.ExitStack() as stack:
        sessions = []
        for role in ("host", "guest"):
            config = Path(temp) / role / "session.json"
            config.parent.mkdir(mode=0o700)
            config.write_text(json.dumps({"role": role, **settings[role]}))
            config.chmod(0o600)
            song, param = fixture()
            adapter = Session(song, config_path=config, log=print)
            stack.callback(adapter.close)
            sessions.append((adapter, param))

        def until(sequence, value):
            # Approximate the slower Control Surface display callback.
            for _ in range(60):
                for session, _ in sessions:
                    session.tick()
                if all(s.ready and s.seq == sequence and abs(p.value - value) < .001
                       for s, p in sessions):
                    return
                time.sleep(.10)
            raise AssertionError("The Live doubles did not converge")

        until(2, 70.0)
        sessions[0][1].value = 82.0
        until(4, 82.0)
        sessions[1][1].value = 27.0
        until(6, 27.0)
        print("PASS guest panel plus separate guest Live stream, edits in both directions")


if __name__ == "__main__":
    run(json.loads(sys.stdin.buffer.readline(2048)))
