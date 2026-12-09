# Portage 2.5D — ESCALADE (Godot 4.7.2, gl_compatibility)

Rendu 3D temps réel en parallèle du rendu 2D historique, **sans aucune
modification du gameplay** : physique AABB 120 Hz, contrôles, caméra,
respawn, chrono — tout reste exactement identique.

## Architecture « cerveau + miroir »

```
Niveau3D (Node3D, scene parallèle)
├── Cerveau2D (niveau.gd, visible=false, decor_2d=false)
│     → fait tourner TOUTE la simulation (physique, caméra,
│       particules, sortie) ; son rendu 2D (_draw, Fond, Falaise)
│       est simplement masqué / non créé
├── Caméra3D (orthographique, size=54, Z=+10)
│     → miroite la Camera2D du cerveau chaque frame
├── Mondes 3D construits depuis les MÊMES données :
│     terrains (Rect2 → boîtes + liseré), piques (cônes),
│     haricots (fèves émissives + halo), porte de lumière
├── Joueur3D (joueur_3d.gd) : rig Jacques en blocs, miroir pur
│     par frame de l'état du joueur 2D (position, vx/vy, etat,
│     squash, face, mort, traînée d'écharpe scarf[])
└── MultiMesh : particules (miroir de parts[]) et motes dorés
      de la porte (miroir de mote_porte[])
```

Mapping : **1 unité monde = 10 px de niveau** (960×540 px → 96×54 u).
Face avant des terrains affleurante à z=0 ; joueur à z=+0.6 (devant
la roche) ; parallaxe en z négatif (-25 à -60) avec collines
silhouettées déterministes (3 sinusoïdes incommensurables).

### Gotchas Godot rencontrés (documentés pour l'avenir)

- **CanvasLayer ignore la visibilité du parent** : le Fond 2D (ciel +
  reliefs en CanvasLayers) recouvrait la vue 3D malgré
  `_cerveau.visible = false`. Solution : drapeau `decor_2d` dans
  niveau.gd — le Fond n'est tout simplement pas créé en mode 2.5D.
- `class_name` global non résolu hors éditeur → préférence par
  `preload("res://scripts/….gd")` + `const`.
- `MultiMesh.set_instance_transform` exige `index < instance_count` :
  capacité pré-allouée, slots inutilisés masqués hors-champ.
- `Node3D.visible` est natif — ne pas le redéfinir dans un script.
- Pas de `ConeMesh` → `CylinderMesh` avec `top_radius = 0`.

## Activation

- **En jeu** : Paramètres → « Rendu 2.5D » (appliqué au prochain
  niveau ; persisté dans `Sauvegarde.options["rendu"]`).
- **En ligne de commande** : `--rendu=2d` (défaut) ou `--rendu=25d`.
- Captures de vérification : voir `captures/25d_phase*.png`.

## Contenu du rendu 2.5D

