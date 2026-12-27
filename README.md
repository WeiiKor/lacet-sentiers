# lacet-sentiers

Sentiers de randonnée et itinéraires vélo balisés, tirés d'OpenStreetMap et découpés en petites cases de carte. Refaits chaque semaine.

**Données : © les contributeurs d'[OpenStreetMap](https://www.openstreetmap.org/copyright), sous licence [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/).** Ces fichiers en sont dérivés et restent sous la même licence : chacun peut les reprendre en gardant cette mention. Extraits fournis par [Geofabrik](https://download.geofabrik.de/).

## Fichiers
- `index.json` : date, pays et cases disponibles.
- `9/x/y.json` : une case (niveau de zoom 9). `s` : itinéraires nommés `[id, nom, numéro, niveau, type, couleur, marque, tracés]`. `p` : tronçons sans nom `[type, couleur, tracés]`.
- Niveau : 0 international, 1 national, 2 régional, 3 local. Type : 0 à pied, 1 vélo, 2 VTT. Tracés au format « encoded polyline », précision 5.

Certains noms et balisages (GR®, GR® de Pays) sont des marques de la FFRandonnée. Le champ `marque` vaut 1 pour ces itinéraires, afin de pouvoir les écarter.

Une erreur sur un sentier se corrige directement dans OpenStreetMap ; elle arrive ici la semaine suivante.
