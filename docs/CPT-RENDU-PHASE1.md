# Compte-rendu — Phase 1, slice verticale « L'Éveil » (Godot 4.7.2)

Date : 2026-12-07 — Projet : `escalade-godot/` (le projet web reste la source
de vérité, non modifié ; seule l'extension prévue `tools/exporter_niveaux.js`
a été ajoutée côté web).

## 1. Bug critique corrigé : le monde invisible

**Symptôme** : ciel, HUD et reliefs s'affichaient, mais plateformes et joueur
n'apparaissaient pas (captures `captures/v1c.png`).

**Diagnostic** : `cam_x`/`cam_y` étaient calculés comme le **coin haut-gauche**
de la vue (fidèle au web, qui translate le canvas), mais assignés directement à
`Camera2D.position`, qui est le **centre** de la vue. La fenêtre visible était
décalée de 480×270 vers le haut — au-dessus du plan de jeu. Même confusion de
repère dans `fond.gd` pour les crêtes de parallaxe (la brume, elle, utilisait
le bon repère).

**Correctifs** :
- `niveau.gd` : `cam.position = (cam_x, cam_y) + (VW/2, VH/2)` (2 endroits :
  initialisation + boucle).
- `fond.gd` : les crêtes sont repositionnées depuis le coin haut-gauche de la
  vue (`get_screen_center_position() − (VW/2, VH/2)`).

## 2. Itérations DA du plan de jeu (portage de `plateformeLisse`)

| Capture | État |
|---|---|
| `v1d.png` | Premier rendu : plateformes = dalles sombres plates, rendu faible |
| `v1e.png` | Portage fidèle : silhouette ondulée, dégradé, veinage, strates, grain minéral, lumière de bord, mousse + pierres saillantes (mais bandes dures + pierres trop fines) |
| `v1f.png` / `v1g.png` | Dégradé vertical lissé (texture 3 couleurs `TexProc.degrade_3_couleurs`), pierres épaisses intégrées à la paroi |
| `v1_porte.png` | Porte de lumière (ex-drapeau) : arc doré, halo pulsé, motes montantes |
| `v1_checkpoint.png` | Plan de haricots magique + invite « [E] Éveiller le haricot » (touche action, comme demandé — pas F) |

Détails fidèles au web conservés : hachoir déterministe (mêmes graines que
`render.js`), ombre de profondeur sous le bord (AO 30 px), strates
sédimentaires, cailloux, liseré du bord `clairer(bord, 0.3)` à 0.7.

**Demande utilisateur « pierres qui ressortent »** : blocs rocheux
déterministes sur les flancs des massifs (silhouette irrégulière, teinte
reprise du dégradé local de la paroi, arête claire côté soleil levant).
La variante « longue branche fond → premier plan » est couverte par le pack
ComfyUI (`assets_comfy/PROMPTS.md`, couche 4).

## 3. Validation jouabilité (test automatisé `--demo`)

Nouveau mode de test : `godot --path escalade-godot -- --demo
--capture=… --capture-attendre=16`. Le joueur court à droite et saute au bord
des plateformes (sondes de sol), sans aucune entrée humaine.

**Résultat** (`v1_demo_fin.png`) : niveau I traversé de bout en bout —
5 failles de 140 px franchies, 2 montées de 60–70 px, **0 chute**,
2/8 haricots ramassés en cours de route, contact de la porte → voile
coulissant → panneau bilan glissant (« Temps 00:06.5 ★ sous le temps par
00:25.0 »). `etat=fini`.

**Physique** : `phys` du JSON exporté = `PHYS` de `js/core.js` au mot près
(accSol 2200, sautV 565, gravHaut 1300, gravBas 2100, dashV 500…). Hauteur de
saut théorique 565²/(2×1300) ≈ 123 px = repère de `levels.js`. Pas fixe
120 Hz (`physics_ticks_per_second=120`), collision AABB identique à
`bougeAxe()`.

## 4. Outils de capture ajoutés

- `--capture=chemin.png [--capture-attendre=N]` : capture automatisée + sortie.
- `--joueur=x,y` : cadrer la capture ailleurs dans le niveau (porte, checkpoint).
- `--demo` : test de traversée automatisé.
- F12 en jeu : capture dans `user://captures/`.

## 5. Pack ComfyUI préparé

`assets_comfy/PROMPTS.md` : 4 couches séparables du thème « Aube dorée »
(ciel opaque, reliefs lointains 0.12, reliefs moyens 0.26, premier plan
organique branche/paroi 1.3), prompts positifs + négatifs (verbatim §3 de
`docs/prompts-da.md`), réglages SDXL/Flux, graine commune par région,
nommage `aube_<couche>.png`, consignes d'intégration parallaxe Godot.
À exécuter par l'utilisateur ; les PNG iront dans `assets/fonds/aube/`.

## 6. Rappels des contraintes respectées

- Pas de touche F pour le plein écran (F11 par défaut, réattribuable).
- Binds personnalisables (`Entrees`, `user://parametres.json`).
- Drapeau de fin remplacé par la porte de lumière + voile coulissant → bilan.
- Checkpoint = plan de haricots au contact + touche ACTION (E par défaut).
- Projet web intact.

## 7. Boucle DA n°2 — fidélité chromatique au web original

Retour utilisateur : « les couleurs ne sont pas les mêmes que celles d'origine ».
Diagnostic ligne à ligne de `rendu_peinture.js` contre `fond.gd`, puis
**réécriture complète du fond** d'après `renduMondeLisse` :

- ciel : dégradé linéaire 3 stops exacts (0 / 0.55 / 1) au lieu des
  double-smoothstep qui écrasaient l'orange ;
- astre : position fixe écran (VW-150, 92), halos r150 α0.55 + r60 α0.8
  avec le falloff `spriteHalo` du web (0.80 → 0.30 → 0, linéaire), cœur
  r26 à dégradé radial décentré `#fff8e8 → clairer(soleil, 0.25)` ; cas
  lune (thèmes nocturnes) portés aussi ;
