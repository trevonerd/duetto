"""The fixture is a test double. No Ableton installation is needed."""
import unittest
from types import SimpleNamespace as Record

from bridge.Duetto.binding import Binding, UnsafeBinding


class Parameter:
    original_name = "Frequency"
    name = "Frequency"
    is_enabled = True
    is_quantized = False
    state = automation_state = 0
    min, max = 10.0, 110.0

    def __init__(self):
        self.listeners = []
        self._value = 30.0

    def add_value_listener(self, callback):
        self.listeners.append(callback)

    def remove_value_listener(self, callback):
        self.listeners.remove(callback)

    @property
    def value(self):
        return self._value

    @value.setter
    def value(self, value):
        self._value = value
        for callback in list(self.listeners):
            callback()


def fixture():
    cutoff = Parameter()
    device = Record(class_name="AutoFilter", parameters=[cutoff])
    track = Record(name="DUETTO PROBE", devices=[device], is_frozen=False,
                   view=Record(selected_device=device))
    song = Record(tracks=[track], view=Record(selected_track=track),
                  session_automation_record=False, record_mode=False, session_record=False)
    return song, cutoff


class BindingTest(unittest.TestCase):
    def setUp(self):
        self.song, self.param = fixture()
        self.changed = []
        self.binding = Binding(self.song, self.changed.append)
        self.addCleanup(self.binding.close)

    def test_roundtrip_restore_and_cleanup(self):
        self.assertEqual(self.binding.read(), 200000)
        self.param.value = 100
        self.assertEqual(self.changed, [900000])
        self.assertEqual(self.binding.apply(500000), 500000)
        self.assertEqual(self.param.value, 60)
        self.assertEqual(self.changed, [900000])
        self.binding.restore()
        self.assertEqual(self.param.value, 30)
        self.binding.close()
        self.binding.close()
        self.assertEqual(self.param.listeners, [])

    def test_unsafe_controls_fail_before_write(self):
        for key, bad in (("automation_state", 1), ("automation_state", 2),
                         ("state", 1), ("state", 2), ("is_enabled", False),
                         ("is_quantized", True), ("is_mapped", True),
                         ("max", float("inf")), ("min", -1.0)):
            with self.subTest(key=key):
                setattr(self.param, key, bad)
                with self.assertRaises(UnsafeBinding):
                    self.binding.apply(100000)
                delattr(self.param, key)
                self.assertEqual(self.param.value, 30)

    def test_identity_change_and_replacement(self):
        self.param.value = 52
        self.song.tracks[0].devices[0].parameters[0] = Parameter()
        with self.assertRaises(UnsafeBinding):
            self.binding.restore()
        self.assertEqual(self.param.value, 52)

    def test_refuse_ambiguous_or_unselected(self):
        with self.assertRaises(UnsafeBinding):
            self.song.tracks.append(self.song.tracks[0])
            self.binding.apply(42)
        self.song.tracks.pop()
        self.song.view.selected_track = None
        with self.assertRaises(UnsafeBinding):
            Binding(self.song, self.changed.append)

    def test_unknown_parameter_is_not_inferred_by_index(self):
        self.param.original_name = self.param.name = "Unknown"
        with self.assertRaises(UnsafeBinding):
            Binding(self.song, self.changed.append)

    def test_refuse_bad_values(self):
        for value in (True, -1, 0.1, 1000001, float("nan")):
            with self.assertRaises(UnsafeBinding):
                self.binding.apply(value)
        self.assertEqual(self.param.value, 30)

    def test_second_filter_on_same_track_invalidates_binding(self):
        track = self.song.tracks[0]
        track.devices.append(Record(class_name="AutoFilter", parameters=[Parameter()]))
        with self.assertRaises(UnsafeBinding):
            self.binding.apply(700000)
        self.assertEqual(self.param.value, 30)

    def test_session_record_disallows_write_and_restore(self):
        self.param.value = 50
        self.song.session_record = True
        with self.assertRaises(UnsafeBinding):
            self.binding.apply(700000)
        with self.assertRaises(UnsafeBinding):
            self.binding.restore()
        self.assertEqual(self.param.value, 50)
