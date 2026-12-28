"""Simulated Live lifecycle and deterministic transport fault injection."""
import json
import os
import struct
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from types import SimpleNamespace as Record

from bridge.Duetto import create_instance
from bridge.Duetto.session import Session
from bridge.Duetto.wire import Wire, MAX_FRAME
from test_surface_binding import fixture


class TestWire(unittest.TestCase):
    def test_fragment_and_bound(self):
        wire = object.__new__(Wire)
        wire.rx = bytearray()
        wire.tx = bytearray()
        payload = {"type": "state"}
        wire.send(payload)
        for byte in wire.tx[:-1]:
            wire.rx.append(byte)
            self.assertIsNone(wire.pop())
        wire.rx.append(wire.tx[-1])
        wire.rx.extend(wire.tx)
        self.assertEqual(wire.pop(), payload)
        self.assertEqual(wire.pop(), payload)
        for size in (0, MAX_FRAME + 1):
            wire.rx = bytearray(struct.pack(">I", size))
            with self.assertRaises(ValueError):
                wire.pop()
        wire.rx = bytearray(b'\x00\x00\x00\x0d{"a":1,"a":2}')
        with self.assertRaises(ValueError):
            wire.pop()

    def test_framework_lifecycle(self):
        class FakeControlSurface:
            def __init__(self, instance):
                self.instance = instance

            def song(self):
                return self.instance

            def log_message(self, message):
                pass

            def disconnect(self):
                self.stopped = True

            def update_display(self):
                pass

        fake = Record(ControlSurface=FakeControlSurface)
        with patch.dict("sys.modules", {"_Framework.ControlSurface": fake}), \
                patch("bridge.Duetto.session.Session") as adapter:
            song, _ = fixture()
            surface = create_instance(song)
            surface.update_display()
            adapter.return_value.tick.assert_called_once()
            surface.disconnect()
            adapter.return_value.close.assert_called_once()
            self.assertTrue(surface.stopped)


class Link:
    def __init__(self, config=None):
        self.sent = []
        self.pending = []
        self.closed = False

    def send(self, message):
        self.sent.append(message)

    def flush(self):
        pass

    def poll(self):
        pass

    def pop(self):
        return self.pending.pop(0) if self.pending else None

    def close(self):
        self.closed = True


@unittest.skipUnless(os.name == "posix", "Mac probe requires Unix permissions")
class TestSession(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.config = Path(temp.name) / "session.json"
        self.config.parent.chmod(0o700)
        self.secret = "d" * 64
        self.config.write_text(json.dumps({"token": self.secret, "port": 3016, "role": "guest"}))
        self.config.chmod(0o600)
        self.logs = []
        self.song, self.param = fixture()
        self.clock = 10.0
        self.s = Session(self.song, self.config, self.logs.append, lambda: self.clock)
        self.addCleanup(self.s.close)
        self.wire = Link()
        self.state = {"type": "state", "guest": True, "host": True, "guest_live": True,
                      "host_live": False, "host_counter": 0, "guest_counter": 60,
                      "value": 500000, "seq": 7, "epoch": 11}
        self.wire.pending.append(self.state)
        socket_stub = patch("bridge.Duetto.session.Wire", return_value=self.wire)
        self.constructor = socket_stub.start()
        self.addCleanup(socket_stub.stop)

    def test_silent_readback_drift_stops_probe(self):
        self.s.tick()
        self.param._value = 55.0
        self.s.tick()
        self.assertFalse(self.s.ready)
        self.assertEqual(self.param.listeners, [])

    def test_no_log_storm_after_grant_tampering(self):
        self.s.tick()
        self.config.chmod(0o644)
        self.s.tick()
        self.assertFalse(self.s.ready)
        before = len(self.logs)
        self.s.tick()
        self.assertEqual(len(self.logs), before)

    def test_enable_and_revoke(self):
        self.s.tick()
        self.assertTrue(self.s.ready)
        self.assertEqual(self.param.value, 60.0)
        self.assertEqual(len(self.param.listeners), 1)
        self.assertEqual(self.wire.sent, [{"type": "ack", "seq": 7, "value": 500000}])
        self.config.unlink()
        self.s.tick()
        self.assertFalse(self.s.ready)
        self.assertTrue(self.wire.closed)
        self.assertEqual(self.param.listeners, [])
        self.assertEqual(self.param.value, 60.0)

    def test_restore_with_marker(self):
        self.config.with_name("restore-on-disable").touch(mode=0o600)
        self.s.tick()
        self.config.unlink()
        self.s.tick()
        self.assertEqual(self.param.value, 30.0)

    def test_invalid_permissions(self):
        self.config.chmod(0o644)
        self.s.tick()
        self.constructor.assert_not_called()
        self.assertFalse(self.s.ready)
        self.assertEqual(self.param.value, 30.0)
        self.assertNotIn(self.secret, str(self.logs))

    def test_auth_timeout_and_rearm(self):
        self.wire.pending.clear()
        self.s.tick()
        self.clock += 6
        self.s.tick()
        self.s.tick()
        self.constructor.assert_called_once()
        self.assertTrue(self.wire.closed)
        self.assertFalse(self.s.ready)
        self.assertEqual(self.param.listeners, [])
        self.assertNotIn(self.secret, str(self.logs))

    def test_stale_commit_does_not_change_live(self):
        self.s.tick()
        self.wire.pending.append({"type": "commit", "seq": 9, "author": "host", "op": {}})
        self.s.tick()
        self.assertFalse(self.s.ready)
        self.assertEqual(self.param.value, 60.0)

    def test_automation_blocks_replacement_and_restore(self):
        self.config.with_name("restore-on-disable").touch(mode=0o600)
        self.s.tick()
        self.param.automation_state = 1
        self.config.unlink()
        self.s.tick()
        self.assertFalse(self.s.ready)
        self.assertEqual(self.param.listeners, [])
        self.assertEqual(self.param.value, 60.0)

    def test_contention_and_recovery(self):
        self.s.tick()
        self.param.value = 83
        self.s.tick()
        op = self.wire.sent[-1]
        self.assertEqual((op["phase"], op["touch"]), ("begin", 61))
        self.wire.pending.append({"type": "reject", "reason": "Busy", "counter": 61,
                                  "seq": 7, "value": 500000})
        self.s.tick()
        self.assertEqual(self.param.value, 60)
        self.assertIsNone(self.s.touch)
        self.assertEqual(self.wire.sent[-1]["type"], "ack")
        self.clock += 0.1
        self.param.value = 84
        self.s.tick()
        self.assertEqual(self.wire.sent[-1]["touch"], 62)

    def test_newer_local_gesture_not_rolled_back(self):
        self.s.tick()
        self.param.value = 88
        self.s.tick()
        op = self.wire.sent[-1]
        self.clock += 0.1
        self.param.value = 75
        self.wire.pending.append({"type": "commit", "seq": 8, "author": "guest", "op": op})
        self.s.tick()
        self.assertEqual(self.param.value, 75.0)
        self.assertEqual(self.wire.sent[-1]["phase"], "update")
        self.assertEqual(self.wire.sent[-1]["value"], 650000)

    def test_idle_drift_drops_stale_confirmation(self):
        for _ in range(5):
            self.s.tick()
        self.assertTrue(self.s.ready)
        self.param._value = 35.0
        self.s.tick()
        self.assertFalse(self.s.ready)
        self.assertEqual(self.param.listeners, [])
