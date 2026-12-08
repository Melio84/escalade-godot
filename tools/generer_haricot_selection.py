# -*- coding: utf-8 -*-
"""
Générateur de la texture PEINTE du haricot géant (écran de sélection).

Contraintes métier (voir docs/PROMPT-REFONTE-2026.md §1 et §4) :
- rendu PEINT/professionnel (l'utilisateur préfère les fonds peints aux
  tracés procéduraux « fil de fer ») — inspiré des plans de haricot de
  référence : tige épaisse tressée, contour sombre net, grandes feuilles
  pointues, vrilles en spirale, fleurs roses, gousses, motte de terre ;
- lumière HAUTE-DROITE unique : liseré chaud #e8a05a sur les bords droits/
  hauts, ombre portée côté gauche/bas ;
- séparation de VALEURS (Hollow Knight / Dead Cells) : contour très sombre,
  corps medium, faces éclairées claires — les nœuds (boutons sombres 40 px)
  doivent rester lisibles POSÉS SUR la tige ;
- palette dérivée du thème aube (verts + liseré chaud) ;
- hors-ligne, déterministe (seed fixe).

Sortie : assets/ui/haricot_selection.png — 1920×1080 (×2 le repère logique
960×540), fond transparent, rendu en suréchantillon ×4 puis réduction.

Les positions des nœuds sont LUES dans data/niveaux.json ("arbre") pour que
la tige passe exactement sous les boutons. Ne pas ré-écrire ce JSON.

Usage :  python tools/generer_haricot_selection.py
"""
import json
import math
import os
import random

from PIL import Image, ImageDraw

RACINE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SORTIE = os.path.join(RACINE, "assets", "ui", "haricot_selection.png")

LW, LH = 960.0, 540.0          # repère logique
SS = 4                          # suréchantillon
OUT_W, OUT_H = 1920, 1080       # sortie (×2 logique)

random.seed(7)

# ------------------------------------------------------------------ palette
CONT = (24, 40, 22)             # contour sombre (valeur la plus profonde)
CORPS = (74, 107, 65)           # vert medium de la tige
OMBRE = (49, 76, 44)            # face dans l'ombre (gauche/bas)
CLAIR = (111, 154, 85)          # face éclairée (droite/haut)
RIM = (232, 160, 90, 210)       # liseré chaud lumière haute-droite
TIGE_O1 = (56, 84, 50)          # bandes d'ombrage cylindrique (gauche)
TIGE_O2 = (42, 66, 40)          # ombre profonde bord gauche
TIGE_C1 = (111, 154, 85)        # face éclairée (droite)
COUTURE = (40, 62, 38, 150)     # couture de torsade (bande courbe sombre)
COUTURE_C = (152, 192, 116, 120) # lumière de la couture (bande claire)
FEUILLE_S = (46, 74, 42)
FEUILLE_M = (74, 122, 60)
FEUILLE_C = (127, 174, 94)
FEUILLE_RIM = (217, 154, 82, 200)
FLEUR = (242, 168, 200)
FLEUR_C = (255, 228, 239)
FLEUR_S = (206, 122, 160)
FLEUR_COEUR = (255, 215, 94)
GOSSE = (93, 138, 70)
GOSSE_S = (56, 88, 46)
GOSSE_C = (138, 184, 106)
HARICOT = (255, 215, 94)
HARICOT_S = (185, 138, 44)
HARICOT_C = (255, 242, 192)
TERRE = (122, 82, 48)
TERRE_S = (90, 60, 34)
TERRE_C = (156, 108, 64)
TERRE_RIM = (214, 150, 90, 190)
CLOUD = (255, 255, 255, 240)
CLOUD_S = (196, 216, 234, 210)
CHATEAU = (36, 18, 38)
CHATEAU_TOIT = (52, 26, 56)
FENETRE = (255, 217, 160)

POS_CHATEAU = (480.0, 44.0)     # doit rester aligné avec ui_toile_selection.gd


def P(x, y):
    """Repère logique → pixels de rendu (suréchantillon)."""
    return (x * SS, y * SS)


