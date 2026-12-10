# PLAN DE PRODUCTION — Mission DA « rendu & animation » (réf. méthode Retold)

> Document de pilotage créé le 2026-12-10 (nuit, session non supervisée).
> Contexte : `docs/PROMPT-DA-2026-RENDU.md` (§2 prompt v2, §6 déroulé),
> `docs/FEUILLE-DE-ROUTE-2026.md` (pièges + journal),
> `docs/PROMPT-REFONTE-2026.md` §1 (DA à conserver).
> Contraintes permanentes : univers dark/magic/humour, palette et niveaux
> de détails INTOUCHÉS ; gameplay/contrôles/physique INTOUCHÉS ; projet
> 100 % local (aucun remote, aucun asset externe) ; CommfyUI = l'utilisateur
> lance le serveur avec ses réglages ; Krita = retouche ; Sculta = volumes
> 2.5D.

---

## 1. Décisions utilisateur actées (2026-12-10, réponses au §6)

1. **Scène de référence = niveau I « éveil »** (thème aube). On continue
   dans la palette graphique actuelle. Objectif : rendu « triple A »,
   ultra détaillé, propre, agréable à regarder, optimisé et fluide
   (références de niveau : Celeste / Nine Sols / Hollow Knight côté 2D peint).
2. **Sprites joueur** : les poses Jacques existantes sont réutilisables.
   - « jacques_idle test » = **ancre de style** (celui de base, jugé bon).
   - `jump` et les `run` = les moins jolis ; les runs se ressemblent trop
     (positions bras/jambes trop proches) → à régénérer différenciés.
   - Question posée par l'utilisateur : « générer 4 images pour un rendu
     3D pour garder la cohérence d'animation ? » → **décision de l'agent
     (§3 ci-dessous) : NON pour le chemin 2D principal**, oui comme
     référence de volumes optionnelle via Sculta.
3. **HD** : oui, on passe en HD, « on réajustera ce qu'il faut ».
   → Analyse technique §2 : le framebuffer est déjà natif 1080p ; le HD
   réel = assets raster au double. Fait ce soir pour les sprites joueur.
4. **Rythme** : moins d'allers-retours, MAIS règle d'arrêt absolue :
   si une génération produit du bruit, une image en boucle ou une dérive,
   S'ARRÊTER, documenter, ne pas enchaîner les erreurs. (L'utilisateur
   dormait — pas de supervision possible.)
5. **Commits** : docs commitées (fait : `5893a59`) ; commit dès que
   nécessaire, repo strictement local (vérifié : aucun remote).

---

## 2. Analyse HD (faite et tranchée le 2026-12-10)

- Le projet renderait déjà en **1080p natif** : viewport logique 960×540,
  fenêtre override 1920×1080, stretch `canvas_items` → le framebuffer est
  1920×1080 ; vecteurs, textes et shaders sont dessinés à cette密度.
  Test : `window/size/viewport_scale=2.0` → **aucun effet** (capture
  toujours 1920×1080 ; paramètre écrasé par `window_*_override`). Paramètre
  retiré, conclusion consignée dans l'en-tête de `project.godot`.
