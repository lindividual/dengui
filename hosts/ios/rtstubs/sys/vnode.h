// minimal vnode type enum values used by dir.c filetype mapping.
// Values mirror the macOS kernel enum; only the names matter here,
// the numbers never cross a boundary on iOS (getattrlist is not
// exercised by the demos at all).
#pragma once
typedef enum {
  VNON, VREG, VDIR, VBLK, VCHR, VLNK, VSOCK, VFIFO, VBAD, VSTR, VCPLX
} vtype;