- étoiles : 70 étoiles déterministes scintillantes (`hachoir`, alpha
  0.25+0.45·|sin|, halo r5 si r>1.3) — les « motes » bleus inventés
  sont supprimés ;
- brume : 2 bandes horizontales plein écran ciel[1]/ciel[2] α0.12
  (92 px, oscillation lente) entre les reliefs 2 et 3, au lieu des
  3 sprites halo ;
- reliefs : lissage quadratique `tracerLisse` échantillonné, dégradé
  étendu jusqu'à VH (corrigé : le dénominateur compressait le dégradé) ;
- voile atmosphérique ciel[1] α0.10 plein écran entre fond et plan de
  jeu (élément clé de la palette, manquant) ;
- gradation de thème (table GRADATION de `render.js`, « Aube dorée » =
  rgba(255,170,110,0.045)) au-dessus du jeu ;
- lucioles dorées de premier plan (10, layer 3) portées de
  `particulesAvantLisse` ;
- vignette : radial VH·0.42 → VH·0.95 linéaire rgba(2,3,10,0.34),
  aspect corrigé ×1.7778 ;
- plateformes : stop intermédiaire du dégradé à 0.55 comme `gradV()`.

**Validation objective** : le pipeline web (`cielLisse → etoiles → astre
→ reliefs → brume → voile → gradation → vignette`) a été réimplémenté
en Python/PIL à l'identique pour servir de référence pixel à pixel.
Comparaison zone par zone avec la capture Godot (`captures/v2_fond_spawn.png`,
composite `compare_aube.png`) : écarts ≤ 2/255 sur ciel, reliefs 1, halo
solaire — le fond est désormais fidèle au web au pixel près. Les écarts
résiduels sur les zones relief2/relief3 venaient des plateformes (absentes
de la référence), pas du fond.

Captures : `v2_fond_spawn.png`, `v2_fond_milieu.png`, `v2_demo_fin.png`,
`v2_menu_pause.png`.

## 8. UI de réattribution des touches (menu pause)

Le menu pause n'est plus un simple overlay : panneau central avec les 9
actions (Gauche → Plein écran), chaque ligne affichant les touches actives
(libellés lisibles ◀ ▶ ▲ ▼ ESPACE…), clic → « … appuyez sur une touche » →
la prochaine touche pressée est liée (`Entrees.relier_action`, persistance
`user://parametres.json`, conflits retirés des autres actions), Échap
annule sans dépauser. Boutons « Réinitialiser » (binds d'usine) et
« Reprendre ». Hook de capture `--pause` pour valider l'UI en image
(`v2_menu_pause.png`).

## 9. Intégration des fonds ComfyUI (couches « aube »)

Les 4 couches générées par l'utilisateur (Qwen-Image, dossier output
ComfyUI) sont intégrées au thème « aube » du niveau I :

- **Traitement** (PIL, reproductible) : ciel recadré en 16:9 (1024×576,
  soleil à ~45 % de hauteur) ; reliefs et branche détourés du fond noir
  (alpha smoothstep sur la luminance max + unpremultiply sur matte noir)
  et recadrés au contenu. Originaux archivés dans
  `assets/fonds/aube/raw/`, versions traitées : `aube_ciel.png`,
  `aube_relief_loin.png`, `aube_relief_milieu.png`, `aube_branche.png`.
  La branche a d'abord été détourée avec une rampe haute (résultat
  fantôme translucide), puis re-traitée avec rampe basse (lo=5, hi=38)
  pour obtenir la silhouette sombre + liseré chaud voulue.
- **Intégration** (`fond.gd`, mode « image ») : champ optionnel
  `images` dans le thème JSON (`data/niveaux.json`). Ciel plein cadre
  (layer −10), reliefs lointains/moyens ancrés bas écran écrasés
  verticalement (sommets dans la moitié basse, facteurs 0.12 / 0.26 comme
  les reliefs procéduraux), branche en premier plan (layer 2, facteur
  écran 0.42, α 0.92) au-dessus du plan de jeu. Voile atmosphérique,
  lucioles, gradation et vignette conservées. Repli automatique sur le
  rendu procédural si les fichiers manquent (autres thèmes non affectés).
- **Validation** : captures `v3_fond_spawn.png` (composition au spawn :
  soleil droit, montagnes bas écran, branche qui encadre le haut),
  `v3_fond_milieu.png` (parallaxe en course, checkpoint haricot visible),
  `v3_demo_fin.png` (bilan : porte atteinte, 2/8 haricots, 0 chute).

### Correction v4 (retours utilisateur)

Retours : « détourages mal fait, la branche au premier plan obstrue la vue
sans intérêt ». Corrections :

1. **Branche premier plan retirée** du thème (l'asset `aube_branche.png`
   reste en réserve pour l'idée « branche fond → plateformes »).
2. **Détourage des reliefs réécrit** : rampe alpha continue (smoothstep,
   sans seuil dur), densité par gamma (loin 0.75 → voilé atmosphérique,
   milieu 0.50 → dense), flou gaussien 1.2 px sur l'alpha (supprime les
   bords pointillés), légère remontée de luminance (×1.06).
   Captures de validation : `v4_fond_spawn.png`, `v4_fond_milieu.png`.

### Refonte v5 — plateformes « paroi de montagne »

Demande utilisateur : « une paroi de montagne avec des pierres qui
ressortent qui forment des plateformes », cohérente avec le ciel aube
(soleil à droite). Refonte de `_dessiner_plateforme` (`niveau.gd`) :

1. **Palette réchauffée** : corps mélangé vers `lum` en haut, silhouette
   qui s'enfonce vers `prof` assombri en bas (`_tex_grad` à 3 stops).
2. **Pierres saillantes** sur les massifs hauts (blocs rocheux irréguliers
   débordant du flanc, teinte locale + arête éclairée côté soleil).
3. **Blocs posés sur le bord** (pierres qui ressortent), biaisés vers les
   extrémités pour garder le centre jouable lisible.
4. **Fissures verticales** déterministes descendant du bord, **veinage**,
   **grain minéral**.
