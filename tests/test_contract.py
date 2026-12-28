import json
import unittest
from pathlib import Path
from types import SimpleNamespace
from bridge.probe import decode_gesture, media_key, set_normalized


class Contract(unittest.TestCase):
    body = Path("protocol/gesture.json").read_bytes()

    def test_roundtrip(self):
        self.assertEqual(decode_gesture(self.body)["value"], 680000)

    def test_malformed(self):
        for raw in (b'', b'[]', b'{}', b'\xff', b'['*2000+b']'*2000,
                    b'x'*16385, b'{"v":1,'+self.body[1:]):
            with self.subTest(n=len(raw)), self.assertRaises(ValueError):
                decode_gesture(raw)

    def test_values(self):
        for field, value in (("epoch", -1), ("counter", 2**64), ("v", True),
                             ("phase", "delete"), ("phase", []), ("value", 1000001),
                             ("touch", 0), ("value", float("nan")), ("peer", "host")):
            msg = json.loads(self.body)
            msg[field] = value
            with self.subTest(field=field), self.assertRaises(ValueError):
                decode_gesture(json.dumps(msg).encode())

    def test_paths(self):
        for path in ["../x.wav", "Samples/../x.wav", "Samples//x.wav",
                     "/Samples/a.wav", "Samples/a:b.wav", "Samples/CON.wav",
                     "Samples/a.exe", "Samples/a\x00.wav", "Samples/..\\b.wav"]:
            with self.subTest(path=path), self.assertRaises(ValueError):
                media_key(path)

    def test_collisions(self):
        self.assertEqual(media_key("Samples/É.WAV"), media_key("Samples/e\u0301.wav"))

    def test_parameter(self):
        p = SimpleNamespace(min=-1, max=1, value=0, is_enabled=True, is_quantized=False)
        self.assertEqual(set_normalized(p, 750000), 750000)
        self.assertEqual(p.value, 0.5)
        p.is_quantized = True
        with self.assertRaises(ValueError):
            set_normalized(p, 0)
        self.assertEqual(p.value, 0.5)

    def test_reject_bad_bounds(self):
        for hi in [0, -1, float("inf"), float("nan")]:
            p = SimpleNamespace(min=0, max=hi, value=0, is_enabled=True, is_quantized=False)
            with self.assertRaises(ValueError):
                set_normalized(p, 0)
