# FEUILLE DE ROUTE 2026 — ESCALADE (Godot)

> Document de suivi pour les prochains agents. Mis à jour à chaque jalon.
> Dernière mise à jour : 2026-12-08 (fin du lot 1 — menu/sélection/brouillard).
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
- Écran de sélection = haricot géant : tiges tressées épaisses, grandes
  feuilles, fleurs roses, haricots dorés aux sommets, château du nuage.
- Verrouillage = BROUILLARD (`scripts/ui_brouillard.gd`) au lieu du cadenas 🔒
  (demande utilisateur explicite).

## File des lots (ordre validé par l'utilisateur)

### Lot 2 — MONTAGNE EN PARALLAXE À PARTIR DES TUILES/ASSETS  ← EN COURS
- Remplacer les crêtes procédurales `_crete()` de `scripts/fond.gd` par une
  pile de couches (Parallax2D recommandé) : ciel peint (`aube_ciel.png` bon)
  → reliefs lointains → reliefs moyens → premier plan (branche ComfyUI
  `aube_premier_plan_branche_00001.png`) + brume existante conservée.
- Bases de matière : `assets/textures/tuile_roche_falaise.png`,
  `tuile_roche_massif.png`. Thème aube en vitrine d'abord.
- Uniformité stricte : lumière unique haute-droite, valeurs séparées par
  profondeur, pas de grain photographic, pas de segments visibles.
- Captures avant/après OBLIGATOIRES + présentation avant de continuer.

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