| Élément | Détail |
| --- | --- |
| Ciel | `ProceduralSkyMaterial` aux couleurs du thème + soleil directionnel rasant avec ombres |
| Brume | `FOG_MODE_DEPTH` 22→85 u : parallaxe noyée, plan de jeu net |
| Parallaxe | 2 dégradés + 2 couches de collines (facteurs 0.92/0.88/0.82/0.78) |
| Terrains | Boîtes 3D + liseré supérieur clair ; matériaux par style (roche, branche, nuage, neige, chateau) ; blocs `glace` translucides |
| Piques | Rangées de cônes ; synchronisation « ronce coupée » (mécanique IX) |
| Haricots | Fève dorée émissive, halo pulsant déphasé, pop de ramassage |
| Porte | Pilier de lumière texturé procéduralement + OmniLight + motes montantes |
| Joueur | Rig blocs : jambes pendule `sin(tps*16)`, corps capsule + salopette, tête + calotte + mèche, yeux à clignement lent, chapeau si skin, écharpe ruban 8 segments (traînée `scarf[]`), afterimages de dash, squash/étirement repris tels quels, mort = rotation + fondu |
| Particules | MultiMesh miroir de `parts[]` (poussière, étincelles, pouff d'atterrissage), même courbe d'alpha `(1-t)²` |
| Carte sprite | Phase 5a : les sheets peints de Jacques sont rejoués sur un quad 96×96 en miroir de l'`AnimatedSprite2D` du cerveau (rebond, squash, frames) |
| Roche organique | Phases 5b/5c : texture roche procédurale (bruit valeur 3 octaves tuilable + normales Sobel) sur maillage SurfaceTool ; décalage de sommet **continu en position monde** (`_dep_roche`) pour épouser les colonnes du cerveau sans trous ; winding avant `[cen, b, a]` (gl_compat dérive les normales du winding) |
| Végétation | Phase 6a : miroir 3D du Fond 2D — touffes le long des arêtes, lames en cônes 3 faces en MultiMesh, couleurs vert_prof/vert_lum |
| Nuages | Phase 6a : 7 quads halo dérivants à z=-20 (devant CollinePres pour échapper au brouillard), wrap autour caméra |
| Rim light | Phase 6a : 2ᵉ DirectionalLight3D froide sans ombres melangeant ciel du thème + bleu pâle |
| Arrière-plans | Phase 6b : crêtes fbm 1D multi-octaves + ridged piloté par thème (`_forme_crete` : dentelé roche/château, dunes neige/branche) |
| Météo | Phase 6c : MultiMesh 220 instances par thème — neige (givre), pluie en gouttes (orage), feuilles (tige), poussière (grotte) ; chute + wrap boîte caméra |
| Arête peinte | Phase 7a : profil de crête lissé partagé (roche + ruban `_creer_lisere`) : ligne d'horizon continue à la place des marches Rect2 |
| Poussière | Phase 7b : pouffs MultiMesh facon Rayman — foulées, atterrissage, dash ; alpha `(1-t)²` |
| Atmosphère | Phase 7c : rayons de soleil obliques additifs + bandes de brume horizontales |

## Performances

- ~50 nœuds MeshInstance3D + 3 MultiMesh par niveau : négligeable.
- Le cerveau 2D continue de simuler (coût existant) ; la vue 3D ajoute
  un rendu gl_compatibility léger (géométrie simple, 1 lumière
  ombrée, particules en MultiMesh).
- Captures validées sans erreur headless ni warning sur eveil /
  ronceux / givre ; parity 2D vérifiée (mêmes coordonnées caméra et
  joueur dans les deux modes).

## Limites connues & prochaines étapes

- Les particules sont des quads non billboardés (la caméra de profil
  fixe le rend correctement) ; un passage en `GPUParticles3D` n'est
  pas nécessaire.
- Pas de post-process (Bloom/DoF) : gl_compatibility les supporte
  mal ; les halos texturés remplissent ce rôle.
- `abs()` et variantes renvoient un Variant non inférable : toujours
  annoter `var x: float =` sous warnings-as-errors.
- Le sheet `assets/sprites/joueur_dash.png` reste absent (warning au
  démarrage, pré-existant) ; la carte sprite 5a retombe sur le rig
  blocs tant qu'il manque.
- Évolutions possibles : vertex displacement sur les branches,
  billboard GPU pour la météo si densité augmentée, reflets glace.

## Note DA « Rayman Legends Retold »

Retold (2026, Snowdrop) = 3D intégrale PBR + 7 000 animations
keyframées + volumétriques : hors de portée d'un pipeline
procédural gl_compatibility. Ce que le portage 2.5D en reprend :
profondeur peinte en couches (parallaxe, brume, rayons), éclairage
dynamique chaud/froid (soleil rasant + rim), silhouettes lisses et
organiques, secondary motion (écharpe, squash, tilt), poussière
d'impact et météo — le tout à 60 fps avec la simulation 120 Hz du
cerveau miroitée chaque frame.