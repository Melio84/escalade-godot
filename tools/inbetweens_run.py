#!/usr/bin/env python3
"""In-betweenings du cycle run de Jacques (optical flow Farneback).

Produit `assets/sprites/joueur_run10.png` : 10 cellules 96×96 =
les 5 poses originales + 5 frames intermédiaires (y compris le
midpoint 5→1 qui lisse le « pop » de boucle). Même durée de boucle
en jeu : 10 frames @ 20 fps au lieu de 5 @ 10 fps — la fluidité
douteuse des poses peintes se règle par le nombre d'images, pas
par un rig (les poses sont des composites peints sans couches).

Usage : `python tools/inbetweens_run.py` (depuis la racine du repo).
Dépendances : numpy, opencv-python-headless, Pillow.
"""
import os

import cv2
import numpy as np
from PIL import Image

RACINE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(RACINE, "assets", "sprites", "joueur_run.png")
DST = os.path.join(RACINE, "assets", "sprites", "joueur_run10.png")
CELL = 96


def charge_frames(chemin: str) -> list:
    im = Image.open(chemin).convert("RGBA")
    n = im.width // CELL
    frames = []
    for i in range(n):
        a = np.asarray(im.crop((i * CELL, 0, (i + 1) * CELL, CELL))).astype(np.float32) / 255.0
        frames.append(a)
    return frames


def gris_premultiplie(img: np.ndarray) -> np.ndarray:
    """Luminance sur fond noir en 8 bit (regions transparentes = noires).

    OpenCV 5 refuse le float32 dans Farneback (assert !_flow0.empty())."""
    rgb = img[..., :3] * img[..., 3:4]
    rgb8 = (np.clip(rgb, 0.0, 1.0) * 255.0).astype(np.uint8)
    return cv2.cvtColor(rgb8, cv2.COLOR_RGB2GRAY)


def flux(a: np.ndarray, b: np.ndarray) -> np.ndarray:
    """Déplacement de A vers B (Farneback), lissé pour éviter le jitter."""
    # (pyr_scale, levels, winsize, iterations, poly_n, poly_sigma, flags)
    # — levels 5 / winsize 25 cassent OpenCV 5 sur du 96×96 (assert interne)
    f = cv2.calcOpticalFlowFarneback(
        gris_premultiplie(a), gris_premultiplie(b), None,
        0.5, 4, 21, 4, 7, 1.2, 0)
    return cv2.GaussianBlur(f, (5, 5), 0)


def warp(img: np.ndarray, f: np.ndarray, k: float) -> np.ndarray:
    """Échantillonne img décalé de k*flux (replicate pour pas de fringe noir)."""
    h, w = img.shape[:2]
    y, x = np.meshgrid(np.arange(h, dtype=np.float32),
                       np.arange(w, dtype=np.float32), indexing="ij")
    mx = x + k * f[..., 0]
    my = y + k * f[..., 1]
    return cv2.remap(img, mx, my, cv2.INTER_LINEAR,
                     borderMode=cv2.BORDER_REPLICATE)


def midpoint(a: np.ndarray, b: np.ndarray) -> np.ndarray:
    """Frame intermédiaire t=0.5 : warp A et B à mi-chemin, moyenne."""
    fab = flux(a, b)
    fba = flux(b, a)
    ma = warp(a, fab, -0.5)   # M(q) = A(q - 0.5*F_AB(q))
    mb = warp(b, fba, -0.5)   # M(q) = B(q - 0.5*F_BA(q))
    aa, ab = ma[..., 3], mb[..., 3]
    alpha = np.maximum(aa, ab)          # union des silhouettes (motion-blur)
    s = aa + ab
    rgb = (ma[..., :3] * aa[..., None] + mb[..., :3] * ab[..., None]) \
        / np.maximum(s, 1e-4)[..., None]
    out = np.dstack([rgb, alpha]).astype(np.float32)
    return out


def main() -> None:
    frames = charge_frames(SRC)
    n = len(frames)
    assert n == 5, f"cycle run attendu à 5 frames, lu {n}"
    sheet = []
    for i in range(n):
        sheet.append(frames[i])
        sheet.append(midpoint(frames[i], frames[(i + 1) % n]))
    ligne = np.hstack(sheet)
    Image.fromarray((np.clip(ligne, 0, 1) * 255).astype(np.uint8), "RGBA").save(DST)
    print(f"ecrit : {DST} ({ligne.shape[1]}x{ligne.shape[0]})")


if __name__ == "__main__":
    main()