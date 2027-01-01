"""Inspect the unsigned Google Play app bundle without exposing keys."""
import struct
import sys
import zipfile
from pathlib import Path

bundle = Path(sys.argv[1])
print(f"Bundle bytes: {bundle.stat().st_size}")
with zipfile.ZipFile(bundle) as z:
    assert z.testzip() is None, "Bundle archive is corrupt"
    names = z.namelist()
    assert "base/manifest/AndroidManifest.xml" in names, "Missing Android manifest"
    assert "BundleConfig.pb" in names, "Missing bundle config"
    assert "base/assets/flutter_assets/assets/gm3tna_logo.png" in names, "Missing brand logo"
    assert not any(n.startswith("META-INF/") and n.upper().endswith((".RSA", ".DSA", ".EC")) for n in names), "Unexpected signing certificate"
    libs = [n for n in names if n.startswith("base/lib/") and n.endswith(".so")]
    archs = sorted({n.split("/")[2] for n in libs})
    print("Native architectures:", ", ".join(archs))
    assert "arm64-v8a" in archs, "Missing arm64 build"
    print("Native ELF load segment alignment:")
    issues = []
    for name in libs:
        b = z.read(name)
        if b[:4] != b"\x7fELF":
            issues.append((name, "Not ELF"))
            continue
        endian = "<" if b[5] == 1 else ">"
        if b[4] == 2:
            hdr = struct.unpack_from(endian + "HHIQQQIHHHHHH", b, 16)
            off, size, count = hdr[4], hdr[8], hdr[9]
            fmt = endian + "IIQQQQQQ"
            align_idx = 7
        else:
            hdr = struct.unpack_from(endian + "HHIIIIIHHHHHH", b, 16)
            off, size, count = hdr[4], hdr[8], hdr[9]
            fmt = endian + "IIIIIIII"
            align_idx = 7
        aligns = [p[align_idx] for i in range(count)
                  if (p := struct.unpack_from(fmt, b, off + i * size))[0] == 1]
        minimum = min(aligns) if aligns else 0
        print(f"{name}: 0x{minimum:x}")
        if "arm64-v8a" in name and minimum < 16384:
            issues.append((name, f"64-bit LOAD alignment {minimum} < 16384"))
    if issues:
        print("16 KB ALIGNMENT ISSUES:", issues)
    else:
        print("64-bit ELF LOAD alignment: PASS (16 KB)")
    print("ZIP structure and required app assets: PASS")
