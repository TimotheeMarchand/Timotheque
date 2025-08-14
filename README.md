
# Timothèque — Starter (Ariane)

- Index : **codex.json**
- Client : **ariane.ps1** (supporte Bearer/token/Basic + headers custom)
- Objet : centraliser tes artefacts (mods, outils, docs) avec des **raccourcis stables** utilisables dans n’importe quel thread.

## Exemples
Lister :  
```powershell
.riane.ps1 -List
```

Télécharger la dernière version + vérifier + dézipper :  
```powershell
.riane.ps1 -Id cleansweep.win -Latest -Verify -Unzip
```

Utiliser un **codex distant** (GitHub/Gist/Drive/serveur perso) :  
```powershell
$env:PANTSU_TOKEN = "<TOKEN_PRIVÉ_SI_BESOIN>"
.riane.ps1 -Shortcut cs -IndexUrl "https://raw.githubusercontent.com/<toi>/Timotheque/main/codex.json" -AuthToken $env:PANTSU_TOKEN -AuthScheme token -Verify -Unzip -Open
```

## Conventions
- IDs `groupe.nom` (ex: `ptx.visible_shield`, `scripts.tac.reassemble`)
- Versions SemVer
- `sha256` et `size` toujours renseignés
- `shortcuts` pour les alias rapides (`"cs"`, `"tac"`, `"ptx-memo"`)
