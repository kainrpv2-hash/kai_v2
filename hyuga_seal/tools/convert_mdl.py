"""Convertit un modele de joueur Source (.mdl + .vvd + .dx90.vtx, version 44 a 49) et ses textures
(.vtf DXT1 / DXT5 / BGRA) en un fichier JavaScript lisible par la preview.

    python3 convert_mdl.py MODELE.mdl DOSSIER_MATERIALS SORTIE.js [NOM_VARIABLE]

Le fichier produit definit window.<NOM_VARIABLE> = {
  bones:   [{ name, parent, bind: [16 flottants, matrice monde du repos en coordonnees du modele] }],
  vertex:  { pos, nrm, uv, bi, bw } (tableaux en base64), meshes: [{ material, index (base64, Uint32) }],
  materials: [{ name, base: png base64, lightwarp: png base64 | null }]
}
Coordonnees du modele : celles de Source (x avant, y gauche, z haut), en pouces.
"""
import base64
import io
import os
import re
import struct
import sys

import numpy as np
from PIL import Image


# --------------------------------------------------------------------------- MDL

def cstr(b, off):
    return b[off:b.index(b"\0", off)].decode("latin-1")


def read_mdl(path):
    b = open(path, "rb").read()
    ident, ver = struct.unpack_from("<4si", b, 0)
    assert ident == b"IDST" and 44 <= ver <= 49, "MDL inattendu"
    numbones, boneindex = struct.unpack_from("<ii", b, 156)
    numtex, texidx, numcd, cdidx, _, numfam, famidx, numbp, bpidx = struct.unpack_from("<9i", b, 204)

    bones = []
    for i in range(numbones):
        o = boneindex + i * 216
        name = cstr(b, o + struct.unpack_from("<i", b, o)[0])
        parent = struct.unpack_from("<i", b, o + 4)[0]
        p2b = np.array(struct.unpack_from("<12f", b, o + 96), dtype=np.float64).reshape(3, 4)
        m = np.eye(4)
        m[:3, :4] = p2b
        bones.append({"name": name, "parent": parent, "bind": np.linalg.inv(m)})   # repos : os -> modele

    textures = [cstr(b, texidx + i * 64 + struct.unpack_from("<i", b, texidx + i * 64)[0]) for i in range(numtex)]
    cdpaths = [cstr(b, struct.unpack_from("<i", b, cdidx + i * 4)[0]) for i in range(numcd)]
    skin = [struct.unpack_from("<h", b, famidx + k * 2)[0] for k in range(numtex)] if numfam else list(range(numtex))

    models = []
    for bp in range(numbp):
        bo = bpidx + bp * 16
        _, nummodels, _, modelindex = struct.unpack_from("<iiii", b, bo)
        for mi in range(nummodels):
            mo = bo + modelindex + mi * 148
            nummeshes, meshindex, numverts, vertexindex = struct.unpack_from("<iiii", b, mo + 72)
            meshes = []
            for k in range(nummeshes):
                so = mo + meshindex + k * 116
                material, _, mverts, voff = struct.unpack_from("<iiii", b, so)
                meshes.append({"material": material, "vertexoffset": voff, "numverts": mverts})
            models.append({"bodypart": bp, "vertexstart": vertexindex // 48, "meshes": meshes})
    return {"bones": bones, "textures": textures, "cdpaths": cdpaths, "skin": skin, "models": models}


# --------------------------------------------------------------------------- VVD

def read_vvd(path):
    b = open(path, "rb").read()
    assert b[:4] == b"IDSV"
    numlods = struct.unpack_from("<i", b, 12)[0]
    lodverts = struct.unpack_from("<8i", b, 16)
    numfix, fixstart, vstart, _ = struct.unpack_from("<4i", b, 48)
    n = lodverts[0]
    raw = np.frombuffer(b, dtype=np.uint8, count=n * 48, offset=vstart).reshape(n, 48)
    if numfix:
        # reconstitue la liste du LOD 0 a partir de la table de corrections
        order = []
        for i in range(numfix):
            lod, src, cnt = struct.unpack_from("<iii", b, fixstart + i * 12)
            if lod >= 0:
                order.extend(range(src, src + cnt))
        total = struct.unpack_from("<i", b, 16)[0]
        allraw = np.frombuffer(b, dtype=np.uint8, count=max(order) * 48 + 48, offset=vstart).reshape(-1, 48)
        raw = allraw[order]
    w = raw[:, 0:12].copy().view("<f4").reshape(-1, 3)
    bi = raw[:, 12:15].astype(np.uint8)
    nb = raw[:, 15]
    pos = raw[:, 16:28].copy().view("<f4").reshape(-1, 3)
    nrm = raw[:, 28:40].copy().view("<f4").reshape(-1, 3)
    uv = raw[:, 40:48].copy().view("<f4").reshape(-1, 2)
    # poids au-dela du nombre d'os utilises mis a zero, puis normalises
    for k in range(3):
        w[nb <= k, k] = 0
        bi[nb <= k, k] = 0
    s = w.sum(1, keepdims=True)
    s[s == 0] = 1
    w = w / s
    return {"pos": pos, "nrm": nrm, "uv": uv, "bi": bi, "bw": w}


# --------------------------------------------------------------------------- VTX

def read_vtx(path, mdl):
    b = open(path, "rb").read()
    ver, _, _, _, _, _, numlods, _, numbp, bpoff = struct.unpack_from("<iiHHiiiiii", b, 0)
    assert ver == 7

    def strip_group_size(sg_off, nverts, nidx, idx_off):
        # anciennes versions : 25 octets ; recentes (topologie) : 33 octets. On teste la coherence.
        return 25

    out = []      # (material, indices dans le tableau global de sommets)
    mi_global = 0
    for bp in range(numbp):
        bo = bpoff + bp * 8
        nummodels, modoff = struct.unpack_from("<ii", b, bo)
        for m in range(nummodels):
            mo = bo + modoff + m * 8
            _, lodoff = struct.unpack_from("<ii", b, mo)
            lo = mo + lodoff                                   # LOD 0
            nummeshes, meshoff, _ = struct.unpack_from("<iif", b, lo)
            model = mdl["models"][mi_global]
            mi_global += 1
            for k in range(nummeshes):
                me = lo + meshoff + k * 9
                numsg, sgoff = struct.unpack_from("<ii", b, me)
                mesh = model["meshes"][k]
                base = model["vertexstart"] + mesh["vertexoffset"]
                tris = []
                sgsize = None
                for g in range(numsg):
                    for size in ((sgsize,) if sgsize else (25, 33)):
                        so = me + sgoff + g * size
                        nv, voff, ni, ioff, ns, soff = struct.unpack_from("<6i", b, so)
                        if 0 < nv < 200000 and 0 < ni < 2000000 and so + ioff + ni * 2 <= len(b) and so + voff + nv * 9 <= len(b):
                            sgsize = size
                            break
                    verts = [struct.unpack_from("<H", b, so + voff + v * 9 + 4)[0] for v in range(nv)]
                    idx = struct.unpack_from("<%dH" % ni, b, so + ioff)
                    tris.extend(base + verts[i] for i in idx)
                out.append({"material": mdl["skin"][mesh["material"]] if mesh["material"] < len(mdl["skin"]) else mesh["material"],
                            "index": np.array(tris, dtype=np.uint32)})
    return out


# --------------------------------------------------------------------------- VTF

def dxt_block_colors(c0, c1):
    def rgb(c):
        return np.stack([((c >> 11) & 31) * 255 // 31, ((c >> 5) & 63) * 255 // 63, (c & 31) * 255 // 31], -1).astype(np.int32)
    a, b = rgb(c0), rgb(c1)
    gt = (c0 > c1)[:, None]
    c2 = np.where(gt, (2 * a + b) // 3, (a + b) // 2)
    c3 = np.where(gt, (a + 2 * b) // 3, 0)
    return np.stack([a, b, c2, c3], 1), ~gt[:, 0]


def decode_dxt(data, w, h, dxt5):
    bw, bh = max(1, (w + 3) // 4), max(1, (h + 3) // 4)
    bs = 16 if dxt5 else 8
    blk = np.frombuffer(data, dtype=np.uint8, count=bw * bh * bs).reshape(-1, bs)
    col = blk[:, 8:] if dxt5 else blk
    c0 = col[:, 0].astype(np.uint32) | (col[:, 1].astype(np.uint32) << 8)
    c1 = col[:, 2].astype(np.uint32) | (col[:, 3].astype(np.uint32) << 8)
    pal, punch = dxt_block_colors(c0, c1)
    bits = col[:, 4:8].astype(np.uint32)
    code = (bits[:, 0] | bits[:, 1] << 8 | bits[:, 2] << 16 | bits[:, 3] << 24)
    idx = np.stack([(code >> (2 * i)) & 3 for i in range(16)], 1)
    rgb = np.take_along_axis(pal, idx[:, :, None].repeat(3, 2), 1)
    alpha = np.full(idx.shape, 255, np.int32)
    if dxt5:
        a0 = blk[:, 0].astype(np.int32)
        a1 = blk[:, 1].astype(np.int32)
        ab = blk[:, 2:8].astype(np.uint64)
        acode = sum(ab[:, i] << np.uint64(8 * i) for i in range(6))
        aidx = np.stack([((acode >> np.uint64(3 * i)) & np.uint64(7)).astype(np.int32) for i in range(16)], 1)
        tab = np.zeros((len(blk), 8), np.int32)
        tab[:, 0], tab[:, 1] = a0, a1
        big = a0 > a1
        for i in range(1, 7):
            tab[:, i + 1] = np.where(big, ((7 - i) * a0 + i * a1) // 7, 0)
        for i in range(1, 5):
            tab[:, i + 1] = np.where(big, tab[:, i + 1], ((5 - i) * a0 + i * a1) // 5)
        tab[:, 6] = np.where(big, tab[:, 6], 0)
        tab[:, 7] = np.where(big, tab[:, 7], 255)
        alpha = np.take_along_axis(tab, aidx, 1)
    elif punch.any():
        alpha[(idx == 3) & punch[:, None]] = 0
    px = np.concatenate([rgb, alpha[:, :, None]], 2).reshape(bh, bw, 4, 4, 4).transpose(0, 2, 1, 3, 4).reshape(bh * 4, bw * 4, 4)
    return px[:h, :w].astype(np.uint8)


FMT = {0: ("RGBA8888", 4), 2: ("RGB888", 3), 3: ("BGR888", 3), 12: ("BGRA8888", 4), 13: ("DXT1", 0.5), 15: ("DXT5", 1), 16: ("BGRX8888", 4)}


def mip_size(fmt, w, h):
    name, bpp = FMT[fmt]
    if name.startswith("DXT"):
        return max(1, (w + 3) // 4) * max(1, (h + 3) // 4) * (8 if name == "DXT1" else 16)
    return int(w * h * bpp)


def read_vtf(path):
    b = open(path, "rb").read()
    vmaj, vmin, hsize = struct.unpack_from("<III", b, 4)
    w, h, flags, frames, first = struct.unpack_from("<HHIHH", b, 16)
    fmt, mips, lowfmt, lw, lh = struct.unpack_from("<IBIBB", b, 52)
    depth = struct.unpack_from("<H", b, 63)[0] if vmin >= 2 else 1
    frames = max(1, frames)
    faces = 6 if flags & 0x4000 else 1
    hi_off = None
    if vmin >= 3:
        nres = struct.unpack_from("<I", b, 68)[0]
        for i in range(nres):
            tag, off = struct.unpack_from("<3sxI", b, 80 + i * 8)
            if tag == b"\x30\x00\x00":
                hi_off = off
    if hi_off is None:
        low = mip_size(lowfmt, lw, lh) if lowfmt != 0xFFFFFFFF and lw else 0
        hi_off = hsize + low
    # mips du plus petit au plus grand : on saute jusqu'au niveau 0
    off = hi_off
    for m in range(mips - 1, 0, -1):
        off += mip_size(fmt, max(1, w >> m), max(1, h >> m)) * frames * faces * max(1, depth >> m)
    data = b[off:off + mip_size(fmt, w, h)]
    name = FMT[fmt][0]
    if name == "DXT1":
        return decode_dxt(data, w, h, False)
    if name == "DXT5":
        return decode_dxt(data, w, h, True)
    px = np.frombuffer(data, dtype=np.uint8).reshape(h, w, -1)
    if name == "BGRA8888" or name == "BGRX8888":
        px = px[..., [2, 1, 0, 3]]
    elif name == "BGR888":
        px = px[..., [2, 1, 0]]
    if px.shape[2] == 3:
        px = np.dstack([px, np.full((h, w), 255, np.uint8)])
    return px


def png64(rgba):
    buf = io.BytesIO()
    Image.fromarray(rgba, "RGBA").save(buf, "PNG", optimize=True)
    return base64.b64encode(buf.getvalue()).decode()


def find_vmt_param(text, key):
    m = re.search(r'"?\$%s"?\s+"([^"]*)"' % re.escape(key), text, re.I)
    return m.group(1) if m else None


def find_file(root, rel, ext):
    rel = re.sub(r"/+", "/", rel.replace("\\", "/")).strip("/").lower()
    for dp, _, fs in os.walk(root):
        for f in fs:
            full = os.path.join(dp, f)
            r = os.path.relpath(full, root).replace("\\", "/").lower()
            if r == rel + ext:
                return full
    return None


def b64(a):
    return base64.b64encode(np.ascontiguousarray(a).tobytes()).decode()


def main():
    mdl_path, mat_root, out_path = sys.argv[1:4]
    var = sys.argv[4] if len(sys.argv) > 4 else "GMOD_MODEL"
    stem = mdl_path[:-4]
    mdl = read_mdl(mdl_path)
    vvd = read_vvd(stem + ".vvd")
    meshes = read_vtx(stem + ".dx90.vtx", mdl)

    mats = []
    for tex in mdl["textures"]:
        entry = {"name": tex, "base": None, "lightwarp": None}
        for cd in mdl["cdpaths"]:
            vmt = find_file(mat_root, os.path.join("materials", cd, tex), ".vmt")
            if not vmt:
                continue
            text = open(vmt, encoding="latin-1").read()
            for key, field in (("basetexture", "base"), ("lightwarptexture", "lightwarp")):
                ref = find_vmt_param(text, key)
                if ref:
                    vtf = find_file(mat_root, os.path.join("materials", ref), ".vtf")
                    if vtf:
                        entry[field] = png64(read_vtf(vtf))
                        print(field, "<-", os.path.relpath(vtf, mat_root))
            break
        mats.append(entry)

    js = {
        "bones": [{"name": bn["name"], "parent": bn["parent"], "bind": [round(float(x), 5) for x in bn["bind"].T.reshape(-1)]}
                  for bn in mdl["bones"]],
        "vertex": {"count": len(vvd["pos"]), "pos": b64(vvd["pos"].astype("<f4")), "nrm": b64(vvd["nrm"].astype("<f4")),
                   "uv": b64(vvd["uv"].astype("<f4")), "bi": b64(np.pad(vvd["bi"], ((0, 0), (0, 1))).astype(np.uint8)),
                   "bw": b64(np.pad(vvd["bw"], ((0, 0), (0, 1))).astype("<f4"))},
        "meshes": [{"material": m["material"], "count": len(m["index"]), "index": b64(m["index"].astype("<u4"))} for m in meshes],
        "materials": mats,
    }
    import json
    with open(out_path, "w", newline="\n") as f:
        f.write("// Genere par tools/convert_mdl.py a partir de %s\n" % os.path.basename(mdl_path))
        f.write("window.%s = %s;\n" % (var, json.dumps(js, separators=(",", ":"))))
    pos = vvd["pos"]
    print("os", len(mdl["bones"]), "sommets", len(pos), "triangles", sum(len(m["index"]) for m in meshes) // 3,
          "boite", pos.min(0).round(1), pos.max(0).round(1))


if __name__ == "__main__":
    main()
