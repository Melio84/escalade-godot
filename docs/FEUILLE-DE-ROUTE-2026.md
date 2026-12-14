# FEUILLE DE ROUTE 2026 — JAKOBOU, ex-ESCALADE (Godot)

> Document de suivi pour les prochains agents. Mis à jour à chaque jalon.
> Dernière mise à jour : 2026-12-13 (polish DA suite 4 : banding ronceux,
> luminosité nuage, couture Dents, artefact glace GIVRE, fondu neige
> caméra — voir section « 2026-12-13 — Polish DA suite 4 »).
> ⚠️ Le jeu s'appelle désormais **JAKOBOU** (« Jacques au bout » — arbitrage
> utilisateur 2026-12-12) ; `project.godot` et le titre du menu sont à jour.
> Le dossier/repo `escalade-godot` et le script de lancement ne sont PAS
> renommés (aucune demande explicite en ce sens).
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

### 📝 NOTE utilisateur (2026-12-12) — décors par SECTEUR, pas par niveau
> « Pour les niveaux, il ne faudrait pas changer le thème à chaque niveau
> mais le faire par sections/secteur. » — À implémenter PLUS TARD (noté ici,
> pas fait) : regrouper les thèmes par secteur (ex. I+II = aube, …) au lieu
> d'un thème par niveau. Concernera `data/niveaux.json` (bloc images/thème)
> et l'assignation dans `niveau_3d.gd` / `fond.gd`.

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

### Lot « révision organique du haricot »  ← TERMINÉ 2026-12-08
- Retour utilisateur : « évite les formes en Z, plus organique, élargis le
  tronc, niveaux sur une feuille du gros tronc, branches épaisses qui
  s'affinent vers la pointe ».
- `tools/generer_haricot_selection.py` révisé :
  - Tronc = S-courbe LISSÉE hors des nœuds (`ctrl_tronc`, 10 points),
    élargi `Tige(ctrl, 42.0, 22.0, renflement=2.0)` au lieu des segments en Z.
  - Branches naissent du tronc via `point_tronc_a_y()` (attaches à y=158 ouest
    / y=172 est, décalées ±0.2) — plus de raccord anguleux.
  - Branches effilées : `Tige(..., 20.0, 4.5)` SANS renflement, vrilles aux
    pointes.
  - NOUVEAU : `noeud_sur_feuille(draw, tige, noeud, taille, vrille_p)` —
    chaque nœud de niveau repose sur une grande feuille-terrasse (pétiole
    `troncon_vers` + `feuille(..., L=88*taille)`).
  - `feuille()` a un nouveau paramètre `sens=1` (courbure = 0.22*L*sens) —
    INDISPENSABLE sinon les feuilles gauches courbaient vers le haut.
  - Nuages ceinturant le tronc (pas seulement au château).
  - Ordre de peinture : nuages → branches (avant tronc) → tronc → habiller →
    nœuds-sur-feuilles → motte → haricots dorés (cime/souffle) → château.
- ⚠️ L'id du niveau est `"evroulement"` (typo présente dans les données,
  ne pas « corriger » en "eboulement").
- Capture validée : `captures/r9b_selection_organique.png`
  (avant = `r8b_selection_haricot.png`). Reste optionnel : variations de
  teinte des feuilles, densité du haut près du château.

### Fix bug « écran vide » au changement de niveau  ← TERMINÉ 2026-12-08
- Symptôme utilisateur : après avoir fini un niveau, changer de niveau depuis
  le menu affiche parfois un écran vide.
- Cause racine : `_sur_sortie` (`scripts/niveau.gd`) laisse le voile de
  transition coulissant à x=0 (recouvre tout l'écran) et `charger_niveau` ne
  le remettait jamais hors écran → le nouveau niveau était masqué.
- FIX : dans `charger_niveau`, après `_creer_overlays()` si besoin :
  `voile.color = Utl.hc(theme.get("prof", "#160a18"))` +
  `voile.position = Vector2(Donnees.vw, 0.0)` (remise à zéro hors écran).
- Garde défensive `scripts/hud.gd` : `if lab_haricots == null: return` /
  `if lab_chrono == null: return` (SCRIPT ERROR réel : signal
  `haricots_changes` émis par `charger_niveau` avant `construire()`).
- `scripts/main.gd` : `_retour_menu()` rafraîchit la sélection
  (`menu.ouvrir_ecran("selection")` si `etat == "selection"`).
- Diagnostic rejouable : flag `--test-bug-selection` (scénario
  finir niveau → bilan → menu → changer de niveau, force
  `voile.position = Vector2.ZERO` à t=3.0). Captures : avant
  `captures/dbg_bug_selection.png`, après `captures/dbg_fix_voile.png`.

### Prompts sprites joueur  ← DOC CRÉÉE, EN ATTENTE DU CHOIX PERSO
- `docs/PROMPTS-SPRITES-JOUEUR.md` : prompts ComfyUI complets + §2 « CHOIX À
  FAIRE PAR L'UTILISATEUR » (profils A/B/C par ligne : silhouette,
  proportions, vêtements, écharpe, cheveux, teintes ; recommandations
  marquées : profil A, silhouette A 1:2, salopette A, écharpe rouge-orangé).
- ⚠️ NE PAS générer les sprites sans que l'utilisateur ait fait ses choix.

### Note DA (2026-12-08, consignée 2026-12-09)
- « Aligner les graphismes généraux avec ceux de Jacques » : la DA de
  référence = le rendu des poses Jacques (peinture douce, palette aube,
  rim light haute-droite). Guide les lots suivants (tileset, parallaxe,
  menu, particules).

### Manques §6 du brief — à traiter dans cet ordre (validé « go manques 1-5 »)
1. **Sprites joueur animés** — idle, run, jump, fall, dash, hurt, land.
   INTÉGRÉS DANS GODOT (2026-12-09) : mode sprite par défaut dans
   `scripts/joueur.gd` (AnimatedSprite2D + AnimationPlayer, repli
   procédural conservé), captures idle/run/jump/fall validées en jeu.
   Restent : régénérations `falling`+`dash` (utilisateur). Cycle run doublé
   à 10 frames via in-betweenings optical flow (fluidité validée, §3 quater).
   Détails : `docs/PROMPTS-SPRITES-JOUEUR.md` §3 ter + §3 quater.
2. **Tileset peint plateformes** — repaint/régénération uniforme des tuiles
   existantes (pas de marches visibles, lumière haute-droite).
3. **Normal/height maps** (Laigter) pour l'éclairage 2D.
4. **Post-processing** → passage renderer Forward+ (RTX 5080 dispo,
   justification à donner) ou plugin Lit / bloom SubViewport maison.
5. **Couches parallaxe peintes par thème** (seul le ciel aube existe ;
   10 thèmes « ambiances » dans `data/niveaux.json`).
   (Le lot 2 ci-dessus en est le début pour le thème aube.)

### Retour utilisateur « PLUS TARD » (après manques 1-5) — noté 2026-12-08
- « Le graphisme des NIVEAUX et des PARTÍCULES est encore trop basique »
  → lot détail des niveaux : particules enrichies (plus de variété,
  traînées, lueurs), décors de bord (vignettes de sol/murs peints), decals
  (mousses, fissures, traces), environnement animé subtil.
- À planifier APRÈS la file manques 1-5 validée.

### Après (quand l'utilisateur le demandera)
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
- 2026-12-08 bis : révision organique du haricot (S-courbe lissée, tronc
  élargi 42→22, branches effilées 20→4.5, nœuds sur feuilles-terrasses L=88,
  nuages ceinturant le tronc) + FIX bug « écran vide » (remise à zéro du
  voile dans `charger_niveau`, gardes HUD, refresh sélection au retour menu,
  scénario `--test-bug-selection`) + création `docs/PROMPTS-SPRITES-JOUEUR.md`
  (prompts ComfyUI + choix du perso à faire par l'utilisateur).
  Captures : r9b_selection_organique.png, dbg_fix_voile.png.
- 2026-12-09 : sprites Jacques — évaluation des poses générées par
  l'utilisateur (✅ idle/run×5/walk/jump/land/hurt ; ⚠️ falling en dérive de
  style ; ⏳ dash à refaire) + création du pipeline détourage local
  `tools/detourage_jacques.py` (fond gris + ombres peintes + halo soleil →
  RGBA normalisé 96×96) + sprite sheets `assets/sprites/joueur_*.png` +
  aperçus `captures/jacques_pipeline/`. Recommandation fluidité transmise :
  rig skeletal 2.5D (méthode Dead Cells) + secondaire procédural (écharpe/
  cape en verlet) plutôt que plus de frames IA ou interpolation d'images.
  À faire ensuite : intégration Godot + capture `--demo`.
- 2026-12-09→10 : mission DA — première itération REJETÉE par
  l'utilisateur puis entièrement effacée (4 commits DA retirés, HEAD
  restauré à `bb07e44`, DemoDA/assets/bible/captures supprimés,
  journaux restaurés). Référence confirmée : **Rayman Legends RETOLD
  (2026, Snowdrop)** pour le RENDU et L'ANIMATION uniquement — univers
  dark/magic/humour, palette et niveaux de détails conservés. Outils
  installés et vérifiés : FFmpeg 9.1 (winget), Krita 5.3.5 portable
  (workspace `outils/` ; winget KDE.Krita bloqué UAC 0x800704c7),
  Sculta 0.4.6 (npm `sculta-3d`, CLI + MCP). Brief complet, prompt v2
  ajusté et inventaire des skills : `docs/PROMPT-DA-2026-RENDU.md`
  (NON commité — l'utilisateur décide). Prochaine session : démarrer
  par §6 de ce document, confirmer les questions ouvertes AVANT
  production.
- 2026-12-10 (nuit, non supervisée) : mission DA — réponses §6 confirmées
  par l'utilisateur (référence = niveau I « éveil » ; animation hybride
  Skeleton2D + poses ComfyUI ancrées sur l'idle ; HD oui ; validation avec
  RÈGLE D'ARRÊT sur génération ratée : bruit/image en boucle → stop, pas
  de spam ; commits locaux dès que nécessaire). FAIT : commit docs
  `5893a59` (repo vérifié SANS remote) ; analyse HD (framebuffer déjà
  natif 1080p ; `viewport_scale=2.0` testé sans effet puis retiré ; le HD
  réel = assets raster ×2 — consigné dans project.godot) ;
  `tools/detourage_jacques.py --hd` + `tools/inbetweens_run.py --cell=192`
  → sheets HD 192×192 (`joueur_*_hd.png` + `joueur_run10_hd.png`) depuis
  les raws ComfyUI existants ; `scripts/joueur.gd` détecte les sheets HD
  automatiquement (même taille logique, densité ×2, repli 96 conservé) ;
  capture Éveil vérifiée (diff pixel = zone joueur uniquement ; seul
  warning attendu = `joueur_dash_hd` jamais régénéré). ⚠️ OBSERVATION :
  lisibilité du joueur faible sur le mur sombre-chaud d'Éveil → à traiter
  au lot éclairage (rim light, contraste de valeurs — §2 du prompt DA).
  NON FAIT volontairement : aucune génération d'image (ComfyUI = serveur
  lancé par l'utilisateur). Plan complet + prompts ComfyUI prêts (poses
  run/jump/dash/falling différenciées, tuile 4096, ciel 2048, créatures
  ambiantes) : `docs/PLAN-PRODUCTION-DA-2026-12-10.md`. Captures :
  `r_hd_avant.png` / `r_hd_zoom2.png` / `r_hd_comparaison_joueur.png`,
  aperçus `captures/jacques_pipeline/apercu_poses_hd.png` +
  `apercu_run_hd.gif`.
