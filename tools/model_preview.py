#!/usr/bin/env python3
"""Podgląd modelu .glb bez karty graficznej (dla agentów, którzy nie widzą gry).

Wymaga: pip install numpy pillow

Przykłady:
  python tools/model_preview.py models/Czolg_1.glb --list
  python tools/model_preview.py models/Czolg_1.glb -o podglad.png
  python tools/model_preview.py models/Czolg_1.glb -o wieza.png --highlight "Turret 1" "Turret 2" Lufa

--list wypisuje części (hierarchię, położenie, rozmiar, materiały). Bez --list rysuje 4 widoki
(przód 3/4, tył 3/4, bok, góra) w kolorach materiałów z Blendera albo z wyróżnionymi częściami.
Współrzędne są takie jak w Godocie: +Z przód wozu, +X lewa burta, +Y góra.
"""
import argparse
import json
import struct

import numpy as np
from PIL import Image

HIGHLIGHT_COLORS = [(0.95, 0.25, 0.2), (0.2, 0.45, 1.0), (1.0, 0.85, 0.1), (0.1, 0.85, 0.3),
                    (0.9, 0.3, 0.9), (0.1, 0.85, 0.85), (1.0, 0.55, 0.1)]


def load_glb(path):
    data = open(path, "rb").read()
    json_len, _ = struct.unpack("<II", data[12:20])
    gltf = json.loads(data[20:20 + json_len])
    bin_start = 20 + json_len
    bin_len, _ = struct.unpack("<II", data[bin_start:bin_start + 8])
    blob = data[bin_start + 8:bin_start + 8 + bin_len]

    def accessor(index):
        acc = gltf["accessors"][index]
        view = gltf["bufferViews"][acc["bufferView"]]
        offset = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        count = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[acc["type"]]
        dtype = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}[acc["componentType"]]
        arr = np.frombuffer(blob, dtype=dtype, count=acc["count"] * count, offset=offset)
        return arr.reshape(acc["count"], count) if count > 1 else arr

    def local_matrix(node):
        if "matrix" in node:
            return np.array(node["matrix"], dtype=float).reshape(4, 4).T
        x, y, z, w = node.get("rotation", [0, 0, 0, 1])
        rot = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
        m = np.eye(4)
        m[:3, :3] = rot * np.array(node.get("scale", [1, 1, 1]))
        m[:3, 3] = node.get("translation", [0, 0, 0])
        return m

    materials = gltf.get("materials", [])
    parts = []

    def walk(index, parent_matrix, depth, parent_name):
        node = gltf["nodes"][index]
        matrix = parent_matrix @ local_matrix(node)
        name = node.get("name", f"node{index}")
        if "mesh" in node:
            for prim in gltf["meshes"][node["mesh"]]["primitives"]:
                pos = accessor(prim["attributes"]["POSITION"]).astype(float)
                tris = accessor(prim["indices"]).astype(np.int64).reshape(-1, 3)
                world = pos @ matrix[:3, :3].T + matrix[:3, 3]
                mat = materials[prim["material"]] if "material" in prim else {}
                color = mat.get("pbrMetallicRoughness", {}).get("baseColorFactor", [0.8, 0.8, 0.8, 1])[:3]
                parts.append(dict(name=name, parent=parent_name, depth=depth, tris=world[tris],
                                  material=mat.get("name", "-"), color=np.array(color) ** (1 / 2.2)))
        for child in node.get("children", []):
            walk(child, matrix, depth + 1, name)

    for root in gltf["scenes"][gltf.get("scene", 0)]["nodes"]:
        walk(root, np.eye(4), 0, None)
    return parts


