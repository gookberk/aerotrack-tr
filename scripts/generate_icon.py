#!/usr/bin/env python3
"""Generate the 1024x1024 app icon with only the Python standard library.

The PNG is generated in CI so the repository contains no binary files.
"""
import math
import struct
import zlib
from pathlib import Path

SIZE = 1024
OUT = Path("AeroTrack/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png")


def chunk(kind: bytes, data: bytes) -> bytes:
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)


def pixel(x: int, y: int):
    # Deep navy to teal diagonal gradient.
    t = (x + y) / (2 * SIZE)
    r = int(8 + 10 * t)
    g = int(24 + 90 * t)
    b = int(58 + 110 * t)

    # A bright great-circle style arc from lower-left to upper-right.
    # Distance from a quadratic curve approximated by sampled points.
    # Cheap analytic approximation: parabola through the icon.
    u = x / SIZE
    curve_y = SIZE * (0.78 - 0.95 * u + 0.42 * u * u)
    if abs(y - curve_y) < 13 and 90 < x < 934:
        return (255, 255, 255)

    # Endpoint dots.
    for cx, cy in ((150, 700), (874, 300)):
        if math.hypot(x - cx, y - cy) < 42:
            return (255, 255, 255)
        if math.hypot(x - cx, y - cy) < 62:
            return (94, 234, 212)

    # Simple paper-plane-like triangle near the upper endpoint.
    if 700 < x < 920 and 150 < y < 360:
        if y > 150 + (x - 700) * 0.55 and y < 360 - (x - 700) * 0.25:
            return (255, 255, 255)

    return (r, g, b)


def main() -> None:
    raw = bytearray()
    for y in range(SIZE):
        raw.append(0)  # filter: none
        for x in range(SIZE):
            raw.extend(pixel(x, y))
    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", SIZE, SIZE, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 6))
    png += chunk(b"IEND", b"")
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_bytes(png)
    print(f"Wrote {OUT} ({len(png)} bytes)")


if __name__ == "__main__":
    main()
