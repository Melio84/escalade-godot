# PROMPT — Portage « 2.5D » d'ESCALADE : rendu 3D, gameplay 2D intact

## Ton rôle

Tu es un développeur senior Godot 4. Tu travailles sur le projet existant
`escalade-godot` (portage Godot d'un jeu de plateforme 2D web nommé ESCALADE,
inspiré de Celeste / Nine Sols, thème « haricot géant »). Objectif : créer une
**version 2.5D** — graphismes et animations en **3D temps réel**, mais gameplay,
contrôles et physique **strictement inchangés** (vue de profil 2D, caméra
latérale verrouillée). Références de design : Crash Bandicoot (modèles 3D,
jeu 2D), Rayman Legends, Octahdron.

## Contexte technique du projet (à respecter)

- Godot 4.7.x, renderer `gl_compatibility`, fenêtre 1920×1080, résolution de
  base 960×540 (stretch `canvas_items`). Unités des données de niveaux =
  pixels de cette base.
- Physique à 120 Hz (`physics_ticks_per_second=120`), **collision AABB pure
  écrite à la main** dans `scripts/joueur.gd` (aucun nœud physique Godot :
  `solides` = tableau de `Rect2`, `piques`, `coupe`, sortie = `Rect2`).
  Coyote time, buffer de saut, dash 8 directions avec hitstop/freeze, squash
  & stretch, écharpe ruban, saut variable — tout est dans `joueur.gd`.
- Les niveaux sont chargés depuis `data/niveaux.json` (export fidèle du projet
  web ; **ne pas dupliquer ni modifier ces données**). `scripts/niveau.gd`
  construit la scène, gère caméra lissée + look-ahead, screen shake, mort /
  respawn, chrono, haricots, transition « voile coulissant ».
- Rendu actuel : 2D procédural + sprites (`AnimatedSprite2D` + sheets
  `assets/sprites/`), HUD/UI en `CanvasLayer` (`scripts/hud.gd`, `menu.gd`).
- autoloads : `Donnees`, `Entrees`, `Sauvegarde`. Commentaire d'en-tête et
  identification en français, comme le reste du code.

## Règles absolues

1. **La logique de jeu est intouchable** : mêmes constantes de physique, même
   pas de 120 Hz, mêmes collisions AABB, mêmes contrôles. La 3D ne remplace que
   le *rendu*. Si un comportement change d'un pixel, c'est un bug.
2. **Ne pas modifier le projet web** (`../escalade`), ni `data/niveaux.json`,
   ni les autoloads sauf ajout strictement nécessaire.
3. Rester en `gl_compatibility` par défaut. Tu peux tester `forward_plus`
   dans une branche/scene de test pour comparer le rendu, mais le livrable
   doit tourner dans les deux.
4. Assets gratuits uniquement : packs CC0 (Kenney, Quaternius) ou 3D
   placeholder procédural (meshes primitifs + matériaux). Pas de téléchargement
   payant. Animations : créer des placeholders procéduraux (rotations/positions
   de nœuds) en phase 1 ; les modèles skelettiques viendront plus tard.
5. Commit par phase, messages clairs. Ne rien casser : la version 2D actuelle
   doit toujours fonctionner (bascule par scene/option).

## Architecture cible

Scène parallèle `Niveau3D` (Node3D racine) qui **miroir** la scène 2D :

- **Mapping d'unités** : 1 unité monde = 10 px de niveau (960×540 px →
  96×54 unités). Le gameplay se joue dans le plan X/Y (Z = profondeur,
  épaissis purement visuel).
- **Caméra** : `Camera3D` orthogonale (`projection = ORTHOGONAL`,
  `size = 54.0`) placée à Z > 0 regardant vers l'origine — vue de profil.
  Recopier EXACTEMENT la caméra 2D de `niveau.gd` (lissage, look-ahead,
  clamp, screen shake) en 3D.