# ------------------------------------------------------------------ géométrie
def catmull_rom(pts, seg=26):
    """Spline Catmull-Rom uniforme passant par tous les points."""
    pts = list(pts)
    Q = [pts[0]] + pts + [pts[-1]]
    out = []
    for i in range(1, len(Q) - 2):
        p0, p1, p2, p3 = Q[i - 1], Q[i], Q[i + 1], Q[i + 2]
        for j in range(seg):
            t = j / seg
            t2, t3 = t * t, t * t * t
            x = 0.5 * (2 * p1[0] + (-p0[0] + p2[0]) * t
                       + (2 * p0[0] - 5 * p1[0] + 4 * p2[0] - p3[0]) * t2
                       + (-p0[0] + 3 * p1[0] - 3 * p2[0] + p3[0]) * t3)
            y = 0.5 * (2 * p1[1] + (-p0[1] + p2[1]) * t
                       + (2 * p0[1] - 5 * p1[1] + 4 * p2[1] - p3[1]) * t2
                       + (-p0[1] + 3 * p1[1] - 3 * p2[1] + p3[1]) * t3)
            out.append((x, y))
    out.append(pts[-1])
    return out


def normales(pts):
    nrm = []
    for i in range(len(pts)):
        a = pts[max(0, i - 1)]
        b = pts[min(len(pts) - 1, i + 1)]
        tx, ty = b[0] - a[0], b[1] - a[1]
        l = math.hypot(tx, ty) or 1.0
        nrm.append((-ty / l, tx / l))
    return nrm


class Tige:
    """Chemin échantillonné + normales + épaisseur (dégradé + renflement)."""

    def __init__(self, ctrl, w0, w1, renflement=0.0):
        self.pts = catmull_rom(ctrl)
        # normales LISSÉES : tangentes moyennées sur un voisinage ±4 — évite
        # les retournements brutaux aux cuspes du zigzag (artefacts de liseré)
        n = len(self.pts)
        tan = []
        for i in range(n):
            a = self.pts[max(0, i - 4)]
            b = self.pts[min(n - 1, i + 4)]
            tx, ty = b[0] - a[0], b[1] - a[1]
            l = math.hypot(tx, ty) or 1.0
            tan.append((tx / l, ty / l))
        self.nrm = [(-t[1], t[0]) for t in tan]
        # longueur cumulée pour un espacement régulier des décorations
        n = len(self.pts)
        self.cum = [0.0]
        for i in range(1, n):
            self.cum.append(self.cum[-1] + math.dist(self.pts[i - 1], self.pts[i]))
        self.w = []
        for i in range(n):
            t = self.cum[-1] and self.cum[i] / self.cum[-1] or 0.0
            w = w0 + (w1 - w0) * t
            if renflement:
                w += renflement * math.sin(math.pi * t)
            self.w.append(w)

    def point_a_longueur(self, d):
        for i in range(1, len(self.cum)):
            if self.cum[i] >= d:
                return i
        return len(self.pts) - 1


def strip(draw, tige, off, frac, fill):
    """Bande le long de la tige : centre décalé `off`×w, demi-largeur frac×w."""
    gauche, droite = [], []
    for i, p in enumerate(tige.pts):
        w = tige.w[i] * SS
        o = off * w if isinstance(off, (int, float)) else off[i] * SS
        h = frac * w if isinstance(frac, (int, float)) else frac[i] * SS
        nx, ny = tige.nrm[i]
        gauche.append((p[0] * SS + nx * (o - h), p[1] * SS + ny * (o - h)))
        droite.append((p[0] * SS + nx * (o + h), p[1] * SS + ny * (o + h)))
    draw.polygon(gauche + droite[::-1], fill=fill)