5. **Éclairage directionnel** : liseré chaud flanc droit (soleil levant),
   ombre froide flanc gauche ; ligne de surface scindée (éteinte gauche,
   vive côté soleil) ; couronne de mousse affinée (6 px).
6. **Strates sédimentaires** en polylignes ondulées (voir correction v6).

Première itération (captures `v5_plateformes_*.png`) : effet de grille /
tuilage visible sur les corps de plateformes.

### Correction v6 (seams)

Causes de la grille identifiées et corrigées :

1. **Halo solaire** : les 14 `draw_rect` empilés (α 0.032 chacun) laissaient
   13 seams verticaux accumulés → remplacés par une **texture de dégradé
   horizontal lissée** (nouveau `TexProc.degrade_horizontal`, 64×1, rampe
   smoothstep, étirée) : zéro seam.
2. **Strates** : chaque strate cassée en 3 segments rectangulaires décalés
   créait marches et arêtes verticales → remplacées par une **polyligne
   ondulée continue** (6 points hashés) avec rebord éclairé suivant la même
   courbe : trait organique, plus de quadrillage.

Captures de validation : `v6_roche_spawn.png` (roche lisse au spawn),
`v6_roche_course.png` (course, porte visible), `v6_roche_bilan.png`
(démo : porte atteinte, 2/8 haricots, 0 chute, 6.5 s — sous le temps
référence 25 s).

### Intégration v7 (retours utilisateur)

Retours : « intégrer les plateformes avec l'arrière-plan » + « les
arrière-plans sont légèrement transparents, c'est normal ? ». La
transparence était voulue (perspective aérienne du détourage v4 :
loin 0.75, milieu 0.50) mais trop marquée → effet fantôme.

1. **Alpha des reliefs remonté** (courbe puissance sur le canal alpha,
   ramps lisses préservés) : loin ~0.92, milieu ~0.75 en interne.
   Modulate du relief loin passé à plein (opacité cuite dans le PNG).
2. **Brume d'aube au premier plan** (`fond.gd`, mode image, layer 1) :
   dégradé doré (ciel[2] mélangé ciel[1]) étiré sur 36 % de la hauteur
   d'écran, dense en bas, α max 0.20 — les masses rocheuses se dissolvent
   dans la brume, premier plan et fond partagent la même atmosphère.

Captures de validation : `v7_integration_spawn.png`,
`v7_integration_course.png`.

### Ambiance & matière v8 (« rester près du AAA »)

Demande utilisateur : « c'est quand même pas un triple A, est-ce qu'on
peut mieux faire ? ». Passe atmosphère/matière entièrement procédurale
(le renderer `gl_compatibility` n'a pas de bloom natif → halos additifs
en alpha classique, comme le reste du projet) :

1. **God rays + bloom solaire** (`fond.gd`, classe `NoeudRayons`, layer
   -8) : 5 rayons de lumière éventés depuis le soleil peint
   (0.80·vw, 0.45·vh), alpha/angle oscillant lentement + halo chaud
   pulsé (bloom fabulé). NB : `CanvasItem.blend_mode` a disparu de ce
   build 4.7.2 → alpha normal.
2. **Bandes de brume dérivantes** (`NoeudBrume`, entre les couches de
   parallaxe) : 2 bandes horizontales dorées qui dérivent lentement —
   jonctions lointain→moyen adoucies, profondeur atmosphérique.
3. **Matière rocheuse** : bruit de valeur multi-octaves 256²
   (`TexProc.bruit_roche`, tavelures sombres/chaudes), recadré aléatoirement
   par plateforme (`draw_texture_rect_region`) → chaque bloc a sa veine.
4. **Grosses assises rocheuses** : polygones anguleux macro (teinte
   ±subtile) sur les massifs — structure de masse lisible de loin.

Captures : `v8_ambiance_spawn.png`, `v8_ambiance_course.png`,
`v8_ambiance_bilan.png` (démo : porte atteinte, 0 chute).
Limite honnête : le procèdent plafonne ; le prochain palier de qualité
viendra des textures ComfyUI (pack « roche » ajouté dans
`assets_comfy/PROMPTS.md`).

## 10. v9 — Terrain organique « roche » (demande utilisateur)

Demande : « rochers des plateformes beaucoup plus naturel et avec plus de
formes, en modifiant la hitbox » — parties rocheuses/branchues organiques
et non horizontales, plateformes horizontales conservées pour les thèmes
« châteaux » ; haricots collectables avec meilleure forme, beaucoup moins
nombreux mais plus durs à obtenir.

### 10.1 Collision organique (`niveau.gd`)

- `_scinder_massif(r)` : tout solide ≥ 110×60 px d'un thème `style: "roche"`
  est scindé en colonnes AABB de ~16 px dont le toit suit une courbe
  ondulée déterministe (2 octaves de sinusoïdes, amplitudes 7 + 4 px,
  enveloppe `pow(sin(PI·t), 0.7)` nulle aux bords → les hauteurs de saut
  conçues au niveau sont préservées). La hitbox épouse la silhouette
  visible ; les thèmes « châteaux » (et les blocs glacés) restent plats.
- Vérification géométrique (rejeu Python de la fonction) : le plus grand
  dénivelé entre colonnes consécutives du niveau I est de 9,8 px.
- `_bouge_axe_marche(dx)` (`joueur.gd`) : marche automatique qui franchit
  les marches organiques ≤ `MARCHE_H` (12 px) en marchant, sans saut ni
  blocage ; sonde de support 3 px pour ne pas « marcher dans le vide ».

### 10.2 Rendu du massif (`_dessiner_massif`)

- Corps : polygone le long du toit avec dégradé par couleurs de sommets ;
  **flancs érodés** (encoches déterministes ±4,5 px qui cassent la
  silhouette rectangulaire).
