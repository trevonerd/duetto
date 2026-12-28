"""One-command Duetto integration trial. Uses loopback and disposable test doubles only."""
import argparse
import contextlib
import json
import os
from pathlib import Path
import queue
import secrets
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import time
from types import SimpleNamespace

ROOT = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(ROOT), str(ROOT / "tests")]
from bridge.probe import decode_gesture, set_normalized  # noqa: E402

FIXTURE = decode_gesture((ROOT / "protocol/gesture.json").read_bytes())
MAX_FRAME = 16384


def frame(message):
    body = json.dumps(message, separators=(",", ":"), allow_nan=False).encode()
    assert 0 < len(body) <= MAX_FRAME
    return struct.pack(">I", len(body)) + body


def exact(conn, count):
    data = bytearray()
    while len(data) < count:
        block = conn.recv(count - len(data))
        if not block:
            raise EOFError("connection closed")
        data.extend(block)
    return bytes(data)


def receive(conn):
    size, = struct.unpack(">I", exact(conn, 4))
    assert 0 < size <= MAX_FRAME
    return json.loads(exact(conn, size))


@contextlib.contextmanager
def room(binary, epoch):
    tokens = {name: secrets.token_hex(32) for name in ("host", "guest")}
    process = subprocess.Popen([str(binary), "--port", "0"], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
    try:
        process.stdin.write(json.dumps({**tokens, "epoch": epoch}).encode() + b"\n")
        process.stdin.flush()
        result = queue.Queue()
        threading.Thread(target=lambda: result.put(process.stdout.readline(1024)), daemon=True).start()
        port = json.loads(result.get(timeout=10))["port"]
        assert 0 < port <= 65535
        yield port, tokens
    finally:
        process.stdin.close()
        try:
            status = process.wait(5)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()
            raise
        finally:
            process.stdout.close()
        assert status == 0, "host exited abnormally"


def connect(port):
    conn = socket.create_connection(("127.0.0.1", port), timeout=4)
    conn.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
    return conn


def hello(role, token, client="panel"):
    return {"v": 1, "type": "hello", "role": role, "client": client, "token": token}


def expect_closed(port, payload):
    with connect(port) as conn:
        try:
            conn.sendall(payload)
            assert not conn.recv(1), "invalid client received data"
        except (ConnectionResetError, ConnectionAbortedError, BrokenPipeError):
            pass


class Fake:
    """A distinct socket, mock device and independent contiguous commit cursor."""
    def __init__(self, stack, role, port, tokens):
        self.role = role
        self.conn = stack.enter_context(connect(port))
        self.device = SimpleNamespace(min=10.0, max=110.0, value=10.0,
                                      is_quantized=False, is_enabled=True)
        self.counter = self.seq = 0
        data = frame(hello(role, tokens[role]))
        self.conn.sendall(data[:2])
        self.conn.sendall(data[2:])
        self.snapshot()

    def until(self, kind):
        for _ in range(32):
            msg = receive(self.conn)
            if msg["type"] == kind:
                return msg
            assert msg["type"] in ("state", "ack"), (kind, msg["type"])
        raise AssertionError("excess intermediate events")

    def snapshot(self):
        msg = self.until("state")
        self.epoch = msg["epoch"]
        self.seq = msg["seq"]
        self.counter = msg[self.role + "_counter"]
        self.actual = set_normalized(self.device, msg["value"])
        assert self.actual == msg["value"]
        return msg

    def send(self, msg):
        self.conn.sendall(frame(msg))

    def submit(self, phase, value):
        self.counter += 1
        if phase == "begin":
            self.touch = self.counter
        op = dict(FIXTURE, epoch=self.epoch, counter=self.counter, touch=self.touch,
                  phase=phase, value=value)
        self.send(op)
        return op

    def apply(self, op):
        event = self.until("commit")
        if event["seq"] != self.seq + 1:
            return False
        assert event["op"] == op
        self.seq += 1
        self.actual = set_normalized(self.device, op["value"])
        assert self.actual == op["value"]
        self.send({"type": "ack", "seq": self.seq, "value": self.actual})
        return True


def rehearsal(binary):
    timings = []
    with room(binary, 7) as (port, tokens), contextlib.ExitStack() as stack:
        expect_closed(port, frame(hello("guest", secrets.token_hex(32))))
        expect_closed(port, struct.pack(">I", MAX_FRAME + 1))
        host = Fake(stack, "host", port, tokens)
        guest = Fake(stack, "guest", port, tokens)
        assert host.snapshot()["guest"]
        expect_closed(port, frame(hello("host", tokens["host"])))
        assert host.actual == guest.actual == 500000

        def apply_both(op):
            for peer in (host, guest):
                assert peer.apply(op)
            assert host.seq == guest.seq and host.actual == guest.actual
            # Verify delivery of each read-back to the opposite side.
            for peer, other in ((host, guest), (guest, host)):
                for _ in range(3):
                    ack = peer.until("ack")
                    if ack["role"] == other.role:
                        assert (ack["seq"], ack["value"]) == (other.seq, other.actual)
                        break
                else:
                    raise AssertionError("missing remote ACK")

        first = guest.submit("begin", 680000)
        assert first == FIXTURE
        apply_both(first)
        host.submit("begin", 170000)
        assert host.until("reject")["reason"] == "Busy"
        apply_both(guest.submit("end", 680000))
        for invalid, reason in [(first, "Replay"), (dict(first, generation=2, counter=3, touch=3), "Generation")]:
            guest.send(invalid)
            assert guest.until("reject")["reason"] == reason
        for n in range(100):
            for sender in (host, guest):
                for phase in ("begin", "update", "end"):
                    value = (sender.counter * 7919) % 1000001
                    start = time.perf_counter_ns()
                    apply_both(sender.submit(phase, value))
                    timings.append((time.perf_counter_ns() - start) / 1e6)
        assert host.seq == guest.seq == 602
        print(f"PASS 100 gestures per direction, 600 updates. Both read back {host.actual}/1000000.")
        print(f"Local commit + two mock read-backs + crossed ACKs, p95 {sorted(timings)[569]:.2f} ms.")
        print("PASS authentication, duplicate client, contention, replay and stale generation.")

        # Ignore a real commit locally, prevent out-of-order writes, ask for a snapshot.
        op = host.submit("begin", 300000)
        assert host.apply(op)
        guest.until("commit")
        op = host.submit("end", 400000)
        assert host.apply(op) and not guest.apply(op)
        guest.send({"type": "sync"})
        guest.snapshot()
        assert host.seq == guest.seq == 604 and host.actual == guest.actual == 400000
        old = tokens["guest"]
        print("PASS gap detected and recovered by snapshot at seq 604.")
    with room(binary, 8) as (port, tokens), contextlib.ExitStack() as stack:
        expect_closed(port, frame(hello("guest", old)))
        guest = Fake(stack, "guest", port, tokens)
        guest.send(FIXTURE)
        assert guest.until("reject")["reason"] == "Epoch"
        assert guest.seq == 0 and guest.actual == 500000
        print("PASS fresh epoch rejects stale credentials and proposals. No persisted state.")


def surface_pair(binary):
    from bridge.Duetto.session import Session
    from test_surface_binding import fixture
    with room(binary, 937) as (port, tokens), tempfile.TemporaryDirectory() as temp, contextlib.ExitStack() as stack:
        pair = []
        for role in ("host", "guest"):
            config = Path(temp) / role / "session.json"
            config.parent.mkdir(mode=0o700)
            with config.open("x", encoding="utf-8") as file:
                file.write(json.dumps(dict(role=role, port=port, token=tokens[role])))
            config.chmod(0o600)
            song, param = fixture()
            session = Session(song, config_path=config, log=print)
            stack.callback(session.close)
            pair.append((session, param))

        def pump(seconds):
            end = time.monotonic() + seconds
            while time.monotonic() < end:
                for s, _ in pair:
                    s.tick()
                time.sleep(0.01)

        for _ in range(50):
            pump(0.1)
            if all(s.ready and abs(p.value-60) < .001 for s, p in pair):
                break
        assert all(s.ready and abs(p.value-60) < .001 for s, p in pair)
        panel = Fake(stack, "host", port, tokens)
        panel.submit("begin", 200000)
        assert panel.until("reject")["reason"] == "ReadOnly"
        for index, value in [(0, 85.0), (1, 26.0)]:
            seq = pair[index][0].seq
            pair[index][1].value = value
            pump(0.55)
            assert all(s.ready and s.seq > seq and abs(p.value-value) < .001 for s, p in pair)
            assert pair[0][0].seq == pair[1][0].seq
            stable = pair[0][0].seq
            pump(0.25)
            assert all(s.seq == stable for s, _ in pair), "feedback loop"
        print("PASS two actual Python adapters over TCP, bidirectional mock parameters, panel read-only, no echo.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--binary", type=Path, help="Prebuilt host to test instead of building")
    options = parser.parse_args()
    if not __debug__:
        sys.exit("Run this trial without -O.")
    binary = options.binary
    if not binary:
        subprocess.run(["cargo", "build", "--locked", "--offline", "-p", "duetto-host"], cwd=ROOT, check=True)
        binary = ROOT / "target/debug" / ("duetto-host.exe" if os.name == "nt" else "duetto-host")
    binary = binary.resolve(strict=True)
    rehearsal(binary)
    if os.name == "posix":
        surface_pair(binary)
    print("Synthetic test only. Ableton Live, the audio thread and WAN were not exercised.")


if __name__ == "__main__":
    main()