def dessiner_tige(draw, tige, contour=2.6, pas_tresse=26.0, phase=0.0):
    """Tige PEINTE (réf. images) : ombrage cylindrique en bandes discrètes
    (ombre gauche → corps → lumière droite → liseré chaud) + coutures de
    torsade courbes tous les `pas_tresse` px (torsade de la liane)."""
    # contour (silhouette épaissie : demi-largeur + contour en px logiques)
    epaisseurs = [0.5 + contour / (2 * w) for w in tige.w]
    strip(draw, tige, 0.0, epaisseurs, CONT)
    # corps
    strip(draw, tige, 0.0, 0.5, CORPS)
    # ombrage cylindrique (lumière haute-droite) : bandes parallèles au chemin
    strip(draw, tige, -0.34, 0.16, TIGE_O1)
    strip(draw, tige, -0.44, 0.06, TIGE_O2)
    strip(draw, tige, 0.30, 0.20, TIGE_C1)
    strip(draw, tige, 0.455, 0.045, (150, 190, 110))
    strip(draw, tige, 0.478, 0.022, RIM)
    # coutures de torsade : bandes courbes traversant la tige, bowées dans
    # le sens de la croissance (lisent la vigne qui s'enroule)
    d = pas_tresse * (0.35 + 0.3 * ((phase * 7.0) % 1.0))
    while d < tige.cum[-1] - pas_tresse * 0.5:
        i = tige.point_a_longueur(d)
        p = tige.pts[i]
        nx, ny = tige.nrm[i]
        w = tige.w[i]
        bow = w * 0.34
        tx, ty = -ny, nx          # tangente au chemin (sens de croissance)
        pts_cout = []
        for k in range(7):
            t = k / 6.0
            off = (t - 0.5) * 2 * 0.46 * w
            arc = math.sin(t * math.pi) * bow
            pts_cout.append((p[0] + nx * off + tx * arc,
                             p[1] + ny * off + ty * arc))
        draw.line([P(*q) for q in pts_cout], fill=COUTURE,
                  width=max(1, int(2.1 * SS)), joint="curve")
        pts_lum = [(q[0] + 2.6, q[1] - 1.2) for q in pts_cout[1:-1]]
        draw.line([P(*q) for q in pts_lum], fill=COUTURE_C,
                  width=max(1, int(1.3 * SS)), joint="curve")
        d += pas_tresse


# ------------------------------------------------------------------ décorations
def feuille(draw, base, angle, L, nuance=0, sens=1):
    """Feuille pointue dessinée (2 arcs), contour net + nervure + liseré.
    `sens` : +1 = plumage vers le local +y (bas si la feuille va à droite),
    -1 = plumage inversé (pour les feuilles allant à gauche : sinon leur
    courbure pointerait vers le haut et la « terrasse » lisrait mal)."""
    ca, sa = math.cos(angle), math.sin(angle)

    def rot(x, y):
        return (base[0] + x * ca - y * sa, base[1] + x * sa + y * ca)

    n = 14
    courbure = 0.22 * L * sens
    dos, vent = [], []
    for k in range(n + 1):
        t = k / n
        x = t * L
        y = courbure * t * t                       # dos courbé
        hw = L * 0.30 * math.sin(math.pi * t) ** 0.85
        dos.append(rot(x, y - hw))
        vent.append(rot(x, y + hw))
    poly = dos + vent[::-1]
    # contour (silhouette pleine en sombre, corps dessiné en dessus)
    draw.polygon([P(*q) for q in poly], fill=CONT)
    poly2 = []
    for k in range(n + 1):
        t = 0.06 + 0.88 * k / n
        x = t * L
        y = courbure * t * t
        hw = L * 0.30 * math.sin(math.pi * t) ** 0.85 - 1.6
        poly2.append(rot(x, y - hw))
    for k in range(n + 1):
        t = 0.06 + 0.88 * k / n
        x = t * L
        y = courbure * t * t
        hw = L * 0.30 * math.sin(math.pi * t) ** 0.85 - 1.6
        poly2.append(rot(x, y + hw))
    corps = FEUILLE_M if nuance == 0 else (FEUILLE_C if nuance == 1 else FEUILLE_S)
    draw.polygon([P(*q) for q in poly2], fill=corps)
    # moité éclairée (côté dos = haut-droite)
    demi = [rot(0.10 * L + k / n * 0.8 * L,
                courbure * ((0.10 * L + k / n * 0.8 * L) / L) ** 2
                - (L * 0.30 * math.sin(math.pi * ((0.10 * L + k / n * 0.8 * L) / L)) ** 0.85) * 0.75)
            for k in range(n + 1)]
    demi += [rot(0.10 * L + k / n * 0.8 * L,
                 courbure * ((0.10 * L + k / n * 0.8 * L) / L) ** 2
                 - (L * 0.30 * math.sin(math.pi * ((0.10 * L + k / n * 0.8 * L) / L)) ** 0.85) * 0.15)
             for k in range(n, -1, -1)]
    if demi:
        draw.polygon([P(*q) for q in demi], fill=FEUILLE_C if nuance != 1 else FEUILLE_M)
    # nervure claire
    nerv = [rot(k / n * 0.92 * L, courbure * (k / n * 0.92) ** 2) for k in range(n + 1)]
    draw.line([P(*q) for q in nerv], fill=FEUILLE_C, width=max(1, int(1.3 * SS)))