def render(tris, colors, eye, target, width=800, height=500, fov=40.0):
    eye, target = np.array(eye, float), np.array(target, float)
    forward = target - eye
    forward /= np.linalg.norm(forward)
    right = np.cross(forward, [0, 1, 0])
    right /= np.linalg.norm(right)
    up = np.cross(right, forward)
    rel = tris - eye
    cx, cy, cz = rel @ right, rel @ up, rel @ forward
    focal = (height / 2) / np.tan(np.radians(fov / 2))
    z = np.maximum(cz, 1e-3)
    sx, sy = cx / z * focal + width / 2, -cy / z * focal + height / 2
    normal = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
    length = np.linalg.norm(normal, axis=1)
    valid = length > 1e-12
    normal[valid] /= length[valid, None]
    light = np.array([-0.4, 0.8, 0.45])
    light /= np.linalg.norm(light)
    shade = 0.35 + 0.65 * np.abs(normal @ light)
    image = np.full((height, width, 3), [0.62, 0.72, 0.85])
    depth = np.full((height, width), np.inf)
    for i in range(len(tris)):
        if not valid[i] or np.any(cz[i] <= 0.05):
            continue
        xs, ys = sx[i], sy[i]
        x0, x1 = max(int(xs.min()), 0), min(int(np.ceil(xs.max())), width - 1)
        y0, y1 = max(int(ys.min()), 0), min(int(np.ceil(ys.max())), height - 1)
        if x0 > x1 or y0 > y1:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        (ax, bx, cx2), (ay, by, cy2) = xs, ys
        det = (by - cy2) * (ax - cx2) + (cx2 - bx) * (ay - cy2)
        if abs(det) < 1e-12:
            continue
        w0 = ((by - cy2) * (gx - cx2) + (cx2 - bx) * (gy - cy2)) / det
        w1 = ((cy2 - ay) * (gx - cx2) + (ax - cx2) * (gy - cy2)) / det
        w2 = 1 - w0 - w1
        inside = (w0 >= 0) & (w1 >= 0) & (w2 >= 0)
        zz = w0 * cz[i][0] + w1 * cz[i][1] + w2 * cz[i][2]
        region = depth[y0:y1 + 1, x0:x1 + 1]
        closer = inside & (zz < region)
        region[closer] = zz[closer]
        image[y0:y1 + 1, x0:x1 + 1][closer] = colors[i] * shade[i]
    return Image.fromarray((np.clip(image, 0, 1) * 255).astype(np.uint8))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("glb")
    parser.add_argument("-o", "--out", default="podglad.png")
    parser.add_argument("--list", action="store_true", help="wypisz części zamiast rysować")
    parser.add_argument("--highlight", nargs="*", default=[], help="części (początek nazwy) w jaskrawych kolorach")
    parser.add_argument("--hide", nargs="*", default=["Caly APFSDS", "Luska", "pocisk APFSDS"],
                        help="części pominięte na obrazku (domyślnie amunicja leżąca nad wozem)")
    args = parser.parse_args()
    parts = load_glb(args.glb)

    if args.list:
        for p in parts:
            pts = p["tris"].reshape(-1, 3)
            lo, hi = pts.min(0), pts.max(0)
            print(f"{'  ' * p['depth']}{p['name']}  [materiał: {p['material']}]  "
                  f"środek {np.round((lo + hi) / 2, 3).tolist()}  rozmiar {np.round(hi - lo, 3).tolist()}"
                  + (f"  (rodzic: {p['parent']})" if p["parent"] else ""))
        return

    tris, colors = [], []
    for p in parts:
        if any(p["name"].startswith(name) for name in args.hide):
            continue
        color = p["color"]
        for k, prefix in enumerate(args.highlight):
            if p["name"].startswith(prefix):
                color = np.array(HIGHLIGHT_COLORS[k % len(HIGHLIGHT_COLORS)])
        tris.append(p["tris"])
        colors.append(np.tile(color, (len(p["tris"]), 1)))
    tris, colors = np.concatenate(tris), np.concatenate(colors)
    pts = tris.reshape(-1, 3)
    center = (pts.min(0) + pts.max(0)) / 2
    size = np.ptp(pts, axis=0).max()
    views = [(1.0, 0.6, 1.3), (-1.0, 0.6, -1.3), (1.6, 0.25, 0.0), (0.05, 1.8, 0.2)]
    sheet = Image.new("RGB", (1600, 1000))
    for i, direction in enumerate(views):
        eye = center + np.array(direction) / np.linalg.norm(direction) * size * 1.6
        sheet.paste(render(tris, colors, eye, center), ((i % 2) * 800, (i // 2) * 500))
    sheet.save(args.out)
    print(f"Zapisano {args.out}")


if __name__ == "__main__":
    main()
