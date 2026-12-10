# -*- coding: utf-8 -*-
"""
detourage_jacques.py — Pipeline détourage + normalisation + sprite sheets Jacques.

Entrées : poses générées par l'utilisateur dans ComfyUI-Shared/output/
          (fond gris clair dégradé + ombre au sol peinte).
Sorties :
  - assets/sprites/source/poses/<nom>.png   poses détourées normalisées (RGBA, cellules 96x96)
  - assets/sprites/joueur_<anim>.png        sprite sheets (cellules 96x96, pieds sur baseline)
  - captures/jacques_pipeline/apercu_*.png  montages de contrôle (hors repo)
  - captures/jacques_pipeline/apercu_run.gif animation de contrôle

Méthode de détourage (pas de dépendance réseau, 100% local) :
  1. Masque "fond candidat" = pixels désaturés ET lumineux (S < seuil, V > seuil).
     Le fond gris, le halo de soleil et l'ombre peinte sont tous désaturés ;
     le perso (cape verte, écharpe orange, peau, cheveux, pantalon sombre) ne l'est pas.
  2. Composantes connexes : on supprime celles reliées au bord (fond) ou de grande
     surface (ombres détachées, vides fermés entre les membres).
     Les petits trous clairs inclus dans le perso (reflets d'yeux, boucles) sont conservés.
  3. Érosion 1px + flou 1.5px sur l'alpha pour éviter le liseré du fond.

Usage :  python tools/detourage_jacques.py [--hd]

Mode --hd (mission DA 2026-12-10) : cellules 192×192, hauteur perso 132 px,
baseline 180, sorties suffisées _hd (joueur_*_hd.png). Les sheets 96×96
sont conservés intacts (repli automatique dans joueur.gd). Les poses
sources et les seuils de surface sont recyclés depuis ComfyUI-Shared/output.
"""

import os
import sys
from collections import deque

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy import ndimage

RACINE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOSSIER_SORTIE = "C:/Users/FlowUP/AppData/Local/Comfy-Desktop/ComfyUI-Shared/output"
DOSSIER_POSES = os.path.join(RACINE, "assets", "sprites", "source", "poses")
DOSSIER_SPRITES = os.path.join(RACINE, "assets", "sprites")
DOSSIER_APERCUS = os.path.join(RACINE, "..", "captures", "jacques_pipeline")

# Mode HD : facteur géométrique F=2, facteur de surfaces A=F².
HD = "--hd" in sys.argv
F = 2 if HD else 1
A = F * F
SUFFIX = "_hd" if HD else ""

CELLLE = 96 * F          # taille d'une cellule de sprite sheet
HAUTEUR_PERSO = 66 * F   # hauteur cible du personnage debout (px dans la cellule)
BASELINE = 90 * F        # y des pieds dans la cellule (marge de 6px×F en bas)

SEUIL_SAT = 0.14     # en dessous : pixel désaturé (gris/blanc)
SEUIL_VAL = 0.50     # au-dessus : pixel lumineux
SURFACE_MIN_SUPPR = 1500 * A  # composante désaturée fermée > cette surface => supprimée

# Halo de soleil peint en haut à droite : très lumineux et à peine chaud
# (S ~0.19, V ~0.96) — trop saturé pour le masque "gris", d'où la règle dédiée.
SEUIL_HALO_VAL = 0.80
SEUIL_HALO_SAT = 0.32
SURFACE_HALO_MIN = 2000 * A

# (nom_fichier, nom_sortie, au_sol)
# au_sol=False : pose aérienne ou accroupie -> échelle ajustée après coup
POSES = [
    ("jacques_idle test_00001_.png", "idle",   True),
    ("run jacques.png",              "run_1",  True),
    ("run jacques (2).png",          "run_2",  True),
    ("run jacques 3.png",            "run_3",  True),
    ("run jacques 4.png",            "run_4",  True),
    ("run jacques 5.png",            "run_5",  True),
    ("walk jacques.png",             "walk",   True),
    ("jump jacques.png",             "jump",   False),
    ("land jacques.png",             "land",   False),
    ("hurt jacques.png",             "hurt",   True),
    ("falling jacques.png",          "falling", False),
]

# Facteurs d'échelle pour les poses non au sol : une pose repliée/accroupie
# occupe moins de hauteur que le personnage debout (~66px) sans être plus grand.
FACTEURS_AERIENS = {
    "jump": 0.80,
    "land": 0.72,
    "falling": 0.80,
}

