# PROMPT — DA 2026 : MONTER LE RENDU ET L'ANIMATION (réf. Rayman Legends RETOLD 2026)

> Document de référence pour la prochaine session. Mis à jour 2026-12-10.
> Décisions utilisateur actées : référence = **Rayman Legends RETOLD (2026)**
> pour le RENDU/L'ANIMATION uniquement ; outils téléchargés et installés ;
> univers dark/magic/humour, palette et niveaux de détails CONSERVÉS.
> **§6 confirmé par l'utilisateur le 2026-12-10** (référence = niveau I
> « éveil » ; animation hybride ; HD ; règle d'arrêt sur génération ratée ;
> commits locaux). Pilotage + prompts ComfyUI prêts :
> `docs/PLAN-PRODUCTION-DA-2026-12-10.md`.

---

## 0. Ce qui NE CHANGE PAS (contraintes permanentes)

- **L'univers reste : dark / magic / humour.** Pas de bascule « à la Mario »
  ni vers un style coloré-chaleureux. La DA actuelle (§1 de
  `PROMPT-REFONTE-2026.md` : sombre, mélancolique, poétique, références
  Nine Sols / Hollow Knight, palette bleu foncé / violet, accents
  cyan-dorés) est CONSERVÉE.
- **Le changement visé porte uniquement sur le RENDU GRAPHIQUE** : qualité
  d'animation, peinture des décors, rendu visuel, éclairage, vivacité du
  monde. Pas sur la palette, pas sur le thème, pas sur l'ambiance.
- **Les niveaux de détails existants sont conservés.** Les décors actuels
  sont déjà denses (parallaxe peinte §4, éclairage/post-process §5, portage
  2.5D `PROMPT-PORTAGE-25D.md`) : on monte la QUALITÉ de ce qui existe,
  on ne simplifie rien et on ne remplace pas le contenu.
- **Gameplay, contrôles, physique : INTOUCHÉS** (règle absolue).
- **Confidentialité : repo 100 % local, AUCUN remote.** Rien ne sort de la
  machine. Aucun asset de jeu téléchargé depuis Internet (les outils
  logiciels téléchargés le sont, pas les contenus du projet).

## 1. La référence : Rayman Legends RETOLD (sorti décembre 2026)

Jeu remake du classique 2013 par Ubisoft Montpellier/Milan, moteur **Snowdrop**,
60 FPS sur Switch 2 / PS5 / Series X/S. Sert de **balise de niveau de
qualité technique et artistique**, jamais de contenu à copier.

### 1.1 Ce que le jeu fait (résultats de recherches, 2026-12-10)