- **Nœud « Joueur3D »** : nouveau script qui réutilise la physique de
  `joueur.gd` (réutiliser le code par composition/préload, ne pas réécrire la
  physique) mais dont la représentation visuelle est un `Node3D` : placeholder
  capsule + sphère (couleur du skin), squash & stretch mappé sur les mêmes
  variables (`squash_x/y`, `face`, `etat`, `mort`…), écharpe en Trail/mesh
  suivant `scarf`. Machine à états d'animation placeholder : idle, course,
  saut, chute, dash, atterrissage, mort — synchronisée sur les mêmes timers
  (`tps_course`, `_land_t`, etc.).
- **Terrains 3D** : chaque solide (`Rect2`) de `niveau.gd` devient un
  `MeshInstance3D` (BoxMesh adapté, matériau thématique — glace si `glace`,
  organique si massif) + `StaticBody3D` uniquement décoratif (la collision
  réelle reste l'AABB 2D). Piques, haricots, sortie : mêmes données, meshes 3D.
- **HUD/UI** : réutiliser tels quels les `CanvasLayer` existants (chrono,
  haricots, pause, voile de transition) par-dessus la vue 3D.
- **Environment** : `WorldEnvironment` avec ciel/éclairage simple, ombres
  activées si le renderer le permet ; brouillard léger pour la profondeur.
  Arrière-plans 3D en parallaxe (plans texturés ou meshes à Z négatif).
- **Intégration** : `main.gd` / menu doivent permettre de lancer un niveau en
  mode 2D (existant) ou 3D (nouveau), par exemple une option « Rendu : 2D /
  2.5D » dans les paramètres, persistée via `Sauvegarde`.

## Découpage en phases (commit à la fin de chaque phase)

### Phase 1 — Spike « preuve de concept » (priorité absolue)
Scène `scenes/Niveau3D.tscn` minimale : niveau I chargé depuis
`data/niveaux.json`, camera ortho qui suit le joueur avec le même lissage,
placeholder capsule animé par la physique existante, boîtes 3D pour les
solides. Critères d'acceptation : contrôles identiques, 60 FPS stables,
captures d'écran avant/après (mode dev F2 existe déjà pour déverrouiller).

### Phase 2 — Joueur 3D crédible
Remplacer la capsule par un modèle bloqué-assemblé (corps, tête, écharpe,
members) avec animations procédurales (course = balancier, saut = squash/
stretch accentués, dash = étirement directionnel + traînée). Respecter les
skins existants (`Donnees`).

### Phase 3 — Environnement et lumière
Matériaux thématiques par étage (sol, tige, nuages, château), éclairage
directionnel + ombrée, parallaxe 3D, particles 3D pour haricots/atterrissage
(réutiliser les positions d'émission 2D existantes).

### Phase 4 — Intégration complète
Bascule 2D/2.5D depuis les paramètres, tous les niveaux accessibles en 3D
(ou liste explicite des niveaux passés en 3D), bilan/menus cohérents,
README mis à jour (section « Mode 2.5D »).

## Livrables et vérification

- À chaque phase : lancer le projet (`Lancer-Escalade.bat` ou
  `godot --path .`), jouer au niveau I, vérifier : même vitesse de course,
  même hauteur de saut, même dash, même coyote time qu'en 2D.
- Captures d'écran du résultat (dossier `captures/` existant, nommer
  `25d_phase1.png`, etc.).
- Résumé en fin de mission : ce qui a été fait, FPS constatés, limites
  connues, prochaines étapes (modèles skelettiques, Mixamo, etc.).

## Ce que tu ne dois PAS faire

- Réécrire la physique ou les contrôles.
- Modifier `data/niveaux.json` ou le projet web.
- Ajouter des dépendances externes ou des assets payants.
- Migrer massivement les scripts 2D existants : la 3D est une scène
  PARALLÈLE, la 2D reste le chemin de référence.