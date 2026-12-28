"""Small Python bridge contracts. No network, Live imports or filesystem writes."""
import json
import math
import re
import unicodedata

MAX_BYTES = 16384
LIMIT = (1 << 64) - 1


def unique(items):
    obj = {}
    for key, value in items:
        if key in obj:
            raise ValueError("duplicate key")
        obj[key] = value
    return obj


def decode_gesture(raw):
    """Validate a complete body after its frame length has been checked."""
    if type(raw) is not bytes or not 1 <= len(raw) <= MAX_BYTES:
        raise ValueError("body size")
    try:
        msg = json.loads(raw.decode("utf-8"), object_pairs_hook=unique)
    except RecursionError as exc:
        raise ValueError("too deep") from exc
    numbers = {"epoch", "target", "generation", "counter", "touch", "value"}
    if type(msg) is not dict or set(msg) != numbers | {"phase", "v"}:
        raise ValueError("fields")
    if type(msg["v"]) is not int or msg["v"] != 1:
        raise ValueError("version")
    if msg["phase"] not in ("begin", "update", "end"):
        raise ValueError("phase")
    if any(type(msg[k]) is not int or not 0 <= msg[k] <= LIMIT for k in numbers):
        raise ValueError("unsigned integer required")
    if msg["value"] > 1_000_000 or not 0 < msg["touch"] <= msg["counter"]:
        raise ValueError("gesture bounds")
    if msg["phase"] == "begin" and msg["counter"] != msg["touch"]:
        raise ValueError("touch must start at counter")
    return msg


def media_key(path):
    """Portable comparison key only. Never authorize a write based on this alone."""
    if type(path) is not str or len(path.encode("utf-8")) > 1024:
        raise ValueError("path length")
    parts = unicodedata.normalize("NFC", path).split("/")
    if len(parts) < 2 or parts[0] != "Samples":
        raise ValueError("media root")
    for item in parts:
        if not item or item.endswith((" ", ".")) or len(item.encode()) > 240:
            raise ValueError("component")
        if any(c in '\\:*?"<>|' or unicodedata.category(c).startswith("C") for c in item):
            raise ValueError("invalid character")
        if re.fullmatch(r"(?i)(con|prn|aux|nul|com[1-9]|lpt[1-9])", item.split(".")[0]):
            raise ValueError("reserved name")
    if not parts[-1].lower().endswith((".wav", ".aiff", ".aif", ".flac")):
        raise ValueError("media type")
    return "/".join(parts).casefold()


def set_normalized(parameter, units):
    """Mock-tested adapter for a continuous, unmapped, unautomated parameter.
    Caller must check identity, writability and automation on Live's script thread.
    """
    if type(units) is not int or not 0 <= units <= 1_000_000:
        raise ValueError("bad value")
    lo, hi = parameter.min, parameter.max
    if not all(map(math.isfinite, (lo, hi, hi - lo))) or hi <= lo:
        raise ValueError("bad bounds")
    if parameter.is_quantized or not parameter.is_enabled:
        raise ValueError("unsupported parameter")
    parameter.value = lo + (hi - lo) * (units / 1_000_000)
    actual = parameter.value
    if not lo <= actual <= hi:
        raise ValueError("read-back failed")
    return round((actual - lo) / (hi - lo) * 1_000_000)
