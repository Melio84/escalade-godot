# PROMPTS — Sprites du joueur animés (lot 1 des manques §6)

> Document d'attente : les prompts sont PRÊTS, mais **les détails du
> personnage doivent être CHOISIS par l'utilisateur** (§2) avant de
> lancer la production. Rien ne doit être généré sans ce choix.
> Mis à jour : 2026-12-08.

## 1. Contraintes techniques (vérifiées dans le code)

- Joueur : **14×22 px logiques** (`Donnees.pw/ph`), écran 960×540 →
  ~28×44 px à l'écran 1080p. Le sprite doit donc rester LISIBLE en
  petite taille : silhouette forte, peu de détails fins.
- Style imposé (barre de qualité §1 du brief) : **2D peint AAA**
  (Nine Sols / Hollow Knight / Ori), contour sombre net, lumière
  HAUTE-DROITE, palette dérivée du thème aube.
  **Pixel art type Celeste REJETÉ. Grain photographic REJETÉ.**
- Poses nécessaires : `idle`, `run` (4-6 images), `jump`, `fall`,
  `dash`, `hurt`, `land` (+ option écharpe animée séparément).
- Skins à prévoir : `alpiniste` (défaut) puis `dore` (récompense).
- Pipeline prévu (validé par le projet, hors-ligne) :
  ComfyUI (512×512, fond uni) → détourage (rembg / nœud Background
  Removal) → script Pillow de réduction + assemblage de sprite sheet
  (même pattern que `tools/generer_*.py`) → `assets/sprites/joueur_*.png`
  → AnimationPlayer / SpriteFrames côté Godot.

## 2. CHOIX À FAIRE PAR L'UTILISATEUR (avant production)

Le personnage de l'histoire est **Jacques**, grimpeur (conte du haricot
géant portés dans le jeu). Propositions — cocher/choisir une option par
ligne, ou décrire autrement :

### 2.1 Profil
- [ ] A — **Jacques jeune grimpeur** (~15 ans, débrouillard, recommandé)
- [ ] B — Grimpeur expérimenté (barbe, corpulence atlétique)
- [ ] C — Personnage androgyne/espiègle (style Hollow Knight sans visage)

### 2.2 Silhouette / proportions
- [ ] A — Tête corpulente ratio 1:2, membres fins (lisible en 28 px,
      style Ori/Hollow Knight — recommandé)
- [ ] B — Ratio réaliste 1:5, petit et nerveux (style Celeste REJETÉ
      en pixel mais proportion OK en peinture)

### 2.3 Vêtements (palette aube : verts profonds + liseré chaud)
- [ ] A — Salopette d'alpiniste bleu-vert, t-shirt ocre, baudrier +
      mousquetons, petite besace (recommandé : « alpiniste »)
- [ ] B — Cape courte vert mousse + hood, pants sombres, ceinture de cordes
- [ ] C — Tenue légère : débardeur, joggers, chaussons d'escalade,
      magnésium aux mains

### 2.4 Accessoire signature (animé en second — l'écharpe)
- [ ] A — **Écharpe rouge-orangée** au vent (fort move de lisibilité,
      recommandée : contraste chaud sur fonds froids)
- [ ] B — Sac à magnésie rebondi + corde enroulée sur le dos
- [ ] C — Casque d'escalade + headband

### 2.5 Cheveux / tête
- [ ] A — Cheveux châtains en bataille
- [ ] B — Casque + mèche
- [ ] C — Capuche (visage dans l'ombre, yeux lumineux — style HK)

### 2.6 Peau / teintes
- [ ] A — Teint clair, cheveux châtains (classique)
- [ ] B — Teint mat (peau métissée), noir/blue-black
- [ ] C — Autre (préciser)

**Une fois les choix faits** : remplir les placeholders du §3 et lancer
la production (ou demander à l'agent de le faire).

## 3. Prompts ComfyUI (placeholders = choix §2)

### 3.1 Prompt de BASE (portrait de référence — à valider d'abord)
Générer 4-6 variantes, choisir LA référence, figer la graine.

```
2D game character reference sheet, [PROFIL §2.1], [SILHOUETTE §2.2],
wearing [VÊTEMENTS §2.3], [ACCESSOIRE §2.4], [CHEVEUX §2.5], [TEINT §2.6],
strict side view facing right, neutral standing pose, full body,
hand-painted illustration, clean dark outline, soft top-right rim light,
muted dawn palette (deep greens, warm amber highlights), readable
silhouette at small size, plain flat light-gray background,
no text, no watermark, no scenery
```

### 3.2 Suffixe de style (IDENTIQUE dans chaque prompt — anti-dérive)
```
, hand-painted 2D game art, clean dark outline, soft top-right rim
light, dawn palette, plain flat light-gray background, side view
facing right, consistent character design, no text
```

### 3.3 Négatif (IDENTIQUE partout)
```
photo, photorealistic, 3D render, pixel art, grain, noise, texture
paper, background, scenery, floor, shadow on ground, text, watermark,
multiple characters, extra limbs, deformed hands, blurry
```

### 3.4 Prompts de POSE (via img2img depuis la référence, strength 0.55 ;
0.35 pour les variantes subtiles, 0.65 pour hurt)
- `idle` : `standing relaxed idle pose, weight on both feet, [BASE]`
- `run` (×4-6) : `running cycle frame N, [contact / passing / push-off],
  legs mid-stride, leaning forward, [BASE]`
- `jump` : `jumping pose, knees tucked, arms raised, ascending, [BASE]`
- `fall` : `falling pose, limbs loose, hair and scarf lifted up, [BASE]`
- `dash` : `horizontal dash pose, body stretched forward, motion lines,
  dynamic, [BASE]`
- `hurt` : `hurt recoil pose, head thrown back, arms flailing, [BASE]`
- `land` : `landing crouch pose, compressed body, dust-ready stance, [BASE]`

### 3.5 Paramètres recommandés (issues des recherches 2026)
- Même checkpoint pour TOUTES les générations (ne pas mélanger).
- Guidance fixe (~6-7), négatif identique, décrire le personnage
  mot pour mot pareil — seule la pose change.
- Graines consécutives par pose (batch de 4, on garde la meilleure).
- Générer en 512×512 puis réduire (netteté + lissage des frames).
- Personnage à ~70 % de la hauteur de la cellule, baseline des pieds
  ALIGNÉE (sinon flicker en jeu).
- Cellule suggérée : 96×96 (joueur ~67 px de haut → lisible à l'écran).

## 4. Vérification avant intégration
1. Silhouette lisible en 28×44 px (zoom 100 % sur fond du jeu réel).
2. Hauteur constante d'une frame à l'autre (pas de flicker).
3. Boucle run : frame N → frame 1 sans « pop ».
4. Contour sombre + liseré haut-droite cohérents avec le reste de la DA.
5. Capture Godot `--niveau=eveil --demo` pour valider en mouvement.