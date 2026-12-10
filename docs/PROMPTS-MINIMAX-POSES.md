# PROMPTS MINIMAX H3 — Poses Jacques (à lancer depuis ton UI ComfyUI)

Contexte : le workflow « image to image with prompt » (MiniMax H3 + Prompt
Enhancer Qwen3.5) fait planter le backend quand je le rejoue par API
(MiniMax = trop lourd pour la RAM restante ; Qwen Image passe, lui).
Donc : **toi**, depuis ton UI (celle qui tournait hier soir sans problème),
avec **tes réglages habituels** :

- Workflow : « image to image with prompt »
- Image chargée : `jacques_idle test_00001_.png` (l'ancre de style — c'est
  la pose de référence, la plus jolie)
- Redimensionner « scale total pixels » : **8 MP** (comme hier soir)
- KSampler : steps 11, cfg 1.8, euler, simple, denoise 1.00, seed randomisée
- Boolean (Enable PE?) : **true** (mon prompt brut est enrichi auto)
- **Change le nom de sortie** (filename_prefix) comme indiqué sous chaque
  prompt, pour que je retrouve les fichiers sans ambiguity.

Règle (la nôtre) : si une génération sort bruitée, en boucle ou en dérive de
style par rapport à l'idle → ne pas relancer en série, me le dire et on
ajuste le prompt ensemble.

Fond requis pour le pipeline de détourage : **fond gris clair dégradé +
ombre au sol peinte**, profil côté droit, silhouette lisible (comme l'idle).

---

## 1. Run A — contact (jambes EN GRAND ÉCART)

Sortie : `jacques_runA_contact`

```
Conserve exactement le personnage, le style et la palette de l'image de
reference (petit grimpeur echarpe orange, cape verte, peinture douce aube).
Meme character, nouveau pose : course pleine vitesse, JAMBES EN GRAND ECART
(jambe avant tendue vers l'avant, jambe arriere tendue vers l'arriere),
BRAS OPPOSES (bras avant en arriere, bras arriere en avant), buste penche
en avant, echarpe et cape au vent vers l'arriere, pied avant frappant le
sol, silhouette tres lisible, profil cote droit, fond gris clair degrade,
ombre au sol peinte, pas de texte
```

## 2. Run B — sustentation (pass, une jambe fléchie genou haut)

Sortie : `jacques_runB_pass`

```
Conserve exactement le personnage, le style et la palette de l'image de
reference. Meme character, nouvelle phase de course : UNE seule jambe
flechie sous le corps (genou monte haut), l'autre jambe tendue, bras
quasi verticaux et rapproches du buste, echarpe ondulee, silhouette
condensee verticalement, profil cote droit, silhouette tres lisible,
fond gris clair degrade, ombre au sol peinte, pas de texte
```

## 3. Run C — descente (down, amorti)

Sortie : `jacques_runC_down`

```
Conserve exactement le personnage, le style et la palette de l'image de
reference. Meme character, phase de descente de course : jambe avant
flechie qui amortit (talon proche du sol), buste au-dessus de la jambe,
bras en balancier median, echarpe retombante, profil cote droit,
silhouette tres lisible, fond gris clair degrade, ombre au sol peinte,
pas de texte
```

## 4. Run D — poussée (extension arrière)

Sortie : `jacques_runD_poussee`

```
Conserve exactement le personnage, le style et la palette de l'image de
reference. Meme character, phase de_poussee de course : jambe arriere en
extension complete (orteils appuies), jambe avant remontee genou haut,
buste incline vers l'avant, echarpe retombante, profil cote droit,
silhouette tres lisible, fond gris clair degrade, ombre au sol peinte,
pas de texte
```

## 5. Run E — réception opposée (miroir de A)

Sortie : `jacques_runE_reception`

```
Conserve exactement le personnage, le style et la palette de l'image de
reference. Meme character, reception de course OPPOSEE a la frame de
contact : jambe avant tendue en arriere, jambe arriere tendue en avant
(inverse du contact), bras croises inversement, buste redresse, echarpe
au vent, profil cote droit, silhouette tres lisible, fond gris clair
degrade, ombre au sol peinte, pas de texte
```

## 6. Jump v2 (saut dynamique)

Sortie : `jacques_jump_v2`

```
Conserve exactement le personnage, le style et la palette de l'image de
reference. Meme character, SAUT dynamique : genou avant monte haut,
l'autre jambe repliee, un bras vers le haut l'autre vers l'arriere,
echarpe fouettee vers le bas, expression determinee avec sourcils
fronces (petite moue determined humorous), silhouette en diagonale,
profil cote droit, silhouette tres lisible, fond gris clair degrade,
ombre au sol peinte, pas de texte
```

## 7. Dash (traversée éclair)

Sortie : `jacques_dash`

```
Conserve exactement le personnage, le style et la palette de l'image de
reference. Meme character, DASH directionnel vers la droite : corps
etire dans l'axe, jambe avant tendue, bras plaquees le long du buste,
echarpe et cape en ligne droite derriere, legere trainee de vent peinte,
extreme lisibilite de la silhouette, profil cote droit, fond gris clair
degrade, ombre au sol peinte, pas de texte
```

## 8. Falling v2 (chute, sans dérive 3D)

Sortie : `jacques_falling_v2`

```
Conserve exactement le personnage, le style et la palette de l'image de
reference (peinture douce 2D, PAS de rendu 3D). Meme character, CHUTE
libere : bras en augmentation au-dessus de la tete (cailles ouvertes),
jambes flechies desordonnees, echarpe montante au-dessus de la tete,
cape gonflee par le vent ascendant, yeux ecarquilles (humour), profil
cote droit, silhouette tres lisible, fond gris clair degrade,
pas d'ombre au sol, pas de texte
```

---

## Après ta génération

Dépose les PNG dans `ComfyUI-Shared/output/` (comme tes autres raws) et
préviens-moi. Je m'occupe du détourage HD (`tools/detourage_jacques.py
--hd`), des in-betweens de run (`tools/inbetweens_run.py --cell=192`),
de l'intégration des sheets et de la capture Éveil pour validation.

> Note : l'idle et les runs/jump/land/hurt/walk existants restent le repli
> tant que les nouvelles versions ne sont pas validées.