- **Rendu** : abandon des décors 2D peints en parallaxe au profit d'assets
  **entièrement 3D** → un 2.5D qui ressemble à « un film CG interactif ».
  PBR, éclairage dynamique, ombres dynamiques, effets volumétriques ;
  l'éclairage 3D est utilisé pour **approximer le design peint d'origine**
  (la peinture guide la lumière, pas l'inverse).
  *(Digital Foundry, revue technique 2026-12-03)*
- **Animation** : **plus de 7 000 clips d'animation entièrement keyframed,
  faits main**. Principes cités par l'équipe : « strong timing, clear
  posing, a lot of personality » ; jeu d'acteur cartoon exagéré ET
  performance subtile ; règle d'or : « l'animation ne doit jamais gêner la
  compréhension de l'action ». Pipeline : concept art 2D → sculpture
  (ZBrush) → rigs (Maya) → tests itératifs de déformation/jeu d'acteur →
  éclairage et VFX créés directement dans le moteur.
  *(Interview 80.lv, 2026-12-04, Marco Renso / Loïc Gounon)*
- **Décors vivants** : faune considérablement étendue — créatures qui
  errent en arrière-plan et rampent au sol de chaque scène ; « un monde
  vivant, qui respire ». Matériaux plus riches, effets atmosphériques,
  végétation, « une infinité de détails ». Environnements cintrés en 3D.
  *(VGC feature 2026-06-02 ; Nintendo Life 2026-06-02)*
- **Caméra** : système rénové — champs plus larges, angles qui révèlent
  des landmarks au fil de la course (« courber un décor pour qu'un
  landmark apparaisse »), révélations qui n'interrompent pas le niveau.
- **Direction artistique** : « équilibre entre exagération cartoon et
  réalisme des matériaux/lumière ; pas de photoréalisme, mais un monde
  fantastique assez tangible pour qu'on y croie » ; esprit artisanal,
  attention au détail ; alternance de contrastes (moments spectaculaires /
  poétiques / fous).
  *(Xbox Wire interview direction artistique, 2026-12-03)*
- **⚠️ Leçon des critiques (à ne PAS reproduire)** : les arrière-plans très
  détaillés rendaient parfois les plateformes difficiles à lire ;
  l'équipe a compensé (FOV plus large, avertissements visuels plus tôt).
  → Pour nous : la lisibilité gameplay reste NON NÉGOCIABLE, la densité de
  détails ne doit jamais concurrencer le plan de jeu (séparation par les
  VALEURS, pas seulement la couleur).

### 1.2 Traduction méthodologique pour NOTRE jeu (Godot 2D/2.5D, sans copie)

On ne reconstruit PAS le jeu en 3D ; on transpose les méthodes Retold à
notre architecture 2.5D peinte existante :

| Méthode Retold | Adaptation à ESCALADE (univers dark/magic/humour) |
|---|---|
| Décors 3D « film CG interactif » | Plans peints de qualité Retold : matière tangible (pinceau propre, textures riches), perspective atmosphérique, éclairage dynamique par-dessus les plans peints (2D lights + shaders), courbure subtile des silhouettes de décors |
| 7 000 clips keyframed main | Densité d'animation par persona : chaque état a ses poses clés expressives (Godot AnimationPlayer, plusieurs clips par état), timing fort, poses lisibles, SECONDARIRES additives (cheveux/vêtements/écharpe — déjà recommandé — méthode Dead Cells — dans le journal du 2026-12-09) |
| Faune vivante en arrière-plan | Créatures ambiantes dark/magiques qui errent dans les décors (silhouettes ombrageuses, lucioles, spores, petites bêtes à la morgue — humour), mouvements permanents même hors interaction |
| Caméra qui révèle des landmarks | Micro-révélations caméra sans couper le niveau : un vide, une tour, une créature géante qui se révèle au fil de la course |
| Lumière 3D approximant la peinture | Une lumière principale cohérente par zone + rim light + bloom ciblé sur les sources magiques ; la lumière guide l'œil ET le gameplay (règle §1 déjà en place) |
| Lisibilité avant tout | Contraste de valeurs plan de jeu / décor renforcé, densité contrôlée en arrière-plan, signaux d'avertissement visuels tôt (leçon des critiques) |
| Esprit artisanal, contrastes | Alternance moments spectaculaires / poétiques / drôles dans la mise en scène des zones |

**Interdiction absolue** : reproduire des personnages, créatures, décors,
logos, interfaces ou éléments reconnaissables de Rayman (ou toute œuvre
existante). On copie une MÉTHODE DE TRAVAIL, jamais du contenu.

## 2. Le prompt (v2 — ajusté sur Retold 2026)

« Tu es directeur artistique, technical artist et programmeur spécialisé
dans les jeux de plateforme 2D/2.5D.

Améliore le rendu graphique et l'animation d'un jeu de plateforme 2.5D
existant, SANS changer son univers (dark, magique, avec une touche
d'humour), SA palette, SA direction artistique et SON gameplay.
Objectif : un niveau de qualité visuelle comparable à Rayman Legends
Retold (2026) — non pas son contenu, mais ses méthodes : monde vivant et
tangible, décors denses mais hiérarchisés, animation keyframed expressive
et lisible, éclairage dynamique qui respecte le design peint, caméra qui
raconte sans interrompre. Tout doit être ORIGINAL, sans aucun élément
copié d'une œuvre existante.

Rendu :
- décors en plans superposés à matière tangible (pinceau propre, textures
  riches, jamais plates ni photo), perspective atmosphérique ;
- éclairage dynamique cohérent par zone : lumière principale unique,
  rim light sur les personnages, ombres stylisées, bloom limité aux
  sources magiques, effets volumétriques légers, profondeur de champ
  douce sur les plans lointains ;
- monde vivant en permanence : créatures ambiantes, végétation animée,
  particules magiques (spores, lucioles, poussières), même hors
  interaction ;
- lisibilité NON NÉGOCIABLE : contraste de valeurs fort entre le plan de
  jeu et le décor, densité d'arrière-plan contrôlée, avertissements
  visuels précoces ;
- niveaux de détails actuels conservés : on monte la qualité, pas la
  simplification, pas le remplacement du contenu existant.

Animation :
- animation keyframed dense et expressive : timing fort, poses claires,
  personality — l'exagération au service de la lisibilité, jamais contre ;
- transitions fluides entre TOUS les états (repos/marche/course/saut/
  chute/réception/interaction), poses de récupération ;
- animations secondaires additives (cheveux, vêtements, accessoires) ;
- anticipation, overshoot, squash & stretch modéré, follow-through ;
- 60 FPS, game feel réactif (coyote time, jump buffer conservés).

Caméra et mise en scène :
- micro-révélations de décors au fil du déplacement (landmarks en
  profondeur), sans jamais couper le gameplay ;
- alternance de rythmes : moments spectaculaires, respirations poétiques,
  touches d'humour — dans le registre dark/magic du jeu.

Contraintes :
- univers dark/magic/humour et palette actuels INTOUCHÉS ;
- gameplay/contrôles/physique INTOUCHÉS ;
- assets générés localement uniquement (ComfyUI + Krita + Sculta + outils
  du projet), jamais téléchargés depuis Internet ; projet privé ;
- travailler par étapes courtes et vérifiables sur un niveau de
  RÉFÉRENCE existant (pas une scène jetable), avec captures avant/après
  à chaque étape et validation utilisateur entre chaque lot, puis
  généralisation aux autres thèmes après accord. »

## 3. Chaîne d'outils — INSTALLÉE et VÉRIFIÉE (2026-12-10)

Racine outils du workspace Bionic :
`C:\Users\FlowUP\.lmstudio\apps\bionic\projects\1a5798f1-6e63-4a82-a7f2-8078828e2243\workspace`

| Outil | Version | Emplacement / commande | Usage |
|---|---|---|---|
| Godot | 4.7.2 | `C:/Users/FlowUP/AppData/Local/Microsoft/WinGet/Links/godot.exe` | moteur, AnimationPlayer, Skeleton2D, shaders, boucle `--capture` |
| **FFmpeg** ✅ installé (winget `Gyan.FFmpeg`) | 9.1 full | `ffmpeg` / `ffprobe` (alias WinGet Links, PATH utilisateur) | conversion séquences d'animation, mp4/gif de relecture rapide |
| **Krita** ✅ installé (portable, ZIP officiel) | 5.3.5 | `…\workspace\outils\krita-x64-5.3.5\bin\krita.exe` | peinture/retouche des décors et textures peintes. NB : `winget install KDE.Krita` échoue (UAC refusé, erreur 0x800704c7) → version portable utilisée ; l'installeur MSI peut être relancé par l'utilisateur plus tard |
| **Sculta** ✅ installé (npm global `sculta-3d`) | 0.4.6 (WASM) | `sculta` dans le PATH | moteur 3D headless pour agents (remplace Blender) : `sculta eval --strict --out x.glb --render x.png --draw x.svg` ; rendu studio sans GPU ; serveur MCP : `npx -y -p sculta-3d sculta-mcp` ; skill officiel : https://github.com/wrong-nebula/sculta (SKILL.md à la racine du repo) |
| ComfyUI Desktop | installé | `C:\Users\FlowUP\AppData\Local\Comfy-Desktop\` | concepts, planches de style, textures peintes, poses/sprites, in-betweening (modèles locaux ; réglages de l'utilisateur) |
| Python + Pillow | 3.12 | hôte + sandbox | détourage, tuilage, QA raster, compositing, planches de contact |
| Node.js / npm | 24.22.0 / 12.2.0 | PATH | exécution de Sculta et outils npm |
| Git | repo 100 % local, AUCUN remote | `C:\Users\FlowUP\Desktop\ia\mes-jeux\escalade-godot` | versions, confidentialité |

### Optionnels — NON installés (à signaler, installer sur demande)
| Outil | Pourquoi | Coût |
|---|---|---|
| Aseprite ou Libresprite | animation image par image / in-betweening assisté (pas dans winget ; téléchargé depuis leur site) | Aseprite ~20 € ; Libresprite gratuit |
| Blender | remplacé par Sculta pour la 2.5D (volumes, blocks-out, caméras) ; utile seulement si besoin avancé | gratuit, ~1 Go |
| GIMP | redondant avec Krita | gratuit |

**Constat honnête sur l'échec de la démo du 2026-12-09** : elle avait été
produite qu'avec Pillow (peinture procédurale) alors que ComfyUI + modèles
locaux étaient disponibles. La chaîne de production passe désormais par
ComfyUI (génération) + Krita (retouche peinture) + Sculta (volumes 2.5D)
+ Godot (assemblage/animation) + FFmpeg (relecture).

## 4. Skills du projet — inventaire utile

Emplacement : `…\workspace\awesome-gamedev-agent-skills\skills\`
(lire le `SKILL.md` de chaque skill avant usage)

### À utiliser en priorité pour la mission DA
- `genres/platformer/` — spécifiques plateforme 2D
- `disciplines/create-game-assets/` — guide de style, brief direction
  artistique (`assets/art-direction-brief.md`), QA raster
  (`scripts/asset_report.py`), manifestes et provenance des assets
- `disciplines/game-feel/` — juteux, feedback, juice (sans casser le gameplay)
- `disciplines/shader-programming/` — shaders de rendu peint/éclairage
- `godot/godot-animation/` — AnimationPlayer, SpriteFrames, transitions
- `godot/godot-shaders/` — shaders 2D Godot
- `godot/godot-2d-movement/` — cohérence animation/déplacements
- `workflows/prototype-fast/` — boucles de prototypage rapides

### Utiles en support
- `disciplines/camera-systems/` — caméras 2.5D, micro-révélations
- `disciplines/level-design/` — lisibilité, grammaire visuelle
- `disciplines/performance-optimization/` — budget 60 FPS
- `godot/godot-gdscript/`, `godot/godot-nodes-scenes/`,
  `godot/godot-signals-groups/`, `godot/godot-resources/`,
  `godot/godot-tilemap/`
- Skill Sculta officiel (repo GitHub, section Skills) — usage CLI/MCP

## 5. État du repo et de la history (2026-12-10)

- HEAD : `bb07e44` (Docs : phases 7a-7c + note DA Rayman Legends Retold).
  Les 4 commits de la mission DA rejetée ont été retirés (recoverable via
  reflog si besoin).
- Working tree : `.gitignore` modifié (ignore `tools/__pycache__/`) ;
  non suivis : `PROMPT-PORTAGE-25D.md`, 3 fichiers `.uid` Godot existants,
  et LE PRÉSENT document. **Rien n'est commité** — l'utilisateur décide.
- Effacement du 2026-12-09 : mission DA v1 entièrement supprimée
  (scène DemoDA, `assets/da/`, `tools/generer_demo_da.py`,
  `docs/BIBLE-ARTISTIQUE-DA2026.md`, flag `--demo-da`, captures r11/r12,
  journaux §10 restaurés). Cause : interprétation erronée (palette
  « colorée/chaleureuse » au lieu de monter le RENDU en gardant
  dark/magic/humour) + production sans les outils adaptés.

## 6. Déroulé de la prochaine session (nouvelle fenêtre)

1. **Lire en entier** : ce document + `docs/FEUILLE-DE-ROUTE-2026.md`
   (pièges techniques + journal) + `docs/PROMPT-REFONTE-2026.md` (§1 DA
   actuelle à CONSERVER, §4 parallaxe, §5 éclairage, §8 contraintes) +
   `PROMPT-PORTAGE-25D.md` + `prompts-da.md` (workspace — les 5 prompts
   DA de l'utilisateur, dont le prompt visuel dark/mélancolique de référence).
2. **Confirmer avec l'utilisateur** (ne rien produire avant ses réponses) :
   - niveau/thème existant servant de **scène de référence** (banc d'essai
     rendu + animation) ;
   - technique d'animation : hybride squelette 2D (Skeleton2D +
     AnimationPlayer) avec poses clés générées via ComfyUI, ou
     entièrement image par image ? (recommandation : hybride) ;
   - résolution interne : rester 960×540 logique ou passer en HD ?
   - rythme de validation (captures avant/après par lot) ;
   - faut-il committer l'état actuel des docs ?
3. **Produire** la scène de référence selon §2, en étapes courtes :
   captures `--capture` avant/après obligatoires (`view_images` pour
   vérifier), jamais de remplacement massif sans feu vert.
4. Rappels techniques : voir « Pièges techniques » de la feuille de route
   (GDScript, captures, assets) + sandbox Python = Pillow seulement.
5. Confidentialité : aucun remote, aucun asset externe, rien ne sort.