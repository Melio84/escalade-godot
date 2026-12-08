# -*- coding: utf-8 -*-
# ============================================================
# Générateur de reliefs PEINTS — thème « aube » (lot 2 refonte 2026)
#
# Produit les 3 couches RGBA 2400×540 (largeur max de parallaxe pour
# w=4000) utilisées par scripts/fond.gd (_construire_images) :
#   assets/fonds/aube/relief_loin.png   (crête 9-28 % de l'écran)
#   assets/fonds/aube/relief_milieu.png (crête 21-36 %)
#   assets/fonds/aube/relief_proche.png (crête 34-43 %)
#
# CONTRAINTE MÉTIER (apprise en debug du lot 2 — ne pas régresser) :
#   le mur de la falaise (scripts/falaise.gd, z_index -5) est OPAQUE et
#   son bord supérieur oscille vers 38-42 % de la hauteur d'écran.
#   Les crêtes peintes doivent donc monter AU-DESSUS de cette ligne,
#   sinon elles sont 100 % masquées (symptôme du bug « les sprites ne
#   s'affichent pas » : ils rendaient très bien, juste derrière le mur).
#
# Méthode : sommets = cloches gaussiennes aléatoires (hauteurs/largeurs
# variées) + dentelure « ridée » (1-|sin|)^1.6 + creux gaussien à x≈0.80
# pour laisser respirer le soleil ; matière = tuile roche échantillonnée
# en strates étirées ; perspective atmosphérique (wash vers la couleur
# de profondeur) ; liseré chaud #eea860 sur les flancs droits éclairés
# (lumière unique haute-droite) ; alpha lissé sur 1.5 px.
#
# Usage : exécuter dans un Python avec Pillow (ex. sandbox de l'agent),
# avec assets/textures/tuile_roche_falaise.png accessible, puis copier
# les PNG dans assets/fonds/aube/ et relancer :
#   godot.exe --headless --path . --import
# ============================================================
import math
import random
import sys
from PIL import Image, ImageFilter

W, H = 2400, 540          # format final (écran 960×540, parallaxe max 2358)
LW, LH = 600, 135         # basse résolution (upscale ×4 BILINEAR)
RIM = (238, 168, 96)      # liseré chaud côté lumière

CHEMIN_ROCHE = sys.argv[1] if len(sys.argv) > 1 else \
    "assets/textures/tuile_roche_falaise.png"
DOSSIER_SORTIE = sys.argv[2] if len(sys.argv) > 2 else "."


def luma(c):
    return (0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]) / 255.0


