# PROMPT — ESCALADE (Godot 4) : refonte graphisme 2026 + accès complet au jeu

> ⚠️ MIS À JOUR LE 2026-12-08 : le lot 1 (accès complet) est TERMINÉ.
> Lire d'abord `docs/FEUILLE-DE-ROUTE-2026.md` (état + file des lots), puis
> le journal §10 ci-dessous. Les sections §2 et §7 décrivent l'état AVANT
> le lot 1 (elles sont obsolètes sur ce point : menu existe, projet sous git).

> Copier ce prompt entier dans la session du prochain agent.
> Contexte : l'utilisateur ( francophone) veut un vrai jeu 2D moderne et beau.
> Un agent précédent a fait une refonte « silhouette d'aube » (rendu procédural).
> L'utilisateur n'est PAS satisfait : « on est très loin du résultat attendu »,
> il veut un rendu 2026 AAA 2D (ère GTA 6), il préférait les arrière-plans
> PEINTS/IMAGE des premières versions aux crêtes procédurales actuelles, et il
> ne peut JOUER QU'AU NIVEAU I (aucun menu, aucune sélection de niveau).

## 0. Mission
Refondre les bases graphiques d'ESCALADE (plateforme de précision 2D, Godot),
dans cet ordre :
1. ACCÈS COMPLET AU JEU : menu principal + sélection des 16 niveaux, pour que
   l'utilisateur puisse jouer à tout le jeu.
2. BELLE MONTAGNE EN PARALLAXE reconstruite À PARTIR DES TUILES/ASSETS IMAGES,
   avec une uniformité stricte (plus de crêtes procédurales plates, ni de
   photos incohérentes).
3. RENDU AAA 2D 2026 : éclairage réel, post-processing, sprites détaillés.
   L'état actuel est très loin de ce qui est attendu.
Ensuite seulement : mécaniques et juice. NE PAS créer de nouveaux niveaux :
les 16 niveaux de `data/niveaux.json` existent déjà et sont jouables.

## 1. Barre de qualité non négociable (mots de l'utilisateur)
- « on veut un vrai beau rendu 2026, il y a GTA 6 qui vient de sortir, les
  graphismes sont importants, on est très loin du résultat attendu ».
- Références visuelles : NINE SOLS, HOLLOW KNIGHT (2D peint, lisse, haute
  résolution, éclairage riche, atmosphères fortes).
- NE PAS COPIER LES GRAPHISMES DE CELESTE (pixel art, gros pixels = rejeté).
  Celeste ne sert que de référence de MÉCANIQUES / game feel (coyote time,
  dash, contrôle aérien, juice).
- L'utilisateur PRÉFÉRAIT les arrière-plans peints/imagés des premières
  versions aux crêtes procédurales actuelles : revenir à des fonds peints,
  mais UNIFORMES et professionnels (les premières versions avaient été jugées
  ratées pour incohérence et saleté de grain, pas pour le côté « peint »).
- Le jeu doit être DÉTAILLÉ. S'il manque des choses pour un rendu
  professionnel, le dire explicitement à l'utilisateur (§6).

## 2. État du projet (vérifié — ne pas ré-investir, partir de là)
- Projet : `C:\Users\FlowUP\Desktop\ia\mes-jeux\escalade-godot` — Godot
  4.7.2, renderer `gl_compatibility`, viewport de base 960×540, fenêtre
  1920×1080 (stretch canvas_items), physique 120 Hz. 100 % HORS-LIGNE
  (aucun CDN/dépendance). Commentaires en FRANÇAIS.
- Scène : `scenes/Main.tscn`. Scripts : `scripts/{main,niveau,falaise,fond,
  hud,joueur,plan_haricot,textures_proc,utilitaires}.gd`. Autoloads :
  `Donnees`, `Entrees`, `Sauvegarde` (`scripts/autoload/`).
- PAS DE MENU PRINCIPAL NI DE SÉLECTION DE NIVEAU : `scripts/niveau.gd`
  `_ready()` force `charger_niveau("eveil")`. États existants : jeu / pause
  (reprise + réattribution des touches) / bilan. Sauvegarde : `Sauvegarde`
  (`user://sauvegarde.json` : records best, options).
