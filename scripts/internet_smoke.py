"""Opt-in internet smoke test using public iroh signalling and disposable data.

Run only where outbound connectivity is intended. This is a one-machine test.
A successful connection does not establish that media passed through a relay.
"""
import argparse
import contextlib
import json
import os
from pathlib import Path
import re
import secrets
import select
import subprocess
import sys
import time

import rehearsal
import tunnel_probe


class Parser(argparse.ArgumentParser):
    def error(self, message):
        self.exit(2, "Expected --host PATH --link PATH\n")


@contextlib.contextmanager
def quiet_children():
    # rehearsal.room inherits native stderr. Never forward transport diagnostics
    # (including peer IDs or candidate addresses) to the CI log.
    saved = os.dup(2)
    try:
        with open(os.devnull, "wb") as sink:
            os.dup2(sink.fileno(), 2)
            yield
    finally:
        os.dup2(saved, 2)
        os.close(saved)


def ready(pipe):
    # A peer writing one byte must not defeat the deadline by blocking readline.
    deadline = time.monotonic() + 35
    result = bytearray()
    while len(result) < 4096:
        remaining = deadline - time.monotonic()
        if remaining <= 0 or not select.select([pipe], [], [], remaining)[0]:
            raise TimeoutError
        chunk = os.read(pipe.fileno(), 4096 - len(result))
        if not chunk:
            raise EOFError
        result.extend(chunk)
        if b"\n" in chunk:
            data = json.loads(result.split(b"\n", 1)[0].decode("utf-8"))
            if not isinstance(data, dict):
                raise ValueError
            return data
    raise ValueError


@contextlib.contextmanager
def link(binary, settings):
    with subprocess.Popen([str(binary)], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          stderr=subprocess.DEVNULL) as child:
        try:
            child.stdin.write(json.dumps(settings).encode("utf-8") + b"\n")
            child.stdin.flush()
            yield ready(child.stdout)
        finally:
            try:
                child.stdin.close()
                if child.wait(timeout=5) != 0:
                    raise RuntimeError
            finally:
                if child.poll() is None:
                    child.kill()
                    child.wait()


def main():
    parser = Parser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--host", type=Path, required=True)
    parser.add_argument("--link", type=Path, required=True)
    args = parser.parse_args()
    if not __debug__ or os.name != "posix":
        sys.exit("Run this trial on macOS or Linux with assertions enabled.")
    stage = "checking executable paths"
    try:
        host = args.host.resolve(strict=True)
        helper = args.link.resolve(strict=True)
        key = secrets.token_hex(32)
        stage = "starting the local room"
        with quiet_children(), contextlib.ExitStack() as stack:
            port, tokens = stack.enter_context(rehearsal.room(host, 11))
            stage = "starting the host link"
            endpoint = stack.enter_context(link(helper, dict(role="host", port=port, key=key)))
            if (not re.fullmatch(r"[a-fA-F0-9]{64}", endpoint["id"])
                    or type(endpoint["relay"]) is not int or not 0 <= endpoint["relay"] <= 3):
                raise ValueError
            stage = "connecting the guest link"
            settings = dict(role="guest", key=key, id=endpoint["id"], relay=endpoint["relay"])
            guest_port = stack.enter_context(link(helper, settings))["port"]
            if type(guest_port) is not int or not 1 <= guest_port <= 65535:
                raise ValueError
            stage = "authenticating the guest panel"
            panel = rehearsal.Fake(stack, "guest", guest_port, tokens)
            assert panel.epoch == 11 and panel.seq == 0
            stage = "committing the guest panel gesture"
            # Queue both phases together so a slow route cannot expire the
            # 750 ms gesture lease while we wait for the begin acknowledgement.
            ops = [panel.submit(phase, 600000) for phase in ("begin", "end")]
            for op in ops:
                assert panel.apply(op)
            assert panel.seq == 2 and panel.actual == 600000
            stage = "checking both Live doubles alongside the panel"
            tunnel_probe.run({
                "host": {"port": port, "token": tokens["host"]},
                "guest": {"port": guest_port, "token": tokens["guest"]},
            })
            stage = "stopping the links and local room"
    except (Exception, KeyboardInterrupt):
        raise SystemExit("FAIL internet smoke test while " + stage) from None
    print("PASS internet smoke test with synthetic devices on one machine.")


if __name__ == "__main__":
    main()
