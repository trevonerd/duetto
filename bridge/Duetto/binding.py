"""One explicitly selected stock device. No index fallback or project traversal."""
import math

TRACK_NAME = "DUETTO PROBE"
DEVICE_CLASSES = ("AutoFilter", "AutoFilter2")
PARAMETERS = ("frequency", "filter freq", "filter frequency", "cutoff", "freq")
SCALE = 1_000_000


class UnsafeBinding(ValueError):
    """Stop instead of redirecting a write to an ambiguous or changed object."""


def handles_equal(a, b):
    # Live can return fresh proxies for the same object on subsequent reads.
    return a is b or a == b


def check(condition):
    if not condition:
        raise UnsafeBinding("target not safe")


def cutoff(device):
    matches = [
        p for p in device.parameters
        if (getattr(p, "original_name", "") or p.name).strip().lower() in PARAMETERS
    ]
    check(len(matches) == 1)
    return matches[0]


class Binding:
    """Only call from Live's control-surface thread."""

    def __init__(self, song, changed):
        self.song = song
        self.track = song.view.selected_track
        check(self.track is not None)
        self.device = self.track.view.selected_device
        check(self.device is not None and self.device.class_name in DEVICE_CLASSES)
        self.param = cutoff(self.device)
        self.lo, self.hi = self.param.min, self.param.max
        self.changed = changed
        self.writing = False
        self.closed = False
        self.invalid = False
        self.expected = None
        self.original = self.read()
        self.original_native = self.param.value
        self.param.add_value_listener(self._notify)

    def verify(self):
        check(not self.closed and not self.invalid)
        tracks = [t for t in self.song.tracks if t.name == TRACK_NAME]
        check(len(tracks) == 1 and handles_equal(tracks[0], self.track))
        check(not self.track.is_frozen and not self.song.record_mode)
        check(not self.song.session_automation_record and not self.song.session_record)
        filters = [d for d in self.track.devices if d.class_name in DEVICE_CLASSES]
        check(len(filters) == 1 and handles_equal(filters[0], self.device))
        check(self.device.class_name in DEVICE_CLASSES)
        check(handles_equal(self.param, cutoff(self.device)))
        p = self.param
        check(p.is_enabled and not p.is_quantized)
        check(int(p.automation_state) == 0 and int(p.state) == 0)
        check(not getattr(p, "is_mapped", False))
        check((p.min, p.max) == (self.lo, self.hi) and self.hi > self.lo)
        check(math.isfinite(self.hi - self.lo))

    def _units(self):
        native = self.param.value
        check(self.lo <= native <= self.hi)
        return round((native - self.lo) / (self.hi - self.lo) * SCALE)

    def read(self):
        self.verify()
        return self._units()

    def _notify(self):
        # No writes or socket calls from listeners. Validate topology again on tick.
        if self.closed or self.writing:
            return
        try:
            units = self._units()
            if units != self.expected:
                self.expected = None
                self.changed(units)
        except Exception:
            self.invalid = True

    def _write(self, native):
        self.writing = True
        try:
            self.param.value = native
            self.expected = self._units()
            return self.expected
        finally:
            self.writing = False

    def apply(self, units):
        check(type(units) is int and 0 <= units <= SCALE)
        actual = self.read()
        if actual != units:
            actual = self._write(self.lo + (self.hi - self.lo) * (units / SCALE))
        return actual

    def restore(self):
        self.verify()
        return self._write(self.original_native)

    def close(self):
        if not self.closed:
            self.closed = True
            try:
                self.param.remove_value_listener(self._notify)
            except (RuntimeError, ReferenceError):
                # Live may already have invalidated the device handle.
                pass