- 16 NIVEAUX dans `data/niveaux.json` (exporté depuis la version web par
  `escalade/tools/exporter_niveaux.js` — éditer avec SOIN, un ré-export
  écraserait les modifications manuelles). 10 thèmes (« ambiances ») :
  aube (seul avec `images` + `falaise: true`), vent, montagne, nuage, orage,
  jour, tige, grotte, givre, chateau.
- Rendu actuel (refonte précédente) : séparation de valeurs (ciel clair
  brumeux → crêtes sombres → plateformes silhouette foncée + liseré chaud),
  lumière d'aube en haut-droite, peinture procédurale (`textures_proc.gd` :
  dégradés, bruit doux, halos), brume, god rays, vignette. Textures photo
  SUPPRIMÉES (grain photographic salissant). Défauts connus restants :
  joueur dessiné en code (`joueur.gd _draw`, formes vectorielles + écharpe,
  AUCUNE animation), parallaxe = crêtes procédurales (`fond.gd _crete()`),
  plateformes = 100 % code procédural.
- Boucle de capture pour valider visuellement (à utiliser après chaque lot) :
      "C:/Users/FlowUP/AppData/Local/Microsoft/WinGet/Links/godot.exe"
        --path "C:/Users/FlowUP/Desktop/ia/mes-jeux/escalade-godot"
        -- --capture="C:/Users/FlowUP/Desktop/ia/mes-jeux/captures/rX_nom.png"
        --capture-attendre=4.0 [--niveau=id] [--joueur=x,y] [--demo] [--pause]
  Captures avant/après dans `C:\Users\FlowUP\Desktop\ia\mes-jeux\captures\`
  (séries r0…r6).
- Le projet web `C:\Users\FlowUP\Desktop\ia\mes-jeux\escalade` = RÉFÉRENCE DE
  DESIGN SEULEMENT (ne pas y toucher sauf demande explicite).

## 3. PRIORITÉ 0 — Accès complet (menu + sélection des niveaux)
Porter le menu web (références : `escalade/js/ui.js` et `escalade/js/monde.js`) :
- États : MENU (titre, JOUER, ÉQUIPEMENT, PARAMÈTRES) → SÉLECTION (l'arbre
  des niveaux) → jeu ; plus HISTOIRE, BILAN.
- Sélection : ARBRE VERTICAL des 16 niveaux (nœud = niveau : nom, record,
  haricots, verrouillage, récompense). Données : `ARBRE` dans
  `escalade/js/monde.js` (parent, type, pos, recompense, mentor). Déverrouillage
  : nœud parent terminé (`niveauDeverrouilleArbre`). MODE DÉV (F2 sur le web)
  qui ouvre tout : le PORTER aussi — l'utilisateur veut un accès immédiat à
  tous les niveaux (toggle « tout déverrouiller » dans le menu).
- Réutiliser `Sauvegarde` (best/options) et `Donnees` (récompenses, skins).
- Conserver les options CLI (`--niveau=`, `--capture=`…) pour la boucle captures.
- Le menu = première vitrine graphique : fond peint cohérent avec la DA du
  jeu, typo moderne embarquée (licence ouverte, hors-ligne), transitions
  animées.

## 4. Montagne en parallaxe : à partir des tuiles/assets, avec uniformité
Demande explicite de l'utilisateur : « utilise les tuiles et assets pour refaire
une belle montagne en parallaxe avec une uniformité ».
- ASSETS DISPONIBLES (audit fait, les utiliser) :
  - `escalade-godot/assets/textures/tuile_roche_falaise.png` (2048×1149,
    paroi rocheuse stratifiée peinte) et `tuile_roche_massif.png` (pierres
    empilées) → bases de matière pour plateformes/falaises.
  - `assets/fonds/aube/aube_ciel.png` = ciel d'aube BON (à conserver). Les
    reliefs aube ont été rejetés (incohérence entre couches).
  - Sorties ComfyUI `C:\Users\FlowUP\AppData\Local\Comfy-Desktop\
    ComfyUI-Shared\output\` : `aube_ciel.png` (bon),
    `aube_premier_plan_branche_00001.png` (silhouette de branche sur fond noir
    → couche premier plan), `tuile de roche.png` (roche peinte, lumière chaude
    haut-droite) ; calcaires rejetés (grain), `moss_image…` (inutilisable),
    vues 3D (sans rapport). Prompts ComfyUI : `assets_comfy/PROMPTS.md`.
  - Textures photo `roche_detail_*`, `roche_paroi_*`, `rock_*_diff` : rejetées
    en l'état (grain photographic) — utilisables seulement sous lavis peint,
    sinon à oublier.
- MÉTHODE CIBLE (5-6 couches par thème) : ciel (image peinte) → montagnes
  lointaines → montagnes moyennes → collines proches → voiles de brume /
  atmosphère → silhouettes de premier plan (branches, feuillages) +
  occluders. Chaque couche = image PEINTE seamless/tileable (régénérée via
  ComfyUI si besoin, avec prompts d'uniformité stricts : même direction de
  lumière haut-droite, même palette que le thème, même grain, pas de
  perspective cuite), ou silhouettes peintes en code TEXTURÉES avec les
  tuiles.
- RÈGLES D'UNIFORMITÉ (ce qui a raté avant) : une seule direction de lumière
  par scène ; séparation de valeurs claire par profondeur (plus c'est loin,
  plus la couleur tend vers le ciel) ; même bruit/grain sur toutes les
  couches ; palette dérivée du thème (« ambiances » de `data/niveaux.json`) ;
  aucun grain photographic ; hauteurs de silhouettes cohérentes entre thèmes.
- Moteur : node `Parallax2D` (Godot 4.3+, recommandé vs ParallaxLayer) avec
  `scroll_scale` + `repeat_size` par couche.
  - Tutoriel officiel : https://docs.godotengine.org/en/stable/tutorials/2d/2d_parallax.html
  - Système prêt à copier (Parallax2D + Resource) : https://gist.github.com/darkgraycat/e3c940bad0c27a2af5ec824bbc644652
  - Pipeline génération de couches silhouettes + export Godot : https://github.com/gfargo/pixelkiln/blob/main/docs/PARALLAX.md (testé Godot 4.7.2)
- Remplacer les crêtes procédurales `_crete()` de `fond.gd` par cette pile
  (conserver brume/vignette/gradation qui fonctionnent bien).

## 5. Rendu AAA 2D 2026 — techniques et renderer
Aujourd'hui `gl_compatibility` = PAS de post-processing/bloom natif. Pour le
rendu attendu :
- Passer le renderer en FORWARD+ (GPU desktop RTX 5080 = large marge), puis :
  - Éclairage 2D : `PointLight2D` / `DirectionalLight2D` + `LightOccluder2D`
    (tutoriel : https://docs.godotengine.org/en/stable/tutorials/2d/2d_lights_and_shadows.html) ;
    NORMAL MAPS sur les textures peintes via CanvasTexture — générer
    normal/height maps avec LAIGTER (outil libre open source).
  - Plugin [Lit](https://github.com/shawndeprey/lit) (MIT, Godot 4.5+) :
    lumières illimitées, ombres douces, et post-processing en un node
    (bloom, color grade/LUT, vignette, grain, halation…). Forward+/Mobile
    supportés ; Compatibility = desktop GL seulement (compilation lente) →
    raison de plus pour Forward+. Contrainte hors-ligne : embarquer
    l'addon dans le dépôt = OK. Alternative shader custom :
    https://godotshaders.com/shader/dynamic-2d-lights-and-soft-shadows/
    (lumières SDF viewport).
  - Si Forward+ reste impossible : post-maison via SubViewport (downsample +
    blur pour le bloom) — plus lourd mais hors-ligne.
- Check-list « détail 2026 » : particules douces (poussière, traînées de
  dash, feuilles), environnement animé (nuages dérivants, végétation qui
  bouge, oiseaux), occluders de parallaxe premier plan, screen shake /
  hit-stop / flash (partiellement présents), decals riches (mousse, cailloux,
  fissures), UI modernisée (typos embarquées, icônes animées), color grading
  cohérent par thème.
- JOUEUR = plus gros manque : aucun sprite ni animation (dessin en code).
  Options : (a) sprite sheet peint généré via ComfyUI (poses cohérentes) ;
  (b) animation procédurale v1 (poses course/saut/dash/atterrissage +
  écharpe physique) en attendant les vrais sprites. Animations exigées :
  idle, run, jump, fall, dash, hurt, land.

## 6. Ce qui manque pour un rendu professionnel (le dire explicitement)
1. Sprite sheet du joueur + animations (MANQUANT).
2. Tileset peint cohérent pour les plateformes (tuiles existantes brutes ;
   repaint/régénération uniforme nécessaire).
3. Normal maps / height maps pour l'éclairage (MANQUANT ; Laigter).
4. Post-processing (bloom, color grading) → changement de renderer ou plugin
   (INEXISTANT aujourd'hui).
5. Typos/icônes UI modernes (MANQUANT ; doivent être embarquées, hors-ligne).
6. Couches parallaxe peintes par thème (seul le ciel aube existe).
7. Occluders de premier plan détaillés (partiels : feuillages `falaise.gd`).
8. Audio (hors périmètre graphique mais à signaler : musique/SFX manquants).
→ Listuer ces manques explicitement à l'utilisateur et prioriser 1 à 4.

## 7. GitHub — recherches faites
- LE PROJET N'EST PAS SOUS GIT (`mes-jeux` et `escalade-godot` : aucun
  `.git`). Recommandation : `git init` + dépôt GitHub PRIVÉ pour le
  versionning/sauvegarde (`.gitignore` Godot : `.godot/`), commit à chaque
  jalon validé. Proposer/créer le dépôt à l'utilisateur.
- Dépôts/ressources externes utiles (vérifiés) :
  - Lit (éclairage 2D + post-processing) : https://github.com/shawndeprey/lit
  - pixelkiln (pipeline parallaxe → export Godot) : https://github.com/gfargo/pixelkiln
  - Système Parallax2D prêt à copier : https://gist.github.com/darkgraycat/e3c940bad0c27a2af5ec824bbc644652
  - Everest (Celeste) : https://github.com/EverestAPI/Everest — référence de
    MÉCANIQUES UNIQUEMENT, jamais les graphismes (pixel art rejeté).
  - Laigter (normal maps libres) : https://azagaya.itch.io/laigter
  - Lumières SDF 2D : https://godotshaders.com/shader/dynamic-2d-lights-and-soft-shadows/

## 8. Contraintes
- Godot 4.7.2 ; changement de renderer accepté mais justifié dans la réponse.
- 100 % HORS-LIGNE : assets, addons et typos embarqués dans le projet.
- Commentaires et UI en FRANÇAIS.
- Ne pas modifier le projet web (`escalade/`) sauf demande explicite ;
  `data/niveaux.json` est exporté (un ré-export écrase les éditions manuelles).
- Ne pas créer de nouveaux niveaux ; valider avec les 16 existants + la
  boucle de captures.
- Interdits : pixel art à la Celeste, grain photographic, lumières
  incohérentes entre couches, marches/segments visibles dans les silhouettes.

## 9. Ordre de travail attendu
1. git init + menu/sélection des niveaux (accès complet) → valider avec
   l'utilisateur.
2. Pile parallaxe « montagne » (thème aube en vitrine, puis généralisation) →
   captures avant/après.
3. Renderer + éclairage + post-processing + joueur v1 animé → captures.
4. Ensuite seulement : détails, decals, animation d'environnement, puis
   mécaniques/juice si l'utilisateur le demande.
À chaque étape : captures + présentation à l'utilisateur AVANT de continuer.

## 10. Journal de progression (mis à jour par les agents)

### 2026-12-08 — LOT 1 TERMINÉ (commit ace0b45) + docs mises à jour
Fait depuis le prompt initial :
- `git init` (branch `main`, `.gitignore` : `.godot/`, `captures/`, `nul`).
- MENU COMPLET : `scripts/menu.gd` (états menu/selection/equipement/
  parametres + overlay HISTOIRE porté de `../escalade/js/monde.js`),
  `scripts/ui_toile_selection.gd`, `scripts/ui_panneau_touches.gd`,
  `scripts/ui_polices.gd` (Cinzel+Inter OFL embarquées),
  `scripts/ui_apercu_skin.gd`. Option « tout déverrouiller »
  (`Sauvegarde.options.tout_deverrouille`). `main.gd` réécrit
  (états de session menu/jeu/pause/bilan, `--ecran=` pour les captures).
- DEMANDE UTILISATEUR TRAITÉE : arbre de sélection = HARICOT GÉANT
  (tiges tressées épaisses, grandes feuilles, fleurs roses, haricots dorés
  aux sommets) inspiré des captures `v10_haricot_dormant/eveille.png`.
- DEMANDE UTILISATEUR TRAITÉE : verrouillage par BROUILLARD
  (`scripts/ui_brouillard.gd`, bouffées dérivantes) au lieu du cadenas 🔒.
- BUG « il faut fermer le jeu pour lancer un autre niveau » : fix
  `Entrees.purger()` appelé dans `_lancer_niveau`/`_retour_menu` +
  bouton « ≡ Menu (Échap) » dans le HUD (`hud.gd` signal `menu_demande`).
  À reconfirmer en jeu réel par l'utilisateur.
- Docs : `docs/FEUILLE-DE-ROUTE-2026.md` créé (file des lots 2 + manques
  1-5 validés « go » par l'utilisateur).

Prochain lot : §4 (montagne parallaxe à partir des tuiles, thème aube en
vitrine), puis manques §6 dans l'ordre 1→5. Captures avant/après obligatoires.

### 2026-12-08 — LOT 2 TERMINÉ (montagnes parallaxe peintes, thème aube)
Fait :
- Debug du « bug sprites invisibles » : FAUX DIAGNOSTIC du lot précédent —
  les Sprite2D de relief rendaient très bien (prouvé par tests d'isolation :
  ColorRect dans `cl_arriere`, petit carré vert avec la texture relief dans
  `cl_ciel`). Vraie cause : les crêtes des textures générées étaient à
  49-90 % de la hauteur d'écran, donc 100 % MASQUÉES par le mur de falaise
  opaque (`falaise.gd`, z -5, bord sup ≈ 38-42 %).
- Fix : régénération des 3 textures (`relief_loin/milieu/proche.png`,
  2400×540) avec crêtes hautes — loin 9-28 %, milieu 21-36 %, proche
  34-43 %. Méthode : sommets = cloches gaussiennes aléatoires + dentelure
  ridée + creux solaire x≈0.80 ; matière `tuile_roche_falaise` en strates ;
  wash atmosphérique 0.72/0.38/0.24 ; liseré chaud `#eea860` sur flancs
  droits (lumière haute-droite) ; alpha lissé 1.5 px.