- Le « passe en HD » réel = **régénérer les assets raster au double** :
  | Asset | Actuel | HD cible | Méthode |
  |---|---|---|---|
  | Sheets joueur (`joueur_*.png`) | cellules 96×96 | cellules 192×192 | ✅ FAIT ce soir (`detourage_jacques.py --hd` + `inbetweens_run.py --cell=192`) |
  | Reliefs aube (`relief_loin/milieu/proche.png`) | 2400×540 | 4800×1080 | `generer_relief_aube.py` ×2 (matière tuile à repaint 4096 d'abord, sinon strates molles) |
  | Ciel aube (`aube_ciel.png`) | 1024×576 | 2048×1080+ | ComfyUI (repaint même prompt, résolution ×2) |
  | Tuile roche (`tuile_roche_falaise/massif`) | 2048×1149 | 4096×2300 | ComfyUI (repaint) |
  | Haricot sélection (`haricot_selection.png`) | 1920×1080 | 3840×2160 | `generer_haricot_selection.py` ×2 (canvas déjà ×4 suréchantillonné) |
  | Branches premier plan (`aube_branche.png`) | 955×677 | ~1920×1080 | ComfyUI ou détourage du raw 1024×1024 |
- Intégration joueur (FAITE) : `joueur.gd` détecte `joueur_idle_hd.png` →
  cellules 192, hauteur 132, baseline 180, échelle `ph/132` → **taille
  logique et ancrage identiques**, seule la densité double. Sheets 96
  conservés = repli automatique. Vérifié : seul le warning attendu
  `joueur_dash_hd.png` (sheet dash jamais régénéré) ; diff pixel avant/après
  localisé EXCLUSIVEMENT à la zone joueur (x≈120, y≈600 physique) — aucun
  effet de bord. Captures : `r_hd_avant.png` vs `r_hd_zoom2.png`,
  comparaison `r_hd_comparaison_joueur.png`.
- ⚠️ OBSERVATION (lisibilité, à traiter au lot « éclairage ») : dans le
  niveau Éveil, le joueur est très sombre sur mur rocheux sombre-chaud ;
  silhouette quasi illisible sur capture. C'est exactement le point §2 du
  prompt DA (« lisibilité NON NÉGOCIABLE », rim light, contraste de
  valeurs). À traiter quand on fera le lot éclairage — PAS ce soir.

---

## 3. Technique d'animation — décision motivée (question 2 de l'utilisateur)

**Choix retenu : hybride squelette 2D (Skeleton2D + AnimationPlayer) avec
poses clés issues des images peintes ComfyUI — PAS de poses « rendues 3D »
pour le chemin 2D principal.**

Pourquoi pas les « 4 images rendues 3D » :
1. **Dérive de style déjà prouvée** : la pose `falling` générée en 3D-render
   a dérivé (jugée « en dérive de style » le 2026-12-09). Un set 3D-render
   complet amplifierait le problème : le joueur devviendrait « CG » au-dessus
   de décors PEINTS — rupture avec la DA Nine Sols / Hollow Knight / aube
   peinte à conserver (§1 PROMPT-REFONTE).
2. **Cohérence d'animation** : elle s'obtient par (a) ancre de style
   (idle validé) + img2img/référence dans ComfyUI, (b) rig Skeleton2D qui
   déforme UN dessin peint (les membres bougent ensemble), (c) secondaire
   additif (écharpe verlet — déjà recommandé Dead Cells le 2026-12-09).
   Le rig est plus fiable que 4 images 3D pour la cohérence, parce que
   l'artiste contrôle la déformation, pas un rendu.
3. **Où la 3D sert quand même** : Sculta pour des **volumes de référence**
   (bloques-out de poses, perspective) aidant à poser les images ComfyUI —
   méthode du pipeline Retold (sculpture → rig) transposée en 2.5D peint.
   Et le projet garde son experiment parallèle `Niveau3D` (PROMPT-PORTAGE-25D)
   qui, lui, est full 3D — chemin séparé, non prioritaire.

**Plan d'animation cible (niveau de référence Éveil)** :
- Skeleton2D + os : racine, buste, tête, bras L/R (2 os), jambes L/R (2 os),
  écharpe (3 segments verlet/additif), cheveux (1-2 segments).
- Clips AnimationPlayer par état : idle (respiration + clignement + écharpe),
  run (cycle 8 poses différenciées), jump (anticipation/extension/récup),
  fall, land (squash géré par la physique existante), dash, hurt.
- Transitions avec poses de récupération ; 60 FPS ; game feel conservé
  (coyote time, jump buffer — code physique NON TOUCHÉ).
- Les poses run/jump/dash/falling sont à REGENERER demain via ComfyUI
  (prompts §5) avec l'idle en image de référence.

---

## 4. Fait ce soir (2026-12-10, non supervisé — tout vérifié par captures)

1. ✅ Commit docs (`5893a59`) : PROMPT-DA-2026-RENDU.md, PROMPT-PORTAGE-25D.md,
   FEUILLE-DE-ROUTE, .gitignore, 3 .uid Godot. Repo vérifié SANS remote.
2. ✅ Test `viewport_scale=2.0` → sans effet, retiré ; conclusion HD consignée
   dans `project.godot` (en-tête).
3. ✅ `tools/detourage_jacques.py --hd` : mode HD paramétré (cellule 192,
   hauteur 132, baseline 180, seuils de surface ×4, érosion/flou ×2, sorties
   `_hd` — les sheets 96 sont intacts). 11 poses régénérées depuis les raws
   ComfyUI-Shared/output (tous présents) + `joueur_run10_hd.png` (in-betweenings
   optical flow, ordre cycluel [1,3,4,2,5] identique).
4. ✅ `tools/inbetweens_run.py` paramétré (`--src/--dst/--cell`).
5. ✅ `scripts/joueur.gd` : détection auto des sheets HD (même taille
   logique, densité ×2, repli 96 conservé).
6. ✅ Vérification : `--headless --import` sans erreur ; capture Éveil sans
   erreur (seul warning = dash_hd absent, attendu) ; diff pixel avant/après
   = zone joueur uniquement. Aperçus : `captures/jacques_pipeline/
   apercu_poses_hd.png`, `apercu_run_hd.gif` ; captures comparatives
   `r_hd_avant.png` / `r_hd_zoom2.png` / `r_hd_comparaison_joueur.png`.
7. ⛔ NON FAIT volontairement (règle d'arrêt / attente ComfyUI) : aucune
   génération d'image ; reliefs/ciel/tuiles/haricot HD en attente du
   repaint ComfyUI (§5) ; aucune modification gameplay.

---

## 5. Prompts ComfyUI prêts (à exécuter demain, serveur lancé par l'utilisateur)

Règles transverses (rappel §8 PROMPT-REFONTE + DA v2) : palette aube
existante (noirs bleutés → prune → or), lumière unique HAUTE-DROITE,
peinture douce (pas de grain photographic, pas de pixel art), univers
original dark/magic/humour, AUCUN élément reconnaissable d'une œuvre
existante. Négatif standard : voir `prompts-da.md` §3 (workspace) —
photorealistic, 3D render, excessive bloom, copied characters, etc.

### 5.1 Poses joueur (ancre : « jacques_idle test », img2img / référence)
Objectif : casser la similitude des runs (bras/jambes trop proches) et
refaire jump/dash/falling. Générer chaque pose SÉPARÉMENT avec l'idle en
image de référence (force de style), fond gris clair dégradé + ombre au
sol peinte (format du pipeline détourage existant).

- **Run A — contact** : « Jacques (petit grimpeur écharpe orange, cape
  verte, peinture douce aube), course pleine vitesse, JAMBES EN GRAND
  ÉCART (jambe avant tendue en avant, jambe arrière tendue en arrière),
  BRAS opposés (bras avant en arrière, bras arrière en avant), buste
  penché en avant, écharpe et cape au vent vers l'arrière, pied avant
  frappant le sol, silhouette très lisible, profil côté droit, fond gris
  clair dégradé, ombre au sol »
- **Run B — sustentation (pass)** : « même personnage, phase de course où
  UNE jambe est fléchie sous le corps (genou haut), l'autre tendue, bras
  quasi verticaux et rapprochés du buste, écharpe ondulée, silhouette
  condensée verticalement »
- **Run C — descente (down)** : « même personnage, jambe avant fléchie
  amortissant (talon proche du sol), buste au-dessus de la jambe, bras
  en balancier médian »
- **Run D — poussée** : « même personnage, jambe arrière en extension
  complète (orteils), jambe avant remontée genou haut, buste incliné,
  écharpe retombante »
- **Run E — réception opposée** : miroir de A (jambes/bras inversés) pour
  fermer le cycle sans « pop ».
- **Jump v2** : « même personnage, SAUT dynam : genou avant monté haut,
  autre jambe repliée, bras un vers le haut un vers l'arrière, écharpe
  fouettée vers le bas, expression déterminée (humour dark : sourcils
  froncés), silhouette en diagonale »
- **Dash** : « même personnage, DASH directionnel : corps étiré dans
  l'axe, jambe avant tendue, bras plaqués, écharpe et cape en ligne
  droite derrière, traînée de vent peinte, extrême lisibilité »
- **Falling v2** (reprendre le style idle, pas le drift 3D) : « même
  personnage, CHUTE libre : bras en augmentation au-dessus de la tête
  (cailles ouvertes), jambes fléchies désordonnées, écharpe montante
  au-dessus de la tête, cape gonflée par le vent ascendant, humour :
  yeux écarquillés »

### 5.2 Décors Éveil HD (après validation des poses)
- **Tuile roche 4096** : « paroi rocheuse stratifiée peinte à la main,
  strates horizontales chaudes (Brun, ocre, prune), lumière haute-droite,
  fissures détaillées, mousse sombre par places, texture riche mais
  neutre (tileable), peinture douce sans grain photographic, palette
  aube sombre, original »
- **Ciel aube 2048×1080** : « ciel d'aube peint, dégradé vertical noir
  bleuté → prune → or pâle à l'horizon, voile de brume dorée, soleil bas
  à droite avec halo, quelques nuages filants sombres, peinture douce,
  atmospheric, original, pas de photo »
- **Créatures ambiantes (faune vivante, méthode Retold)** : « petite
  créature ombreuse de l'ombre dark/fantasy, silhouette simple arrondie
  avec deux yeux cyan lumineux, pattes courtes, humoristique et pas
  effrayante, peinture douce, fond transparent ou gris clair, variante
  : lucioles et spores dorées » (×2-3 variantes, pour peupler l'arrière-plan)
- **Branche premier plan 2K** : « silhouette de branche tordue avec
  feuilles pointues sombres, contour peint, fond noir pour détourage,
  palette aube, original »

### 5.3 Protocole de génération (règle d'arrêt utilisateur)
1. Une série à la fois (poses d'abord, décors ensuite).
2. Vérifier chaque sortie AVANT la suivante (bruit ? dérive de style par
   rapport à l'idle ? image en boucle/identique ?).
3. En cas de défaut : S'ARRITER, noter le prompt + la sortie dans le
   journal, demander à l'utilisateur — ne pas enchaîner les régénérations.
4. Poses validées → `python tools/detourage_jacques.py --hd` (recadrage
   192) → `inbetweens_run.py --cell=192` → capture Godot → validation.

---

## 6. Prochaines étapes (ordre proposé, validation utilisateur entre lots)

1. **Lot demain-matin** : poses joueur ComfyUI (§5.1) → détourage HD →
   capture Éveil (idle/run/jump) → validation utilisateur.
2. **Lot rig** : Skeleton2D + clips expressifs (idle/run/jump/fall/land/
   dash/hurt) + écharpe additive → capture + mp4 FFmpeg → validation.
3. **Lot décor Éveil HD** : tuile 4096 + ciel 2048 + reliefs 4800×1080
   (regenerator ×2) → capture → validation.
4. **Lot monde vivant** : créatures ambiantes, particules (spores,
   lucioles — existantes à densifier), végétation animée, rim light
   joueur (lisibilité §2) → captures → validation.
5. **Lot micro-révélations caméra** (landmarks en profondeur, sans
   couper le gameplay) → captures → validation.
6. Puis généralisation aux autres thèmes (palette par ambiance de
   `data/niveaux.json`), jamais sans accord explicite.

Rappels pièges techniques (FEUILLE-DE-ROUTE) : `preload` plutôt que
`class_name` ; captures `--capture` + `--headless --import` ; sandbox
Python = Pillow seulement (numpy/scipy/cv2 OK sur l'hôte) ; crêtes des
reliefs au-dessus du mur de falaise (≈38-42 % de l'écran) ; id niveau
« evroulement » (typo des données, ne pas corriger).