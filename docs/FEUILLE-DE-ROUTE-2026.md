# FEUILLE DE ROUTE 2026 — ESCALADE (Godot)

> Document de suivi pour les prochains agents. Mis à jour à chaque jalon.
> Dernière mise à jour : 2026-12-08 (lot « haricot peint » terminé — écran de
> sélection en texture peinte hors-jeu).
> Contraintes permanentes : voir `docs/PROMPT-REFONTE-2026.md` §1 et §8
> (rendu 2026 AAA 2D, hors-ligne, français, pixel art CELESTE REJETÉ,
> grain photographic REJETÉ, ne pas toucher `../escalade/`, ne pas
> ré-exporter `data/niveaux.json`).

## État des lieux (2026-12-08)

- Sous git (branch `main`). Commit jalon : menu complet + haricot géant
  (sélection) + brouillard verrouillage.
- Lot 1 TERMINÉ : menu principal, sélection (arbre 16 niveaux), équipement,
  paramètres, histoire, « tout déverrouiller », retour menu depuis pause/HUD,
  purge des entrées (fix du bug « il faut fermer le jeu pour changer de
  niveau » — à reconfirmer en jeu par l'utilisateur).
- Écran de sélection = haricot géant PEINT (`assets/ui/haricot_selection.png`,
  1920×1080, fond transparent) généré par `tools/generer_haricot_selection.py`
  — remplace le tracé `_draw()` procédural jugé « plan de haricot » par
  l'utilisateur. Repli procédural automatique si le PNG est absent.
- Verrouillage = BROUILLARD (`scripts/ui_brouillard.gd`) au lieu du cadenas 🔒
  (demande utilisateur explicite).

## File des lots (ordre validé par l'utilisateur)

### Lot 2 — MONTAGNE EN PARALLAXE PEINTES (thème aube)  ← TERMINÉ 2026-12-08
- `scripts/fond.gd` : `_construire_images` charge `relief_loin/milieu/proche.png`
  (2400×540) via `_ajouter_relief` (Sprite2D plein format, parallaxe écran
  0.12/0.26/0.46, y verrouillé) ; repli `_crete()` procédural si fichier absent.
- Textures générées par `tools/generer_relief_aube.py` (Pillow) : sommets en
  cloches gaussiennes + dentelure ridée + creux solaire x≈0.80 + matière
  `tuile_roche_falaise` en strates + wash atmosphérique + liseré chaud
  `#eea860` flanc droit. Crêtes : loin 9-28 %, milieu 21-36 %, proche 34-43 %.
- ⚠️ LEÇON DEBUG (bug « sprites invisibles ») : les reliefs rendaient TRÈS
  BIEN mais étaient 100 % masqués par le mur de falaise opaque (z -5, bord
  sup ≈ 38-42 % de l'écran) car les crêtes des anciennes textures étaient à
  49-90 % de la hauteur. Toute nouvelle couche de fond DOIT monter au-dessus
  de cette ligne. Captures : `captures/r2_reliefs.png` (après) vs
  `r2_avant_eveil.png` (avant).
- Bandes de brume (`NoeudBrume`) repositionnées sur les jonctions : 0.27 /
  0.40 / 0.52 de VH. Régression thème procédural (« vent ») validée.
- Pour un autre thème : copier/adapter `tools/generer_relief_aube.py`
  (changer palettes + paramètres de crête) — voir manque 5 ci-dessous.

### Lot « haricot peint » (écran de sélection)  ← TERMINÉ 2026-12-08
- Demande utilisateur : le haricot `_draw()` procédural ressemblait à un
  « plan de haricot » ; refonte « propre et professionnel » inspirée de 2
  images de référence (haricot géant illustré : tige torsadée segmentée,
  contour sombre, grandes feuilles pointues, vrilles spirales, fleurs roses
  5 pétales, gousses pendantes, motte de terre, nuages, château sur nuage).
- Méthode validée par le projet (même pattern que lot 2) : texture PNG peinte
  hors-jeu via Pillow, **pas** d'amélioration du tracé procédural.
- `tools/generer_haricot_selection.py` : canvas 1920×1080 (= ×2 le repère
  logique 960×540), suréchantillonnage ×4 + LANCZOS, fond transparent,
  seed 7 (déterministe). Lit les positions des nœuds dans `data/niveaux.json`
  ("arbre") pour que la tige passe sous les boutons. Tronc principal
  (sol→éveil→…→averse→château) + branches ouest (racine/givre/cime) et est
  (faille/éboulement/souffle) ; ombrage cylindrique EN BANDES (ombre gauche →
  corps → lumière droite → liseré chaud `#e8a05a`) ; coutures de torsade ;
  feuilles/nervures, vrilles, fleurs, gousses, haricots dorés (halo discret)
  à cime/souffle ; nuages blancs opaques ; château ×1.3 sur nuage.
- ⚠️ LEÇON : les « rubans hélicoïdaux » sur la tige lisaient « ruban
  adhésif » → remplacés par ombrage en bandes + coutures courbes. Normales
  lissées ±4 px pour éviter les artefacts aux cuspes.
- `scripts/ui_toile_selection.gd` : `_ready()` charge le PNG si présent →
  `_draw()` en mode texture (`draw_texture_rect` + étiquette château) ;
  sinon repli sur l'ancien code procédural (`_tracer_tige` restauré).
  Étiquette « LE CHÂTEAU DU NUAGE » recalée à `(c.x+52, c.y+14)`.
- ⚠️ PosChateau = (480, 44) dans le générateur ET dans `ui_toile_selection.gd`
  — garder aligné. Le brouillard couvre les nœuds verrouillés = normal.
- Regénération : `python tools/generer_haricot_selection.py` (depuis
  `escalade-godot`), puis `--headless --import` avant capture. Capture validée :
  `captures/r8b_selection_haricot.png`.

### Manques §6 du brief — à traiter dans cet ordre (validé « go manques 1-5 »)
1. **Sprites joueur animés** — idle, run, jump, fall, dash, hurt, land.
   Option v1 : animation procédurale (poses + écharpe) avant sprite sheet
   ComfyUI. GROS MANQUE.
2. **Tileset peint plateformes** — repaint/régénération uniforme des tuiles
   existantes (pas de marches visibles, lumière haute-droite).
3. **Normal/height maps** (Laigter) pour l'éclairage 2D.
4. **Post-processing** → passage renderer Forward+ (RTX 5080 dispo,
   justification à donner) ou plugin Lit / bloom SubViewport maison.
5. **Couches parallaxe peintes par thème** (seul le ciel aube existe ;
   10 thèmes « ambiances » dans `data/niveaux.json`).
   (Le lot 2 ci-dessus en est le début pour le thème aube.)

### Après (quand l'utilisateur le demandera)
- Détails 2026 : particules, environnement animé, decals, occluders riches.
- Mécaniques/juice si demandé.
- ⚠️ AUDIO : musique/SFX manquants — hors périmètre graphique, à signaler
  à l'utilisateur, ne pas le faire sans demande.

## Pièges techniques vérifiés (ne pas les re-découvrir)
- `class_name` : le cache global n'est pas régénéré en run direct →
  préférer `preload` dans les nouveaux scripts.
- `StyleBoxFlat` = propriétés (`corner_radius_top_left`), pas de setters.
- `remove_theme_font_override(...)` (jamais `add_theme_font_override("font", null)`).
- GDScript : `for ... in ...:` AVEc deux-points ; `var x := []` obligatoire
  (`:=` seul = erreur de parse).
- Boucle captures : `godot.exe --path . -- --capture=... --capture-attendre=4.0
  [--niveau=id] [--ecran=menu|selection|equipement|parametres] [--demo] [--pause]`
  puis `--headless --import` après ajout d'assets ; vérifier via view_images.
- La sauvegarde utilisateur contient d'anciens records de test → affichage
  clampé avec `mini()` (déjà fait).

## Journal des sessions
- 2026-12-07→08 : lot 1 (menu, sélection, équipement, paramètres, histoire,
  tout-déverrouiller) + fix changement de niveau (purge entrées + bouton HUD)
  + haricot géant (ui_toile_selection) + brouillard (ui_brouillard).
- 2026-12-08 : lot 2 — debug « reliefs invisibles » (diagnostic : masqués par
  le mur, pas un problème de rendu) + régénération des 3 textures de relief
  avec crêtes hautes + repositionnement brumes + archive du générateur
  (`tools/generer_relief_aube.py`). Captures r2_reliefs / r2_regression_vent.
- 2026-12-08 : lot « haricot peint » — refonte de l'arbre de sélection en
  texture Pillow (`tools/generer_haricot_selection.py` →
  `assets/ui/haricot_selection.png`) + `ui_toile_selection.gd` en mode
  texture avec repli procédural. Recherches 2D appliquées (Hollow Knight :
  séparation par valeurs, Ori : lumière peinte, Dead Cells : lisibilité).
  Capture validée : r8b_selection_haricot.png.