- `scripts/fond.gd` : code de debug retiré ; bandes de brume repositionnées
  sur les jonctions des crêtes (0.27 / 0.40 / 0.52 de VH).
- `tools/generer_relief_aube.py` : générateur archivé dans le repo (Pillow),
  avec la contrainte métier documentée en tête (les crêtes doivent monter
  au-dessus du mur ≈ 38-42 %).
- Régression validée : thème procédural « vent » (`r2_regression_vent.png`),
  aucun ERROR. Capture finale : `captures/r2_reliefs.png`.

Prochain lot : manques §6 dans l'ordre 1→5 (sprites joueur animés en tête).
### 2026-12-08 — LOT « HARICOT PEINT » TERMINÉ (écran de sélection)
Demande utilisateur : l'arbre `_draw()` procédural ressemblait à un « plan de
haricot » ; refonte propre/professionnelle inspirée de 2 images de référence
de haricots géants illustrés.
Fait :
- Recherches 2D AAA appliquées : Hollow Knight = séparation des plans par
  VALEURS (pas couleur) ; Dead Cells = hiérarchie de lisibilité + fonds
  calmes ; Ori = couches peintes + lumière PEINTE (pas de normal maps
  « plasticky »). Transposées à l'UI de sélection.
- Nouvelle méthode (validée par le projet, pattern du lot 2) : texture PNG
  peinte hors-jeu via Pillow plutôt que tracé procédural →
  `tools/generer_haricot_selection.py` (seed 7, suréchantillonnage ×4 +
  LANCZOS, canvas 1920×1080 = ×2 le repère 960×540) →
  `assets/ui/haricot_selection.png` (fond transparent).
