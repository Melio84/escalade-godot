# PROMPT — OBJECTIF UNIQUE : JACQUES PARFAIT (rendu 3D/2.5D + particules + dash)

> Document de passation rédigé le 2026-12-10 (fin de nuit, feedback utilisateur).
> Destiné au prochain agent. Lis CE document en entier avant toute production,
> puis les lectures listées §2. Ne passe aux autres lots (décors, créatures,
> thèmes) QU'APRÈS accord explicite de l'utilisateur — Jacques d'abord.

---

## 1. La mission, en une phrase

**Rendre Jacques impeccable en 3D/2.5D — aussi beau que le dessin de référence
`assets/sprites/source/poses/idle.png` — particules, dash et animation compris —
avant de toucher au reste du jeu.** C'est la demande explicite et littérale de
l'utilisateur (verbatim) :

> « Il faut vraiment un beau rendu de jacques en 3D (2.5D) comme le dessins
> original le "idle" mais pour cette version, les particules, dash, etc ne sont
> pas encore bien non aussi, il faut le retravailler à la perfection avant de
> passer à la suite. »
> « Pour l'instant objectif principal, rendre Jacques parfait avant de continuer
> les décors et autres. »

## 2. Ce qu'il faut LIRE, dans cet ordre

1. **Ce document** (contraintes, état, plan, pièges).
2. `docs/FEUILLE-DE-ROUTE-2026.md` — le journal de tous les lots (lire au
   MINIMUM les 4 dernières entrées : rig 3D, apparence/orientation, monde
   vivant, Jacques v2). C'est la source de vérité « ce qui a été fait ».
3. `assets/sprites/source/poses/idle.png` — LA référence d'apparence (regarde-la).
4. `scripts/joueur_3d.gd` — le rig complet (~880 lignes, commenté).
5. `docs/PROMPT-DA-2026-RENDU.md` (§1 univers, §2 prompt v2, §6 règles) et
   `docs/PROMPT-REFONTE-2026.md` (§1 DA à conserver) — contexte DA général.
6. Pièges techniques : fin de `docs/FEUILLE-DE-ROUTE-2026.md` + §6 ci-dessous.

## 3. Contraintes absolues (NON NÉGOCIABLES)

