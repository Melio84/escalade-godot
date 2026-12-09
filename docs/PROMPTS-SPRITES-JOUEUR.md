# PROMPTS — Sprites du joueur animés (lot 1 des manques §6)

> ✅ CHOIX VALIDÉS PAR L'UTILISATEUR le 2026-12-08 : **A B B A A A**
> (profil A, silhouette B, vêtements B, accessoire A, cheveux A, teinte A).
> Production lancée — voir §3.1 pour le prompt de base figé.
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
- [X] A — **Jacques jeune grimpeur** (~15 ans, débrouillard, recommandé) ✅ CHOISI
- [ ] B — Grimpeur expérimenté (barbe, corpulence atlétique)
- [ ] C — Personnage androgyne/espiègle (style Hollow Knight sans visage)

### 2.2 Silhouette / proportions
- [ ] A — Tête corpulente ratio 1:2, membres fins (lisible en 28 px,
      style Ori/Hollow Knight — recommandé)
- [X] B — Ratio réaliste 1:5, petit et nerveux (style Celeste REJETÉ
      en pixel mais proportion OK en peinture) ✅ CHOISI

### 2.3 Vêtements (palette aube : verts profonds + liseré chaud)
- [ ] A — Salopette d'alpiniste bleu-vert, t-shirt ocre, baudrier +
      mousquetons, petite besace (recommandé : « alpiniste »)
- [X] B — Cape courte vert mousse + hood, pants sombres, ceinture de cordes ✅ CHOISI
- [ ] C — Tenue légère : débardeur, joggers, chaussons d'escalade,
      magnésium aux mains

### 2.4 Accessoire signature (animé en second — l'écharpe)
- [X] A — **Écharpe rouge-orangée** au vent (fort move de lisibilité,
      recommandée : contraste chaud sur fonds froids) ✅ CHOISI
- [ ] B — Sac à magnésie rebondi + corde enroulée sur le dos
- [ ] C — Casque d'escalade + headband