def vrille(draw, attente, direction, echelle=1.0):
    """Tentacule en spirale (réf. images 1 et 2)."""
    pts = []
    theta = 0.0
    a = 1.15 * echelle
    ca, sa = math.cos(direction), math.sin(direction)
    while theta < math.pi * 4.6:
        r = a * theta * (1.0 - theta / (math.pi * 6.0))
        x = r * math.cos(theta + 2.2)
        y = r * math.sin(theta + 2.2)
        pts.append((attente[0] + x * ca - y * sa, attente[1] + x * sa + y * ca))
        theta += 0.22
    draw.line([P(*q) for q in pts], fill=CONT, width=int(3.4 * SS), joint="curve")
    draw.line([P(*q) for q in pts], fill=(88, 128, 70), width=int(1.8 * SS), joint="curve")


def fleur(draw, c, r):
    """Fleurs roses à 5 pétales (réf. image 2), contour net, cœur doré."""
    for k in range(5):
        a = k * (2 * math.pi / 5) + 0.4
        pc = (c[0] + math.cos(a) * r * 0.72, c[1] + math.sin(a) * r * 0.72)
        draw.ellipse([P(pc[0] - r * 0.62 - 1.4, pc[1] - r * 0.62 - 1.4),
                      P(pc[0] + r * 0.62 + 1.4, pc[1] + r * 0.62 + 1.4)], fill=CONT)
    for k in range(5):
        a = k * (2 * math.pi / 5) + 0.4
        pc = (c[0] + math.cos(a) * r * 0.72, c[1] + math.sin(a) * r * 0.72)
        col = FLEUR if k % 2 == 0 else FLEUR_C
        draw.ellipse([P(pc[0] - r * 0.62, pc[1] - r * 0.62),
                      P(pc[0] + r * 0.62, pc[1] + r * 0.62)], fill=col)
        # reflet haut-droite
        draw.ellipse([P(pc[0] - r * 0.1, pc[1] - r * 0.42),
                      P(pc[0] + r * 0.34, pc[1] - r * 0.05)],
                     fill=(255, 244, 249, 220))
    draw.ellipse([P(c[0] - r * 0.42, c[1] - r * 0.42),
                  P(c[0] + r * 0.42, c[1] + r * 0.42)], fill=CONT)
    draw.ellipse([P(c[0] - r * 0.30, c[1] - r * 0.30),
                  P(c[0] + r * 0.30, c[1] + r * 0.30)], fill=FLEUR_COEUR)


def gousse(draw, attente, direction, L=34.0):
    """Gousse de haricot pendouillante (réf. image 2) : chapelet de bosses."""
    ca, sa = math.cos(direction), math.sin(direction)
    pts = []
    n = 7
    for k in range(n + 1):
        t = k / n
        x = t * L
        y = 0.30 * L * t * t                        # pendoulie vers le bas
        r = (7.5 - 4.2 * t) * (0.55 + 0.45 * math.sin(math.pi * min(1.0, t * 1.15)))
        pts.append((attente[0] + x * ca - y * sa, attente[1] + x * sa + y * ca, r))
    # contour fusionné puis corps
    for (x, y, r) in pts:
        draw.ellipse([P(x - r - 1.6, y - r - 1.6), P(x + r + 1.6, y + r + 1.6)], fill=CONT)
    for (x, y, r) in pts:
        draw.ellipse([P(x - r, y - r), P(x + r, y + r)], fill=GOSSE_S)
        draw.ellipse([P(x - r * 0.86, y - r * 0.94), P(x + r * 0.86, y + r * 0.72)],
                     fill=GOSSE)
        draw.ellipse([P(x - r * 0.34, y - r * 0.66), P(x + r * 0.42, y + r * 0.05)],
                     fill=GOSSE_C)


def haricot_dore(draw, c, r=9.5, halo=True):
    """Haricot doré (récompense) : halo tiède DISCRET + fève lustrée."""
    if halo:
        for k in range(3, 0, -1):
            rr = r * (1.0 + 0.30 * k)
            a = int(16 + 6 * (3 - k))
            draw.ellipse([P(c[0] - rr, c[1] - rr), P(c[0] + rr, c[1] + rr)],
                         fill=(255, 214, 110, a))
    draw.line([P(c[0], c[1] - r - 10), P(c[0], c[1] - r + 1)],
              fill=(88, 128, 70), width=int(2.0 * SS))
    # fève : ellipse inclinée, contour, corps, reflet
    ang = 0.5
    ca, sa = math.cos(ang), math.sin(ang)

    def ell(rx, ry, col, dx=0.0, dy=0.0):
        pts = []
        for k in range(28):
            t = k / 28 * 2 * math.pi
            x, y = math.cos(t) * rx, math.sin(t) * ry
            pts.append(P(c[0] + dx + x * ca - y * sa, c[1] + dy + x * sa + y * ca))
        draw.polygon(pts, fill=col)

    ell(r + 1.7, r * 1.35 + 1.7, CONT)
    ell(r, r * 1.35, HARICOT_S)
    ell(r * 0.82, r * 1.18, HARICOT, dx=-0.8, dy=-0.8)
    ell(r * 0.30, r * 0.52, HARICOT_C, dx=r * 0.28, dy=-r * 0.42)


