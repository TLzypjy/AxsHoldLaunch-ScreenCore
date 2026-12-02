#!/usr/bin/env python3
"""Binary-patch ScreenCore.dylib arm64e slice: floating host window level 30.0 -> 2200.0.

Why: ScreenCore's SCFloatingSceneManager sc_ensureHostHierarchy sets the
SCFloatingHostWindow windowLevel to 30.0 (fmov d0,#30.0 @ vm 0x45270, then
setWindowLevel:). 30.0 is far below the Control Center window, so when a
floating window is opened from Control Center it is created but hidden behind
Control Center. Raising it to 2200.0 (UIWindowLevelAlert + 200) lets it appear
above Control Center without touching any SpringBoard/system window level.

Implementation: single-instruction patch + an in-segment code cave trampoline.
  @ vm 0x45270 :  fmov d0, #30.0   ->  b 0x95548          (4 bytes)
  @ vm 0x95548 :  (code cave, all zero, inside __TEXT, no section)
                    adrp x16, #0x90000
                    ldr  d0, [x16, #0x798]   ; 0x90798 = 2200.0 (existing const)
                    b    0x45274            ; original: mov x0,x22 ; bl setWindowLevel:

Only the arm64e slice (cpusub 0x80000002) is patched; that is the architecture
shipped in the roothide (iphoneos-arm64e) package. The arm64 slice is untouched.
No Mach-O structure changes, no PAC pointer changes (all patched instructions
are plain branches / immediate arithmetic), so ldid -Hsha256 re-signing in the
roothide patcher works unchanged.

Idempotent: if the site already contains the patched branch, does nothing.
"""
import struct
import sys

PATH = sys.argv[1] if len(sys.argv) > 1 else None
if not PATH:
    print("usage: patch_screencore_level.py <ScreenCore.dylib>", file=sys.stderr)
    sys.exit(2)

with open(PATH, "rb") as f:
    b = bytearray(f.read())

fat_magic = b[:4]
if fat_magic != b"\xca\xfe\xba\xbe":
    print("ERROR: not a fat Mach-O", file=sys.stderr)
    sys.exit(1)
nfat = struct.unpack_from(">I", b, 4)[0]

# Locate arm64e slice (cputype 0x0100000c, cpusubtype 0x80000002)
slice_off = slice_size = None
for i in range(nfat):
    cputype, cpusub, off, size, align = struct.unpack_from(">IIIII", b, 8 + 20 * i)
    if cputype == 0x0100000C and cpusub == 0x80000002:
        slice_off, slice_size = off, size
        break
if slice_off is None:
    print("ERROR: arm64e slice not found", file=sys.stderr)
    sys.exit(1)

# Parse LC_SEGMENT_64 commands for vm->file mapping within this slice
magic = struct.unpack_from("<I", b, slice_off)[0]
if magic != 0xFEEDFACF:
    print("ERROR: unexpected Mach-O magic", file=sys.stderr)
    sys.exit(1)
ncmds = struct.unpack_from("<I", b, slice_off + 16)[0]
pos = slice_off + 32
segs = []
for _ in range(ncmds):
    cmd, cmdsize = struct.unpack_from("<II", b, pos)
    if cmd == 0x19:  # LC_SEGMENT_64
        va, vs, fo, fs = struct.unpack_from("<QQQQ", b, pos + 24)
        segs.append((va, vs, fo, fs))
    pos += cmdsize

def vm2off(vm):
    for va, vs, fo, fs in segs:
        if va <= vm < va + vs:
            return slice_off + fo + (vm - va)
    return None

# Key addresses (vm, arm64e slice)
SITE = 0x45270         # fmov d0, #30.0
RET  = 0x45274         # mov x0, x22 (kept as-is)
CAVE = 0x95548         # zero code cave in __TEXT tail
CONST = 0x90798        # existing double 2200.0

ORIG_SITE_WORD = 0x1E67D000                       # fmov d0, #30.0
PATCH_SITE = bytes.fromhex("b6400114")            # b 0x95548
PATCH_TRAMP = bytes.fromhex("d0fffff000ce43fd49bffe17")  # adrp/ldr d0/b 0x45274

o_site = vm2off(SITE)
o_cave = vm2off(CAVE)
o_const = vm2off(CONST)
if o_site is None or o_cave is None or o_const is None:
    print("ERROR: key vm address unmapped", file=sys.stderr)
    sys.exit(1)

site_word = struct.unpack_from("<I", b, o_site)[0]
if site_word == struct.unpack_from("<I", PATCH_SITE)[0]:
    print("ScreenCore level patch: already applied, nothing to do")
    sys.exit(0)
if site_word != ORIG_SITE_WORD:
    print("ERROR: unexpected site word 0x%08x (expected 0x%08x)" % (site_word, ORIG_SITE_WORD), file=sys.stderr)
    sys.exit(1)
if any(x != 0 for x in b[o_cave:o_cave + len(PATCH_TRAMP)]):
    print("ERROR: code cave not zero", file=sys.stderr)
    sys.exit(1)
const_val = struct.unpack_from("<d", b, o_const)[0]
if abs(const_val - 2200.0) > 0.001:
    print("ERROR: const @0x%x is %r, expected 2200.0" % (CONST, const_val), file=sys.stderr)
    sys.exit(1)

b[o_site:o_site + 4] = PATCH_SITE
b[o_cave:o_cave + len(PATCH_TRAMP)] = PATCH_TRAMP
with open(PATH, "wb") as f:
    f.write(b)

print("ScreenCore level patch applied: windowLevel 30.0 -> 2200.0 (arm64e slice only)")
print("  site   0x%06x: %s" % (SITE, PATCH_SITE.hex()))
print("  tramp  0x%06x: %s" % (CAVE, PATCH_TRAMP.hex()))
