#!/usr/bin/env python3
"""Diferencias entre dos APK, para que la app se actualice bajando menos.

Formato (lo aplica FluxerApkPatch.kt): «FXPATCH1», tamaño del APK nuevo (8
bytes) y después órdenes hasta el final:
  C + desplazamiento (8) + longitud (8): copiar esos bytes del APK instalado
  D + longitud (8) + bytes: añadir esos bytes tal cual
Los ficheros de un APK van comprimidos uno a uno, así que lo que no cambia
entre versiones está igual en los dos, solo que en otro sitio: se copia. Lo
demás (lo que cambió, el índice del zip y la firma) va dentro.

Uso: make_patch.py <apk instalado> <apk nuevo> <salida>
"""
import struct
import sys
import zipfile


def entries(path: str) -> dict[tuple, tuple[int, int]]:
    """(nombre, crc, comprimido) -> (inicio, fin) de cabecera local + datos."""
    out = {}
    with open(path, "rb") as f, zipfile.ZipFile(path) as z:
        for info in z.infolist():
            f.seek(info.header_offset)
            head = f.read(30)
            if head[:4] != b"PK\x03\x04":
                sys.exit(f"{path}: cabecera local rara en {info.filename}")
            name_len, extra_len = struct.unpack("<HH", head[26:30])
            start = info.header_offset + 30 + name_len + extra_len
            out[(info.filename, info.CRC, info.compress_size)] = (start, start + info.compress_size)
    return out


def main(old_path: str, new_path: str, out_path: str) -> None:
    old = entries(old_path)
    new = entries(new_path)
    old_data = open(old_path, "rb").read()
    new_data = open(new_path, "rb").read()
    # Tramos del APK nuevo que se pueden copiar del instalado.
    copies = []
    for key, (ns, ne) in new.items():
        if key in old:
            os_, oe = old[key]
            if old_data[os_:oe] == new_data[ns:ne] and ne > ns:
                copies.append((ns, ne, os_))
    copies.sort()
    with open(out_path, "wb") as out:
        out.write(b"FXPATCH1" + struct.pack(">Q", len(new_data)))
        pos = 0
        for ns, ne, os_ in copies:
            if ns > pos:
                out.write(b"D" + struct.pack(">Q", ns - pos) + new_data[pos:ns])
            out.write(b"C" + struct.pack(">QQ", os_, ne - ns))
            pos = ne
        if pos < len(new_data):
            out.write(b"D" + struct.pack(">Q", len(new_data) - pos) + new_data[pos:])


def apply(old_path: str, patch_path: str, out_path: str) -> None:
    """Lo mismo que hace la app, para comprobar el resultado aquí."""
    old = open(old_path, "rb").read()
    p = open(patch_path, "rb").read()
    assert p[:8] == b"FXPATCH1"
    size = struct.unpack(">Q", p[8:16])[0]
    i, res = 16, bytearray()
    while i < len(p):
        op = p[i:i + 1]
        if op == b"C":
            off, n = struct.unpack(">QQ", p[i + 1:i + 17])
            res += old[off:off + n]
            i += 17
        elif op == b"D":
            n = struct.unpack(">Q", p[i + 1:i + 9])[0]
            res += p[i + 9:i + 9 + n]
            i += 9 + n
        else:
            sys.exit("diferencias estropeadas")
    assert len(res) == size
    open(out_path, "wb").write(res)


if __name__ == "__main__":
    if len(sys.argv) == 5 and sys.argv[1] == "--apply":
        apply(*sys.argv[2:])
    elif len(sys.argv) == 4:
        main(*sys.argv[1:])
    else:
        sys.exit(__doc__)
