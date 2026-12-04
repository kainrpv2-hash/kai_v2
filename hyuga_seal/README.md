# Hyuga : sceau de l'oiseau en cage

La cérémonie où la branche principale Hyûga grave le sceau de l'oiseau en cage (Kago no Tori no Juin) sur le front d'un membre de la branche secondaire. C'est un addon Garry's Mod pour serveur Naruto RP, accompagné d'une preview 3D jouable dans le navigateur.

Le sceau est redessiné d'après la vidéo de référence : X vert aux bras évasés, deux volutes, deux traits effilés et contour noir, dessiné de gauche à droite avec une lueur verte. L'aura de chakra bleu reprend la scène de la branche secondaire de la seconde vidéo.

Fan-art non commercial. Naruto © Masashi Kishimoto / Shueisha / Studio Pierrot.

| Dossier | Contenu |
|---|---|
| `gmod/addon/hyuga_seal/` | L'addon à copier dans `garrysmod/addons/` (installation et commandes : `gmod/LISEZMOI.txt`) |
| `preview/index.html` | Preview jouable : double-clic, rien à installer |
| `tools/make_assets.py` | Génère le sceau, les textures de l'aura (VTF + PNG) et les sons (WAV) |
| `tools/build_preview.py` | Encode les sons de la preview et produit une version en un seul fichier |
| `tools/convert_mdl.py` | Convertit un modèle de joueur GMod (`.mdl` + `.vvd` + `.dx90.vtx` + `.vtf`) pour la preview |

## La cérémonie

1. La cible accepte (E) ou refuse (R).
2. Elle s'assoit en seiza. L'ancien forme le sceau à une main.
3. Une aura de chakra bleu, discrète, monte autour de la cible.
4. L'ancien pose deux doigts sur le front, puis le sceau se grave de gauche à droite.
5. Éclat final, puis l'aura se dissipe. Le sceau reste sur le front et il est sauvegardé.

## Preview

Elle reprend les mêmes poses, le même sceau, la même aura et la même mise en scène que l'addon.

Les personnages sont le modèle de joueur du serveur (`man_p_pyjama`), converti depuis ses fichiers GMod : maillage, squelette ValveBiped, texture et ombrage cartoon de la rampe `$lightwarptexture`. La peau est teintée comme en jeu (alpha de la texture). Ce modèle est un corps sans tête, car la tête est un modèle séparé sur le serveur. En attendant le modèle de tête, la preview pose une tête dessinée sur l'os `Head1`.

Le fichier converti (`preview/gmod_model.js`) n'est pas versionné, car c'est le contenu de votre serveur. Pour le régénérer, ou pour convertir un autre modèle :

```
python3 tools/convert_mdl.py chemin/vers/modele.mdl dossier_contenant_materials preview/gmod_model.js GMOD_MODEL
``` Le rendu passe par un pipeline HDR : bloom façon Unreal, tone mapping ACES, vignettage, grain et légère aberration chromatique.

- La cérémonie se lance seule au chargement. Le bouton « Lancer la cérémonie » la rejoue.
- Glisser : caméra libre. Molette : zoom.

## Régénérer les fichiers

```
cd tools
python3 make_assets.py        # sceau, textures, sons de l'addon, preview/assets.js
python3 build_preview.py      # preview/sounds.js (ffmpeg requis)
```
