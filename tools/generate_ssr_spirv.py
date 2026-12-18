#!/usr/bin/env python3
"""Regenerate only the SSR Vulkan shader blobs embedded in the native header.

Run from any directory:
  python tools/generate_ssr_spirv.py --dxc /path/to/dxc --check
  python tools/generate_ssr_spirv.py --dxc /path/to/dxc

The compiler version is printed because different DXC builds can emit
different valid SPIR-V. This script only changes the six ssr.hlsl blobs.
"""

import argparse
import hashlib
import os
from pathlib import Path
import re
import struct
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "src/native/shaders/ssr.hlsl"
HEADER = ROOT / "src/native/shaders/spirv/skate3_native_shaders_spirv.h"

# entry, shader model, runtime variant, C++ array name.
MATRIX = (
    ("vs_main", "vs_6_0", "", "k_ssr_vs_main"),
    ("ps_linearize", "ps_6_0", "", "k_ssr_ps_linearize"),
    ("ps_linearize", "ps_6_0", "SSR_MSAA=1", "k_ssr_ps_linearize_SSR_MSAA_1"),
    ("ps_march", "ps_6_0", "", "k_ssr_ps_march"),
    ("ps_composite", "ps_6_0", "", "k_ssr_ps_composite"),
    ("ps_composite", "ps_6_0", "SHOWCASE=1", "k_ssr_ps_composite_SHOWCASE_1"),
)
BINDINGS = {
    "b0": (0, 0), "s0": (0, 1), "s1": (0, 2),
    "t0": (1, 0), "t1": (2, 0), "t2": (3, 0),
}
NAMES = {entry[3] for entry in MATRIX}
ARRAY_RE = re.compile(r"static const uint32_t (\w+)\[\] = \{.*?\n\};", re.S)
COMMENT_RE = re.compile(r"// ssr\.hlsl : ([^\n]+)\n(static const uint32_t \w+\[\] = \{.*?\n\};)", re.S)


def compile_blobs(dxc, directory, source):
    blobs = {}
    for entry, profile, variant, name in MATRIX:
        output = directory / (name + ".spv")
        args = [str(dxc), str(source), "-E", entry, "-T", profile,
                "-spirv", "-fspv-target-env=vulkan1.1", "-O3", "-Fo", str(output)]
        for register, (descriptor_set, binding) in BINDINGS.items():
            args.extend(["-fvk-bind-register", register, "0", str(binding), str(descriptor_set)])
        for define in filter(None, variant.split(";")):
            args.extend(["-D", define])
        subprocess.run(args, check=True)
        data = output.read_bytes()
        if len(data) < 20 or len(data) % 4 or struct.unpack_from("<I", data)[0] != 0x07230203:
            raise ValueError("DXC emitted invalid SPIR-V for " + entry + " " + variant)
        blobs[name] = data
    return blobs


def format_words(data):
    words = struct.unpack("<" + "I" * (len(data) // 4), data)
    lines = []
    for start in range(0, len(words), 8):
        lines.append("    " + ", ".join(f"0x{word:08x}" for word in words[start:start + 8]) + ",")
    return "\n".join(lines)


def update_header(original, blobs):
    text = original.decode("utf-8")
    found = set()

    def replace(match):
        comment, array = match.groups()
        name_match = re.match(r"static const uint32_t (\w+)\[\]", array)
        name = name_match.group(1)
        if name not in blobs:
            return match.group(0)
        found.add(name)
        data = blobs[name]
        variant = next(v for _, _, v, n in MATRIX if n == name)
        entry = next(e for e, _, v, n in MATRIX if n == name and v == variant)
        label = entry + (" [" + variant + "]" if variant else "")
        return (f"// ssr.hlsl : {label} ({len(data)} bytes)\n"
                f"static const uint32_t {name}[] = {{\n{format_words(data)}\n}};")

    text = COMMENT_RE.sub(replace, text)
    if found != NAMES:
        raise ValueError("Did not find all expected SSR blobs: " + ", ".join(sorted(NAMES - found)))
    return text.encode("utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dxc", required=True, type=Path)
    parser.add_argument("--source", type=Path, default=SOURCE)
    parser.add_argument("--header", type=Path, default=HEADER)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    source = args.source.resolve()
    header = args.header.resolve()
    original = header.read_bytes()
    compiler = subprocess.check_output([str(args.dxc.resolve()), "--version"], text=True).strip()
    with tempfile.TemporaryDirectory(prefix="ssr-spirv-") as temp:
        blobs = compile_blobs(args.dxc.resolve(), Path(temp), source)
    updated = update_header(original, blobs)
    if args.check and updated != original:
        print("DIFF: SSR SPIR-V differs from current header")
        return 1
    if not args.check and updated != original:
        temporary = header.with_suffix(header.suffix + ".tmp")
        temporary.write_bytes(updated)
        os.replace(temporary, header)
    print("PASS: SSR SPIR-V compiled with " + compiler)
    print("header SHA256: " + hashlib.sha256(updated).hexdigest())
    for _, _, variant, name in MATRIX:
        print(f"{name} [{variant or 'default'}]: {len(blobs[name])} bytes")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
