#!/usr/bin/env python3
"""Refuse a tweak dylib that the arm64e system daemons could not load.

Usage: check_dylib.py <dylib>   (exit 0 = OK)
       check_dylib.py --selftest
"""
import struct
import sys

FAT_MAGIC, CPU_ARM64 = 0xCAFEBABE, 0x0100000C


def slices(data):
    """Return {cpusubtype: thin Mach-O bytes} for a thin or universal file."""
    if len(data) < 8:
        raise ValueError("file too short")
    if struct.unpack(">I", data[:4])[0] == FAT_MAGIC:
        count = struct.unpack(">I", data[4:8])[0]
        found = {}
        for i in range(count):
            cpu, sub, off, size, _ = struct.unpack(">5I", data[8 + 20 * i:28 + 20 * i])
            if cpu == CPU_ARM64:
                found[sub] = data[off:off + size]
        return found
    magic, cpu, sub = struct.unpack("<3I", data[:12])
    if magic != 0xFEEDFACF or cpu != CPU_ARM64:
        raise ValueError("not an arm64 Mach-O")
    return {sub: data}


def problems(data):
    """List why this dylib must not ship ; empty means it is fine."""
    try:
        found = slices(data)
    except (ValueError, struct.error) as err:
        return [str(err)]
    out = []
    if not any(s & 0xFFFFFF == 0 for s in found):
        out.append("missing arm64 slice")
    arm64e = [s for s in found if s & 0xFFFFFF == 2]
    if not arm64e:
        out.append("missing arm64e slice: arm64e daemons cannot load it")
    for sub in arm64e:
        if sub >> 24 != 0x80:
            out.append("arm64e slice is old ABI (caps 0x%02x, need 0x80)" % (sub >> 24))
    return out


def macho(sub):
    return struct.pack("<3I", 0xFEEDFACF, CPU_ARM64, sub) + b"\0" * 20


def fat(*subs):
    head = struct.pack(">2I", FAT_MAGIC, len(subs))
    offset = 8 + 20 * len(subs)
    for sub in subs:
        head += struct.pack(">5I", CPU_ARM64, sub, offset, 32, 0)
        offset += 32
    return head + b"".join(macho(s) for s in subs)


def selftest():
    assert problems(fat(0, 0x80000002)) == []
    assert "missing arm64e" in problems(macho(0))[0]
    assert "old ABI" in problems(fat(0, 2))[0]
    assert "old ABI" in problems(fat(0, 0x00000002))[0]
    assert "missing arm64 slice" in problems(macho(0x80000002))[0]
    assert problems(b"nope")
    print("selftest OK")


if __name__ == "__main__":
    if sys.argv[1:] == ["--selftest"]:
        selftest()
        sys.exit(0)
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    with open(sys.argv[1], "rb") as fh:
        errors = problems(fh.read())
    for error in errors:
        print("REFUSED: " + error, file=sys.stderr)
    if errors:
        sys.exit(1)
    print("OK: arm64 + arm64e new ABI")