- Matière rocheuse par colonne (`TexProc.bruit_roche`, veine unique par
  pilier), **facettes rocheuses** anguleuses aux tons légèrement différents
  avec arête rase par la lumière du matin, **bis de lumière** chaud sous la
  ligne de toit (même lumière que rasent les crêtes du fond — cohérence
  arrière-plan ↔ premier plan demandée par l'utilisateur).
- Couronne chaude + ligne de surface scindée gauche (ombre) / droite (lumière),
  liseré solaire droit renforcé, **pierres saillantes** plus nombreuses et
  plus grandes (côté droit réchauffé), strates sédimentaires ondulées,
  fissures partant de la surface locale, grain minéral.

### 10.3 Haricots (demande : moins nombreux, plus durs)

- `niveaux.json` niveau I : 8 → **4 haricots**, placés au-dessus des
  gouffres / à portée d'apex de saut (saut ≈ 76-120 px selon tenue) : il
  faut un saut précis pour les obtenir, le passage ne les donne plus.
- Rendu : silhouette de fève reiniforme (16 points, gouttière gaussienne),
  rotation lente, ombrage côté opposé au soleil, spéculaire.

### 10.4 Bot de démo corrigé (régression v9)

Les deux premiers runs `--demo` échouaient (joueur rebondi en milieu de
pilier puis chute dans un gouffre à x≈786) : la sonde de sol du bot
(8 px de haut) ne voyait pas la colonne suivante quand le toit organique
formait un creux de ~12 px → sauts intempestifs en milieu de pilier,
perte de vitesse, saut final trop court.

- Sonde approfondie à 30 px : le bot ne saute que sur un vrai gouffre.
- Tenue du saut 0,30 → 0,45 s (jusqu'à l'apex, pleine hauteur).
- Résultat : course complète jusqu'à la porte de lumière (temps 00:06,6,
  0 chute, haricots 1/4 — le bot ne prend pas les haricots « difficiles »,
  comportement attendu).

### 10.5 Bug HUD corrigé

« Haricots 0/0 » au spawn : le niveau s'est chargé (et émis
`haricots_changes`) avant la connexion du signal et la création du HUD.
`main.gd` repousse maintenant l'état initial après `construire()`.

### 10.6 Captures

`v9_organique_spawn.png` (large, spawn), `v9_organique_course.png` (mi-course,
joueur en vol entre les piliers 5-6), `v9_organique_bilan.png` (porte atteinte).

Limite honnête : la roche reste procédurale ; le palier « matière peinte »
suite viendra des tuiles ComfyUI du pack « roche de paroi »
(`assets_comfy/PROMPTS.md` §215), qui alimenteront un champ `images.rock`
du thème quand l'utilisateur les aura générées.

## 11. v10 — Checkpoint « plan de haricot magique » redesigné

D'après les deux planches de haricot fournies par l'utilisateur (tige tordue
en spirale, feuilles composées, gousses pendantes, vrilles, fleurs roses,
butte de terre), `scripts/plan_haricot.gd` a été entièrement redessiné
(300 lignes, rendu 100 % procédural) :

### 11.1 Formes (inspirées des références, adaptées à l'échelle du jeu)

- **Tige en torsade** : deux bandes sinusoïdales entrelacées (3,1 tours),
  épaisseur décroissante base→sommet, ombrage selon la profondeur de la
  torsade (face avant claire / arrière foncée) + arête chaude `#e8a05a`
  sur les crêtes face à la lumière aube.
- **Feuilles composées** (foliole central + 2 latéraux), formes polygonales
  pointues à nervure — pas des cercles.