# Poses où il faut aussi effacer la poussière/ombre peinte au sol
# (le jeu fera cet effet avec ses propres particules).
NETTOYAGE_SOL = {"land"}

ANIMATIONS = {
    "idle": ["idle"],
    "run": ["run_1", "run_2", "run_3", "run_4", "run_5"],
    "walk": ["walk"],
    "jump": ["jump"],
    "land": ["land"],
    "hurt": ["hurt"],
    "falling": ["falling"],
}


def detoure(im, nom=""):
    """Renvoie (RGBA détouré) à partir d'une image RGB à fond gris clair."""
    rgb = np.asarray(im.convert("RGB"), dtype=np.float32) / 255.0
    v = rgb.max(axis=2)
    mn = rgb.min(axis=2)
    s = np.where(v > 0, (v - mn) / np.maximum(v, 1e-6), 0.0)

    candidat = (s < SEUIL_SAT) & (v > SEUIL_VAL)

    h, w = candidat.shape
    label, n = ndimage.label(candidat)
    supprimer = np.zeros(n + 1, dtype=bool)
    for lbl in range(1, n + 1):
        comp = label == lbl
        if comp[0, 0] or comp[0, -1] or comp[-1, 0] or comp[-1, -1]:
            supprimer[lbl] = True  # relié au bord => fond
        elif comp.sum() > SURFACE_MIN_SUPPR:
            supprimer[lbl] = True  # ombre peinte / grand vide fermé
    masque_fond = supprimer[label]

    # Ombre peinte sous les pieds : grise intermédiaire (chroma bas, V entre
    # 0.35 et 0.84). Le chroma absolu (max-min) est plus fiable que la saturation
    # HSV. Double protection : uniquement sous le personnage (dernier 20 % de sa
    # hauteur) et jamais sur les pixels sombres (pantalon/bottes à V < 0.35).
    opaque = ~masque_fond
    ys_op, xs_op = np.where(opaque)
    chroma = v - rgb.min(axis=2)
    if len(ys_op):
        bas_perso = ys_op.max()
        haut_perso = ys_op.min()
        zone_ombre = bas_perso - int(0.20 * (bas_perso - haut_perso))
        ombre = (chroma < 0.11) & (v > 0.35) & (v < 0.84)
        ombre[:zone_ombre, :] = False
        if ombre.any():
            lab_o, n_o = ndimage.label(ombre)
            tailles_o = ndimage.sum(ombre, lab_o, range(1, n_o + 1))
            grosses = [i + 1 for i, t in enumerate(tailles_o) if t > 1000 * A]
            if grosses:
                masque_fond |= np.isin(lab_o, grosses)

    # Cœur d'ombre foncé sous les pieds : désaturé ET sombre (V < 0.55),
    # uniquement dans les 15 % derniers lignes du perso. Les bottes brunes
    # (chroma élevé) sont épargnées par le test de chroma.
    opaque = ~masque_fond
    ys_op2, _ = np.where(opaque)
    if len(ys_op2):
        bas2 = ys_op2.max()
        haut2 = ys_op2.min()
        zone_sombre = bas2 - int(0.15 * (bas2 - haut2))
        sombre = (chroma < 0.12) & (v > 0.15) & (v < 0.55)
        sombre[:zone_sombre, :] = False
        if sombre.any():
            lab_s, n_s = ndimage.label(sombre)
            tailles_s = ndimage.sum(sombre, lab_s, range(1, n_s + 1))
            grosses_s = [i + 1 for i, t in enumerate(tailles_s) if t > 400 * A]
            if grosses_s:
                masque_fond |= np.isin(lab_s, grosses_s)

    # Halo de soleil : pixels clairs légèrement chauds reliés au coin haut-droit.
    # Seuils serrés (S<0.26, V>0.85) pour ne pas aspirer tête/visage du perso
    # sur les poses à palette terne (idle).
    halo = (s < 0.26) & (v > 0.85)
    if halo.any():
        lab_h, n_h = ndimage.label(halo)
        # graine = pixels halo dans le coin haut-droit (x>80%, y<15%)
        graine_y = slice(0, max(1, h * 15 // 100))
        graine_x = slice(w * 80 // 100, w)
        lab_coin = np.unique(lab_h[graine_y, graine_x])
        lab_coin = lab_coin[lab_coin > 0]
        if len(lab_coin):
            tailles = ndimage.sum(halo, lab_h, lab_coin)
            coins_valides = lab_coin[tailles >= SURFACE_HALO_MIN]
            if len(coins_valides):
                masque_fond |= np.isin(lab_h, coins_valides)

    # Poussière peinte au sol (pose d'atterrissage) : beige clair/chaud dans le
    # bas de l'image. Le pantalon et les bottes du perso sont sombres (V<0.45)
    # donc épargnés ; la peau et l'écharpe sont hors de cette zone.
    if nom in NETTOYAGE_SOL:
        poussiere = (s < 0.55) & (v > 0.35) & (v < 0.95) & (chroma < 0.22)
        poussiere[: int(h * 0.60), :] = False
        if poussiere.any():
            lab_p, n_p = ndimage.label(poussiere)
            tailles_p = ndimage.sum(poussiere, lab_p, range(1, n_p + 1))
            grosses_p = [i + 1 for i, t in enumerate(tailles_p) if t > 300 * A]
            if grosses_p:
                masque_fond |= np.isin(lab_p, grosses_p)

    # Bilan finale : supprime les petits composants opaques isolés (miettes de
    # poussière, fragments d'ombre) trop petits pour être une partie du perso.
    opaque = ~masque_fond
    lab_f, n_f = ndimage.label(opaque)
    if n_f > 1:
        tailles_f = ndimage.sum(opaque, lab_f, range(1, n_f + 1))
        plus_gros = int(np.argmax(tailles_f)) + 1
        petits = [i for i in range(1, n_f + 1)
                  if i != plus_gros and tailles_f[i - 1] < 2500 * A]
        if petits:
            masque_fond |= np.isin(lab_f, petits)

    # Rebouche les petits trous internes (reflets d'yeux, plis clairs)
    # sans refermer les vrais vides (entre-jambes, bras) qui sont grands.
    fond_lab, fond_n = ndimage.label(masque_fond)
    if fond_n > 1:
        bord = np.zeros_like(masque_fond)
        bord[0, :] = bord[-1, :] = bord[:, 0] = bord[:, -1] = True
        touches_bord = np.unique(fond_lab[bord])
        touches_bord = touches_bord[touches_bord > 0]
        tailles_b = ndimage.sum(masque_fond, fond_lab, range(1, fond_n + 1))
        trous = [i for i in range(1, fond_n + 1)
                 if i not in touches_bord and tailles_b[i - 1] < 2000 * A]
        if trous:
            masque_fond &= ~np.isin(fond_lab, trous)

    # Restes du halo : filaments chauds isolés dans le coin haut-droit qui ont
    # survécu aux seuils serrés. On supprime toute composante claire isolée
    # (pas le composant principal du perso) dans la région haut-droite.
    opaque = ~masque_fond
    lab_m, n_m = ndimage.label(opaque)
    if n_m > 1:
        tailles_m = ndimage.sum(opaque, lab_m, range(1, n_m + 1))
        principal = int(np.argmax(tailles_m)) + 1
        y_max = int(h * 0.42)
        x_min = int(w * 0.58)
        zone_hd = np.zeros_like(opaque)
        zone_hd[:y_max, x_min:] = True
        dans_zone = opaque & zone_hd
        if dans_zone.any():
            lab_z = lab_m[dans_zone]
            v_sum = ndimage.sum(v * opaque, lab_m, range(1, n_m + 1))
            for lbl in np.unique(lab_z):
                if lbl == 0 or lbl == principal:
                    continue
                if v_sum[lbl - 1] / tailles_m[lbl - 1] > 0.68:
                    masque_fond |= lab_m == lbl

    alpha = np.where(masque_fond, 0, 255).astype(np.uint8)
    alpha_im = Image.fromarray(alpha, "L")
    # érosion légère puis flou pour adoucir les bords (anti-liseré)
    alpha_im = alpha_im.filter(ImageFilter.MinFilter(2 * F + 1))
    alpha_im = alpha_im.filter(ImageFilter.GaussianBlur(1.2 * F))

    sortie = im.convert("RGBA")
    sortie.putalpha(alpha_im)
    return sortie


def normaliser(pose_detouree, au_sol, nom):
    """Redimensionne pour que le perso fasse HAUTEUR_PERSO px, pieds sur BASELINE, centré."""
    alpha = np.asarray(pose_detouree.getchannel("A"))
    ys, xs = np.where(alpha > 128)
    if len(ys) == 0:
        raise RuntimeError(f"{nom} : rien de détecté après détourage")
    y0, y1, x0, x1 = ys.min(), ys.max(), xs.min(), xs.max()
    rec = pose_detouree.crop((x0, y0, x1 + 1, y1 + 1))

    hauteur_cible = HAUTEUR_PERSO * (1.0 if au_sol else FACTEURS_AERIENS.get(nom, 1.0))
    echelle = hauteur_cible / rec.height
    l = max(1, round(rec.width * echelle))
    rec = rec.resize((l, round(hauteur_cible)), Image.LANCZOS)

    cellule = Image.new("RGBA", (CELLLE, CELLLE), (0, 0, 0, 0))
    ox = (CELLLE - rec.width) // 2
    oy = BASELINE - rec.height
    cellule.alpha_composite(rec, (ox, oy))
    return cellule


def damier(taille, case=8):
    im = Image.new("RGB", taille, (200, 200, 200))
    d = ImageDraw.Draw(im)
    for y in range(0, taille[1], case):
        for x in range(0, taille[0], case):
            if (x // case + y // case) % 2 == 0:
                d.rectangle([x, y, x + case - 1, y + case - 1], fill=(160, 160, 160))
    return im


def essayer_police(taille):
    for chemin in [
        "C:/Windows/Fonts/segoeui.ttf",
        "C:/Windows/Fonts/arial.ttf",
    ]:
        if os.path.exists(chemin):
            try:
                return ImageFont.truetype(chemin, taille)
            except OSError:
                pass
    return ImageFont.load_default()


def main():
    os.makedirs(DOSSIER_POSES, exist_ok=True)
    os.makedirs(DOSSIER_SPRITES, exist_ok=True)
    os.makedirs(DOSSIER_APERCUS, exist_ok=True)

    cellules = {}
    for fichier, nom, au_sol in POSES:
        chemin = os.path.join(DOSSIER_SORTIE, fichier)
        im = Image.open(chemin)
        d = detoure(im, nom)
        d.save(os.path.join(DOSSIER_POSES, f"{nom}{SUFFIX}.png"))
        cellules[nom] = normaliser(d, au_sol, nom)
        print(f"[ok] {nom:8s} <- {fichier}")

    # Sprite sheets par animation
    for anim, noms in ANIMATIONS.items():
        sheet = Image.new("RGBA", (CELLLE * len(noms), CELLLE), (0, 0, 0, 0))
        for i, nom in enumerate(noms):
            sheet.alpha_composite(cellules[nom], (i * CELLLE, 0))
        sheet.save(os.path.join(DOSSIER_SPRITES, f"joueur_{anim}{SUFFIX}.png"))
        print(f"[sheet] joueur_{anim}{SUFFIX}.png ({len(noms)} frame(s))")

    # Aperçu : planche contact sur damier
    noms = [n for _, n, _ in POSES]
    colonnes = 6
    lignes = (len(noms) + colonnes - 1) // colonnes
    planche = damier((colonnes * CELLLE * 2, lignes * (CELLLE * 2 + 22)))
    d = ImageDraw.Draw(planche)
    police = essayer_police(20)
    for i, nom in enumerate(noms):
        cx = (i % colonnes) * CELLLE * 2
        cy = (i // colonnes) * (CELLLE * 2 + 22)
        grossie = cellules[nom].resize((CELLLE * 2, CELLLE * 2), Image.LANCZOS)
        planche.paste(grossie, (cx, cy), grossie)
        d.text((cx + 6, cy + CELLLE * 2 + 2), nom, fill=(30, 30, 30), font=police)
    planche.save(os.path.join(DOSSIER_APERCUS, f"apercu_poses{SUFFIX}.png"))

    # Aperçu animé du run (x2, 8 ips)
    frames = []
    for nom in ANIMATIONS["run"]:
        grossie = cellules[nom].resize((CELLLE * 2, CELLLE * 2), Image.LANCZOS)
        f = damier((CELLLE * 2, CELLLE * 2)).convert("RGBA")
        f.alpha_composite(grossie)
        frames.append(f.convert("P", palette=Image.ADAPTIVE))
    frames[0].save(
        os.path.join(DOSSIER_APERCUS, f"apercu_run{SUFFIX}.gif"),
        save_all=True, append_images=frames[1:], duration=120, loop=0,
    )

    print(f"[aperçu] captures/jacques_pipeline/apercu_poses{SUFFIX}.png + apercu_run{SUFFIX}.gif")


if __name__ == "__main__":
    main()