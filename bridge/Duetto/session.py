"""Live 12 probe for a single shared Auto Filter frequency."""
import time
from pathlib import Path

from .binding import Binding, UnsafeBinding, SCALE
from .wire import Wire, DEFAULT_PATH, integer, private, read_config, require

STATE_KEYS = {"type", "seq", "epoch", "value", "host", "guest", "host_live",
              "guest_live", "host_counter", "guest_counter"}
OP_KEYS = {"v", "epoch", "target", "generation", "counter", "touch", "phase", "value"}


class Session:
    def __init__(self, song, config_path=DEFAULT_PATH, log=lambda message: None,
                 clock=time.monotonic):
        self.song = song
        self.path = Path(config_path)
        self.log = log
        self.clock = clock
        self.warned = False
        self.stamp = None
        self.binding = self.wire = None
        self.ready = self.closed = False
        self.seq = 0

    def _changed(self, units):
        if self.ready:
            self.pending = units
            self.changed_at = self.clock()

    def _start(self, stamp):
        self.stamp = stamp
        config = read_config(self.path, stamp)
        self.role = config["role"]
        self.restore_enabled = False
        try:
            private(self.path.with_name("restore-on-disable"))
            self.restore_enabled = True
        except FileNotFoundError:
            pass
        self.binding = Binding(self.song, self._changed)
        self.wire = Wire(config)
        self.readback = None
        self.epoch = self.touch = self.inflight = self.pending = None
        self.seq = self.counter = 0
        self.timeout = self.clock() + 5.0
        self.sent_at = 0.0
        self.log("Duetto: selected=True writable=True listener=True")

    def _stop(self, explicit=False):
        if self.wire is not None:
            self.wire.close()
            self.wire = None
        if self.binding is not None:
            try:
                if explicit and self.ready and self.restore_enabled:
                    self.binding.restore()
                    self.log("Duetto: restored=True")
            finally:
                self.binding.close()
                self.binding = None
        self.ready = False

    def close(self):
        self.closed = True
        self._stop()

    def tick(self):
        if self.closed:
            return
        try:
            try:
                private(self.path.parent, directory=True)
                stamp = private(self.path)
            except FileNotFoundError:
                if self.stamp is not None:
                    self.stamp = None
                    self._stop(explicit=True)
                return
            if stamp != self.stamp:
                self.warned = False
                self._stop()
                self._start(stamp)
            if self.wire is not None:
                self._poll()
                self.wire.flush()
        except Exception as exc:
            # Never log protocol bodies, object names, tokens or local paths.
            self._stop()
            if self.warned:
                return
            self.warned = True
            if isinstance(exc, UnsafeBinding):
                self.log("Duetto: unsafe binding. Check the probe fixture and re-enable.")
            elif isinstance(exc, OSError):
                self.log("Duetto: connection stopped. Re-enable to retry.")
            else:
                self.log("Duetto: paused. Check probe configuration and session.")

    def _poll(self):
        observed = self.binding.read()
        if self.readback is not None and self.pending is None:
            require(abs(observed - self.readback) <= 2)
        self.readback = None
        now = self.clock()
        require(self.timeout is None or now <= self.timeout)
        self.wire.poll()
        for _ in range(8):
            msg = self.wire.pop()
            if msg is None:
                break
            self._receive(msg)
            if self.clock() - now >= 0.002:
                break
        if not self.ready or self.inflight is not None:
            return
        if self.pending is not None and now - self.sent_at >= 1 / 30:
            self._propose("begin" if self.touch is None else "update", self.pending)
            self.pending = None
        elif self.pending is None and self.touch is not None and now - self.changed_at >= 0.12:
            self._propose("end", self.binding.read())

    def _propose(self, phase, value):
        self.counter = integer(self.counter + 1)
        if phase == "begin":
            self.touch = self.counter
        self.inflight = self.counter
        self.sent_at = self.clock()
        self.timeout = self.sent_at + 5.0
        self.wire.send({"v": 1, "epoch": self.epoch, "target": 10, "generation": 1,
                        "counter": self.counter, "touch": self.touch,
                        "phase": phase, "value": value})
        if phase == "end":
            self.touch = None

    def _apply(self, value):
        actual = self.binding.apply(integer(value, SCALE))
        self.wire.send({"type": "ack", "seq": self.seq, "value": actual})
        require(abs(actual - value) <= 2)
        self.readback = actual

    def _receive(self, m):
        kind = m["type"]
        seq = integer(m["seq"])
        if kind == "state":
            require(set(m) == STATE_KEYS)
            for role in ("guest", "host"):
                require(type(m[role]) is bool and type(m[role + "_live"]) is bool)
                integer(m[role + "_counter"])
            require(m[self.role] and m[self.role + "_live"])
            epoch = integer(m["epoch"])
            require(self.epoch in (None, epoch) and seq >= self.seq)
            self.epoch = epoch
            self.seq = seq
            self.counter = max(self.counter, m[self.role + "_counter"])
            if not self.ready:
                self.timeout = None
                self.ready = True
                self._apply(m["value"])
                self.log("Duetto: connected=True readback=True")
            elif self.inflight is None and self.pending is None:
                self._apply(m["value"])
            return
        require(self.ready)
        if kind == "ack":
            return
        if kind == "reject":
            require(set(m) == {"type", "reason", "counter", "seq", "value"})
            require(self.inflight is not None and seq == self.seq)
            self.counter = max(self.counter, integer(m["counter"]))
            self.pending = self.touch = self.inflight = self.timeout = None
            self._apply(m["value"])
            return
        require(kind == "commit" and seq == self.seq + 1)
        require(set(m) == {"type", "seq", "author", "op"} and m["author"] in ("host", "guest"))
        op = m["op"]
        require(set(op) == OP_KEYS)
        require(integer(op["v"]) == 1 and integer(op["epoch"]) == self.epoch)
        require(integer(op["target"]) == 10 and integer(op["generation"]) == 1)
        require(0 < integer(op["touch"]) <= integer(op["counter"]))
        require(op["phase"] in ("begin", "update", "end"))
        value = integer(op["value"], SCALE)
        self.seq = seq
        if m["author"] == self.role:
            require(self.inflight == op["counter"])
            self.inflight = self.timeout = None
            if self.pending is not None:
                # A newer manual drag already superseded the previous read-back.
                return
        else:
            self.touch = self.pending = None
        self._apply(value)