- **Gameplay / contrôles / physique INTOUCHÉS** — la hitbox AABB maison
  (`scripts/joueur.gd`, 120 Hz) et tout le cerveau 2D ne bougent pas. Le rig 3D
  est un MIROIR : il lit l'état du joueur 2D (`x, y, vx, vy, etat, au_sol,
  squash, face, mort, scarf[]`), jamais l'inverse.
- **Palette et niveaux de détails actuels INTOUCHÉS** — les couleurs des skins
  (`data/niveaux.json`, skin « alpiniste ») restent celles en place. Pas de
  pixel art, pas de grain photographic (deux fois rejetés par l'utilisateur).
- **100 % local** : aucun remote git, aucun asset Internet. Outils autorisés :
  ComfyUI (décors via `tools/comfy/gen_decor.py`, Qwen — UN image à la fois,
  vérifier avant la suivante ; **MiniMax H3 = uniquement des PROMPTS fournis à
  l'utilisateur, JAMAIS appelés par l'agent** (OOM), Krita (retouches par
  l'utilisateur), Sculta (volumes 2.5D, par l'utilisateur). Ne rien installer
  sans demander.
- **Règle d'arrêt** : si une génération ou une série de captures dérive (bruit,
  boucle, erreurs en chaîne) → S'ARRÊTER, documenter, rendre la main.
- **Commits locaux uniquement**, docs commités dès que jalon validé, journal
  (`FEUILLE-DE-ROUTE-2026.md`) mis à jour à chaque lot.
- Ne commute rien (mode de rendu défaut, etc.) sans accord explicite.

## 4. État ACTUEL de Jacques (ce qui a été fait — commits)

- `09b744a` : rig 3D procédural devient le rendu principal du 2.5D (carte
  sprite derrière l'option `carte_jacques`) ; membres 2 segments ; cycle de
  course synchronisé à la distance ; poses fusionnées idle/marche/course/air/
  dash/hurt ; absorption d'atterrissage ; poussière MultiMesh ; cape flottante.
- `d8c5f45` : apparence alignée idle test (peau, bottes cuir, ceinture +
  bobine de corde, cape re-proportionnée) ; animation (coudes fléchis au
  phasiage, bob vertical, respiration idle, contre-inclinaison tête) ;
  **orientation 3/4** (lacet racine `yaw = face×(π/2 − 0.42)` lissé, membres
  en rotation.x = plan sagittal).
- `c990184` : affinages ressemblance (crâne/calotte resserrés, nez, 4 mèches +
  nuque, capuchon sphère écrasée, panache cape 3 dents, flare cape) + monde
  vivant (créatures, spores, rim chaud joueur) — hors sujet Jacques mais le rim
  chaud `RimChaud` suit le joueur et aide le rendu.
- `7ac236d` (dernier) : **Jacques v2** — membres capsules + mains-mitaines,
  pivot cheville (semelle à plat à l'appui), roll latéral de course, flottement
  secondaire cape en lacet. Captures idle 1440p + course validées « correct »
  par l'agent, mais **l'utilisateur les juge PAS encore assez beaux** : c'est le
  point de départ.

## 5. Diagnostic : ce qui ne va PAS encore (retour utilisateur + analyse)

### 5.1 Ressemblance avec le dessin idle (à corriger en priorité)
Le dessin de référence montre un jeune homme **élancé** (tête ≈ 1/7, PAS chibi) :
- **Silhouette** : fine, droite, tête légèrement en avant, épaules étroites.
  Le rig actuel est trapu/joufflu (tête ~1/5, torse large) — le réélancir sans
  casser la lisibilité en jeu (le perso fait ~90 px à l'écran ; trouver le
  compromis et le FAIRE VALIDER par capture).
- **Cheveux châtien** : masse volumineuse et désordonnée sur le dessus du crâne.
  Actuellement : 4-5 petits cubes — insuffisants, la calotte fait « casque ».
- **Écharpe orange-rouge** : LONGUE traîne de ruban qui flotte loin derrière.
  Actuellement : 8 boîtes segmentaires suivant `scarf[]` — rendu rigide/rectiligne.
- **Cape/hoodie vert** : LONGUE (sous les genoux), bords très déchiquetés,
  panache large qui traîne derrière. Actuellement : panneau court + 3 dents.
- **Pantalon anthracite long** (bords inférieurs effilochés) + chaussures sombres.
  Actuellement : « salopette » capsule courte, jambes nues en dessous ? — vérifier
  le rendu réel et corriger vers le pantalon long.
- **Ceinture cuir + GROSSE bobine de corde** qui pend à la hanche + mousqueton.
  Actuellement : petit cylindre — à agrandir/repositionner pour qu'il soit
  lisible comme sur le dessin.
- Capuche : repliée dans le dos (visible sur le dessin au niveau des épaules).

### 5.2 Particules et dash (retour utilisateur : « pas encore bien »)
- **Poussière** (`_pousser`/`_maj_poussiere`) : quads halo BLANCS additifs —
  génériques. Retravailler : teinte environnement (poussière roche chaude),
  variation de taille/rotation, trajectoires en éventail, éventuellement
  micro-fragments plutôt que halos ronds.
- **Dash** : afterimages = quads UNIS colorés (`#cfeeff`) sans texture ni pose —
  c'est le point le plus faible. Options (à arbitrer par captures) : fantômes
  texurés du rig (clone de mesh simplifié), traînée de rubans/échos orientés
  selon `dash_dx/dy`, étirement directionnel plus franc + particules orientées.
- **Atterrissage** : le squash + genoux existent ; la poussière d'impact doit
  frapper plus fort (éventail large, quelques fragments).
- **Foulée au sol** : poussière 1 particule/0.13 s — à enrichir (puff orienté
  arrière, cadence liée à la vitesse).

