"""Loopback-only nonblocking transport for the probe, driven by script ticks."""
import errno
import json
import os
import re
import select
import socket
import stat
import struct
from pathlib import Path

MAX_FRAME = 16384
MAX_QUEUE = 4 * (MAX_FRAME + 4)
DEFAULT_PATH = Path.home() / ".duetto" / "session.json"


def require(condition):
    if not condition:
        raise ValueError("invalid probe data")


def integer(number, maximum=(1 << 64) - 1):
    require(type(number) is int and 0 <= number <= maximum)
    return number


def _unique(items):
    result = {}
    for key, value in items:
        require(key not in result)
        result[key] = value
    return result


def decode(raw):
    obj = json.loads(raw.decode("utf-8"), object_pairs_hook=_unique)
    require(type(obj) is dict)
    return obj


def signature(s):
    return s.st_dev, s.st_ino, s.st_mtime_ns, s.st_ctime_ns, s.st_size


def private(path, directory=False):
    s = path.lstat()
    require(s.st_uid == os.getuid())
    if directory:
        require(stat.S_ISDIR(s.st_mode) and stat.S_IMODE(s.st_mode) == 0o700)
    else:
        require(stat.S_ISREG(s.st_mode) and stat.S_IMODE(s.st_mode) == 0o600)
        require(s.st_nlink == 1 and s.st_size <= 1024)
    return signature(s)


def read_config(path, stamp):
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    try:
        require(signature(os.fstat(fd)) == stamp)
        config = decode(os.read(fd, 1025))
    finally:
        os.close(fd)
    require(set(config) == {"token", "port", "role"})
    require(config["role"] in ("host", "guest"))
    require(re.fullmatch("[a-f0-9]{64}", config["token"]))
    require(integer(config["port"], 65535) > 0)
    return config


class Wire:
    def __init__(self, config):
        self.rx = bytearray()
        self.tx = bytearray()
        self.socket = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        try:
            self.socket.setblocking(False)
            self.socket.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
            status = self.socket.connect_ex(("127.0.0.1", config["port"]))
            require(status in (0, errno.EINPROGRESS, errno.EWOULDBLOCK))
            self.connected = status == 0
            self.send({"type": "hello", "v": 1, "client": "live",
                       "role": config["role"], "token": config["token"]})
        except Exception:
            self.close()
            raise

    def send(self, message):
        body = json.dumps(message, separators=(",", ":"), allow_nan=False).encode()
        require(0 < len(body) <= MAX_FRAME and len(self.tx) + 4 + len(body) <= MAX_QUEUE)
        self.tx.extend(struct.pack(">I", len(body)))
        self.tx.extend(body)

    def poll(self):
        if not self.connected:
            if not select.select([], [self.socket], [], 0)[1]:
                return
            require(self.socket.getsockopt(socket.SOL_SOCKET, socket.SO_ERROR) == 0)
            self.connected = True
        try:
            room = MAX_QUEUE - len(self.rx)
            require(room > 0)
            chunk = self.socket.recv(min(room, MAX_FRAME))
            if not chunk:
                raise ConnectionError("closed")
            self.rx.extend(chunk)
        except BlockingIOError:
            pass

    def flush(self):
        if self.tx and self.connected:
            try:
                written = self.socket.send(self.tx)
                require(written > 0)
                del self.tx[:written]
            except BlockingIOError:
                pass

    def pop(self):
        if len(self.rx) < 4:
            return None
        size, = struct.unpack_from(">I", self.rx)
        require(0 < size <= MAX_FRAME)
        if len(self.rx) < size + 4:
            return None
        obj = decode(self.rx[4:4 + size])
        del self.rx[:4 + size]
        return obj

    def close(self):
        self.tx.clear()
        self.rx.clear()
        self.socket.close()
