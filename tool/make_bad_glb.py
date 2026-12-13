#!/usr/bin/env python3
"""Genera GLB invalidos a partir del Duck para probar los errores.

Salida en build/bad_glb/ (no se versiona):
  corrupto.glb    firma cambiada: no es un GLB
  truncado.glb    cortado a la mitad: longitud incoherente
  version3.glb    cabecera con version 3
"""

from __future__ import annotations

import pathlib
import struct
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCE = ROOT / "assets" / "models" / "test.glb"
OUTPUT = ROOT / "build" / "bad_glb"

MAGIC = 0x46546C67


def fail(message: str) -> None:
    print(message, file=sys.stderr)
    sys.exit(1)


def main() -> None:
    if not SOURCE.is_file():
        fail(f"No existe {SOURCE}")
    data = bytearray(SOURCE.read_bytes())
    if len(data) < 20:
        fail(f"{SOURCE} es demasiado pequeno para ser un GLB")

    magic, version, length = struct.unpack_from("<III", data, 0)
    if magic != MAGIC:
        fail(f"{SOURCE} no empieza con la firma glTF")

    OUTPUT.mkdir(parents=True, exist_ok=True)

    corrupto = bytearray(data)
    corrupto[0:4] = b"XXXX"
    (OUTPUT / "corrupto.glb").write_bytes(corrupto)

    (OUTPUT / "truncado.glb").write_bytes(bytes(data[: len(data) // 2]))

    version3 = bytearray(data)
    struct.pack_into("<I", version3, 4, 3)
    (OUTPUT / "version3.glb").write_bytes(version3)

    print(f"origen: {SOURCE.relative_to(ROOT)} ({len(data)} bytes, version {version}, "
          f"longitud declarada {length})")
    for name in ("corrupto.glb", "truncado.glb", "version3.glb"):
        path = OUTPUT / name
        print(f"escrito {path.relative_to(ROOT)} ({path.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
