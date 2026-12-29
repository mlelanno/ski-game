# Conventions de travail

## Déroulement

- Une étape = une branche + une pull request + un compte rendu court.
- L'étape suivante ne commence qu'après accord du propriétaire.
- `main` contient uniquement des étapes validées.

Branches : `etape-02-osm-markstein`.
Commits : `type: résumé en français`, avec `feat`, `fix`, `docs`, `test`,
`refactor` ou `chore`.

## Code

- Python : type hints, fonctions courtes, commentaires en français qui
  expliquent le pourquoi.
- GDScript : typage statique, une responsabilité par script.
- Noms de variables et de fichiers en anglais, documentation en français.
- Aucune condition sur le nom d'une station : tout passe par sa config.
- Une dépendance s'ajoute seulement si elle évite un vrai travail. Elle est
  justifiée dans la pull request.

## Tests

- Les tests du pipeline tournent sans réseau, sur de petits extraits enregistrés.
- Un bug corrigé = un test qui l'aurait détecté.

## Données et sécurité

- Jamais de clé API ni de mot de passe dans Git. Les secrets vont dans `.env`,
  qui est ignoré.
- Ne pas copier les plans de pistes officiels. Les valeurs officielles servent
  uniquement à la validation, avec leur source.
- Toute nouvelle source de données est ajoutée au tableau des attributions du
  README avant d'être utilisée.
- Respecter les serveurs publics : cache d'abord, une requête à la fois.

## Travailler sur le disque D

Dans PowerShell, avant d'installer quoi que ce soit :

```powershell
cd D:\ski-game
New-Item -ItemType Directory -Force .local\tmp, .local\pip-cache | Out-Null
$env:TEMP = "D:\ski-game\.local\tmp"; $env:TMP = $env:TEMP
$env:PIP_CACHE_DIR = "D:\ski-game\.local\pip-cache"
python -m venv .venv
```

Ces variables valent pour la fenêtre PowerShell ouverte. Pour Godot, utiliser la
version portable dans `D:\Godot` et créer un fichier vide nommé `_sc_` à côté de
l'exécutable : l'éditeur garde alors ses réglages dans ce dossier.