def nuage(draw, cx, cy, echelle=1.0, alpha=1.0, boule=0):
    """Flocon peint BLANC (réf. images) : assises de cercles, base bleutée
    discrète, duvet éclairé en haut — jamais gris fumé."""
    graine = random.Random(int(cx * 13 + cy * 7))
    boules = []
    n = 5 + boule
    for k in range(n):
        t = k / max(1, n - 1)
        r = (15 + 13 * math.sin(math.pi * t)) * echelle
        x = cx + (t - 0.5) * 76 * echelle + graine.uniform(-5, 5)
        y = cy + graine.uniform(-4, 3) * echelle
        boules.append((x, y, r))
    a = lambda v: int(v * alpha)
    # contour doux (cercles légèrement plus grands, bleutés)
    for (x, y, r) in boules:
        draw.ellipse([P(x - r - 1.4, y - r - 1.4), P(x + r + 1.4, y + r + 1.4)],
                     fill=(206, 222, 238, a(95)))
    for (x, y, r) in boules:
        # corps BLANC OPAQUE (jamais gris : le ciel mauve passait à travers)
        draw.ellipse([P(x - r, y - r), P(x + r, y + r)],
                     fill=(252, 252, 255, a(252)))
        # duvet éclairé en haut
        draw.ellipse([P(x - r * 0.70, y - r * 0.90), P(x + r * 0.52, y + r * 0.08)],
                     fill=(255, 255, 255, a(120)))
        # ombre bleutée discrète sous la boule (base du flocon)
        draw.ellipse([P(x - r * 0.72, y + r * 0.50), P(x + r * 0.72, y + r * 0.98)],
                     fill=(198, 216, 234, a(120)))


def motte(draw):
    """Motte de terre au pied du haricot (réf. images 1 et 2) : dôme
    organique, flancs qui plongent, strates, cailloux, herbe au pied."""
    cx, hw, sommet, bas = 452.0, 148.0, 490.0, 548.0
    pts = []
    n = 54
    graine = random.Random(11)
    bosses = [graine.uniform(0, 6.28) for _ in range(5)]

    def profil(u):
        # dôme puissant au centre, flancs qui plongent vers les bords
        return sommet - 42 * max(0.0, math.cos(u * math.pi / 2)) ** 1.15 \
            + 16 * abs(u) ** 2.4

    for k in range(n + 1):
        t = k / n
        x = cx - hw + t * 2 * hw
        u = (x - cx) / hw
        y = profil(u)
        y += 2.6 * math.sin(u * 9 + bosses[0]) + 1.8 * math.sin(u * 17 + bosses[1])
        pts.append((x, y))
    # contour (silhouette pleine, flancs verticaux jusqu'en bas)
    poly = pts + [(cx + hw, bas), (cx - hw, bas)]
    draw.polygon([P(*q) for q in poly], fill=CONT)
    # corps : terre sombre en bas, terre éclairée en haut (dégradé en bandes)
    corps_in = [(x, y + 2.4) for (x, y) in pts]
    bas_poly = corps_in + [(cx + hw - 2.4, bas), (cx - hw + 2.4, bas)]
    draw.polygon([P(*q) for q in bas_poly], fill=TERRE_S)
    mi_hauteur = [(x, y + 2.4) for (x, y) in
                  [(p[0], min(p[1] + 16, bas)) for p in pts]]
    draw.polygon([P(*q) for q in mi_hauteur + [(cx + hw - 2.4, bas),
                 (cx - hw + 2.4, bas)]], fill=TERRE)
    # liseré chaud sur l'arête (côté lumière : droite)
    for k in range(n):
        x, y = pts[k]
        if x > cx - 20:
            draw.line([P(x, y + 1.6), P(pts[k + 1][0], pts[k + 1][1] + 1.6)],
                      fill=TERRE_RIM, width=int(1.8 * SS))
    # strates + cailloux
    g2 = random.Random(23)
    for k in range(18):
        x = g2.uniform(cx - hw + 14, cx + hw - 14)
        u = abs((x - cx) / hw)
        y = g2.uniform(profil((x - cx) / hw) + 12, bas - 8)
        r = g2.uniform(2.0, 5.5)
        draw.ellipse([P(x - r, y - r * 0.6), P(x + r, y + r * 0.6)],
                     fill=TERRE_S if k % 2 else TERRE_C)
    # brins d'herbe serrés au pied de la tige
    g3 = random.Random(31)
    for k in range(30):
        x = cx - 60 + g3.uniform(0, 120)
        u = (x - cx) / hw
        y = profil(u) + 3
        h = g3.uniform(8, 17)
        pen = g3.uniform(-5, 5)
        draw.polygon([P(x - 2.4, y), P(x + pen, y - h), P(x + 2.4, y)],
                     fill=FEUILLE_S if k % 2 else FEUILLE_M)


