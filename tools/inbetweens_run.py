#!/usr/bin/env python3
"""In-betweenings du cycle run de Jacques (optical flow Farneback).

Produit `assets/sprites/joueur_run10.png` : 10 cellules 96×96 =
les 5 poses originales REMISSES DANS L'ORDRE CYCLUEL OPTIMAL +
5 frames intermédiaires (midpoint 5→1 inclus, lisse le « pop » de
boucle). Même durée de boucle en jeu : 10 frames @ 20 fps au lieu
de 5 @ 10 fps — la fluidité douteuse des poses peintes se règle par
le nombre d'images, pas par un rig (poses = composites peints sans
couches).

Usage : `python tools/inbetweens_run.py` (depuis la racine du repo).
Mode HD (mission DA 2026-12-10) :
  `python tools/inbetweens_run.py --src=…/joueur_run_hd.png
   --dst=…/joueur_run10_hd.png --cell=192`
Dépendances : numpy, opencv-python-headless, Pillow.
"""
import os
import sys

import cv2
import numpy as np
from PIL import Image

RACINE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def _arg(nom: str, defaut: str) -> str:
    """Valeur de --nom=valeur en ligne de commande (sinon défaut)."""
    prefix = f"--{nom}="
    for a in sys.argv[1:]:
        if a.startswith(prefix):
            return a[len(prefix):]
    return defaut


SRC = _arg("src", os.path.join(RACINE, "assets", "sprites", "joueur_run.png"))
DST = _arg("dst", os.path.join(RACINE, "assets", "sprites", "joueur_run10.png"))
CELL = int(_arg("cell", "96"))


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


def dist(a: np.ndarray, b: np.ndarray) -> float:
    """Distance de déplacement moyen entre deux poses (flux A→B)."""
    f = flux(a, b)
    return float(np.sqrt((f ** 2).sum(-1)).mean())


def ordre_optimal(frames: list) -> list:
    """Ordre cycluel des 5 poses minimisant les déplacements consécutifs.

    L'ordre des fichiers source n'est PAS le cycle de course réel (les
    phases de jambe se suivent mal) : d'où des paires éloignées et des
    in-betweenings fantômes. Force brute : 4! = 24 permutations, cycle
    fermé (le wrap compte aussi) — 12 cycles uniques par symétrie."""
    n = len(frames)
    d = np.zeros((n, n), np.float64)
    for i in range(n):
        for j in range(i + 1, n):
            d[i, j] = d[j, i] = dist(frames[i], frames[j])
    import itertools
    meilleur, cout = None, float("inf")
    for perm in itertools.permutations(range(1, n)):
        seq = (0,) + perm
        c = sum(d[seq[i], seq[(i + 1) % n]] for i in range(n))
        if c < cout:
            meilleur, cout = seq, c
    return list(meilleur)


def midpoint(a: np.ndarray, b: np.ndarray) -> np.ndarray:
    """Frame intermédiaire t=0.5 : warp UNIDIRECTIONNEL de A à mi-décalage.

    Anti-ghost « 4 jambes » : la moyenne bidirectionnelle (union des
    silhouettes A et B) montrait deux paires de jambes aux croisements
    de membres. En ne warppant que A, le midpoint garde UNE silhouette
    unique ; l'ordre cycluel optimal (ordre_optimal) borne le
    déplacement à mi-chemin, donc la déformation reste subtile."""
    return warp(a, flux(a, b), -0.5)


def main() -> None:
    frames = charge_frames(SRC)
    n = len(frames)
    assert n == 5, f"cycle run attendu à 5 frames, lu {n}"
    ordre = ordre_optimal(frames)
    print("ordre optimal du cycle :", [i + 1 for i in ordre])
    frames = [frames[i] for i in ordre]
    sheet = []
    for i in range(n):
        sheet.append(frames[i])
        sheet.append(midpoint(frames[i], frames[(i + 1) % n]))
    ligne = np.hstack(sheet)
    Image.fromarray((np.clip(ligne, 0, 1) * 255).astype(np.uint8), "RGBA").save(DST)
    print(f"ecrit : {DST} ({ligne.shape[1]}x{ligne.shape[0]})")


if __name__ == "__main__":
    main()