#!/usr/bin/env python3
"""Generuje tekstury kłębów dymu dla efektów (uruchamia się raz, wynik jest w repo).

Wymaga: pip install numpy pillow
Użycie:  python tools/generate_smoke_atlas.py

Tworzy textures/smoke_atlas.png (białe kłęby, przezroczystość = gęstość) i
textures/smoke_atlas_normal.png (mapa normalnych, żeby kłęby były oświetlone jak bryły).
Atlas ma 4x4 różne kłęby po 256x256 pikseli. Każdy kłąb to kilka nakładających się
"bąbli" z drobnym szumem Perlina, więc ma kalafiorowaty kształt jak prawdziwy dym.
"""
import os

import numpy as np
from PIL import Image

GRID = 4
SIZE = 256
rng = np.random.default_rng(11)


def perlin(x, y, period=64, seed=0):
    """Szum gradientowy Perlina 2D (gładki, bez widocznej siatki)."""
    local = np.random.default_rng(seed)
    angles = local.random((period, period)) * 2 * np.pi
    gx, gy = np.cos(angles), np.sin(angles)
    xi, yi = np.floor(x).astype(int), np.floor(y).astype(int)
    xf, yf = x - xi, y - yi
    fade = lambda t: t * t * t * (t * (t * 6 - 15) + 10)
    u, v = fade(xf), fade(yf)

    def dot(ix, iy, dx, dy):
        return gx[ix % period, iy % period] * dx + gy[ix % period, iy % period] * dy

    n00 = dot(xi, yi, xf, yf)
    n10 = dot(xi + 1, yi, xf - 1, yf)
    n01 = dot(xi, yi + 1, xf, yf - 1)
    n11 = dot(xi + 1, yi + 1, xf - 1, yf - 1)
    return (n00 * (1 - u) + n10 * u) * (1 - v) + (n01 * (1 - u) + n11 * u) * v


def fbm(x, y, octaves, seed):
    total, amplitude, norm = 0.0, 1.0, 0.0
    for octave in range(octaves):
        scale = 2.0 ** octave
        total = total + perlin(x * scale, y * scale, seed=seed + octave) * amplitude
        norm += amplitude
        amplitude *= 0.5
    return total / norm


def blur(image, radius):
    """Rozmycie gaussowskie (rozdzielne), do gładkiej "wysokości" kłębu."""
    sigma = radius / 2.0
    offsets = np.arange(-radius, radius + 1)
    kernel = np.exp(-(offsets ** 2) / (2 * sigma * sigma))
    kernel /= kernel.sum()
    padded = np.pad(image, radius, mode="edge")
    rows = sum(k * padded[:, radius + o: radius + o + image.shape[1]] for o, k in zip(offsets, kernel))
    return sum(k * rows[radius + o: radius + o + image.shape[0], :] for o, k in zip(offsets, kernel))


def puff(index):
    coords = (np.arange(SIZE) + 0.5) / SIZE * 2 - 1
    x, y = np.meshgrid(coords, coords)
    density = np.zeros_like(x)
    for _ in range(rng.integers(6, 11)):
        angle = rng.random() * 2 * np.pi
        distance = rng.random() ** 0.6 * 0.5
        cx, cy = np.cos(angle) * distance, np.sin(angle) * distance
        size = rng.uniform(0.2, 0.36)
        density = density + np.exp(-((x * 0.72 - cx) ** 2 + (y * 0.72 - cy) ** 2) / (2 * size * size))
    density = np.sqrt(density / density.max())
    detail = fbm((x + 3) * 3.0, (y + 3) * 3.0, 4, seed=index * 17)
    swirl = fbm((x + 7) * 1.5, (y + 1) * 1.5, 3, seed=index * 31 + 5)
    field = density * (0.78 + 0.5 * detail) + 0.18 * swirl
    # Brzeg znika płynnie, w środku zostaje lekka przejrzystość (dym nie jest jak wata).
    edge = np.clip(1 - np.sqrt(x * x + y * y) / 0.98, 0, 1)
    alpha = np.clip((field - 0.3) / 0.5, 0, 1) * np.clip(edge * 3, 0, 1)
    alpha = alpha * alpha * (3 - 2 * alpha) * 0.92
    height = blur(alpha + detail * 0.08 * alpha, 3)
    gy, gx = np.gradient(height * 9.0)
    nx, ny, nz = -gx, gy, np.full_like(gx, 0.5)
    length = np.sqrt(nx * nx + ny * ny + nz * nz)
    normal = np.stack([nx / length, ny / length, nz / length], axis=-1) * 0.5 + 0.5
    return alpha, normal


def main():
    root = os.path.join(os.path.dirname(__file__), "..", "textures")
    os.makedirs(root, exist_ok=True)
    color = np.zeros((GRID * SIZE, GRID * SIZE, 4), dtype=np.uint8)
    normal_map = np.zeros((GRID * SIZE, GRID * SIZE, 3), dtype=np.uint8)
    for i in range(GRID * GRID):
        alpha, normal = puff(i)
        row, col = divmod(i, GRID)
        ys, xs = slice(row * SIZE, (row + 1) * SIZE), slice(col * SIZE, (col + 1) * SIZE)
        color[ys, xs, :3] = 255
        color[ys, xs, 3] = (alpha * 255).astype(np.uint8)
        normal_map[ys, xs] = (normal * 255).astype(np.uint8)
    Image.fromarray(color, "RGBA").save(os.path.join(root, "smoke_atlas.png"))
    Image.fromarray(normal_map, "RGB").save(os.path.join(root, "smoke_atlas_normal.png"))
    print("Zapisano textures/smoke_atlas.png i textures/smoke_atlas_normal.png")


if __name__ == "__main__":
    main()