- Contenu : tronc torsadé segmenté (ombrage cylindrique en bandes : ombre
  gauche → corps → lumière droite → liseré chaud #e8a05a, coutures de
  torsade), branches ouest/est suivant les positions réelles des nœuds
  (`data/niveaux.json`), feuilles pointues + nervures, vrilles spirales,
  fleurs roses 5 pétales, gousses pendantes, haricots dorés à halo discret,
  motte de terre, nuages blancs opaques, château ×1.3 sur nuage.
- LEÇON : rubans hélicoïdaux sur la tige = effet « ruban adhésif » →
  remplacés par bandes d'ombrage + coutures.
- `scripts/ui_toile_selection.gd` : mode texture si le PNG existe (sinon
  repli procédural intact) ; étiquette « LE CHÂTEAU DU NUAGE » décalée à
  (c.x+52, c.y+14). PosChateau (480, 44) aligné entre générateur et script.
- Capture validée : `captures/r8b_selection_haricot.png` (brouillard sur les
  niveaux verrouillés = comportement normal).

Prochain lot : manques §6 dans l'ordre 1→5 (sprites joueur animés en tête).

### 2026-12-08 — RÉVISION ORGANIQUE DU HARICOT + FIX BUG « ÉCRAN VIDE » + PROMPTS SPRITES
Retour utilisateur : formes en Z à éviter, rendu plus organique, tronc élargi,
niveaux posés sur des feuilles du gros tronc, branches épaisses → effilées.
Également : bug « écran vide » après avoir fini un niveau, et demande de
prompts pour que l'utilisateur choisisse les détails du perso.
Fait :
- `tools/generer_haricot_selection.py` révisé (révision organique) :
  - Tronc = S-courbe lissée (`ctrl_tronc`, 10 points hors des nœuds),
    élargi à 42→22 px avec renflement — plus de segments en Z.
  - Branches nées du tronc via `point_tronc_a_y()` (attaches y=158 ouest /
    y=172 est) et effilées 20→4.5 px sans renflement, vrilles aux pointes.
  - NOUVEAU `noeud_sur_feuille()` : chaque nœud de niveau repose sur une
    grande feuille-terrasse (pétiole depuis la tige + `feuille(..., L=88)`).
  - `feuille()` : nouveau paramètre `sens=1` (courbure signée) — indispensable
    pour que les feuilles gauches courbent vers le bas.
  - Nuages ceinturant le tronc ; ordre de peinture : nuages → branches →
    tronc → habillage → nœuds-sur-feuilles → motte → haricots dorés → château.
  - ⚠️ L'id du niveau est `"evroulement"` (typo dans les données, ne pas
    corriger). Capture après : `captures/r9b_selection_organique.png`
    (avant : `r8b_selection_haricot.png`).