### 5.3 Animation — perfectionnement
- Transitions plus nerveuses (saut : anticipation au tout début si le cerveau
  le permet en lecture seule ; pose d'atterrissage franche).
- Demi-tour : vérifier que le lacet lissé + la foulée ne « dérapent » pas.
- Idle : respiration OK ; ajouter de la vie (regard qui oscille, mèche qui
  bouge, écharpe qui flotte même à l'arrêt — le système `scarf[]` le permet).
- Mort/hurt : relire les poses et les captures avant de valider.

## 6. File d'attente DIFFÉRÉE (ne PAS faire maintenant — Jacques d'abord)

Consigné par l'utilisateur le 2026-12-10, à traiter UNIQUEMENT après son feu
vert « Jacques est parfait » :
1. **Arrière-plan du niveau éveil qui « scintille par moment »** — suspecter :
   spores MultiMesh additifs (twinkle trop franc ?), alphas des reliefs peints
   qui z-fightent, ou brume. À diagnostiquer par captures rapprochées.
2. **Plateformes au mauvais rendu** (décors) — lot séparé.
3. Créatures « immobilees comme un décor » (lot réactions).
4. Branche premier plan (`branche_2k` = scène complète, détourage Krita par
   l'utilisateur ou archivage — arbitrage en attente).
5. Généralisation du monde vivant aux autres thèmes (accord requis).

## 7. Protocole de validation (obligatoire)

- Captures : `"C:/Users/FlowUP/AppData/Local/Microsoft/WinGet/Links/godot.exe"
  --path <projet> [--resolution 2560x1440] -- --capture=<chemin.png>
  --capture-attendre=N --niveau=eveil --rendu=25d [--demo]`
  - `--resolution 2560x1440` AVANT le `--` = captures nettes pour juger le rig
    (méthode validée ; `--zoom=N` reste déframing idle — symptôme connu).
  - `--demo` = course auto + sauts, termine ~7.3 s ; la course au sol se voit
    entre **1.4 et 2.0 s** ; le dash/les sauts viennent plus tard (adapter
    `--capture-attendre` et faire des allers simples).
  - Toujours `grep -c "ERROR"` dans le log après chaque lancer.
- Comparer systématiquement au dessin idle (côte à côte) avant de commit.
- Moins d'allers-retours que possible, mais UNE tâche à la fois ; si une série
  de captures déraille → règle d'arrêt (§3).

## 8. Pièges techniques consignés (résumé — details au journal)

- **GDScript** : expression sur plusieurs lignes ⇒ backslash `\` en fin de
  ligne. Continuer avec `*` ou un opérateur = Parse Error qui fait TOMBER tout
  le projet (toujours vérifier le log après un edit multi-lignes).
- Après un changement de **lacet racine**, toute `rotation.z` restante sur un
  membre/tête/cape devient un roll/profondeur — revérifier les axes (le petit
  roll de foulée sur la racine est VOLONTAIRE et clampé).
- `_y_profil(x_monde, fallback)` prend x en UNITÉS MONDE et rend y monde
  (négatif vers le bas) — ne pas diviser par PXU.
- Style « roche » : les plateformes sont scindées en colonnes de 16 px — pour
  placer quoi que ce soit sur une « plateforme », lire les rects d'origine des
  `massifs` (`niveau.gd`), pas les solides.
- VRAM : Qwen passe même VRAM bloquée (1 image à la fois + vérifier) ;
  MiniMax H3 ne passe PAS avec l'agent chargé → prompts pour l'utilisateur.
- Git : repo SANS remote ; HEAD avant ce lot = `7ac236d` ; untracked volontaire
  à ne pas committer : `assets/fonds/aube/aube_ciel_v1old.png(+.import)`.

## 9. Definition of Done du lot « Jacques parfait »

1. Ressemblance idle validée PAR CAPTURE (gros plan 1440p idle + course +
   saut + dash) : silhouette élancée lisible, cheveux, écharpe à traîne,
   cape longue déchiquetée, pantalon long, bobine de corde visible.
2. Particules retravaillées (poussière colorée variée, impact d'atterrissage
   franche, puff de foulée) — captures avant/après au journal.
3. Dash retravaillé (plus d'afterimage uni) — capture en plein dash.
4. Zéro SCRIPT ERROR ; 2D contrôlé sans régression ; gameplay/physique/palette
   intouchés (diff `git` limité à `joueur_3d.gd` + éventuels helpers 3D).
5. Journal mis à jour + commit local. Puis DEMANDER l'accord pour passer
   aux décors (§6) — ne pas enchaîner seul.