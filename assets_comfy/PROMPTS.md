# Pack ComfyUI v2 — Niveau I « L'Éveil » (aube dorée)

> Anciens prompts effacés (pipeline changé). Ce pack ne vise QUE le niveau 1.
> Objectif : remplacer les procéduraux les plus visibles par des images
> générées, sans casser la palette aube du jeu.

## Réglages (Qwen Image, workflow texte→image simple)

Un workflow **Qwen Image txt2img basique suffit** pour tout ce pack —
aucun nœud spécial, SAUF pour la tuile 1024² (voir §1, post-traitement
« seamless »). Réglages conseillés :

| Paramètre | Valeur |
|---|---|
| Résolution | 1024×1024 (tuiles/sprites) · 1344×768 (couches fond) |
| Steps | 25–30 |
| CFG / Guidance | 2.5–3.5 (instruct) · 3.5–5 (base) |
| Sampler | euler ou dpmpp_2m (peu importe) |
| Seed | **fixe par ambiance** : 42001 pour l'aube (tous les prompts ci-dessous) |
| Format | PNG, **sans détourage** (je m'occupe des decantes) |

Générer **3 à 5 variations par prompt** (seeds différentes) : je choisis
et j'assemble. Nomme les fichiers `aube_xxx_v1.png`, `_v2.png`… et dépose-les
dans le dossier output de ComfyUI (je les récupère de là).

Règle DA : s'inspirer de la qualité, jamais copier un jeu existant.

---

## §1 — Tuile roche calcaire tileable (la plus importante)

Remplace `assets/textures/roche_detail_1024.png` (roche des plateformes).

**Prompt 1 — calcaire clair :**
```
seamless tileable limestone rock texture, top-down flat albedo map,
pale beige-grey sedimentary stone with fine cracks and mineral speckles,
even diffuse lighting, no shadows, no highlights, photorealistic detail,
uniform brightness across the whole image, game texture
```

**Prompt 2 — calcaire strates verticales :**
```
seamless tileable rock texture, vertical sedimentary strata layers,
limestone cliff face stone, warm beige and soft violet-grey bands,
fine grain detail, flat even lighting, no shadows, photorealistic,
uniform brightness, game texture
```

**Prompt 3 — calcaire strié de veines chaudes :**
```
seamless tileable stone texture, weathered limestone with thin warm
ochre mineral veins, subtle erosion pits, flat diffuse light, albedo
style, no directional light, no shadows, uniform exposure, game texture
```

**Négatif (tous) :**
```
shadow, lighting gradient, vignette, perspective, horizon, objects,
text, watermark, seam, border, frame, blur, low detail
```

**⚠️ Tileable** : Qwen ne garantit pas le raccord des bords. Après
génération, ajoute un post-traitement « seamless tiling » (nœud
`Image Composite` + décalage 50 %, ou l'extension « Tiled Diffusion /
Seamless » si installée). Sinon envoie-moi les images brutes : je ferai
le raccord moi-même.

---

## §2 — Paroi de falaise aube, 3 couches (parallaxe fond)

Remplace `assets/fonds/aube/aube_relief_loin.png` et
`aube_relief_milieu.png`. Chacune = **une seule silhouette de crête**
sur fond transparent ou noir, SANS ciel (le ciel du jeu est déjà là).

**Prompt A — relief LOINTAIN (clair, lavé par la brume) :**
```
single mountain ridge silhouette for 2D parallax game layer, jagged
karst cliff tops, flat solid dark violet-purple color #5a3a5e with
slight warm rim light on the right edges, hazy atmospheric perspective,
plain black background, no sky, no clouds, no ground, clean sharp
silhouette, minimalist painterly style, 2D game asset
```

**Prompt B — relief MOYEN (plus sombre, plus détaillé) :**
```
single cliff wall silhouette for 2D parallax game layer, eroded
mountain wall with rocky outcrops and vertical fissures, flat dark
plum color #3a2242 with faint warm dawn rim light #e8a05a on right
edges, plain black background, no sky, no clouds, clean silhouette,
minimalist painterly style, 2D game asset
```

**Négatif :**
```
sky, sun, clouds, characters, trees, detailed texture, noise,
gradient background, frame, text
```

---

## §3 — Branche de premier plan (profondeur)

Remplace `assets/fonds/aube/aube_branche.png`. Élément traversé par le
joueur (il passe DEVANT). Fond noir pour détourage facile.

**Prompt :**
```
long gnarled tree branch with sparse leaves, 2D game foreground
element, diagonal composition crossing the frame, dark silhouette
plum-brown color #2a1a2e with warm dawn rim light #e8a05a along the
top edge, slight depth-of-field softness, plain black background,
no sky, no leaves falling, clean shapes, painterly minimal style
```

**Négatif :**
```
sky, full tree, bright colors, detailed bark texture, text, frame
```

---

## §4 — Haricots (collectable + checkpoint)

Le joueur envoie ses plans de haricots — ces prompts servent de repli
si ses images ne sont pas exploitables.

**Prompt 1 — fève collectable (item brillant) :**
```
single magical golden bean seed, plump kidney bean shape, glowing warm
amber gold #ffd75e with soft inner light, tiny specular highlight
top-right, subtle rune engraving on the surface, floating collectible
game item, painterly 2D style, centered, plain black background, no
text, no sparkles around
```

**Prompt 2 — plan de haricot magique (checkpoint, planté dans le sol) :**
```
magic bean sprout growing from a small soil mound, two heart-shaped
leaves glowing soft teal-green with faint golden runes, gentle magical
glow, 2D game checkpoint asset, painterly minimal style, centered,
plain black background, no pot, no text
```

**Négatif :**
```
realistic photo, 3D render, multiple beans, bowl, food, text,
watermark, busy background
```

---

## §5 — Feuillage de premier plan (le joueur passe DERIÈRE)

**Prompt :**
```
dark leafy undergrowth silhouette from below, fern fronds and broad
leaves along the bottom edge of frame, deep plum-black #160a18 with
thin warm dawn rim light #e8a05a on leaf edges, 2D game foreground
layer, plain black background, wide aspect, painterly minimal style,
no sky, no text
```
**Négatif :** `sky, bright colors, full plants, text, watermark`

---

## §6 — Vignettes de crevasse (vide dans la falaise)

**Prompt :**
```
irregular dark crevasse opening in rock face, near-black depths with
subtle warm brown rock edges catching dawn light, oval jagged shape,
2D game asset, isolated on plain black background, painterly style,
no text, no characters
```
**Négatif :** `full landscape, sky, multiple openings, text`

---

## Ordre de priorité — MIS À JOUR v31

**§1 (tuiles roche) : OBSOLETE.** La matière rocheuse passe désormais
à de vraies photos CC0 (ambientCG : Rock025/006/011/021/030) traitées
aux couleurs de l'aube, échantillonnées par maillage triangulé +
shader tuilé (zéro rectangle, zéro couture). Ne génère plus ça.

**§2 (reliefs) : DONE** — tes images relief LOINTAIN/moyen/plateau
sont intégrées + floutées (DOF) + câblées en parallaxe.

Il ne reste QUE :
1. **§3 branche** (1 prompt × 3-5 seeds) — l'élément de profondeur
   fond→premier plan. C'est ce qui manque le plus maintenant.
2. **§4 haricots** — SAUF si tes plans de haricots arrivent d'ici là
   (tu as dit vouloir m'envoyer tes images de haricots :优先 à toi).

Bonus si tu veux pousser le rendu (optionnel, je m'occupe du reste) :
3. **§5 — feuillage de premier plan** : brins de feuilles/souches
   sombres, contour léché de lumière aube, fond noir, pour que le
   joueur passe DERRIÈRE au spawn et en bord d'écran.
4. **§6 — vignettes de crevasse** : ouvertures sombres dans la
   falaise (fond noir, forme ovale irrégulière avec rebords de roche)
   à incruster dans les massifs quand il y a du vide.