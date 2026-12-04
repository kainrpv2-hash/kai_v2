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
5. Éclat final, puis l'aura se dissipe.

Le sceau est **à vie** : il reste sur le front après la mort (il est aussi dessiné sur le cadavre), à chaque réapparition, après une déconnexion ou un redémarrage du serveur (sauvegarde par SteamID), et même après un changement de modèle. Le clic droit de l'arme ne l'efface pas (`AllowRemove = false` dans `sh_config.lua`) ; seule la commande superadmin `hyuga_seal_remove <nom>` peut le retirer, en cas d'erreur.

## Preview

Elle reprend les mêmes poses, le même sceau, la même aura et la même mise en scène que l'addon.

Les personnages sont les modèles du serveur, convertis depuis leurs fichiers GMod :
- **Corps :** `man_p_pyjama`, avec son maillage, son squelette ValveBiped, sa texture et l'ombrage cartoon de sa rampe `$lightwarptexture`.
- **Tête :** la tête Solve `head_001`, greffée sur le corps par les noms d'os comme le fait le bonemerge en jeu. Ses yeux sont éclaircis en Byakugan.
- **Peau :** teintée comme en jeu, par la couleur du joueur.
- **Sceau :** il est projeté sur la vraie surface du front.

Les cheveux sont un modèle à part sur le serveur et ne sont pas dans l'archive. La preview pose donc une coiffure longue ajustée au crâne.

Les fichiers convertis (`preview/gmod_model.js` et `preview/gmod_head.js`) ne sont pas versionnés, car c'est le contenu de votre serveur. Pour les régénérer :

```
python3 tools/convert_mdl.py squelette/models/potatoes/man_p_pyjama/man_p_pyjama.mdl squelette preview/gmod_model.js GMOD_MODEL
python3 tools/convert_mdl.py squelette/models/jack/solve/solve_naruto_head/head_001.mdl squelette preview/gmod_head.js GMOD_HEAD
``` Le rendu passe par un pipeline HDR : bloom façon Unreal, tone mapping ACES, vignettage, grain et légère aberration chromatique.

- La cérémonie se lance seule au chargement. Le bouton « Lancer la cérémonie » la rejoue.
- Glisser : caméra libre. Molette : zoom.

## Régénérer les fichiers

```
cd tools
python3 make_assets.py        # sceau, textures, sons de l'addon, preview/assets.js
python3 build_preview.py      # preview/sounds.js (ffmpeg requis)
```
