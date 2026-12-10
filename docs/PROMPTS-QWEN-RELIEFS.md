# Prompts Qwen Image — reliefs peints v2 (bandes panoramiques)

Contexte : les reliefs LOT 2 (`relief_loin/milieu/proche.png`) sont des
bandes planes à arêtes zigragées ; la mission DA veut des silhouettes
peintures organiques « façon Nine Sols / Hollow Knight » sans jamais
copier leur contenu. Génération prévue via ComfyUI workflow
« qwen text to img » (`tools/comfy/gen_decor.py`), **uniquement quand
la VRAM/RAM est libre** (incident MiniMax : serveur tué par OOM ; ne
pas lancer avec < 4 Go VRAM libres ni < 4 Go RAM libres).

## Réglages (repris du workflow utilisateur, voir gen_decor.py)
- UNet `chatrlabs_qwen_image21_step90000_bf16`, CLIP `qwen3vl_8b`
  (type qwen_image), VAE `qwen_image_2.1`, ModelSamplingAuraFlow shift 3
- KSampler : er_sde / simple / 35 steps / cfg 5 / denoise 1.00
- Size : 2048×544 (multiples de 16 ; bande panoramique)
- Sortie : `ComfyUI-Shared/output/escalade_decor/<nom>_00001_.png`
- Fond **noir pur** demandé dans le prompt → détourage luminance
  (même protocole que `aube_branche_hd.png`), puis calibration du
  décalage écran `dy` des crêtes (voir §3).

## Prompt négatif (réutilisable, §3 prompts-da.md + workflow user)
> photorealistic, 3D render, generic fantasy art, muddy colors,
> unreadable silhouettes, excessive bloom, overexposed lighting,
> cluttered composition, random details, flat backgrounds, poorly
> defined platforms, excessive particle effects, UI covering the
> screen, copied characters, copied environments, recognizable
> copyrighted designs, logos, text, watermark, low contrast gameplay
> elements, low quality, bad anatomy, extra limbs, missing limbs,
> photographic grain

## 1. relief_loin_v2 (couche lointaine, saumon rosé)
> Wide panoramic 2D game background band, single distant mountain
> ridge silhouette painted in soft rose-salmon gouache (#c57e65),
> organic smooth eroded ridgeline with gentle dunes and passes, thin
> warm golden rim light traced along the top edge of the ridge, soft
> atmospheric haze dissolving the lower half of the ridge into pure
> black background, painterly brush strokes, melancholic poetic dawn
> mood, dark fantasy art direction, flat horizontal band composition,
> ridge occupying the middle of the band, empty pure black above and
> below, no sky, no sun, no clouds, no stars, no text

## 2. relief_milieu_v2 (couche moyenne, prune)
> Wide panoramic 2D game background band, single middle-distance
> mountain ridge silhouette painted in deep plum gouache (#5d3646),
> organic eroded ridgeline with rocky bumps and shallow valleys,
> subtle warm rim light on the top edge, painterly brush strokes with
> visible gouache texture, lower third dissolving into pure black
> background, melancholic poetic dawn mood, dark fantasy art
> direction, flat horizontal band composition, ridge in the middle of
> the band, empty pure black above and below, no sky, no sun, no
> clouds, no text

## 3. relief_proche_v2 (couche proche, prune sombre)
> Wide panoramic 2D game background band, single near foreground
> ridge silhouette painted in very dark plum gouache (#2e1726),
> bold organic eroded ridgeline, slight golden rim light only on a
> few crest peaks, heavy painterly brush strokes, solid dark body
> filling the lower half of the band over pure black background,
> melancholic poetic dawn mood, dark fantasy art direction, flat
> horizontal band composition, empty pure black above the ridge, no
> sky, no sun, no clouds, no text

## Règles d'arrêt (utilisateur)
- Bruit, image en boucle/identique, dérive de style ou d'arêtes
  triangulaires « papier découpé » → S'ARRÊTER, documenter, ne pas
  enchaîner les régénérations.
- Après détourage : mesurer la y de crête (première ligne alpha >
  seuil, moyenne sur plusieurs x) et poser `dy` écran pour que les
  crêtes tombent à ~55 % / ~68 % / ~80 % de l'écran (convention
  actuelle `dy_px` de `scripts/fond.gd` et `_ajoute_sprite_da` de
  `scripts/niveau_3d.gd`).
- Validation par captures des DEUX modes (2D et 2.5D) avant commit.