- 2026-12-10 (nuit 2, non supervisée) : mission DA — reprise après handoff.
  FAIT : workflows ComfyUI de l'utilisateur récupérés via l'API HTTP du
  serveur (`GET /userdata?dir=workflows` puis `GET /userdata/workflows%2F<nom>`
  — le `%2F` est obligatoire, sinon 404) → `tools/comfy/wf_img2img.json`
  (« image to image with prompt », MiniMax H3 img2img + Prompt Enhancer
  Qwen3.5) et `tools/comfy/wf_qwen_t2i.json` (« qwen text to img »).
  Graphe API reconstruit à l'identique (réglages du live de l'utilisateur :
  KSampler steps 11 / cfg 1.8 / euler / simple / denoise 1.00 ; resize
  « scale total pixels » 8 MP ; PE activé) → `tools/comfy/gen_pose.py`
  (upload ancre idle + POST /prompt + polling + options `--megapixels`
  et `--no-pe`). Ancre `jacques_anchor_idle.png` uploadée dans input/.
  ⛔ INCIDENT (règle d'arrêt appliquée) : 1ʳᵉ génération (runA_contact)
  acceptée et exécutée ~20 min (GPU 8→47 %, VRAM 15,6/16,3 Go) puis le
  serveur ComfyUI a DISPARU (connexion refusée, aucun processus Comfy/
  python restant, logs inaccessibles — dossier hors périmètre de lecture).
  Cause probable : épuisement RAM/VRAM (RAM libre ≈ 0,9 Go avant lancement ;
  pipeline complet = UNet 21 Go + CLIP 32B 25 Go + PE 9B en même temps).
  AUCUNE régénération enchaînée (consigne utilisateur). Aucune image
  produite. À la reprise : relancer ComfyUI (utilisateur) puis relancer
  `gen_pose.py` ; si rechute → proposer `--megapixels 4` (note du workflow)
  et/ou `--no-pe` (l'option existe, default = réglages de l'utilisateur).
- 2026-12-10 (nuit 5, diagnostic 2D → RÉSOLU) : mission DA — mystère
  « reliefs peints quasi invisibles en 2D » élucidé. CE N'EST PAS un bug
  shader/alpha/échelle : mesures pixelielles (`calib_loin0` dy=0 vs
  `sky_only`) montrent que le sprite se dessine correctement (corps
  saumon visible game y 60..230) et que TOUT ce qui est sous y≈230 est
  identique avec ou sans relief → c'est la GÉOMÉTRIE DE NIVEAU (falaise,
  layer 0 / z=-5) qui occupe le bas ~57 % de l'écran (sommet falaise
  ≈ 43 %). Le cadrage 2D, trop serré, ne peut donc pas montrer la DA
  « aube » stratifiée (bande d'or à 62 % derrière la falaise) ; c'est le
  mode 2.5D (cadrage large, défaut utilisateur) qui porte la
  stratification. DÉCISIONS : `fond.gd` dy du relief lointain = 117
  (crête peinte ≈ 33 % de l'écran → bande saumon lisible au-dessus de la
  falaise dans la fenêtre ciel) ; dy milieu/proche = 700 (hors cadre en
  2D, commenté dans le code) ; ciel inchangé (k=1.55, couverture plein
  cadre conservée). CONTRÔLE NON-RÉGRESSION : capture 2.5D
  (`r_chk25d.png`) strictement identique à la capture validée
  `r_val_25d_peintre.png`. Captures diagnostic : `r_fix2d_loin117.png`
  (2D avec bande de relief). ⛔ Aucune génération d'image (VRAM toujours
  bloquée ≈ 15,4/16,3 Go — règle d'arrêt appliquée) ; prompts reliefs v2
  prêts dans `docs/PROMPTS-QWEN-RELIEFS.md`. COMMIT : lot HD sky
  (`aube_ciel.png` Qwen 2048×1152 + `aube_branche_hd.png` +
  `tuile_roche_peinte_2048.png` strates mur peint + `falaise.gd` +
  `data/niveaux.json`) + `scripts/fond.gd` (dy + fix ciel 1.55) + docs
  prompts. ARCHIVES laissées untracked (doublons de l'historique git) :
  `aube_ciel_v1old.png`. QUESTIONS OUVERTES (accord utilisateur requis) :
  (a) mode 2D = repli : le laisser tel quel OU recadrer le ciel (or à
  ~35 %) au prix du bleu nuit haut + couverture plein cadre ;
  (b) rig Jacques : 4 images générées pour cohérence d'animation 3D ?
  (c) lot monde vivant (créatures ombreuses + spores, rim light joueur).
  Piège consigné : ne pas confondre « occlusion par le niveau » et
  « bug de rendu des reliefs » — toujours comparer une capture relief
  ON vs relief OFF avant de suspecter un shader.
- 2026-12-10 (nuit 5bis, lot Jacques 3D + décor) : arbitrage utilisateur
  (« perso 3D + vrai 2.5D, décor beau et récent » ; « fais au mieux ») et
  audits facts : poses MiniMax cohérentes mais fragiles en sprites ;
  16 GLB ComfyUI = 77 k–455 k sommets SANS skin ni animation (inutilisables
  en l'état) ; vues front/back hors-série. Décision : rig procédural 3D
  comme rendu PRINCIPAL du 2.5D ; la carte sprite peinte (sheets générés)
  n'est plus un repli automatique : option de sauvegarde « carte_jacques »
  (défaut false) ; les poses MiniMax restent RÉFÉRENCE de poses futures.
  FAIT (`joueur_3d.gd`) : membres 2 segments (cuisse/tibia, haut/avant-bras)
  balancés en rotation.z = plan écran de la caméra de profil (bug d'axe
  corrigé : rotation.x = profondeur = faux pas de côté) ; cycle de course
  synchronisé à la DISTANCE parcourue (cadence = vitesse réelle) ; poses
  fusionnées par lissage exponentiel (idle/marche/course/montée/chute/dash/
  hurt + absorption d'atterrissage 0.18 s) ; cape 2 panneaux flottante
  (flottaison par vitesse/air) ; proportions relibées sur la référence
  idle test (torse rayon 0.5→0.26 × pw, tête 0.42→0.20 × pw, pivot tête
  ph×0.92) ; couleurs = skin actif INCHANGÉES (cosmétique établie).
  FAIT (`niveau_3d.gd`) : `_creer_props` = roches 3D déterministes sur les
  arêtes praticables (derrière le plan de jeu, jamais occlusantes). FAIT
  (`main.gd`) : option `--zoom=N` (divise la size caméra ortho, captures
  diagnostic uniquement). CONTRÔLES : captures r_rig2_run (pose de course
  lisible, cape/écharpe en flottement), r_fin_25d et r_fin_2d sans
  régression, zéro SCRIPT ERROR. Piège consigné : sous `--zoom=N`, le
  clamp vertical de caméra déframe les captures idle (symptomatique
  diagnostic, le jeu normal est correct). COMMIT `09b744a`. PROCHAINES
  Étapes : polissage lumière/rim sur le rig, décor avant-plan (branches,
  spores), généralisation autres thèmes (accord requis). 2026-12-10 (soir, lot apparence + orientation Jacques 3D) : poursuite
 « améliore animation/apparence » (référence = idle test, profil). FAIT
 (`data/niveaux.json`) : skin alpiniste re-aligné idle test (tunique verte,
 foulard orange-rouge, cheveux châtien, peau, bottes + ceinture cuir, cape
 verte) — le 2D recoit la meme palette (r_2d_chk sans régression). FAIT
 (`joueur_3d.gd`, lot precedent) : ceinture + bobine de corde hanche, cape
 re-proportionnée (panneau haut court + panache), coudes fléchis au
 phasiage vrai, bob vertical torse (2×/cycle course, respiration idle),
 contre-inclinaison tête, flare cape + flottement chute. CE LOT (orientation) :
 le rig faisait face caméra de plain-pied → la racine passe en lacet 3/4
 yaw = face×(π/2 − 0.42) lissé (lerp_angle, demi-tour nerveux) : corps de
 profil vers le regard comme la référence, visage encore lisible ; membres
 basculés rotation.z → rotation.x (plan sagittal : une fois la racine en
 lacet, X local ≈ axe écran → foulée avant/arrière de profil ; miroir
 porté par le lacet, plus de ×face) ; inclination penche vers l'avant du
 regard (axe X local) ; nod + cape sur X local. CAPTURES : r_yaw_idle
 (profil 3/4, visage/capuchon/ceinture lisibles), r_yaw_run/r_yaw_run2
 (poses aériennes lisibles : corps penché, jambes repliées, écharpe
 traîne derrière), r_s2 (saut nerveux), zéro SCRIPT ERROR ; 2D contrôlé.
 RESTE À VERIFIER : foulée au sol non capturée (la démo saute tôt) —
 signes sûrs par construction (opposition bras/jambes alternée préservée,
 genoux fléchis vers l'arrière dans tous les états) ; recontrôler à la
 prochaine boucle de captures. Piège consigné : après un changement de
 lacet racine, toute rotation.z restante sur un membre/tête/cape devient
 un roll/profondeur — revérifier les axes à chaque refonte d'orientation.

2026-12-10 (nuit, lot affinage rig + monde vivant) : poursuite « affine ton
modèle au plus ressemblant » + intégration des assets créatures déjà générés
(PILIER : ne pas régénérer, assets validés propres). FAIT (`joueur_3d.gd`,
suite du lot orientation) : crâne/calotte resserrés, nez, 4 mèches en
bataille + nuque, capuchon = sphère écrasée, panache cape à 3 dents
déchiquetées, flare cape augmenté (idle 0.42 / marche 0.60 / course 1.00),
cibles cape relevées ; captures r_affine_idle + r_vivant6 (zoom Jacques)
valident profil 3/4 lisible, cape déchirée, rim chaud. FAIT (`niveau_3d.gd`,
monde vivant) : `_creer_creatures` (jusqu'à 6 Sprite3D ombreux posés sur les
plateformes, z -7…-11, miroir aléatoire, bob/sway dans `_maj_monde_vivant`),
`_creer_spores_ambiantes` (MultiMesh 56 quads halo additif or #ffd9a0 / cyan
#7fe8e0, twinkle + dérive, yy dérivé du profil `_y_profil`), `_creer_rim_joueur`
(OmniLight3D #ffd9a0 0.55/6.0 sans ombres suivant Jacques). CAUSE RACINE du
« rien ne s'affiche » consignée : en style « roche », niveau.gd scinde les
plateformes en colonnes de 16 px → le filtre « sols > 70 px » sur les solides
ne matchait JAMAIS (supports=0) ; correction = lire les rects D'ORIGINE des
`massifs` (+ solides non scindés) ; diagnostic par prints temporaires DBG
(retirés après correction). Spores initialement invisibles = halo trop petit
/discret noyé dans la roche → sc 0.38…0.80, alpha plancher 0.45, z rapproché
(-1.5…-6). CAPTURES : r_vivant4 (supports=0 diagnostic), r_vivant5 (créatures
OK), r_vivant6 (spores + rim OK), zéro SCRIPT ERROR ; imports `.import` des
créatures commités. PROCHAINES ÉTAPES : branche premier plan (asset branche_2k,
détourage à arbitrer — fond noir inadapté au luminance, envisager Krita),
foulée au sol à recontrôler, généralisation autres thèmes (accord requis).

2026-12-10 (nuit 2, lot rendu/mouvement Jacques v2) : poursuite « améliore
le rendu et le mouvement de Jacques » (tâche unique demandée ; créatures
statiques/sans collision consignées pour le lot suivant ; aucun outil
externe installé — le rig procédural + Sculta suffisent, UniRig/dream loop
non requis pour l'instant). FAIT (`joueur_3d.gd`) : (1) membres boîtes →
capsules (cuisse/tibia/haut-bras/avant-bras, joints recouverts par
chevauchement, radial 8–10 segments), mains → sphères « mitaines » —
silhouette souple style plateforme moderne, palette inchangée ; (2) NOUVEAU
pivot cheville par jambe : la botte compense la pente tibia (hanche −
genou) → semelle à plat à l'appui, clamps ±(0.65/0.45) pour garder
pointe/talon vivants au swing ; (3) roll latéral de foulée sur la racine
(sin(phase)×0.035×facteur vitesse, uniquement au sol en course) ; (4) cape :
flottement secondaire en lacet (sin(tps×2.7), amplitude ∝ flare). CAPTURES :
r_jacq_idle4k (gros plan validé : capsules, capuchon, foulard, rim chaud),
r_jr_t1.4/1.7/2.0 (course : poussière de foulée, cape au flottement,
foulée lisible), zéro SCRIPT ERROR. PIÈGES consignés : (a) GDScript — une
expression sur plusieurs lignes exige un backslash `\` en fin de ligne
(continuer avec `*` = Parse Error qui fait tomber TOUT le projet en
compilation ; vérifier le log après chaque edit multi-lignes) ; (b) méthode
validation : `--resolution 2560x1440` avant `--` donne des captures plus
nettes pour juger le rig (`--zoom=N` reste déframing idle) ; la démo saute
tôt → capturer la course entre 1.4 et 2.0 s. COMMIT à venir. PROCHAINES
ÉTAPES : créatures vivantes (réactions/bob plus ample ou collision
sensorielle — accord), décors (lot séparé), branche premier plan (Krita).

2026-12-10 (fin de nuit, arbitrage utilisateur) : l'utilisateur recule le
décor — **objectif unique : Jacques parfait** (rendu 3D/2.5D fidèle au dessin
idle, particules, dash) avant tout le reste. Document de passation créé :
`docs/PROMPT-JACQUES-PARFAIT-2026-12-10.md` (missions, lectures, diagnostic
ressemblance + particules/dash, file d'attente différée dont le scintillement
de l'arrière-plan éveil et le rendu des plateformes, protocole captures,
pièges, definition of done). Prochain lot = ce document, dans l'ordre.

2026-12-10 (nuit 3, lot « Jacques parfait » exécuté — brief
`PROMPT-JACQUES-PARFAIT-2026-12-10.md`) : rendu 3D/2.5D de Jacques
réélancé d'après le dessin idle. FAIT (`joueur_3d.gd`) : (1) proportions
tête ≈ 1/6 (crâne pw*0.13, cou peau ajouté, tête pivot y=1.98), torse
capsule, membres fins, épaules ±pw*0.26 ; (2) ceinture fine + grosse
bobine de corde à la hanche (disque face caméra + déroulé pendouillant) ;
(3) cape longue reconstruite (pivot 1.66/−pw*0.24, panneau haut
pw*0.55 + panneau bas pw*0.78 en trapèze, panache incliné, 5 dents
déchiquetées) + lacet additionnel LISSE vers −0.5×face : sous le lacet
3/4 de la racine la largeur cape était compressée à ~40 % (panneau de
bord) ; (4) cheveux : calotte REMONTÉE au-dessus des yeux (position
0.14, rayon pw*0.136) — le bonnet inférieur du crâne peau laissait une
« bande crème » au niveau du cou/visage ; 6 mèches en bataille + nuque ;
(5) matériaux roughness ≥ 0.93 (anti-spéculaire crème) ; (6) écharpe en
ruban plat effilé (0.18→0.06) avec traîne synthétisée ondulante à
l'arrêt (le scarf[] du cerveau s'effondre sans déplacement) ; (7)
poussière retravaillée : teinte roche chaude variée, modes atterrissage /
foulée / streaks de dash orientés ; (8) dash : afterimages = 4 fantômes du
rig (capsules/sphères unshaded ADD) cyan SATURÉ (0.35,0.75,1.0) alpha
0.28→0.07 — la teinte pâle cumulée en ADD saturait au blanc ; (9) idle
vivant : regard qui oscille, mèche animée. FAIT (`niveau_3d.gd`, helper
3D — consigné) : RimChaud déplacé DERRIÈRE le joueur (z −1.7 au lieu de
+2.2) : placé côté caméra il sur-exposait la peau crème jusqu'au blanc
(visage sans yeux lisibles) ; derrière il fait un vrai rim chaud sans
toucher le visage. Gameplay/contrôles/physique et palette INTOUCHÉS.
CAPTURES : jp_v2/v3 idle+run, jp_v3 saut (hook démo), jp_v3_dash (chute,
corps horizontal = spin de mort, écharpe à l'envers = cohérent),
jp_v4_dash au sol (fantômes cyan lisibles) ; zéro SCRIPT ERROR ; hook
temporaire main.gd (saut 1.2 s / dash 1.0 s) REVERTÉ avant commit —
diff limité à joueur_3d.gd + niveau_3d.gd. PIÈGES consignés : la démo
saute au premier gouffre ~1.3 s → capturer un dash au sol avant 1.2 s ;
--zoom=N déframe ; échantillonnage pixel + crop manuel pour juger le
rig (détection auto couleur inefficace, éclairage 3D). DO D ATTEINT
(captures comparées au dessin idle, particules + dash retravaillés,
zéro erreur, journal + commit). PROCHAINES ÉTAPES : file différée §6
(décors etc.) — ACCORD UTILISATEUR REQUIS avant d'y toucher.

2026-12-10 (nuit 3, lot Jacques — cycle 2) : demande utilisateur «继续
améliorer Jacques » + bug : **pose chute en pleine course sur plateformes
non lisses**. Diagnostic : le cerveau (120 Hz) recalcule `au_sol` chaque
tick ; sur toit organique / colonnes de roche `_bouge_axe_marche` le fait
vaciller image après image → le rig miroitait la pose aérienne (montée/
chute) + pulses d'étirement + « atterrissages » complets à chaque bosse.
FAIT (`joueur_3d.gd`, gameplay/physique intouchés — hystérésis VISUELLE
du miroir seulement) : (1) membres `_air_t` (temps continu en l'air) et
`_w_air` (rampe 0.15 s) ; la pose aérienne est un BLEND progressif depuis
la pose au sol (course/marche/idle) plutôt qu'un branchement brutal sur
`not au_sol` ; (2) atterrissage complet (éventail 12 + genoux 0.18 s)
gated `_air_t > 0.12` — les micro-vols ne déclenchent qu'un puff de
foulée ; (3) étirement aérien gated `_air_t > 0.10` × `_w_air`. AMÉLIORATIONS
ressemblance idle : masse capillaire « mèche en bataille » élargie
(calotte pw*0.150 × 0.22, mèches 0.105 × 0.19+, bas de calotte toujours
au-dessus des yeux), mèches latérales sur les CÔTÉS du crâne (première
position frontale = masque orange sur le visage, repositionnée y −0.07 /
z +0.01), ruban d'écharpe élargi (0.22→0.07 effilé). CAPTURES : jp_v5
run/saut/t3 (aucune régression, pose aérienne intacte sur vrai saut),
jp_v6 idle/run, jp_v8 tête ; zéro SCRIPT ERROR au repos. PIÈGE consigné :
GDScript interdit de réutiliser dans un bloc interne un nom déjà déclaré
au niveau fonction (« There is already a variable named "cb" declared in
this scope », ligne 286) — la compilation TOMBE ENTIERE (tous les scripts
dependants) ; vérifier avec `--headless --check-only --script` après chaque
edit. Note utilisateur : test fréquent sur le niveau 1 (éveil) — toutes
les captures de ce lot faites sur éveil. PROCHAINES ÉTAPES : file §6
(décors) — accord utilisateur requis ; sinon autres passes Jacques
(ex. lisibilité du visage à l'écran, hem de cape).

2026-12-10 (nuit 3, lot Jacques — cycle 3, passes d'affilée) : arbitrage
utilisateur : **garder les plateformes organiques** (les horizontaliser
« réglait » le bug de chute au prix du charme) → le bug reste corrigé
côté rig (hystérésis cycle 2) et le charme organique rendu par passes
consécutives (`joueur_3d.gd`) : PASSE A charme organique — micro-rebond
`_bump_y` (−0.035 u lissé) quand le sol vacille < 0.12 s sous les pieds,
cadence poussière de foulée étendue aux frames de vacillement,
contrapposto idle (roll sin 0.015) ; PASSE B lisibilité visage — yeux
0.055 × 0.10 à z pw*0.15 (à ~90 px l'œil 0.05 u passait sous le pixel),
nez avancé pw*0.16 ; PASSE C ourlet de cape — dents [0.14, 0.30, 0.18,
0.34, 0.20] + rotations variées (déchiqueté lisible) ; PASSE D appui
lent vivant ; PASSE E follow-through cape — `_cape_imp` 0.6 à l'atterrissage
franc, décroissance 2.2/s, ajouté à rotation.x ; PASSE G motion
secondaire des mèches — `_mèches_list` [mesh, rot_z_base], sin déphasé
×0.05 (la masse capillaire ne fige plus). CAPTURES : jp_v9 idle/run/land,
zéro SCRIPT ERROR ; pose aérienne déjà validée jp_v5 (pas re-capturée —
règle d'arrêt anti-itération sans intérêt). PROCHAINES ÉTAPES : file §6
(décors) — accord utilisateur requis ; sinon autres passes Jacques
(visage à l'écran, hem, regard pendant le dash).

2026-12-10 (nuit 3, lot Jacques — cycle 4, passes d'affilée) : PASSE O —
deux pans courts pendants du nœud d'écharpe (boîtes 0.06 × 0.22 à
(±0.10, −0.30, pw*0.06), rot z ±0.25, `_mat_echarpe`, enfants de la tête)
→ le foulard lit comme « noué » (référence idle), plus simple collier ;
PASSE W — flottement latéral de la cape `_cape.rotation.z` sin double
fréquence (temps 3.3 Hz + cycle de foulée × vitesse) → l'ourlet vit sans
être piloté par les bras. Captures jp_v10 idle/run + crops tête/ourlet :
pans visibles, pas de régression (la « bande sombre » du visage est
préexistante et validée v2→v9, pas un artefact v10). Zéro SCRIPT ERROR
runtime (le save_png null du run headless = capture impossible sans
viewport, pas un script jeu). PROCHAINES ÉTAPES : file §6 (décors) —
accord utilisateur requis ; sinon autres passes Jacques (toe-cap
botttes, regard/lean pendant le dash).

2026-12-10 (nuit 3, lot Jacques — cycle 5, passes d'affilée) : PASSE H
regard dash — le flottement idle du regard (sin 0.6 Hz) et des mèches
est remplacé en dash par un regard fixe avant (osc 0.008) et des cheveux
qui filent en arrière (mèche amp 0.16 × 7 Hz, liste ×0.10) → plus de
« hésitation » du personnage en pleine accélération ; PASSE I balanceur
corde — le déroulé de corde à la hanche (`_corde_fin`) se balance avec
la foulée (sin(_phase+0.7) × 0.22 × vitesse) + tressaut d'atterrissage
via `_cape_imp` (follow-through synchronisé cape/corde) ; PASSE J
toe-cap bottes — boîte sombre au avant de chaque botte, teinte DÉRIVÉE
du cuir du skin (×0.55 même teinte, aucun couleur skin ajoutée), bas
aligné semelle. Captures jp_v11 idle + crops pieds/botte : toe-caps
lisibles, pans écharpe OK, zéro SCRIPT ERROR. PROCHAINES ÉTAPES : file
§6 (décors) — accord utilisateur requis ; sinon cycle 6 (respiration
thoracique, stabilisation du regard en course, balancement capuche).

2026-12-10 (nuit 3, lot Jacques — cycle 6) : PASSE X respiration
thoracique — à l'arrêt la capsule du torse (`_torse`) se gonfle/dégonfle
(sin 1.9 Hz ×0.02 sur x/z, lissé) → le rig respire même sans bob ;
PASSE Y stabilisation du regard — la tête annule 40 % du bob vertical en
course (`_tete.position.y = _tete_y0 − bob×0.4`) → le visage ne « rebondit
plus » comme une caméra embarquée ; PASSE Z capuchon vivant — le capuchon
replié suit la moitié du flare de la cape (`_ang["cape"]×0.12`) + sin idle.
Capture jp_v12 idle : rendu intact, zéro SCRIPT ERROR. PROCHAINES ÉTAPES :
file §6 (décors) — accord utilisateur requis ; sinon cycle 7 (cheveux qui
portent au saut, poings, traîne d'écharpe au demi-tour).

2026-12-10 (nuit 3, lot Jacques — cycle 7) : PASSE AA cheveux qui
portent au saut — en montée (vy>0 × `_w_air`) la mèche principale et la
liste de mèches soulèvent (`-air_lift`, 0.16 rad max) → la masse
capillaire traîne la tête qui monte ; PASSE DD poussée de fin de foulée
— en course (vx>30) la cheville de la jambe arrière tend
(`clampf(-hanche,0,0.66)×0.35`, rotation.x+ = orteil bas) → la foulée
pousse le sol au lieu de traîner. Captures jp_v13 run/saut (boxes
recalculées : en démo la caméra pane → le joueur court vers l'écran
(758,808) pleine résolution, saut ~(1080,688)) : foulée lisible, pose
aérienne intacte, zéro SCRIPT ERROR. PROCHAINES ÉTAPES : file §6
(décors) — accord utilisateur requis ; sinon cycle 8.

2026-12-10 (nuit 3, lot Jacques — cycle 8) : PASSE EE flutter de
l'ourlet — les 5 dents de la cape (`_dents_list`) vibrent en sin déphasé,
amplitude portée par la vitesse + tressaut d'atterrissage (`_cape_imp`)
→ l'ourlet claquette en course ; PASSE FF regard oisif — fenêtre lissée
(sin 1.2 s / 7 s) où le regard dérive à l'arrêt → attente vivante ;
PASSE GG ondulation d'écharpe × vitesse (×1.8 max en course) → le ruban
plutôt qu'une règle. PIÈGE re-confirmé : `vx` local n'existe que dans
`_maj_poses`, pas dans `miroir` (utiliser `absf(float(_j.vx))`).
Captures jp_v14 idle/run : intact, zéro SCRIPT ERROR. PROCHAINES
ÉTAPES : file §6 (décors) — accord utilisateur requis.

2026-12-10 (nuit 3, lot Jacques — cycle 9) : PASSE HH poussière de
foulée synchronisée à la PHASE — au lieu d'une horloge détachée
(`_t_pas`, supprimé), deux puffs par cycle de foulée déclenchés au
dépassement de `fmod(_phase, π)` → la poussière naît de la poussée de
chaque jambe arrière et le rythme suit la vitesse variable sans dériver.
Capture jp_v15 run : foulée/écharpe/toe-caps intacts, zéro SCRIPT ERROR.
Bilan du lot : cycles 4→9 commités (`b7eea7c`, `3552133`, `4fdabe2`,
`fcdd35e`, `5afb97d`, + celui-ci) — pans d'écharpe, flottement cape,
regard/cheveux dash, balancier corde, toe-caps, respiration, stabilisation
regard, capuchon, cheveux au saut, poussée de cheville, flutter ourlet,
regard oisif, ondulation écharpe, poussière phase-syncho. File §6
(décors) : accord utilisateur requis — NON entamée.

2026-12-10 (nuit 4, lot Jacques — cycle 10, fidélité au dessin idle) :
PASSE II cape ALLONGÉE — panneau bas 0.50→0.66, panache ×1.24, 7 dents
au lieu de 5 (0.16→0.40, notre vers la cheville comme les bandes
déchiquetées de la réf.) ; PASSE JJ boucles de capuchon — 2 cônes
pendants (CylinderMesh rayon haut 0 — PIÈGE : « ConeMesh » n'existe pas
dans Godot 4, la compilation TOMBE) ; PASSE KK mop hérissé — 3 mèches
arrière/dessus animées avec la liste ; PASSE LL panaches d'écharpe
LONGS au repos (espacement 0.08+0.95f) — le foulard file loin derrière
comme la réf. ; PASSE MM cuir des bottes assombri ×0.78 même teinte
(ombrage dérivé, palette skin intacte) + toe-cap rééquilibré. Captures
jp_v16 idle/run vs idle.png : silhouette proche (panaches, ourlet,
mop), cape qui flare sans raser le sol en course, zéro SCRIPT ERROR.

2026-12-10 (nuit 4, lot Jacques — cycle 11) : PASSE NN empiècement
d'épaules (joug vert fin : la cape pose sur les épaules comme la réf.) ;
PASSE OO ourlets de manche évasés au coude (cônes verts sur les
haut-bras) ; PASSE PP boucle de ceinture (relief cuir sombre face
avant) ; PASSE QQ inertie cape au demi-tour (lacet lissé 8→6/s : le
tissu traîne le corps). Capture jp_v17 idle : intact, zéro SCRIPT ERROR.

2026-12-10 (nuit 4, lot Jacques — cycle 12) : PASSE RR col du foulard
— sphère orange aplatie en z (scale 0.75) enroulée au cou sous le
menton (référence idle : bande épaisse) sans masquer le visage ;
PASSE SS pointe du capuchon replié — cône vert incliné arrière/bas
derrière le capuchon (la réf. a une pointe qui pend). Captures jp_v18
idle + tête : visage dégagé, col lisible, panache long, zéro SCRIPT
ERROR. BÎLOT FIDÉLITÉ (cycles 10-12) : cape allongée 7 dents cheville,
boucles + pointe capuchon, mop hérissé, panaches longs, joug épaules,
ourlets manche, boucle ceinture, col foulard, cuir bottes usé, inertie
cape. File §6 (décors) : accord utilisateur requis — non entamée.
2026-12-11 (nuit 5, lot Jacques — cycle 13, FX mouvement/particules) :
PASSE TT1 atterrissage ONDÉE — à l'atterrissage franc (_air_t>0.12) 4
puffs horizontaux (mode «ondée» nouveau dans _pousser, elong 2-3.2, vx
±, col #c9a077) : la poussière roule au lieu de sortir en boule ;
PASSE TT2 gratte au sol pendant le dash — 1 puff force 1.2 toutes les
0.05 s au sol, la semelle racle le terrain ; PASSE TT3 poussière de
renversement — flip de signe vx >140 au sol → 5 puffs + _cape_imp 0.35
(le tissu traîne au demi-tour) ; PASSE TT4 motes de lumière idle —
1 motte/0.5 s quand calme (etat normal, |vx|<30), sc 0.04-0.07, col
(1,0.9,0.75), a0 0.18 : ambiance poussière dorée ; PASSE TT5 bandes de
vent du dash — 5 filaments bleus elong 4-7 (rot = vecteur trainant,
a0 0.30) qui traînent derrière Jacques en plus des 12 étincelles.
alpha a0 optionnel par particule dans _maj_poussiere. Captures jp_v19
idle/dash : ghosts + streaks lisibles, zéro SCRIPT ERROR.

2026-12-11 (nuit 5, lot Jacques — cycle 14) : PASSE UU clignement
NATUREL — intervalles aléatoires 2–4.5 s + fermeture/ouverture lisse
sin + double clignement 18 % (remplace le battement mécanique à
période fixe) ; PASSE VV bottes détaillées — semelle sombre fine sur
toute l'empreinte (dérivé ×0.6), 2 lacets sur l'empeigne, revers
roulottis au haut de la botte (réf. idle : bottes lacées à semelle
marquée) ; PASSE WW ahoge — cône fin pointu au sommet du crâne
(réf. idle : mèche debout), animé avec les mèches ; PASSE XX
poussière de DÉCOLLAGE — petit puff à l'envol (gated vy<-40 pour ne
pas cracher sur le vacillement du toit organique). Capture jp_v20
idle + crops tête/bottes : intact, zéro SCRIPT ERROR.

2026-12-11 (nuit 5, lot Jacques — cycle 15) : PASSE YY plissement du
regard — yeux demi-clos en dash (0.75), mi-clos à pleine vitesse
(0.85), lissé 8/s (l'effort se lit) ; PASSE ZZ boucles de corde
pendantes — 2 torus sous la bobine, enfants du déroulé → héritent du
balancement (réf. idle : spire pendante) ; PASSE AAA flottaison
d'apex — au sommet du saut (|vy|→0) la cape soulève 0.18 rad (la
chute semble suspendre) ; PASSE BBB pulsation du halo — onde de choc
sous les pieds à l'atterrissage franc (scale 1+_cape_imp×0.22).
Capture jp_v21 idle : intact, zéro SCRIPT ERROR.

2026-12-11 (nuit 5, lot Jacques — cycle 16) : PASSE CCC lignes de
vitesse en pleine course — filaments bleutés fins (|vx|>200, 1 /
0.18 s, a0 0.16, elong 3-5) derrière Jacques sans attendre le dash ;
PASSE DDD traînée de chute rapide — vy>180 : streaks verticaux
ascendants (le vent file vers le haut) ; PASSE EEE regard verrouillé
en dash — plus de clignement pendant le dash (yeux mi-clos fixes).
Captures jp_v22 idle/air : traînées lisibles en chute, zéro SCRIPT
ERROR. Contrôle qualité démo (jp_v21 run/air) : pose saut+jambe
repliée à l'apex, écharpe en vol, puffs synchro — conformes.

2026-12-11 (§6.1 accord utilisateur — scintillement du fond éveil) :
DIAGNOSTIC par captures rapprochées + diff pixels (t=2.0/2.3/2.6/2.9) :
le ciel HD est statique ; seuls bougeaient les spores additifs et de
fins points épars. CAUSE : alpha des spores = tw×0.8 avec
tw = 0.45+0.55×max(0,sin) → l'alpha tombait à 0 PUIS repop (pop-in
périodique = « scintille par moment »). FIX : sin COMPLET décalé
(0.62+0.38×sin, fréquence ×0.5), alpha plancher ~0.13, multiplier
0.8→0.55, pulsation de taille réduite (0.9+0.1×tw). Même symptôme en
2D : étoiles de fond.gd (thème aube a particules=etoiles) en
abs(sin) rapide → remplacé par sin lent 0.35 rad/s, phases éparses
(i×2.39), alpha 0.32±0.20. Validation : diff 1.5 s après fix ≈ vide
(2160 px épars vs pop avant), zéro SCRIPT ERROR. Fichiers :
niveau_3d.gd (_maj_monde_vivant), fond.gd (NoeudCiel._draw).

2026-12-11 (§6.2 accord utilisateur — rendu des plateformes) :
DIAGNOSTIC captures : piliers = slabs unis, lumière incohérente d'un
pilier à l'autre (le pilier central virait au noir), texture roche
invisible. FIX 1 (_col_roche) : dégradé vertical ancré sur la
PROFONDEUR sous l'arête (fade exponentiel 1-exp(-prof×0.30),
saturation 0.62) au lieu de la hauteur relative du pilier → deux
piliers à la même profondeur du monde se lisent identiques ; +
rattrapage de lumière sous la ligne d'arête (clairer 0.15 sur
prof<1.4 — le soleil rasant frappe la roche sous le liseré).
FIX 2 : col_org_bas assombri 0.5→0.42. FIX 3 (textures_3d.gd) :
contraste de la mouture roche relevé 0.80..1.0 → 0.70..1.0 (à ±10 %
la tache était invisible ; sans normales ni tangentes l'albedo porte
le relief). Capture s6_sol_avant2 : piliers uniformes, mouture lisible.
Zéro SCRIPT ERROR. Reste identifié (lot suivant) : fine couture
pointillée verticale entre colonnes organiques adjacentes.

2026-12-11 (§6.3 accord utilisateur — créatures réactives) : les
créatures ombreuses ne sont plus des décors immobiles — elles
perçoivent Jacques : (1) orientation vers lui (flip scale.x lissé
5/s, amplitude jamais ≤0.12 → le quad ne disparaît pas) ; (2) alerte
par distance (<9 u monde) : bob ×(1+alerte×0.8), fréquence ×(1+
alerte×1.2) ; (3) recroqueviment en approchant (y −alerte×0.22).
Phase ACCUMULÉE (v["ph"] += sp×(1+alerte×1.2)×delta) — pas de saut
de phase quand la fréquence varie. Capture s6_creat : scène saine,
zéro SCRIPT ERROR. Reste §6 : 6.2 fine couture entre colonnes
(adjacentes), 6.4 branche_2k (arbitrage user), 6.5 généralisation
autres thèmes (accord user).

2026-12-11 (§6.1 BIS — RACINE DU « scintillement » found & fixée) :
DIAGNOSTIC DEFINITIF du fond qui « change aux déplacements/saut/dash ».
Les lots précédents capturaient TOUJOURS au spawn (cx≈48) où le bug
est invisible → validés à tort. Deux causes racine :
(1) `_maj_parallaxe` (niveau_3d.gd) : reliefs en `position.x = -cx*f +
demi` alors que la caméra est aussi en monde → décalage écran =
cx×(1+f) (couche glisse 1,46× la caméra À L'INVERSE). Sur Éveil
(cx 48→152) les reliefs 240 u quittaient l'écran (ciel nu à droite,
capture avant_droite) et le screen-shake saut/dash était AMPLIFIÉ
sur les couches (d'où le « scintillement » en mouvement). FIX :
`cx*(1−f) + demi` → décalage écran cx×f, identique au Fond 2D.
(2) `_creer_ambiance` : `env.fog_enabled = true` ré-activait la brume
JUSTE APRÈS la décision DA « coupée avec fond HD » → ciel HD (68 u,
fog 22→85) lavé à ~73 % vers prof (ciel d'aube violet sombre). FIX :
`fog_enabled = not _fond_hd`.
(3) OUTIL DE CAPTURE CASSÉ (main.gd) : `--joueur=` s'appliquait
AVANT `charger_niveau` → position réinitialisée, toutes les captures
« ailleurs dans le niveau » étaient en réalité au spawn. FIX : ordre
inversé. C'EST POURQUOI LES BOUCLES DE VALIDATION NE VOYAIENT PAS LE
BUG. Validation : captures après_gauche/milieu/droite (joueur 250/
870/1750) → reliefs présents et continus sur tout le niveau ; mode 2D
inchangé (verif_2d). Zéro SCRIPT ERROR.
RESTE (arbitrage user) : ressemblance Jacques idle→3D. Constat capture
jacques_zoom2 : palette fidèle (cheveux/écharpe/tunique/corde/bottes)
mais primitives en CUBES (silhouette voxel), CAPE = plan rigide
horizontal (pas de panaches pendant à Ourlets déchirés), pose raide.
Recommandation : rig « cutout 2.5D » (plans peints ancrés sur l'idle,
le plan « animation hybride Skeleton2D + poses ComfyUI » déjà prévu
§Jalons) plutôt que 17e cycle de cubes.

2026-12-11 (§6.1 TER — fonds Éveil 2.5D : cadrage 2D exact + z oublié) :
suite du lot §6.1, captures multi-positions (outil de capture réparé).
DIAGNOSTIC 1 — le 2.5D affichait une AUTRE fenêtre du tableau que la
référence 2D : ciel centré sans dy (bande d'or à ~89 % au lieu de 62 %),
crêtes à dy −243/−189/−162 px au lieu de 117/700/700 (entassées en bas,
occluses par le terrain), milieu/proche chargés alors qu'ils sont hors
cadre en 2D. FIX : `_creer_parallaxe` reproduit EXACTEMENT le cadrage
de `fond.gd::_construire_images` (même formule ciel k=×1.55 / point 75 %
à 62 % de l'écran ; relief lointain seul, dy_3d = −11,7 u = 117 px).
DIAGNOSTIC 2 — ancre horizontale du relief : l'ancre 2D place le bord
gauche de la peinture à l'écran en −L·f (L = bord gauche de la vue).
Le décalage écran d'un point monde X est (X−L)·PXU → X = L·(1−f), soit
centre = cx·(1−f) + 48·f − 48 + W/2. Le demi sans « −48 » décalait la
peinture de +48 u : sa couture verticale dure (peinture OPAQUE dès ~30 %
de hauteur) tombait en PLEIN CENTRE d'écran au spawn et glissait à
chaque déplacement. FIX : `demi = 48·f − 48 + W/2`.
DIAGNOSTIC 3 — RACINE DU « scintillement » résiduel : `_ajoute_sprite_da`
nejetait son paramètre z (jamais appliqué au nœud) → CielHD et ReliefLoin
restaient à z=0, mélangés au plan de jeu (égalités de profondeur avec
terrain/nuages, tri transparent instable) → le relief peint
DISPARAISAIT/REVENAIT selon la position caméra (capture fix6 : absent à
milieu/droite, présent au spawn). Diagnostic instrumenté (print z
temporaire), FIX : `s.position.z = z` dès la création.
Validation : captures fix7 gauche/milieu/droite (joueur 250,300 /
870,600 / 1750,300, rendu 25d) → ciel cadré (or ~62 %, soleil bas),
crête saumon continue SANS couture sur tout le niveau, ancrage
identique au 2D à chaque position, z vérifiés (−58/−50) ; print debug
retiré. Mode 2D inchangé (fond.gd non touché). Zéro SCRIPT ERROR.
NOTE DA : en 2D, le mur de falaise (paroi prune, parallaxe 0,90,
niveau.gd) recouvre le bas de la peinture — inexistants en 2.5D par
design (cerveau visible=false) ; la peinture saumon occupe donc ~65 %
de l'écran en 2.5D. Arbitrage user si parity visuelle desejée.
RESTE : rig Jacques (voir §6.1 — modèle 3D couleur de l'utilisateur
ou voie A cutout depuis l'idle peint).

### 2026-12-11 — Rig Jacques « planches de découpe » 2.5D (voie cutout)

LOT : nouveau rig `scripts/joueur_cutout_3d.gd` — Jacques en papier-
découpé : les 10 pièces détourées des planches fournies par l'utilisateur
(`assets/jacques/cutout/` : tête, torse, 2 bras, 2 jambes, cape, écharpe,
corde) sont montées sur un squelette Node3D (racine pieds → hanche →
torse → épaules/cou) et animées procéduralement. `niveau_3d.gd` bascule
son preload vers ce rig ; `joueur_3d.gd` (voxel) reste intact en
fallback réversible par une seule ligne.
DIAGNOSTIC 1 — pièces blanches : avec `material_override`, la texture
posée sur le Sprite3D ne suffit PAS (albedo matériau blanc uniforme,
silhouette blanche). Le helper `_mat_unshade` de niveau_3d.gd posait
déjà `albedo_texture` sur le matériau — même pattern copié dans
`_piece()`. Couleurs restaurées.
DIAGNOSTIC 2 — proportions idle : tête trop petite (0,48 u) et en
retard → tête 0,55 u, chevauchement profond sur le col (offset 0,38·h),
pivot +0,03 x. Jambes qui se chevauchaient au repos → cassures ±0,05 x
(arrière −x assombrie 0,80, avant +x). Cape trop cachée → pivot −0,11 x.
FIX flip : `cull_mode = DISABLED` sur toutes les pièces — le flip
`scale.x = −1` inverse le sens des faces, sinon les pièces
disparaîtraient (test capturé : face à gauche, toutes pièces visibles,
écharpe/poses miroitées).
Poses procédurales (poids lissés exp, angles lissés 14/s) : idle
respiration/bob/micro-balancements ; course ciseaux ±0,65 jambes, bras
contre-phase ±0,45, torse −0,14, rebond |sin|, cape −0,30 traînante,
écharpe ondulée (phase synchronisée à la distance, k=0,045 rad/px) ;
montante jambes repliées / chute évasée bras levés cape −0,75 ; dash
inclinaison −0,45 tout plaqué arrière, écharpe −1,35 ; atterrissage
accroupi amorti 0,18 s (hystérésis aérienne 0,08 s comme le rig voxel).
Validation : captures rig5 idle (gros plan, proportions OK), rig8
demo t=4,2 (pose aérienne) et t=5,4 (course au sol, cape/écharpe en
motion), rig9 flip forcé face à gauche — tout visible. Zéro SCRIPT
ERROR. Mode 2D inchangé.
HORS PÉRIMÈTRE v1 (à porter ensuite) : poussière/afterimages de dash et
skins alternatifs du rig voxel (l'art peint est fixe pour l'instant).
RESTE : playtest utilisateur ; affûtage des poses si ressenti ; mur de
falaise 2.5D en attente d'arbitrage DA (note ci-dessus).

### 2026-12-11 — Juice Jacques 2.5D : poussière, afterimages, ombre, tissu

LOT : amélioration graphiques du rig cutout (joueur_cutout_3d.gd),
portant depuis le rig voxel les effets déjà validés en DA :
- POUSSIÈRE (MultiMesh 64 quads halo, TEX3DScript.halo) : atterrissage
  franc (nuage + onde de sol allongée), décollage, foulées de course
  (~55 px de distance), étincelles directionnelles + bandes de vent
  bleutées au dash — mêmes formules que joueur_3d.gd::_pousser.
- AFTERIMAGES DE DASH : _racine.duplicate() (sous-arborescence sans
  script), matériaux unshaded bleutés alpha 0.35, un tous les 0,07 s,
  dissolution 0,30 s, max 5 — traînée de vitesse figée.
- OMBRE DE CONTACT : ellipse halo sombre cherchant le solide le plus
  haut sous le joueur (_j.solides), alpha/rétrécissement selon la
  hauteur, z=0,5 (devant la roche, derrière le joueur) — ancrage au
  sol en 2.5D.
- TISSU VIVANT : shader assets/shaders/tissu.gdshader (ripple UV,
  amplitude croissante depuis l'attache) sur cape (sens 0) et écharpe
  (sens 1) ; amp piloté par |vx|/maxRun + air/dash. render_mode
  unshaded/cull_disabled/blend_mix (compat GL OK, flip du rig OK).
- MORT : port du fondu voxel — rotation + flottement + alpha 0,7 s
  (fondu shader via uniforme « fondu », albedo via _pieces[]).
- OUTIL CAPTURE : --demo dash périodique au sol (main.gd, toutes les
  2,5 s si vx>120) pour capturer les effets de dash.
Validation : captures rigA — idle (ombre visible, écharpe ondulée),
demo t=3,6 (3 afterimages + étincelles bleues), t=4,4 (poussière
d'atterrissage). Zéro SCRIPT ERROR. Mode 2D inchangé.
RESTE : playtest utilisateur ; affûtage amplitudes si trop discret.

### 2026-12-11 — Jambes Jacques : reancrage hanche, cuisses lisibles, vrai dash

LOT : corrections apres playtest utilisateur (« les jambes ne sont pas
bien faites », « on dirait qu'il n'y a que les mollets pas les cuisses »,
« la position pendant le dash n'est pas bonne ») :
- REANCRAGE HANCHE (_construire_pieces) : mesures alpha — l'articulation
  de hanche n'est pas au centre de la bounding box (haut de cuisse a 29 %
  de la largeur pour jambe_a, 18 % pour jambe_b, bout du pied a ~100 %).
  Les jambes pivotaienr autour du centre de la boite : haut du pantalon
  decale de la ceinture, bottes qui balaient a l'envers. Offsets sprite
  +0,12 / +0,27 u pour amener la hanche dessinée sur le pivot.
- CUISSES LISIBLES : le pantalon etait quasi noir (47,47,46) et se
  fondait dans le fond — seule la botte se voyait. Lift lumineux
  gradient x1,55 sur les 72 % hauts des deux pieces (plis conserves,
  teinte terre cuite chaude), fondu avant les bottes. Teinte jambe
  arriere 0,80 → 0,88 (plus de masse noire).
- VRAI DASH : grand ciseaux fige en l'air (avant +0,62 frappee du
  talon, arriere −0,85 poussee), inclinaison −0,42 pilotée par le
  vecteur reel du dash (dash_dy), torse −0,12, centre de gravite bas.
  Amplitude course 0,65 → 0,55 (le bout de la botte arriere plantait
  dans le sol apres reancrage) ; montante 0,75/−0,45 → 0,60/−0,55.
- MONTAGE DASH : la duree du dash (~0,2 s) etait plus courte que le
  lissage (poids 20/s + angles 14/s) → la pose n'atteignait que ~60 %
  de sa cible (« course figee »). Poids 40/s + lissage angles 30/s
  pendant le dash uniquement.
- OUTIL : --capture-dash (main.gd) attend la frame ou le joueur est
  vraiment en dash (dash_t > 0,10) — fin des captures de saut a la
  place du dash.
Validation : captures v2_idle (cuisses lisibles, pantalon raccorde a la
ceinture), v3_dash via --capture-dash (ciseaux + inclinaison + cape/
echarpe au vent), v3_run (ciseaux, pied arriere hors sol). Zero SCRIPT
ERROR. Mode 2D inchange.
RESTE : playtest utilisateur. Si « pas de cuisses » persiste : limite
de l'art source (planche 3 sans cuisse detachee — le manteau couvre la
hanche). Arbitrage possible : nouvel art de jambes ou modele 3D propre.

### 2026-12-11 — Fonds Éveil 2.5D réparés + jambes entières de Jacques

LOT 1 — FONDS 2.5D (niveau_3d.gd) :
- MUR DE FALAISE 3D (_creer_falaise_3d) : miroir fidèle du mur 2D de
  falaise.gd — crête facettée à 190 px au-dessus du sommet des grappes
  (_top_y_mur : sem+19u, sinusoïde ±2u, facettes ±1,7u tous 4,3u),
  couleurs exactes (mur_col = corps⊕ciel1 0,24, ombrage vertical
  prof α 0,06→0,52 en t², variation de ton ±0,12 par grappe), liseré
  chaud fin sous la crête, crevasses sombres dans les vides. z=−6,
  parallaxe 0,90 via _mur_n, vertex colors sans texture (zéro aliasing).
  BUG corrigé en cours de lot : repère monde y = −px/10 — le mur avait
  d'abord été construit en y positif (~140u au-dessus de l'écran, donc
  invisible) ; la peinture saumon d'arrière-plan restait exposée (~65 %
  de l'écran = « fonds cassés »).
- GRADATION + VIGNETTE 2.5D (_creer_uperpositions) : les voiles de
  cohérence du fond 2D (gradation_couleur theme, layer 4 ; SHADER_
  VIGNETTE, layer 6) n'étaient jamais recréés en 2.5D (decor_2d=false)
  → rendu cru/lavé face à la référence 2D. Recréés en CanvasLayers sous
  les overlays du cerveau (layer 8).
- Lot précédent non commité inclus : shader SHADER_RELIEF_3D (lum
  0,70→1,10 crête→base, UV.y quad 3D inversé vs 2D), nuages procéduraux
  coupés en mode HD, rayons z=−6,8 (plus d'entremêlage au tri de
  profondeur), _vn1d(x, g:int).
Validation : captures x1/x2/x3 (positions 600,738 / 1150,678 /
1900,608) comparées aux références 2D f2dA/B/C — même fenêtre saumon,
ciel et mur dans les mêmes teintes (écarts RGB < ~20/255 sur ciel/
terrain), vignette et gradation présentes, zéro bord de quad visible.
RESTE : strates/textures sur la paroi (à plat pour l'instant), strate
« feuillages avant » (joueur passe derrière) absente en 2.5D, paliers
verticaux entre grappes plus durs qu'en 2D (pas de rochers de liaison).

LOT 2 — JAMBES ENTIÈRES (planche découpe1.png) :
- EXTRACTION : les 2 jambes complètes (cuisse+pantalon+bottes) détachées
  de la planche — flood-fill du blanc depuis les bords, élimination des
  grives de cape vert olive, recadrage alpha. jambe_a = jambe pliée
  (234×626), jambe_b = jambe tendue (182×528). Les anciennes pièces
  (mollets seuls, 168×269 / 250×270) remplacées — git les préserve.
- RIG (joueur_cutout_3d.gd) : hauteurs inchangées (H_JAMBE 0,92 u — la
  piece est mise à l'échelle), offsets de hanche remesurés sur les
  nouvelles alpha (+0,07 / +0,03 au lieu de +0,12 / +0,27 : jambes
  entières = hanche plus proche du centre de la boîte). Poses
  inchangées (course 0,55, montante 0,60/−0,55, dash 0,62/−0,85).
Validation : captures j_idle (jambes entières posées au sol, pantalon
raccordé à la ceinture) et j_dash2 (--demo --capture-dash : ciseaux
avec jambes complètes, afterimages). Zero SCRIPT ERROR. Mode 2D
inchangé.
RESTE : playtest utilisateur ; affûtage dash si les ciseaux paraissent
trop amples avec les jambes longues (amplitudes prêtes à réduire
~15 %).

### 2026-12-11 (bis) — Scènes Éveil 2.5D : paroi géologique + avant-plan + pose dash

POSE DASH recalée sur « run jacques 5.png » (fournie par l'utilisateur,
mesures pixels : ceinture (1266,989), botte avant relevée (1227,1372),
botte arrière (679,1694) → cuisse avant ~23° genou PLAGÉ pied relevé,
jambe arrière TENDUE ~40° derrière, tronc penché léger, bras avant poing
levé devant la poitrine, bras arrière PENDANT) :
- joueur_cutout_3d.gd : jambe_av 0,62→0,45 (la pièce est déjà pliée —
  l'ancienne amplitude sur-tendait), jambe_ar −0,85→−0,70, root −0,42→
  −0,30, torse −0,12→−0,10, bras_av −0,55→−0,75 (poing levé), bras_ar
  −0,80→+0,25 (l'ancien « bras levés des deux côtés » ne collait pas
  à la course : le bras arrière pend maintenant). Cape −0,70.

PAROI 3D — détail géologique (miroir du lot « paroi PEINTE » de
falaise.gd, absent en 2.5D = RESTE du journal précédent) :
- _det_strates_tuile : tuile mur_strates (Qwen 2048) échantillonnée en
  espace MONDE — bandes verticales 2,8 u suivant la crête (marge +0,6 u
  comme les 6 px 2D), miroir périodique (_miroir_mod3), segments
  verticaux découpés aux bornes miroir (UV linéaires par quad), teinte
  modu (0,62 0,58 0,66) α0,34 atténuée par l'ombrage vertical t²
  (règle DA : détail sans clarté). Mesh « Strates3D » z=−5,95.
- _det_mur : coulures d'érosion (stries prof α0,14, 1/13 u, longueur
  6–22 u + wig), 6 strates horizontales (α0,04, pente −0,4 u), pierres
  saillantes (polygones 5 pts prof α0,18 + arête chaude lum α0,14,
  1/22 u) — un mesh alpha « DetailMur3D ».
- Crevasses : rectangles plats α0,8 remplacés par le miroir v29/v32 —
  bords dentelés évasés (20 marches, ±1,3 u × (0,35+f²·1,8)), alpha
  0,30→0,82 vers le fond, liserés chauds bord/lum sur les deux bords,
  halo de brume lum (disque radial 64 px, α0,055 comme 2D, étiré
  20 u de haut, centre cy0−27 u).

AVANT-PLAN : branche « premier_plan » du thème (aube_branche_hd.png)
recréée en 2.5D — z=2,5 (devant le plan de jeu 0,6, le joueur passe
derrière comme en 2D), parallaxe 0,42 (même formule ancre que les
reliefs), dy verrou écran (haut à +25 u au-dessus du bord haut),
alpha 0,92. Le 2.5D avait perdu l'encadrement du 2D (couches
proche/loin/avant-plan demandées par l'utilisateur).

Validation : captures r1_idle/r1_dash/r1_x2 vs référence 2D forcée
(--rendu=2d) en x=1900 — diffs zone ciel 21,9 / mur 17,5 / branche
16,5 sur 255 (dans la tolérance du lot fonds), strates et coulures
visibles sur la paroi, branche présente aux deux coins, zéro SCRIPT
ERROR. Mode 2D inchangé (scripts touchés : niveau_3d.gd +
joueur_cutout_3d.gd uniquement). NB captures : les options sauvegardées
sont en 25d → la référence 2D exige --rendu=2d explicite.
RESTE : playtest utilisateur (pose dash, densité strates) ; nouvelles
découpes Jacques annoncées par l'utilisateur (intégrer à réception) ;
vertical de la branche verrouillé écran alors que le 2D dérive ×0,168
(négligeable en niveaux horizontaux, à réévaluer si niveau vertical).

## 2026-12-11 (lot suivant) — Branches retirées + décors procéduraux II/III/IV

DEMANDES : « la branche dorée en avant plan n'est pas esthétique » +
« le jeu est très loin des graphismes d'un triple A, améliore les
premiers niveaux » + « il y a des textures/arrières-plans dans les
résultats ComfyUI pour essais ».

- BRANCHE AVANT-PLAN 2.5D : SUPPRIMÉE (commit 279d81c). Validation
  capture branche_off.png — plus aucune forme sombre dominante, scène
  Éveil intacte. Ne pas réintégrer (refus utilisateur).
- Audits ComfyUI output + escalade_decor : tuile_roche_2048 (déjà en
  projet), ciel_aube v1/v2 (déjà intégrés), creature_ombre, spores
  (fond gris, non alpha — inutilisable en l'état), test assises 5472²
  (photoréaliste, hors DA pixel/peint). Rien de neuf directement
  intégrable pour vent/montagne/nuage → améliorations procédurales.
- _creer_ciel_proc (nouveau, thèmes non HD uniquement) : halo d'astre
  (halo 64 α0,40, 25 u, verrou écran haut-droite), lueur d'horizon
  (halo étiré ×4/×0,7 α0,22 teinte ciel[2]×astre), étoiles (90 quads
  MultiMesh α0,20-0,90, thèmes « etoiles » ou ciel[0] lum ≤ 0,16,
  parallaxe 0,92 comme la couche Loin). z ≤ −59,4 : derrière tout.
- Collines : dégradé vertical par pilier (degrade_vertical 128, stops
  serrés en haut : arête éclairée clairer 0,32 → base assombrie 0,38)
  + variation de ton par instance (0,86-1,10) + 3e crête « CollineMid »
  z=−14 facteur 0,66 assombrie 0,42 → profondeur loin/moyen/proche
  lisible (les crêtes lointaines se lavaient au même ton sous la brume).
- _det_terrain (nouveau) : détail alpha des masses rocheuses, un mesh
  UNI (fissures verticales prof α0,10, éclats clairs lum α0,05 sous la
  crête) + un mesh TEXTURÉ « StratesTerrain3D » (tuile
  roche_paroi_2048, UV monde linéaire + offset hachoir/solide, teinte
  thème melanger(clairer(corps,0,55), clairer(prof,0,45),0,5),
  α0,14-0,26, épaisseur 0,10-0,18 u, espacement bruité 0,9-1,7 u).
  z=+0,04 (devant roche, derrière liseré 0,12 et joueur 0,6), inset
  0,35 u. Thème surchargeable via « sol_strates » dans niveaux.json.
- Validation : captures tex2_vent/tex2_dents/tex2_ascension (spawn) +
  amel_eveil (non-régression) — ciel avec astre et horizon, trois
  strates de montagnes, masses géologiques texturées. NB : les captures
  à --joueur=1500,630 sur vent/dents tombent HORS NIVEAU (téléport dans
  le vide/géométrie) → artefacts de bandes ; utiliser les spawns par
  défaut ou les positions sûres Éveil.
- Commits : 279d81c (retrait branche), 1ee08b1 (ciel+collines+détail),
  74ba659 (strates texturées).

RESTE : playtest utilisateur ; découpes Jacques « en cours de refaire »
(par l'utilisateur) à intégrer à réception ; modèle 3D Jacques = option
non implémentée ; assets ComfyUI dédiés vent/montagne/nuage si
l'utilisateur en génère (même pipeline que les fonds aube).

## 2026-12-11 (bis) — Lot décors II/III/IV : parallaxe 2.5D thème-driven (commit 9b3f5e7)

Fin du « cubes/lignes » procéduraux sur les thèmes II (vent), III
(montagne), IV (nuage) signalés par l'utilisateur (« fonds cassés »).

- `niveau_3d.gd` `_creer_parallaxe` : le bloc HD n'est plus codé en dur
  aube. Le thème pilote tout via `images` :
  - ciel : cadrage « tableau » (formules aube validées, clé JSON
    `images.cadrage`) ou cover générique centré écran (défaut) ;
  - reliefs : boucle `images.loin/milieu/milieu2` (clés jusqu'ici
    mortes — ni fond.gd ni niveau_3d.gd ne les lisaient) → helper
    `_ajoute_couche_silhouette` : quads alpha hauteur 0.58/0.72/0.90
    d'écran (comme `_ajouter_relief` du Fond 2D), bas ancré 2 u sous
    l'écran, parallaxe 0.12/0.26/0.46, N copies horizontales couvrant
    la dérive (cx_min→cx_max), shader SHADER_RELIEF_3D (base 0.70 →
    sommet 1.10).
- Fix shader : UV clampé à 1 texel du bord — le wrap d'échantillonnage
  tirait la ligne opposée de la texture → fil d'1 px sombre sur les
  bords haut des couches (mesuré à 31.7 % d'écran = bord haut « milieu »
  sur vent/ascension, disparu après fix).
- Assets ComfyUI (Qwen, workflow utilisateur, seeds 42011-42033) :
  cieux 1536×864 (vent bleu jour, montagne nuit étoilée + lune, nuage
  au-dessus des nuages) + 6 reliefs 1024² silhouettes, détourés
  flood-fill (assets_pipeline.detourer), installés dans
  `assets/fonds/{vent,montagne,nuage}/`. Aucune génération bruitée ni
  doublon (contrôle visuel des 9 images avant intégration).
- `niveaux.json` : `images.cadrage="tableau"` pour aube ; blocs images
  vent/montagne/nuage (ciel+loin+milieu).
- Validation : captures cap8 eveil/vent/dents/ascension — plus de
  collines BoxMesh procédurales sur II-III-IV, reliefs peints en
  parallaxe, aube non régressée (silhouettes v3 au lieu de la peinture
  2400×540, cadrage ciel inchangé).

RESTE (dans l'ordre suggéré) :
- nuage : la couche « milieu » est un unique gros nuage → répétition
  visible à la tuile (proposition : variante miroir ou 2e nuage large) ;
- plateformes du thème nuage : dalles blanches « papier réglé » (tuile
  assises claire) → à replonger (nuages peints ?) — « textures pas
  correctement sur les plateformes » signalé par l'utilisateur ;
- lot éclairage/atmo (rim light Jacques, AO, bloom) puis Jacques ;
- playtest utilisateur des niveaux I-IV en 2.5D.

## 2026-12-11 (ter) — Lisibilité niveau III : fix « tours noires »

RETOUR UTILISATEUR : « le niveau 3 est bizarre, les plateformes sont peu
lisibles » — captures : enormes tours noires occupant toute la hauteur.

DIAGNOSTIC (dumps AABB runtime + captures avec masquage par node) :
les tours n'etaient ni le relief `milieu`, ni `corps`, ni la falaise —
ce sont les MAILLAGES ROCHES des plateformes (`_maillage_roche`). Le
niveau dents est vertical, plusieurs solides se chevauchent en x sous la
dalle de spawn ; le profil global 1D `_y_profil` ne porte qu'une hauteur
par x et renvoyait la crete du premier solide contenant x (la dalle,
y≈-140u) → chaque plateforme etait maillée du sommet de la dalle
jusqu'à son propre bas. Bug secondaire : `_creer_lisere` depended du
même profil global → liserés des plateformes masquées absents.

FIX (`scripts/niveau_3d.gd`) :
- `_y_profil_solide(x, yt)` : ne retient le profil global que si
  `abs(yp - yt) <= 2.5`, sinon l'arete du solide lui-même ; utilisé aux
  3 endroits de `_maillage_roche`.
- `_creer_lisere(racine, mat, runs)` réécrite par solide (au lieu du
  profil global) ; piège : `rr["y"]` stocke des px vers le BAS →
  `ya = -float(rr["y"])` (sans le signe moins, tous les liserés
  disparaissent).
- `niveaux.json` : thème montagne — `images.milieu` retiré du bloc
  images (quasi noir, gros mur → lisibilité), `corps` restauré
  `#141a33`, `prof` `#04060f`.

Validation : cap18/19 eveil/vent/dents — tours disparues sur dents,
plateformes flottantes lisibles avec liseré bleu, liseré doré eveil
rétabli, vent inchangé vs cap8 (non régression), zéro erreur script.

## 2026-12-12 — Renommage JAKOBOU + 10 poses Jacques détourées au rig 2.5D

DEMANDES UTILISATEUR : « Jacques au bout => Jakobou, qu'en penses-tu ? »
(choix validé) + « intègre tout ça au mieux pour voir le rendu, et fais
quand même avec le heurt » (intégration des poses détourées approuvée,
pose hurt utilisée pour l'état mort — le cerveau n'a pas d'état hurt
persistant, `degats` = flash sur mort seulement).

FAIT — détourage : 10 poses sources (scratchpad `ln/`) détourées via le
pipeline validé `ln/cutout_poses.py` (classification bg gris/beige → CCL
bord → interstices → ombres de sol → nettoyage composantes → alpha σ1.1 →
defringe). Livré : `assets/jacques/poses/{run_a..run_d,run_alt,dash,land,
hurt,jump,fall}.png` + zip `mes-jeux/jacques_poses_cutouts.zip`.

FAIT — intégration (`scripts/joueur_cutout_3d.gd`) : mode « planches » —
`PLANCHES_DEF` [fichier, hauteur monde, ancre x, contact pieds] (ancres
calculées offline sur les centroïdes de contact), Sprite3D unshaded
enfants d'un nœud « Planches », sélection par état dans `miroir()` :
dash→dash, atterrissage→land, air→jump/fall (hystérésis 0,08 s), course→
cycle run_a/c/b/d synchronisé à la distance, mort→hurt (rotation+fondu
existants). Le rig en couches reste l'idle (`_hanche.visible`).

FIX MAJEUR — afterimages de dash : les fantômes rendaient en COULEURS
NORMALS (4 Jacques opaques sur les captures). Diagnostic instrumenté :
(1) `Node.duplicate()` de Godot 4 est PROFOND (les enfants sont copiés) —
une double récursion manuelle dupliquait l'arbre (jumeaux superposés) ;
(2) `find_children("*", "Sprite3D")` renvoyait 0 sur l'arbre dupliqué →
la teinte bleue n'était JAMAIS appliquée → collecte MANUELLE récursive
`_sprites_de()` ; (3) le 1er fantôme était cloné avant `_afficher_planche`
(pose de l'état précédent) → cadence des fantômes déplacée APRÈS le choix
du planche ; (4) teinte alpha normale = « ombre boueuse » (texture sombre
× bleu) → blend ADDITIF `Color(0.45,0.70,1.0,0.55)` comme les fantômes
capsules du rig voxel → traînée lumineuse lisible.

Validation captures (zoom 5, `--demo --capture-dash`, `--joueur=800,650`) :
idle rig pieds au sol, cycle de course sans saut de torse, poses jump/fall
lisibles, dash = Jacques + traînée bleue fantômes. Pièges consignés :
sans `--demo` le joueur ne bouge pas (capture fallback) ; `--zoom=N` près
du spawn = clamp caméra qui déframe (utiliser `--joueur=x,y`) ; `--demo`
termine ~7,3 s (capturer avant).

RENOMMAGE : `project.godot` `config/name="Jakobou"`, `scripts/menu.gd`
titre « JAKOBOU ». NOTE décors par secteur ajoutée en tête de la file des
lots (demande utilisateur, implémentation plus tard).

## 2026-12-12 — AUDIT 2.5D + LOT A (éclairage, liserés, lisibilité)

DEMANDE UTILISATEUR : « il est joli mais est-ce vraiment de la 2.5D, est-ce
que les graphismes et arrière-plan et décor font vraiment jeu 2.5D récent ? »
→ Audit honnête sur 4 captures pleine frame (`captures/cap25_full_*`) :
technique 2.5D légitime (parallaxe peinte sur plans + géométrie 3D) mais
rendu incomplet — corps de plateformes quasi noirs (Éveil/Dents), liseré fin
« marque de debug », strates géologiques sur les dalles nuage = « lignes de
papier réglé » (Ascension), Jacques unshaded flottant hors du lighting.
Verdict présenté + plan A→D validé par l'utilisateur (« on va commencer par
A puis B et après C »). B = couche de premier plan + brume/particules ;
C = post-processing (compatibilité gl_compat à vérifier) ; D (optionnel,
direction artistique majeure) = caméra perspective FOV étroit.

FAIT — LOT A (`scripts/niveau_3d.gd`, `scripts/joueur_cutout_3d.gd`) :
1. Lisibilité automatique : corps dont la luminance < 0,11 (Dents III)
   remonté vers la lumière du thème (lum) — calculé AVANT la passe tuile
   (sinon le clairer du corps passait le seuil). RimFroid renforcé 0,4 →
   0,75 sur les thèmes nocturnes pour décoller les silhouettes.
2. Tuile peinte roche : clairer du corps 0,30 → 0,50 (la tuile, lum ≈ 0,26,
   multipliée par un corps sombre rendait les piliers quasi noirs — le grain
   existait mais n'était pas lisible) ; ventre des piliers profonds
   assombrir 0,55 → 0,72 (la moitié basse dominait le cadre et virait au
   noir). Éveil : roche chaude lisible, grain géologique visible.
3. Liseré d'arête volumétrique (`_creer_lisere`) : dégradé cuit en couleurs
   de sommets (dessus clairé 0,35, dessous assombri 0,45, dos de lèvre
   intermédiaire) + émission légère 0,18 — le ruban lit mousse/roche
   éclairée rasante au lieu d'une ligne unie.
4. Nuage (Ascension IV) : `_det_terrain` court-circuité sur style nuage
   (strates/fissures = « lignes de papier réglé » sur dalles claires) ;
   nouveau `_ombre_douce_nuage` — quad dégradé alpha 0→0,38 sous chaque
   dalle (ventre à l'ombre, un seul mesh alpha/niveau). Dalles propres et
   volumétriques.
5. Intégration éclairage joueur : `teinter(amb)` dans joueur_cutout_3d —
   teinte ambiante de la zone (lum du thème, 22 %) multipliée sur les
   planches StandardMaterial ET le paramètre shader « teinte » du tissu
   (cape/écharpe), superposable au fondu de mort via `_alpha_vu`.
   Appelé depuis `_creer_joueur` : Jacques (unshaded) ne « flotte » plus
   hors du lighting du décor.

Validation : captures `captures/lotA_full_*` + `lotA2_full_*` (eveil, vent,
dents, ascension) — Éveil roche lisible et chaude, Dents plateformes
détachées du fond, Ascension sans lignes + ventre ombré, Vent inchangé
(non régression, corps au-dessus du seuil), zéro erreur script.

RESTANT (lots validés, pas encore faits) : B couche de premier plan +
brume animée + particules par zone ; C post-processing (bloom/grading/
vignette, tester gl_compat d'abord) ; D caméra perspective (à valider).
NOTÉreste : l'arrière-plan d'Éveil reste constitué de blocs rectangulaires
(le « mur » de falaise 3D + reliefs peints) — chantier détourage reliefs /
refonte par SECTEUR (note utilisateur plus haut).

FAIT — LOT A2 (2026-12-12, `scripts/niveau_3d.gd`, `assets/fonds/nuage/*`,
`scripts/main.gd` diagnostics) — « trous dans les structures » niveau IV :
1. Craquelures sombres des fonds nuage (relief_loin/milieu) : contours
   brun foncé inpaintés (PNG), validé en capture. Backups *_v1old.
2. Ovales bleu acier (RGB ~75,133,190) : diagnostic par élimination
   binaire (--masquer= dans main.gd) → nœud @MeshInstance3D@245 = sphère
   de haricot ; test décisif cast_shadow OFF → ovale supprimé (814 px →
   17 px). C'était l'OMBRE PORTÉE des fèves/halos projetée sur les
   dalles. FIX : cast_shadow OFF sur feve + halo (_creer_haricots) —
   les collectibles flottants ne projettent plus d'ombre (tous niveaux).
3. Plateformes en forme de nuage : `_poufs_nuage` — MultiMesh sphères
   (1 draw call) en bolles le long du BAS + piles aux BOUTS de chaque
   dalle, z dans la profondeur de la dalle, couleurs blanc→lavande par
   instance. Surface supérieure PLATE (lisibilité/jouabilité préservée).
4. Contraste « niveau trop clair » : corps nuage clairer 0,55 → 0,38 +
   melange 22 % vers #8fb0e0 — les dalles se détachent du ciel blanc.
5. Outils diagnostic main.gd (gardés) : --masquer=motifs, --liste-noeuds,
   _dbg245 derrière JAKOBOU_DEBUG_245.

Validation : captures dbg22→dbg25 (fix ovale, poufs, contraste, vue
haute sans trous) + non-régression reg_A2_{eveil,vent,dents} — zéro
erreur script, niveaux I-III inchangés.

FAIT — LOT A3 (2026-12-12, `scripts/niveau_3d.gd`) — « barres horizontales
et éléments cubiques » (retour utilisateur après Lot A2) :
1. CAUSE DES « BARRES HORIZONTALES » IDENTIFIÉE : la tuile de tests
   `tuile_tuiles_roche_test.png` était une photo d'ardoise EN ASSISES —
   rangées horizontales cuites dans l'image. Remplacée par de la roche
   naturelle, PAR AMBIANCE (via `donnees_niveau.theme`) :
   `roche_paroi_1024` (paroi froide) pour montagne/orage,
   `roche_detail_1024` (roche moussue) pour aube/grotte/chateau.
2. Strates `_det_terrain` réécrites (`_strate_douce`) : bandes ondulées
   (sinus le long de x, 6 segments) à bords verticaux en dégradé d'alpha
   (0→a1→0), alpha atténué 0,11-0,20 — fini les quads tendus à bords
   durs empilés en « barres ».
3. Silhouette organique lissée (`_dep_roche`/`_bruit_lisse`) :
   amplitude horizontale 0,22→0,31 (flancs moins droits), longueurs
   d'onde allongées (0,55→0,34 / 1,3→0,80) — ondulations ~3 u au lieu
   de la « dentelle » 1,8 u. Amplitude verticale conservée (couverture
   du liseré 0,42 u).
4. Nuage IV : poufs agrandis (rad 0,42-0,76 → 0,70-1,15, caps 0,85),
   auto-éclairage (émission 0,30 — ils rendaient gris sale sous la
   lumière rasante), corps de dalle remonté (clairer 0,38→0,45, bleu
   22→15 %) — le volume vient des poufs, la dalle lit « nuage blanc ».

Validation : captures a3*/a3b*/a3c* (eveil, vent, dents, ascension) —
plus aucune barre horizontale, silhouettes ondulées continues, nuages
lisiblements nuageux, Vent inchangé, zéro erreur script.

## 2026-12-13 — Polish DA suite 4 : ronceux, nuage, Dents, GIVRE

1. **Banding vertical de ronceux (IX) CORRIGÉ** — réécriture de `_colline`
   (`scripts/niveau_3d.gd`) : bande de triangles SurfaceTool échantillonnée
   à 0,5 u suivant la crête locale (dégradés `_col_colline`, profs
   [0,4,13,90]), modulation de ton fbm lisse (`_bruit_1d` ±5 %),
   `CULL_DISABLED`. Contraste strates renforcé (CollinePres assombrir
   0,25→0,38, CollineMid 0,42→0,55). Captures g5/g6 : crêtes lisses,
   zéro banding.
2. **Luminosité nuage (IV) réduite** — `col_n_haut` clairer 0,48→0,36 /
   mix blanc 0,22→0,14, `col_n_bas` assombrir 0,35→0,45 / mix 0,35→0,42,
   émission `mat_nuage` 0,04→0,015, `atm_teinte` nuage `#a8c0e8`→`#92abd6`
   (`data/niveaux.json`). Volume porté par le dégradé cuit, plus par
   l'auto-illumination.
3. **Ligne de couture horizontale de Dents (III) CORRIGÉE** — nouveau
   paramètre shader `fondu_haut` dans `SHADER_RELIEF_3D`
   (`ALPHA *= clamp(UV.y/fondu_haut, 0, 1)`, réglé 0,06 dans
   `_ajoute_couche_silhouette`) : l'arête haute des quads
   `Relief_loin_*` ne dessine plus la ligne sombre à ~38 % de l'écran.
4. **ARTÉFACT GIVRE (XII) CORRIGÉ** — diagnostic par élimination
   (`--masquer=@MeshInstance3D@105` prouve que le « grand rectangle pâle
   aux bords nets » = le solide glace `{x:420,y:780,w:260,h:220}` rendu en
   BoxMesh UNI sans texture : les blocs glace contournaient tous les
   maillages texturés, branche « marches nettes assumées »). Fix :
   `mat_glace_org` (dup de `mat_org` — tuile roche monde + normales —,
   roughness 0,30, émission `#9fd8f0` 0,05) + dégradé cuit
   `col_g_haut`/`col_g_bas` ; les solides `glace` passent par
   `_maillage_roche`. Le liseré de marche (mat_glace) est conservé comme
   repère de surface glissante.
5. **Fondu de proximité des particules météo** — boîte z étendue à −12…+6
   et alpha par instance recalculé chaque frame (`_maj_meteo`) : un flocon
   à moins de 5 u de la caméra s'efface (le halo de 0,5 u≈80 px lisait
   « rectangle blanc » au premier plan — capture givre bas-droite).
6. **Warning « sheet manquant joueur_dash_hd.png » neutralisé** —
   `scripts/joueur.gd` : appel à `_ajouter_sheet` gardé par
   `ResourceLoader.exists` (absence documentée, repli « jump » déjà géré
   via `has_animation("dash")`). Logs propres au chargement.

Validation : `--test-chute` 16/16 « échecs: aucun » ; captures g7_*
(eveil, vent, dents, ascension, racine, givre, cime, tempete, haricot,
averse) — aucun artefact, aucune régression des correctifs précédents.