def chateau(draw, c, s=1.3):
    """Château du Nuage posé sur un nuage — silhouette sombre, fenêtres
    chaudes, liseré chaud côté lumière. `s` = échelle logique."""
    nuage(draw, c[0], c[1] + 22 * s, echelle=0.95 * s, alpha=1.0, boule=1)
    col, toit = CHATEAU, CHATEAU_TOIT
    def R(x0, y0, x1, y1, fill):
        draw.rectangle([P(c[0] + x0 * s, c[1] + y0 * s),
                        P(c[0] + x1 * s, c[1] + y1 * s)], fill=fill)

    def T(p, fill):
        draw.polygon([P(c[0] + qx * s, c[1] + qy * s) for (qx, qy) in p], fill=fill)

    # donjon central + tours est/ouest
    R(-11, -22, 11, 16, col)
    R(-27, -8, -17, 16, col)
    R(17, -8, 27, 16, col)
    # toits coniques
    T([(-30, -8), (-22, -27), (-14, -8)], toit)
    T([(14, -8), (22, -27), (30, -8)], toit)
    T([(-14, -22), (0, -42), (14, -22)], toit)
    # courtine + créneaux
    R(-19, 6, 19, 16, col)
    for i in range(5):
        R(-17 + i * 8, 2, -13 + i * 8, 7, col)
    # fanion au donjon
    draw.line([P(c[0], c[1] - 42 * s), P(c[0], c[1] - 54 * s)],
              fill=col, width=int(1.6 * SS))
    T([(0, -54), (10, -50.5), (0, -47)], (214, 120, 84))
    # fenêtres éclairées (côté lumière : droite)
    for (wx, wy, ww, wh, al) in [(2, -16, 4, 6, 235), (-7, -6, 3, 5, 160),
                                 (19, -2, 3, 5, 190), (-24, 0, 3, 4, 130)]:
        R(wx, wy, wx + ww, wy + wh, FENETRE[:3] + (al,))
    # liseré chaud sur les arêtes droites (lumière haute-droite)
    draw.line([P(c[0] + 11 * s, c[1] - 22 * s), P(c[0] + 11 * s, c[1] + 14 * s)],
              fill=(232, 160, 90, 120), width=int(1.4 * SS))
    draw.line([P(c[0] + 27 * s, c[1] - 8 * s), P(c[0] + 27 * s, c[1] + 14 * s)],
              fill=(232, 160, 90, 95), width=int(1.2 * SS))


# ------------------------------------------------------------------ composition
def troncon_vers(draw, p0, p1, ep=3.0):
    """Pétiole peint : contour sombre + corps vert (jonction tige→feuille)."""
    draw.line([P(*p0), P(*p1)], fill=CONT, width=int((ep + 2.4) * SS))
    draw.line([P(*p0), P(*p1)], fill=(88, 128, 70), width=int(ep * SS))


def index_y_voisin(tige, y):
    """Index du point de la tige le plus proche de la hauteur `y`."""
    best, bi = 1e18, 0
    for i, p in enumerate(tige.pts):
        d = abs(p[1] - y)
        if d < best:
            best, bi = d, i
    return bi