def generer(rock, base, amp, wash, rim, flou, col_top, col_bot, col_wash,
            graine, n_sommets=11, jagged=0.22):
    """base/amp en pixels d'écran final ; wash/rim 0..1 ; flou en px."""
    RW, RH = rock.size
    rpx = rock.load()
    rnd = random.Random(int(graine * 1000))
    # --- sommets : cloches gaussiennes (évite le soleil vers x≈0.80) ---
    sommets = []
    for _ in range(n_sommets):
        cx = rnd.uniform(-0.05, 1.05)
        wd = rnd.uniform(0.045, 0.16)
        ht = rnd.uniform(0.55, 1.0)
        if abs(cx - 0.80) < 0.16:
            ht *= 0.35 + 0.65 * abs(cx - 0.80) / 0.16
        sommets.append((cx, wd, ht))
    # --- courbe de crête ---
    freqs = [(3.0, 0.5), (5.5, 0.3), (9.0, 0.2), (15.0, 0.12), (26.0, 0.07)]
    somme_a = sum(a for (_f, a) in freqs)
    ridge = [0.0] * LW
    for i in range(LW):
        x = i / LW
        m = 0.0
        for (cx, wd, ht) in sommets:
            d = (x - cx) / wd
            m = max(m, ht * math.exp(-d * d))
        jn = 0.0
        for (f, a) in freqs:
            s = 1.0 - abs(math.sin(graine * 2.3 + f * 6.28 * x + i * 0.01))
            jn += a * (max(0.0, s) ** 1.6)
        jn /= somme_a
        m = m * (1.0 - jagged) + jagged * m * (0.55 + 0.9 * jn)
        d = x - 0.80
        m *= (1.0 - 0.90 * math.exp(-(d * d) / (2 * 0.075 * 0.075)))
        ridge[i] = (base - amp * max(0.0, min(1.0, m))) / 4.0
    rs = ridge[:]
    for i in range(1, LW - 1):
        rs[i] = (ridge[i - 1] + ridge[i] * 2.4 + ridge[i + 1]) / 4.4
    # --- remplissage (matière rocheuse en strates + atmosphère + liseré) ---
    img = Image.new("RGBA", (LW, LH), (0, 0, 0, 0))
    px = img.load()
    for x in range(LW):
        top = rs[x]
        xf = x * 4
        for y in range(int(top), LH):
            yf = y * 4
            rc = rpx[(xf * 3) % RW, (yf * 2) % RH]   # strates étirées
            t = max(0.0, (yf - top * 4) / max(1.0, H - top * 4))
            tp = t ** 0.8
            gr = (col_top[0] + (col_bot[0] - col_top[0]) * tp,
                  col_top[1] + (col_bot[1] - col_top[1]) * tp,
                  col_top[2] + (col_bot[2] - col_top[2]) * tp)
            lv = 0.62 + 0.78 * luma(rc)
            c0 = gr[0] * lv * (1 - wash) + col_wash[0] * wash
            c1 = gr[1] * lv * (1 - wash) + col_wash[1] * wash
            c2 = gr[2] * lv * (1 - wash) + col_wash[2] * wash
            slope = rs[min(x + 1, LW - 1)] - rs[max(x - 1, 0)]
            if slope > 0.12:                # flanc droit = côté lumière
                depth = yf - top * 4
                if depth < 16:
                    kk = rim * (1.0 - depth / 16.0) * min(1.0, slope / 1.0)
                    c0 = c0 * (1 - kk) + RIM[0] * kk
                    c1 = c1 * (1 - kk) + RIM[1] * kk
                    c2 = c2 * (1 - kk) + RIM[2] * kk
            px[x, y] = (int(c0), int(c1), int(c2), 255)
    img = img.resize((W, H), Image.BILINEAR)
    if flou > 0:
        img = img.filter(ImageFilter.GaussianBlur(flou))
    # alpha reconstruit depuis la crête lissée (bord net + lissage 1.5 px)
    aimg = Image.new("L", (W, H), 0)
    apx = aimg.load()
    for x in range(W):
        top = rs[x // 4] * 4
        for y in range(int(top), H):
            apx[x, y] = int(255 * min(1.0, (y - top) / 1.5)) \
                if y < top + 1.5 else 255
    img.putalpha(aimg)
    return img


# --- paramètres validés visuellement (captures r2_reliefs.png) ---
COUCHE_LOIN = dict(base=150, amp=115, wash=0.72, rim=0.12, flou=1.0,
                   n_sommets=12, jagged=0.20, graine=3.1,
                   col_top=(0xC9, 0x8A, 0x78), col_bot=(0x9A, 0x5A, 0x68),
                   col_wash=(0xD9, 0x8A, 0x6A))
COUCHE_MILIEU = dict(base=195, amp=85, wash=0.38, rim=0.28, flou=0.7,
                     n_sommets=9, jagged=0.24, graine=7.7,
                     col_top=(0x6A, 0x3A, 0x50), col_bot=(0x3A, 0x1C, 0x2E),
                     col_wash=(0x7A, 0x4A, 0x5A))
COUCHE_PROCHE = dict(base=240, amp=62, wash=0.24, rim=0.48, flou=0.5,
                     n_sommets=7, jagged=0.26, graine=11.3,
                     col_top=(0x3A, 0x1C, 0x30), col_bot=(0x16, 0x0A, 0x18),
                     col_wash=(0x3A, 0x20, 0x30))

if __name__ == "__main__":
    roche = Image.open(CHEMIN_ROCHE).convert("RGB")
    for nom, params in [("relief_loin", COUCHE_LOIN),
                        ("relief_milieu", COUCHE_MILIEU),
                        ("relief_proche", COUCHE_PROCHE)]:
        im = generer(roche, **params)
        sortie = DOSSIER_SORTIE.rstrip("/\\") + "/" + nom + ".png"
        im.save(sortie)
        a = im.getchannel("A")
        tops = []
        for x in range(0, W, 60):
            t = H
            for y in range(0, H, 2):
                if a.getpixel((x, y)) > 128:
                    t = y
                    break
            tops.append(t)
        print(nom, "→", sortie,
              f"crête {100 * min(tops) // H}%-{100 * max(tops) // H}%")