- FIX bug « écran vide » : `_sur_sortie` (niveau.gd) laisse le voile de
  transition à x=0 et `charger_niveau` ne le remettait jamais hors écran →
  le niveau suivant était masqué. Corrigé par remise à zéro du voile dans
  `charger_niveau`. En complément : gardes null dans `hud.gd` (SCRIPT ERROR
  réel : signal `haricots_changes` émis avant `construire()`), et
  `_retour_menu()` (main.gd) rafraîchit la sélection.
- Diagnostic rejouable : `--test-bug-selection` dans main.gd (scénario finir
  niveau → bilan → menu → changer de niveau). Captures : avant
  `dbg_bug_selection.png`, après `dbg_fix_voile.png`.
- NOUVEAU doc `docs/PROMPTS-SPRITES-JOUEUR.md` : prompts ComfyUI complets
  (idle/run/jump/fall/dash/hurt/land + planches) + §2 « CHOIX À FAIRE PAR
  L'UTILISATEUR » (profils A/B/C par ligne, recommandations marquées).
  ⚠️ NE PAS générer sans les choix de l'utilisateur.
- File des lots : manques 1-5 validés (« go manques 1-5 »). Nouveau retour
  utilisateur NOTÉ pour PLUS TARD (après manques 1-5) : « graphisme des
  niveaux et des particules encore trop basique » → lot détail des niveaux
  (particules enrichies, décors de bord, decals).

Prochain lot : manques §6 dans l'ordre 1→5 — le lot 1 (sprites joueur)
est BLOQUÉ tant que l'utilisateur n'a pas choisi les détails du perso
(§2 de `docs/PROMPTS-SPRITES-JOUEUR.md`).