- **Gousses segmentées** pendantes (3 bosses décroissants avec halo
  d'assombrissement et reflet), suspendues à de courtes tiges.
- **Vrilles** en spirales fines au sommet, **fleurs roses à 5 pétales**
  (`#f084ac`, cœur doré) accordées au ciel `#8a4a6a`.
- **Butte de terre** : dôme polygonal jerrisé (hachoir), mottes latérales,
  liseré chaud sur la crête.

### 11.2 États dormant / éveillé

- **Dormant** : pousse courte (15 px), verts désaturés, immobile, halo
  à peine visible ; invite « [E] Éveiller le haricot » quand le joueur est
  proche, pieds au sol (activation volontaire, jamais au contact).
- **Éveillé** : animation de croissance ease-out (58 px), flash
  blanc-vert, balancement de la tige, fleurs qui s'ouvrent en cascade,
  halo pulsé, 7 étincelles dorées/vertes en montée scintillante.

### 11.3 Outillage de capture

- Nouveau flag `--veille-plans` (`main.gd`) : éveille tous les plans avec
  croissance terminée, pour capturer l'état final.
- Captures : `captures/v10_haricot_dormant.png`, `v10_haricot_eveille.png`
  (+ zooms), `v10_demo_bilan.png` (run bot sans régression : etat=fini).

## 12. v11 — DA « ambiances par zones » (planches d'inspiration utilisateur)

L'utilisateur a fourni 8 planches d'inspiration (montagne automnale,
grotte turquoise à cascade, marais, village nocturne à lanternes, îles
flottantes au crépuscule, karst brumeux, grotte bioluminescente, village
sur falaises). Directive : **une ambiance par zone, sans copier, avec des
règles de cohérence globales**.

### 12.1 Règles de cohérence (documentées dans `assets_comfy/PROMPTS.md`)

- Une source lumineuse dominante par zone + accent chaud commun (ambre)
  qui « raccroche » toutes les zones au même monde.
- Profondeurs désaturées vers la teinte du ciel, premier plan sombre saturé.
- Mêmes facteurs de parallaxe partout : la palette change, pas la compose.
- Un seed par zone partagé entre les couches ComfyUI.

### 12.2 Première zone retravaillée : `grotte` → « Caverne Luminescente »

Niveaux XI (La Racine Tortue) et XV (L'Effondrement). Inspirée des planches
grotte turquoise/champignons lumineux, sans les copier :

- ciel `#0a1418 → #0f2e2c → #1a5248` (voûte teal profonde)
- reliefs `#123a38` / `#1a5248`, corps `#122820`, prof `#050e0c`
- bord bioluminescent `#54e8b0`, lum `#9af0d0`
- accent chaud : astre `#ffb060` (lanterne lointaine) — cohérence avec
  l'ambre du reste du jeu
- style `roche` conservé (terrain organique v9), stalactites conservées

Captures : `v11_grotte_avant.png`, `v11_grotte_apres.png`,
`v11_grotte_evroulement.png`. Niveau I (`v11_eveil_check.png`) inchangé.

### 12.3 Outillage

- `--niveau=id` dans `main.gd` : charger n'importe quel niveau pour les
  captures DA (HUD reconstruit à jour).
- `hud.gd::construire` nettoie ses enfants avant de reconstruire
  (plus de superposition de titres).
- Pack de prompts ComfyUI « Caverne Luminescente » (3 couches) écrit dans
  `assets_comfy/PROMPTS.md` — à exécuter par l'utilisateur, intégration
  via le champ `images` du thème (mécanisme `aube` déjà câblé).

### 12.4 À venir (validation utilisateur requise)

- `chateau` (XIII) vers « village nocturne à lanternes ».
- `montagne` (III) vers « karst brumeux » (variante teal).
- Éventuelle ambiance bonus `marais` (planche marais rouge).

## 13. v21→v24 — Roche en texture photo (pipeline `draw_texture_rect_region`)

### 13.1 Choix technique

- Le pipeline Polygon2D + UV + shader (`roche_tintee.gdshader`) a été
  **abandonné** : Godot 4.7.2 wrappe les textures importées en CLAMP pour
  les UV hors [0,1) → étalage en colonnes, surface lisse (prouvé
  empiriquement). Shader, conteneur `RochesTextuees` et code Polygon2D
  associés retirés ; le helper mort `_matiere_roche` de `niveau.gd` a
  aussi été supprimé.
- Pipeline retenu : `draw_texture_rect_region` avec recadrage source par
  colonne sur la tuile calcaire **`assets/textures/roche_detail_1024.png`**
  (Poly Haven CC0 `rock_boulder_dry` + renforcement détail : UnsharpMask,
  contraste 1.18, saturation 0.85). Le détail minéral est maintenant réel.

### 13.2 Correctifs v22 (bandes et teinte du premier plan)

- **Banding vertical supprimé** : `sy_n` (tranche verticale de la tuile)
  est désormais CONSTANTE par massif / par grappe de falaise, calculée
  avant la boucle de colonnes. Chaque colonne ne varie plus qu'en `off`
  (horizontal) → plus de rayures en planches.
- **Perspective atmosphérique corrigée** : le premier plan est plus sombre
  que la paroi lointaine via modulate `teinte_ph =
  assombrir(melanger(blanc, bord, 0.18), 0.42)` (alpha 0.95).
- **Facettes adoucies** : alpha 0.85 → 0.45 (les « plaques » ne masquent
  plus la photo), strates horizontales du premier plan adoucies
  (épaisseur 5.0→3.2, alpha 0.10→0.065) pour un rendu moins « contreplaqué ».

### 13.3 Correctifs v23/v24 (paroi de fond)

- **Ombrage de la paroi** : les 9 bandes `draw_rect` par grappe (coutures
  rectilignes visibles) remplacées par un dégradé vertical continu
  appliqué sur la silhouette (`draw_polygon` + couleurs par sommet),
  référencé sur le `top_global` commun → aucune couture entre grappes.
- **Liseré de crête** : rectangle dur remplacé par un dégradé le long de
  la crête facettée (alpha 0.22 → 0).
- **Crevasses organiques** : les rectangles à toit plat (qui noircissaient
  le ciel au-dessus de la crête et donnaient un effet « boîte ») sont
  désormais des failles à bords dentelés déterministes, plus étroites en
  haut, s'élargissant en profondeur, alpha 0.35→0.95, bords éclairés par
  la lumière rasante — le vide « creuse une crevasse dans la falaise »
  comme demandé.

### 13.4 Captures

- `captures/v22_fix_spawn.png` — correctifs bandes/teinte/facettes.
- `captures/v23_mur_continu.png` — dégradé de paroi continu.
- `captures/v24_crevasse_organique.png` (+ `_bis`) — crevasses organiques.
- `captures/v24_demo_course2.png` — rendu en cours de course (bot démo).

Réserve : `assets/textures/` contient encore `rock_face`, `rock_wall`,
`rock_boulder_dry` (.jpg) et les tuiles AI `tuile_roche_*.png` pour de
 futures variantes (strates verticales, etc.).

## 14. v25→v28 — Abysse, haricots, particules, prompts v2, sprite haricot

Demandes utilisateur traitées (« recommence les graphismes… rectangles de
partout, vide pas noir, particules grossières, haricots pas en forme de
haricot, haricot difficilement prenable, haricot après la ligne d'arrivée »).

### v25 — Abysse noire au vide (`niveau.gd`, fin de `_draw`)
- Polygone 8 sommets couvrant `-600..largeur+600`, dégradé d'alpha :
  0 au-dessus de `hauteur-280`, 0.45 à `hauteur-140`, 0.98-1.0 à
  `hauteur-20` et plus bas. En tombant vers le vide on voit du noir au
  lieu du ciel/blocs en dessous. Captures : `v25_haricots_abysse.png`,
  `v26_chute_noir.png` (test `--joueur=440,880 --capture-attendre=0.22`).

### v26 — Haricots : rares et bien placés (`data/niveaux.json`)
- Seulement 3 haricots sur le niveau I : (430,700), (1290,585) au-dessus du
  trou intermédiaire, (1585,585) au-dessus du trou 1510-1650 — « moins
  nombreux, plus durs à obtenir ».
- Drapeau déplacé à x=1952 (bord droit) : plus aucun haricot après la
  ligne d'arrivée. HUD « Haricots 0/3 ».
- Ramassage plus permissif (`joueur.gd` ~ligne 352) : rayon dist² 400→576
  (24 px), corrige le haricot « difficilement prenable ».

### v26 — Particules douces (`niveau.gd`)
- `_poussiere` : couleur chaude `#e9cba6`, vélocités réduites, durée
  0.55-1.05 s, r 2.2-5.8 ; gravité 600→150 + drag `*= 1.0-1.6*delta`.
- Rendu par `draw_texture_rect(_tex_particule…)` avec
  `_tex_particule = TexProc.halo(24, 0.9)` (plus de `draw_circle` dur),
  alpha (1-t)² et grossissement ×(1+0.9t). Fini les carrés/cercles grossiers.

### v27 — Rotation haricot oscillante (`niveau.gd`)
- Oscillation douce `-0.35 + sin(tps*1.1+phase)*0.22` rad (±12°) au lieu de
  la rotation complète qui donnait une lecture « lune/croissant ».

### v27 — Prompts ComfyUI réécrits (`assets_comfy/PROMPTS.md`, v2)
- Anciens prompts effacés sur demande. Nouveau pack niveau I uniquement :
  §1 tuiles calcaires tileables ×3 (avertissement seamless + post-traitement),
  §2 reliefs parallaxe A/B, §3 branche premier plan, §4 haricots (repli).
  Seed fixe 42001, workflow Qwen Image txt2img basique suffit.

### v28 — Sprite « fève de haricot » final (`assets/textures/haricot_feve.png`)
- Forme rein paramétrique : disque R=1 écrasé y×0.80, moins un GRAND cercle
  soustractif (R=2.0, profondeur d'encoche 0.32, décalage x +0.08) → encoche
  large et peu profond = vrai haricot (les tentatives V1-V6 avec petit
  cutter circularisaient la forme).
- Dégradé doré diagonal `#f5c86a → #b06a24`, rim sombre `(90,40,12,190)`
  en anneau (MinFilter), reflet spéculaire flouté haut-gauche, pli courbe le
  long de l'encoche. Supersampling ×4 + LANCZOS.
- Pièges PIL documentés : `paste(RGB, masque)` sur RGBA laisse alpha=0
  (remettre `putalpha`) ; `putalpha(mask)` sur une couche rim noircit tout le
  corps — utiliser `ImageChops.multiply(alpha, mask)`.
- Validé en jeu : `captures/v28_haricots_jeu.png` (HUD 0/3, haricots lisibles).

## 15. v29 — Intégration des assets utilisateur + effets (dash, atterrissage, plante)

L'utilisateur a généré §1 (tuiles calcaires) et §2 (reliefs parallaxe) dans
ComfyUI. Intégration + chasse aux artefacts (« traits et rectangles »).

### Assets retenus et traitement (`assets_comfy/`, sortie ComfyUI)
- **Reliefs détourés** : flood-fill du noir de bord → transparence (BFS,
  seuil 14), érosion 1 px + flou 0.8 px (liseré anti-aité). Sauvegardes
  `*_v1old.png` des anciens PNG.
  - `aube_relief_loin.png` ← « relief LOINTAIN v1 » (crête rimlight).
  - `aube_relief_milieu.png` ← « relief_moyen v3 » (falaise striée).
  - `aube_relief_milieu2.png` ← « relief_moyen v2 » (plateau) → **nouvelle
    couche parallaxe facteur 0.38** dans `fond.gd` (+ clé `milieu2` dans
    `niveaux.json`) + brume de jonction br3.
- **Tuile calcaire** ← « strié de veines chaudes v4 » : seamless par
  roll-blend `np.roll` ±512 px avec rampes 128 px → remplace
  `assets/textures/roche_detail_1024.png` (utilisée par niveau.gd ET
  falaise.gd). Backup `roche_detail_1024_v1old.png`.

### Correction des artefacts verticaux (demande récurrente utilisateur)
- `niveau.gd` `_dessiner_massif` : pas de prélèvement texture 7 px/colonne
  (au lieu de w×0.5) + échantillonnage vertical aligné sur `min_y` global
  (`sy_n + (y0 - min_y)`) → surface rocheuse continue.
- `falaise.gd` `_dessiner_mur` : pas 4 px/colonne + alignement vertical
  `oy + (ht_max - ht)` → plus de rayures sur la paroi.
- **Crevasses** (`falaise.gd`) : sommet en V (3 points intermédiaires qui
  s'enfoncent), 20 segments, dentelle ±26 px, alpha 0.30→0.82 (au lieu de
  0.35→0.95) → creux organiques au lieu de rectangles sombres.
- **Pierres saillantes** (`niveau.gd`) : mélangées à `bord` 0.16 et `lum`
  0.18, assombrissement réduit (0.04-0.14) → roches tièdes au lieu de
  trous noirs.

### Effets
- **Dash** (`joueur.gd`) : afterimages du corps (4 silhouettes `_tex_corps`
  alpha 0.30→0.06 le long de l'axe opposé) + filets de lumière horizontaux
  étirés — les lignes dures bleues ont disparu.
- **Étincelles de dash** (`niveau.gd` `_etincelles_dash`) : 12 halos
  directionnels (biais axe opposé + dérive tangentielle), blanc-bleu et
  or, durée 0.28-0.58 s.
- **Atterrissage** : poussière dynamique (7→20 selon la force) +
  `_pouff_aterrissage` (9 halos rasants qui s'étalent horizontalement,
  vy > 350).
- **Plante de haricot** (`plan_haricot.gd`) : `_anneaux_eveil` (2 anneaux
  elliptiques décalés, expansion ease-out, écrasés ×0.45), `_spores`
  (10 lucioles vertes deterministes montant en hélice), feuilles à
  déploiement progressif avec rebond (pop + sin(π·pop)×0.30).

### Captures
- `v29_final_spawn.png`, `v29_gameplay_milieu.png`,
  `v29_plante_eveil_zoom.png`, `v29_zoom_roche_continue.png`.

## Prochaines étapes (Phase 2)

1. Multi-salles : enchaîner les salles via le voile coulissant (architecture
   déjà en place dans `niveau.gd`).
2. Cohérence fond ↔ premier plan demandée par l'utilisateur : faire
   passer une longue branche (ou une paroi à renforts) du fond au
   premier plan pour qu'elle forme des plateformes jouables.
3. Méta : arbre des 16 nœuds, mentor ChiFou, skins (données déjà exportées).
4. Ré-évaluer les lumières 2D (PointLight2D) vs halos additifs en Phase 4.
---

## §16 — v30 : cohérence fond ↔ plateformes (DOF + végétation d'arêtes)

### Objectif
Renforcer la sensation de profondeur et l'ancrage des plateformes
jouables dans le décor, conformément à la demande « cohérence entre
l'arrière-plan et le premier plan ».

### 1. Profondeur de champ pré-appliquée (PIL, avant intégration)
Flou gaussien appliqué directement sur les couches images lointaines
(`assets/fonds/aube/`, sauvegardes `*_v1old.png` conservées) :

| Couche | Rayon | Justification |
|---|---|---|
| `aube_relief_loin.png` | 2.5 px | perspective aérienne — le lointain ne peut pas être net |
| `aube_relief_milieu.png` | 1.5 px | intermédiaire, focus encore ouvert |
| `aube_relief_milieu2.png` | 0.8 px | quasi net, seule différence subtile avec le plan de jeu |

Effet : l'œil verrouille la netteté sur le premier plan jouable ;
les couches floues lisent comme du volume atmosphérique, plus comme
des « découpes » posées devant le ciel.

### 2. Végétation en silhouette sur les arêtes (`niveau.gd`,
`_dessiner_massif`)
- Touffes d'herbe déterministes (graine du massif, pas de 26 px,
  densité 65 %) : 3 à 7 lames incurvées par touffe, hauteur 6–15 px,
  dessinées en polygones fins.
- Couleur directionnelle comme le reste du massif : côté droit
  (soleil d'aube) teinte chaude mélangée à `lum`, côté gauche vert
  sombre dérivé de `prof`.
- Lianes pendantes sur les flancs (1 toutes les ~90 px de hauteur) :
  polyline ondulée + 2 feuilles, alpha 0.70.
- Objectif : les massifs cessent d'être des blocs de roche nue et
  deviennent du décor vivant — la hitbox organique reste invisible
  pour l'œil car elle est « habillée ».

### 3. Constats techniques
- La parallaxe verticale des couches image existait déjà
  (`position = base − origine × facteur` sur les deux axes dans
  `fond.gd._process`) — pas de modification nécessaire.
- Piège GDScript (déjà Known en §14) : `for f in [..]` non typé casse
  l'inférence `:=` → utiliser `for f: float in [..]`.

### Captures
- `v30_spawn.png`, `v30_milieu.png` (+ zooms) — copies dans
  `mes-jeux/captures/`.

### Suite prévue
- Attendre les images ComfyUI §3 (branche fond→premier plan) et §4
  (haricots) de l'utilisateur, puis détourage + câblage.
- Améliorations possibles : micro-vent animé sur les touffes,
  fireflies nocturnes, étalonnage color LUT commun ciel/reliefs.

---

## §17 — v31 : vraie matière rocheuse (photo CC0 + maillage tuilé)

### Constat
La méthode « colonnes draw_texture_rect_region » produisait des
coutures/rectangles visibles. Cause racine : échantillonnage par
bandes verticales sur une texture importée en clamp.

### Solution (root cause)
1. **Textures photo réelles CC0** téléchargées depuis ambientCG
   (Rock025, Rock006, Rock011, Rock021, Rock030 — 1K JPG), traitées
   en PIL : AO multipliée (crevasses profondes), désaturation 0.55,
   étalonnage palette aube (ombres violettes `#2a1a3d`, hautes
   lumières chaudes `#ffb877`), assombrissement 0.62. Enregistrées
   `assets/textures/roche_detail[_rockNNN]_1024.png`. Ancienne tuile
   sauvegardée `roche_detail_1024_v2old.png`.
2. **Maillage triangulé** : `Geometry2D.triangulate_polygon` sur le
   polygone du massif → ArrayMesh avec UV = position monde / 420 px.
   `draw_mesh` (signature ce build : mesh, texture, transform,
   modulate). Mesh caché dans `m["_mesh_roche"]` (build une fois).
3. **Shader tuilé** `repeat_enable` : `COLOR = texture(tex_roche, UV)
   * COLOR` — UV hors [0,1) tuillent au lieu d'être clampées →
   zéro seam, zéro rectangle. Un ShaderMaterial par variante ; le
   massif tire sa variante via hachoir(graine) (déterministe).
4. Facettes abaissées alpha 0.45 → 0.26 (lisaient comme des plaques).

### Pièges
- `draw_mesh` dans CE build prend 4 args : (mesh, texture, transform,
  modulate) — pas la signature standard Godot 4 (mesh, xform, modulate).
- Chaîne shader avec vrais retours à la ligne → utiliser `"""` en
  GDScript, pas d'échappements.
- ambientCG : API `queryString` ne filtre pas ; tester les IDs via
  `https://ambientcg.com/view?id=RockNNN` puis télécharger
  `https://ambientcg.com/get?file=RockNNN_1K-JPG.zip` (suivre le
  302 avec `curl -L`).

### Suite
- Falaise (arrière-plan) toujours en colonnes 4 px — acceptable en
  fond, à passer au maillage si artefacts visibles.
- Normales map CC0 disponibles (non utilisées) : option
  d'éclairage directionnel par pixel plus tard.

## §18 — v32/v33 : élimination des rectangles d'arrière-plan

Demande utilisateur : « travaille en autonomie pour enlever ces
formes rectangulaires sur l'arrière-plan ». Diagnostic par détection
numpy de gradients (captures ×2, seuil > 60/px) + zooms PIL.

### Causes identifiées et correctifs

1. **Le vrai bug des rectangles (v33)** — `falaise.gd` `_dessiner_mur` :
   la matière rocheuse est peinte par colonnes de 28 px
   (`draw_texture_rect_region`), dont le sommet `yt` était échantillonné
   à `_top_y(g, xc)` (crête au BORD GAUCHE de la colonne). La silhouette
   est un polygone facetté (pas 43 px) : là où la crête monte vers la
   droite, le coin rectangulaire de la texture (teinte claire, alpha
   0.30) dépassait AU-DESSUS du polygone → rectangles gris clairs
   semi-transparentes sur le ciel, alignés en escalier sur les sommets.
   **Fix** : nouvelle fonction `_y_crete_poly(g, x0, x1, x)` qui
   évalue le bord exact du polygone de silhouette ; `yt` = max du bord
   aux deux extrémités de la colonne (segments linéaires → le max est
   toujours à une extrémité). La texture ne dépasse plus jamais.
2. **Feathering des reliefs (v32)** — `aube_relief_{loin,milieu,milieu2}.png` :
   rampe alpha smoothstep 160 px sur les flancs G/D (le contenu coupait
   dur en bordure d'image → lignes verticales). Backups `*_v2old.png`.
3. **Marges sprites ≥ dérive parallaxe (v32)** — `fond.gd`
   `_construire_images` : loin `(vw+300)`, milieu `(vw+600)`,
   milieu2 `(vw+860)` — marges supérieures à la dérive max
   (facteur × origine max ≈ 1040 × facteur) → les bords des sprites
   ne stickent plus dans l'écran.
4. **Parallaxe verticale atténuée ×0.4 (v32)** — `fond.gd` `_process` :
   la dérive verticale faisait remonter le bord bas OPAQUE des reliefs
   dans l'écran (ligne dure horizontale). Typage explicif
   `var b_img: Vector2 = c["base"]` (sinon erreur parse « Cannot find
   member x in float »).
5. **Crévasse falaise (v32)** — halo `TexProc.disque_radial(64)` étiré
   à la place du `draw_rect` dur alpha 0.045.

### Résultat mesuré
- Détection bords numpy H et V sur 3 positions (spawn 700,500 /
  gap 1250,500 / droite 1650,500) : **0 ligne marquée** (seuil 60).
- Captures `v33_{spawn,gap,right}.png` → `mes-jeux/captures/`.
- Note : les « lignes » détectées dans v32_right étaient le PANNEAU de
  fin de niveau (bot démo arrivé au drapeau) — pas un bug de rendu.

### Suite
- §3 (branche premier plan) et §4 (haricots) ComfyUI restent en attente
  des générations utilisateur (voir `assets_comfy/PROMPTS.md`).

---

## §19 — v34/v35 : la paroi texturée EN UNE PIÈCE (Polygon2D, bug uv)

### Contexte
Demande utilisateur : « la texture des arrière-plans n'est pas belle, ça
fait des bandes de textures visibles ; appliquer la texture en 1 fois sans
découpage, uniquement sur la forme de l'arrière-plan, sans dépasser ni
faire des collages à côté. »

### Ce qui a été découvert (pièges majeurs, ce build Godot 4.7.2-compat)
1. **`draw_mesh` ne rend rien** (maillage valide, shader, 0 erreur) — mort
   depuis v31. Ne pas réinvestir.
2. **Bug critique : `Polygon2D.uv` explicite → rendu PLAT.** Le Polygon2D
   avec `texture` + `uv` assignées dessine la couleur `modulate` pleine,
   texture ignorée (prouvé par élimination : texture valide affichée par
   Sprite2D ; même texture sur Polygon2D SANS uv → texture rendue ;
   uv avant/après texture, `set_deferred` → toujours plat).
3. **Sans uv explicite**, Godot mappe la texture en **coordonnées monde
   1:1** (1 texel = 1 px) → chaque grappe échantillonne sa propre veine
   selon sa position dans le niveau, variation gratuite, aucune couture.
4. Conséquence : la tuile doit **couvrir la largeur max du niveau** sinon
   clamp aux bords (bandes). D'où la texture **2048²** (niveau 2140 px max
   avec les padges → léger clamp invisible en bordure droite seulement).

### Solution retenue (v35, `falaise.gd _construire_nodes_mur`)
- Un `Polygon2D` par grappe : `polygon` = silhouette facettée (identique à
  `_dessiner_mur`), `texture` = `roche_paroi_2048.png`, **aucune uv**,
  `modulate` = tint atmosphérique. Les enfants Polygon2D se dessinent
  AU-DESSUS du `_draw` parent (sous les overlays du premier plan).
- Tint : `melanger(blanc, mur_col, 0.42)`, `a = 0.42` — la matière reste
  lisible tout en restant en arrière-plan atmosphérique (la paroi se
  reclare derrière les plateformes sombres).
- Texture `assets/textures/roche_paroi_2048.png` générée en PIL depuis
  `roche_paroi_1024.png` (v2) : upscale LANCZOS ×2, unsharp large rayon
  (contraste moyen-échelle ×1.55 pour survivre au rendu 1:1), gradient
  vertical de profondeur (1.08 haut → 0.74 bas), saturation ×0.88.
  std gris 48.6 (structure riche).
- Le `_dessiner_mur` parent conserve : silhouette `mur_col`, ombrage,
  liseré, strates (α 0.04), pierres, arête, crevasses — la texture
  Polygon2D se superpose à la silhouette, jamais dehors (par construction).

### Historique v34 (pour mémoire)
- v34a-g : colonnes de texture 28 px (ex-colonnes v33) remplacées par
  Polygon2D ; texture paroi 1024 v1 TROP SOMBRE (invisible, diff 2.277)
  → v2 éclaircie (+30 %) → toujours plat → bug uv identifié en v35.

### Vérification
- Détection bords adaptée (gradient > 25 sur ≥ 70 % de la largeur/hauteur,
  car la texture crée du contraste légitime partout) sur 3 positions
  (700,500 / 1250,500 / 1650,500) : **0 ligne rectiligne** H et V.
- Captures `v36_{spawn,gap,droite}.png` → `mes-jeux/captures/`.
- Zooms bords : aucun artefact de clamp visible.

### Suite
- §3 (branche premier plan) et §4 (haricots) ComfyUI restent en attente
  des générations utilisateur (voir `assets_comfy/PROMPTS.md`).