### 2.5 Cheveux / tête
- [X] A — Cheveux châtains en bataille ✅ CHOISI
- [ ] B — Casque + mèche
- [ ] C — Capuche (visage dans l'ombre, yeux lumineux — style HK)

### 2.6 Peau / teintes
- [X] A — Teint clair, cheveux châtains (classique) ✅ CHOISI
- [ ] B — Teint mat (peau métissée), noir/blue-black
- [ ] C — Autre (préciser)

**Une fois les choix faits** : remplir les placeholders du §3 et lancer
la production (ou demander à l'agent de le faire).

## 3. Prompts ComfyUI (placeholders = choix §2)

### 3.1 Prompt de BASE (portrait de référence — à valider d'abord)
Générer 4-6 variantes, choisir LA référence, figer la graine.

Prompt de base FIGÉ (choix A/B/B/A/A/A du 2026-12-08) :

```
2D game character reference sheet, young Jacques, 15-year-old boy climber,
slight and wiry build, realistic 1:5 head-to-body ratio, small and nimble,
wearing a short moss-green cape with hood, dark trousers, coiled climbing
rope at the belt, flowing red-orange scarf in the wind, messy chestnut
brown hair, fair skin,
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

## 3 bis. PIPELINE COMFYUI VALIDÉ (testé 2026-12-08, port API 8188)

Workflow exact qui FONCTIONNE (validé sur Jacques, capture
`captures/jacques_refs/ref_A_seed42001.png`) — à réutiliser tel quel
via l'API `POST /prompt` (driver : `comfy_jacques.py` dans le scratchpad,
copier dans `tools/` si durable) :

| Nœud | Réglages |
|---|---|
| UNETLoader | `chatrlabs_qwen_image21_step90000_bf16.safetensors`, dtype `default` |
| CLIPLoader | `qwen3vl_8b_int8_convrot.safetensors`, type `qwen_image`, device `default` |
| ModelSamplingAuraFlow | shift **3.0**, sampling `flow` |
| CLIPTextEncode ×2 | prompt / négatif classiques (§3.1, §3.3) |
| EmptySD3LatentImage | 1024×1024, lot 1 |
| KSampler | seed fixée, **30 steps, cfg 2.6, dpmpp_2m, simple, denoise 1.0** |
| VAELoader | `qwen_image_2.1_vae_bf16.safetensors` |
| VAEDecode → SaveImage | préfixe de sortie |

⚠️ LEÇONS (ne pas re-découvrir) :
- `qwen_image_2.1_int8_convrot` + `qwen3.5_9b_..._pe_t2i` + `EmptySD3LatentImage`
  → BRUIT PUR (le modèle `QwenImage21` attend 64 canaux latents + nœud
  `TextEncodeQwenImage21`, pipeline différent ; le graphe de l'utilisateur
  avec chatrlabs+qwen3vl_8b+EmptySD3 est CEUI QUI MARCHE pour le T2I).
- Le temps de génération ≈ 1-2 min/image (RTX 5080, 1024², 30 steps).
- Poser la graine à `fixed` par référence puis réutiliser pour l'img2img.
- API : `GET /history/<id>` pour le statut, `GET /view?filename=...&type=output`
  pour télécharger. Le serveur tourne dans « ComfyUI Desktop » (le backend
  n'écoute que quand l'app est lancée et le serveur démarré).

### État de la production (2026-12-08, suite)
- ✅ **RÉFÉRENCE OFFICIELLE FIGÉE** : `jacques_test_00001_.png`
  (= `captures/jacques_refs/ref_A_seed42001.png`, seed 42001, copie aussi dans
  `ComfyUI-Shared/input/jacques_ref.png`). Les variantes B/C/D ont été
  supprimées sur demande utilisateur.
- ⚠️ LEÇON img2img (tentatives de l'agent, toutes supprimées) :
  - denoise 0.35-0.55 → l'identité est tenue MAIS la pose ne change pas
    (le modèle reste debout comme la référence).
  - denoise 0.80-0.85 → la pose change VRAIMENT (jump/run lisibles) mais
    l'identité dérive (cheveux plus clairs, vêtements modifiés, style
    croquis). 0.70 = compromis insuffisant des deux côtés.
  - CONCLUSION : l'img2img naïf (VAEEncode + KSampler denoise) n'est pas
    concluant pour des sprites multi-poses cohérents.
- ✅ **L'UTILISATEUR A GÉNÉRÉ LES POSES LUI-MÊME** (son setup img2img,
  2026-12-08/09, dans `ComfyUI-Shared/output/`) — voir §3 ter pour l'évaluation.
- Les poses attendues restent : idle, run ×4-6, jump, fall, dash, hurt, land.
  - ⏳ **dash** : l'utilisateur le refait (« la génération s'est transformée
    en run ») — ne PAS en générer un.
  - ⚠️ **falling** : dérive de style constatée → régénération proposée.

## 3 ter. ÉVALUATION DES POSES UTILISATEUR + PIPELINE DÉTOURAGE (2026-12-09)

### Évaluation des générations (poses utilisateur, 2048² sauf idle 1024²)
| Pose | Fichier | Verdict |
|---|---|---|
| idle | `jacques_idle test_00001_.png` | ✅ Parfait (= référence officielle, palette plus terne que les autres poses — attention au détourage) |
| run ×5 | `run jacques*.png` | ✅ Identité très cohérente sur les 5 frames, poses lisibles et variées. Ordre dans les fichiers ≠ cycle parfait → boucle à ajuster |
| walk | `walk jacques.png` | ✅ Bon |
| jump | `jump jacques.png` | ✅ Excellent (airborne, jambes repliées, bras levés) |
| land | `land jacques.png` | ✅ Excellent (accroupi + poussière peinte à retirer) |
| hurt | `hurt jacques.png` | ✅ Bon (style légèrement plus manga, identité acceptable) |
| falling | `falling jacques.png` | ⚠️ **DÉRIVE DE STYLE** : écharpe rouge vif (au lieu rouge-orangée), cheveux plus pointus, visage plus jeune/manga → **à régénérer** |
| dash | — | ⏳ L'utilisateur le refait |

### Pipeline de détourage LOCAL (outil : `tools/detourage_jacques.py`)
Fond gris clair + ombre peinte + halo de soleil → RGBA propre, 100 % local
(Pillow + numpy + scipy, Python système 3.12 ; PAS le sandbox `run_python`).
Règles validées par itérations (2026-12-09) :
1. Fond = `(S<0.14 & V>0.50)` en composantes connexes : reliées au bord OU
   >1500 px supprimées (fond, ombres, vides fermés entre les membres).
2. Cœur d'ombre intermédiaire sous les pieds : `(chroma<0.11 & 0.35<V<0.84)`,
   uniquement dans le bas 20 % du bbox perso (protège les pantalons délavés).
3. Cœur d'ombre foncé : `(chroma<0.12 & 0.15<V<0.55)`, bas 15 % du bbox
   (le pantalon est à V<0.15, l'ombre à V≈0.27 — la discrimination marche).
4. Halo de soleil : `(S<0.26 & V>0.85)` relié au coin haut-droit (seuils
   serrés obligés : l'idle a une palette terne, un halo « large » aspirait la tête).
   + passe « filaments » : composantes claires isolées (V moy >0.68) dans la
   région x>58 %, y<42 % supprimées.
5. Poussière peinte (land) : `(S<0.55 & chroma<0.22 & V>0.35)`, bas 40 % de l'image.
6. Bilan : petits composants opaques isolés (<2500 px, sauf le principal)
   supprimés + petits trous internes (<2000 px) rebouchés.
7. Normalisation : hauteur 66 px debout (facteurs 0.80/0.72 pour jump/land/
   falling), pieds sur la baseline y=90, cellules 96×96, centrage horizontal.

Pièges vérifiés à ne pas re-casser :
- Le chroma absolu (max−min) est plus fiable que la saturation HSV pour les
  pixels sombres (l'ombre et le pantalon se discriminent mieux au chroma).
- Bug d'off-by-one déjà commis : les labels `ndimage.label` sont 1-indexés —
  `tailles[i-1]` ↔ label `i`, pas `tailles[i]` ↔ label `i`.
- L'idle (1024², palette terne) casse les seuils « larges » : toujours
  vérifier l'idle EN PREMIER quand on modifie les seuils.

### Produits (2026-12-09)
- `assets/sprites/source/poses/*.png` — 11 poses détourées normalisées (96×96).
- `assets/sprites/joueur_{idle,run,walk,jump,land,hurt,falling}.png` — sheets
  (run = 5 frames).
- Aperçus hors-repo : `captures/jacques_pipeline/apercu_poses.png`,
  `apercu_run.gif`, `zoom_land.png`.

### Restant pour lot 1
- [ ] Régénération `falling` (dérive de style) par l'utilisateur.
- [ ] Régénération `dash` par l'utilisateur.
- [ ] Ordre optimal du cycle run (la boucle « pop » entre frame 5 → 1).
- [x] Intégration Godot (SpriteFrames + AnimationPlayer) + captures en jeu
  (2026-12-09 — voir §3 quater).
- [ ] Crossfades / interpolation légère pour la fluidité (recommandation
  « rig skeletal + secondaire procédurale » donnée à l'utilisateur 2026-12-09).

### §3 quater. INTÉGRATION GODOT (2026-12-09)
- `scripts/joueur.gd` : mode sprite par défaut (`rendu_sprites := true`).
  `AnimatedSprite2D` « SpriteJacques » avec `SpriteFrames` construites en
  code (AtlasTexture sur cellules 96×96) + `AnimationPlayer` « AnimJoueur »
  avec un one-shot « degats » (flash modulate blanc→rouge à la mort).
- Machine à états (`_animation_courante`) : mort→`hurt`, atterrissage→
  `land` (one-shot 0,16 s), dash→`dash` (repli `jump` si le sheet est
  absent), air→`jump`/`fall`, sol avec |vx|>30→`run`, sinon `idle`.
  `flip_h` selon le regard. Transform identique au corps procédural :
  ancre aux pieds + inclinaison + squash/stretch, échelle 66 px sprite →
  22 px logiques (`HAUTEUR_PERSO`).
- Ancre pieds : baseline y=90 → `offset = (0, 48−90)`. LEÇON : il n'existe
  PAS de propriété `sprite_center` sur AnimatedSprite2D en Godot 4.7
  (utiliser `offset` + `centered`).
- Repli procédural conservé (`rendu_sprites = false`) ; effets communs aux
  deux modes extraits dans `_dessiner_effets()` (traînées de dash, halo
  « dash prêt »). Sheets absents au démarrage → repli automatique.
- ⚠️ LEÇON pipeline : un PNG ajouté hors Godot doit être importé avant le
  premier lancement : `godot --headless --path . --import` (sinon
  `ResourceLoader.exists` = false → repli procédural silencieux).
- Captures en jeu (`captures/`, gitignoré) validées : idle debout,
  cycle de course, saut, chute — DA, ancre et échelle conformes.
  `land`/`hurt` câblés ; `dash` en attente de la régénération utilisateur.
- **Fluidité (2026-12-09, séance 2)** : cycle run doublé à 10 frames —
  `assets/sprites/joueur_run10.png` produit en local (`tools/inbetweens_run.py`,
  optical flow Farneback), midpoint 5→1 inclus pour lisser le « pop » de
  boucle. Godot priorise ce sheet automatiquement (10 frames @ 20 fps,
  même boucle de 0,5 s), repli 5 frames @ 10 fps sinon. Comparatif côte à
  côte : `captures/_comparaison_fluidite.gif`.
- **Ghost « 4 jambes » corrigé (séance 2, feedback utilisateur)** : deux
  causes, deux correctifs dans `tools/inbetweens_run.py` :
  1. ordre des poses sources ≠ cycle réel → `ordre_optimal()` (force brute
     12 cycles, distance = flux moyen) reorder en [1, 3, 4, 2, 5] ;
  2. midpoint en moyenne bidirectionnelle = union des silhouettes → deux
     paires de jambes aux croisements de membres. Remplacé par un warp
     UNIDIRECTIONNEL de A à mi-décalage (silhouette unique, déformation
     subtile grâce à (1)). Validé au zoom 2× et en jeu.
- **Verdict rig skeletal 2D** : à la taille de Jacques (22 px logiques,
  ~44 px en 1080p), un rig posé sur un **composite peint** (aucune couche
  séparée) ne ferait que déformer l’art peint sans corriger le pop entre
  frames — les in-betweenings apportent ~90 % du gain de fluidité pour
  zéro coût d’art. Un vrai rig exige de découper Jacques en couches
  (tête / torse / bras ×2 / jambes ×2 / écharpe) : à envisager lot 2+
  seulement si la fluidité reste insuffisante après in-betweenings.
- LEÇONS OpenCV 5 : Farneback refuse le float32 (gris 8 bit obligatoire)
  et levels 5 / winsize 25 déclenchent un assert interne sur du 96×96 →
  paramètres retenus (0.5, 4, 21, 4, 7, 1.2, 0).

## 4. Vérification avant intégration
1. Silhouette lisible en 28×44 px (zoom 100 % sur fond du jeu réel).
2. Hauteur constante d'une frame à l'autre (pas de flicker).
3. Boucle run : frame N → frame 1 sans « pop ».
4. Contour sombre + liseré haut-droite cohérents avec le reste de la DA.
5. Capture Godot `--niveau=eveil --demo` pour valider en mouvement.