def point_tronc_a_y(tige, y, cote=0.0):
    """Point de la tige à la hauteur `y`, décalé de `cote`×demi-largeur
    vers la normale (cote<0 gauche, >0 droite)."""
    i = index_y_voisin(tige, y)
    p, n, w = tige.pts[i], tige.nrm[i], tige.w[i]
    return (p[0] + n[0] * cote * w, p[1] + n[1] * cote * w)


def noeud_sur_feuille(draw, tige, noeud, taille=1.0, vrille_p=0.35):
    """NOEUD-SUR-FEUILLE (demande utilisateur : « les niveaux soient sur une
    feuille du gros tronc ») : pétiole depuis la tige + grande feuille
    pointue en « terrasse » ; le bouton (40 px, posé par menu.gd) repose
    au centre de la feuille."""
    i = index_y_voisin(tige, noeud[1])
    p, n, w = tige.pts[i], tige.nrm[i], tige.w[i]
    cote = 1.0 if noeud[0] >= p[0] else -1.0
    att = (p[0] + n[0] * cote * w * 0.42, p[1] + n[1] * cote * w * 0.42)
    L = 88.0 * taille
    # base de la feuille : côté tige, SOUS le bouton — la pointe déborde
    # nettement de part et d'autre du bouton (40 px) : effet « terrasse »
    e = (noeud[0] - cote * L * 0.42, noeud[1] + 11.0)
    troncon_vers(draw, att, e, ep=3.2)
    if cote > 0:
        angle, sens = -0.10, 1
    else:
        angle, sens = math.pi + 0.10, -1
    feuille(draw, e, angle, L, nuance=0, sens=sens)
    if random.random() < vrille_p:
        vrille(draw, att, math.atan2(n[1] * cote, n[0] * cote) + 0.7,
               echelle=0.5)


def habiller(draw, tige, noeuds, espacement=30.0, taille0=22.0, fleurs=True):
    """Feuilles + vrilles + fleurs + gousses le long d'une tige."""
    total = tige.cum[-1]
    d = espacement * 0.5
    cote = 1
    while d < total - espacement * 0.4:
        i = tige.point_a_longueur(d)
        p = tige.pts[i]
        nx, ny = tige.nrm[i]
        w = tige.w[i]
        # éviter de coller un décor pile sur un nœud (boutons 40 px)
        loin = all(math.dist(p, n) > 30.0 for n in noeuds)
        if loin:
            att = (p[0] + nx * cote * w * 0.42, p[1] + ny * cote * w * 0.42)
            angle = math.atan2(ny * cote, nx * cote)
            angle += random.uniform(-0.35, 0.35) - 0.18
            L = taille0 * random.uniform(0.8, 1.35)
            feuille(draw, att, angle, L, nuance=random.choice([0, 0, 1, 2]))
            # pétiole
            draw.line([P(*p), P(*att)], fill=CONT, width=int(3.0 * SS))
            draw.line([P(*p), P(*att)], fill=(88, 128, 70), width=int(1.5 * SS))
            # vrille occasionnelle en face opposée
            if random.random() < 0.30:
                vrille(draw, (p[0] - nx * cote * w * 0.4, p[1] - ny * cote * w * 0.4),
                       math.atan2(-ny * cote, -nx * cote) + random.uniform(-0.5, 0.5),
                       echelle=random.uniform(0.7, 1.1))
        cote = -cote
        d += espacement * random.uniform(0.75, 1.3)

    if fleurs:
        # bouquet de fleurs vers le milieu de la tige (réf. image 2)
        for frac in (0.38, 0.55):
            i = tige.point_a_longueur(total * frac)
            p = tige.pts[i]
            nx, ny = tige.nrm[i]
            c = (p[0] + nx * 20.0, p[1] + ny * 20.0 - 6.0)
            draw.line([P(*p), P(*c)], fill=(88, 128, 70), width=int(2.0 * SS))
            fleur(draw, c, random.uniform(6.5, 8.5))
        # gousse pendante
        i = tige.point_a_longueur(total * 0.47)
        p = tige.pts[i]
        gousse(draw, (p[0] - 6.0, p[1] + 8.0), math.pi / 2 + 0.35, L=32.0)


def principal():
    data = json.load(open(os.path.join(RACINE, "data", "niveaux.json"),
                          encoding="utf-8"))
    arbre = data["arbre"]
    pos = {n["id"]: (float(n["pos"]["x"]), float(n["pos"]["y"])) for n in arbre}
    parent = {n["id"]: n.get("parent") for n in arbre}
    noeuds = list(pos.values())

    img = Image.new("RGBA", (int(LW * SS), int(LH * SS)), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)

    # ---- ordre de peinture (du fond vers le premier plan) ----
    # 1. nuage lointain derrière le château
    nuage(draw, POS_CHATEAU[0] + 6, POS_CHATEAU[1] + 46, echelle=1.15, alpha=0.55)

    # 2. nuages légers ceinturant la tige vers le milieu (réf. image 1)
    nuage(draw, 432, 296, echelle=0.62, alpha=0.85, boule=1)
    nuage(draw, 545, 304, echelle=0.50, alpha=0.72)

    # 3. TRONC principal : S-courbe LISSÉE (plus de zigzag « forme en Z »,
    #    demande utilisateur) et ÉLARGI (base 42 → sommet 22). Il ne passe
    #    PLUS par les nœuds : chaque niveau est posé sur une feuille-terrasse
    #    poussée depuis le tronc (étape 5).
    ctrl_tronc = [(455, 548), (446, 476), (470, 408), (490, 348),
                  (472, 288), (488, 230), (470, 176), (484, 126),
                  (480, 84), (POS_CHATEAU[0] - 2, POS_CHATEAU[1] + 18)]
    tige_tronc = Tige(ctrl_tronc, 42.0, 22.0, renflement=2.0)

    # 4. branches : arcs DOUX épanouis depuis le haut du tronc, ÉPAISSES à
    #    la naissance et qui S'AFFINENT vers la pointe (20 → 4.5 px).
    #    Dessinées AVANT le tronc : la jonction est recouverte.
    att_ouest = point_tronc_a_y(tige_tronc, 158.0, -0.2)
    att_est = point_tronc_a_y(tige_tronc, 172.0, 0.2)
    ctrl_ouest = [att_ouest, (392, 206), pos["racine"], pos["givre"], pos["cime"]]
    tige_ouest = Tige(ctrl_ouest, 20.0, 4.5)
    dessiner_tige(draw, tige_ouest, pas_tresse=24.0, phase=1.7)
    ctrl_est = [att_est, (568, 214), pos["faille"], pos["evroulement"], pos["souffle"]]
    tige_est = Tige(ctrl_est, 20.0, 4.5)
    dessiner_tige(draw, tige_est, pas_tresse=24.0, phase=4.1)
    vrille(draw, pos["cime"], math.pi - 0.5, echelle=0.8)
    vrille(draw, pos["souffle"], -0.5, echelle=0.8)
    habiller(draw, tige_ouest, [pos["racine"], pos["givre"], pos["cime"]],
             espacement=34.0, taille0=25.0, fleurs=True)
    habiller(draw, tige_est, [pos["faille"], pos["evroulement"], pos["souffle"]],
             espacement=34.0, taille0=25.0, fleurs=True)

    dessiner_tige(draw, tige_tronc, pas_tresse=30.0, phase=0.6)
    habiller(draw, tige_tronc, [pos[k] for k in pos],
             espacement=30.0, taille0=25.0, fleurs=True)

    # 5. NŒUDS-SUR-FEUILLES : chaque niveau repose sur une grande feuille
    #    pointue (« terrasse ») poussée depuis le tronc ou une branche.
    for nid in ("eveil", "vent", "dents", "ascension", "tempete", "haricot",
                "tige", "rafale", "ronceux", "averse"):
        noeud_sur_feuille(draw, tige_tronc, pos[nid])
    for nid in ("racine", "givre", "cime"):
        noeud_sur_feuille(draw, tige_ouest, pos[nid], taille=0.92)
    for nid in ("faille", "evroulement", "souffle"):
        noeud_sur_feuille(draw, tige_est, pos[nid], taille=0.92)

    # 6. motte de terre au pied (devant la base du tronc)
    motte(draw)

    # 7. haricots dorés aux sommets de branche (récompenses)
    for nid in ("cime", "souffle"):
        p = pos[nid]
        haricot_dore(draw, (p[0] + 2.0, p[1] + 34.0), r=9.0)

    # 8. château du nuage au sommet (couronne)
    chateau(draw, POS_CHATEAU)

    # ---- rendu : réduction du suréchantillon ----
    img = img.resize((OUT_W, OUT_H), Image.LANCZOS)
    os.makedirs(os.path.dirname(SORTIE), exist_ok=True)
    img.save(SORTIE)
    print("Texture écrite :", SORTIE, img.size)


if __name__ == "__main__":
    principal()