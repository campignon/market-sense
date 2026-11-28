# MarketSense 0.1

MarketSense affiche dans les infobulles natives de WoW Forever le prix de revente au marchand et les prix unitaires observés lors du dernier scan valide de l’hôtel des ventes. Une fois le scan enregistré, les prix restent consultables en ramassant du butin, loin du commissaire-priseur et après reconnexion. L’addon fonctionne seul, en français ou en anglais.

**Client ciblé** — World of Warcraft Forever 1.60.1, interface 16001. Le produit `wowf` et le build installé **71139** ont été identifiés sur disque. La lecture des sources Forever et les tests hors jeu couvrent l’implémentation. La validation en session de jeu reste à effectuer.

## Installation

1. Fermer le client puis copier le dossier [MarketSense](MarketSense) dans `World of Warcraft/_forever_/Interface/AddOns/`.
2. Vérifier que le manifeste se trouve exactement dans `AddOns/MarketSense/MarketSense.toc`.
3. Démarrer Forever et activer **MarketSense** dans la liste des addons.

## Utilisation

1. Ouvrir l’HV du marché voulu. Le panneau MarketSense indique le dernier scan validé, sa durée, le nombre d’objets distincts et d’annonces avec achat immédiat.
2. Cliquer sur **Scanner l’hôtel des ventes**. Si le panneau signale une recherche filtrée, lancer une recherche vide toutes catégories pour libérer le catalogue natif. Pendant le scan, le compteur indique les lignes effectivement résolues. Fermer l’HV interrompt l’opération.
3. Après **Scan terminé**, survoler un objet. Le minimum, la médiane et le maximum portent sur les unités disponibles pour cette variante. Le volume et l’ancienneté situent l’observation. Le prix marchand provient directement du client et est accessible dès la première utilisation.

Le marché d’un personnage correspond à l’HV visitée pendant l’interaction. Hors HV, le personnage retrouve son marché de faction ou le marché neutre s’il l’a visité en dernier dans le même ensemble de règles. Les données de prix sont communes aux personnages ayant accès au même marché. WoW écrit les SavedVariables au rechargement de l’interface ou à la déconnexion normale.

## Limites à connaître

- **Un scan peut être écarté malgré une réponse du serveur.** Des mesures sur Forever ont mis en évidence des lots de marchandises absents de la réplication. MarketSense confronte les quantités au catalogue complet. En cas d’écart, y compris si le marché a bougé entre les deux lectures, l’ancien instantané reste disponible. Sur un marché très actif, plusieurs tentatives peuvent échouer pour cette raison. [Observation dans AuctionDB](https://github.com/mooreatv/AuctionDB/pull/82)
- MarketSense espace ses propres demandes manuelles de 15 minutes et affiche le temps local restant, y compris après `/reload`. Un scan lancé par un autre addon laisse le premier clic disponible dès que le canal de l’HV est prêt. Blizzard peut encore limiter la réplication. L’API Forever ne fournit pas de décompte pour cette limite. Si la demande reste sans réponse, le panneau le signale. [API de l’HV de Forever](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua)
- Une variante irrésolue, un catalogue incomplet ou un changement d’HV peut empêcher la publication. Les infobulles distinguent l’absence d’instantané, l’absence d’offre et une variante inconnue. Le prix marchand reste masqué quand le client ne permet pas de confirmer une valeur de rachat positive.
- Les prix décrivent les achats immédiats affichés au moment du relevé. La vente effective peut se faire à un autre prix.

## Tests hors jeu

À la racine du projet, avec un interpréteur Lua et sa bibliothèque standard, exécuter la suite sans installer de paquet Lua.

```sh
lua Tests/run.lua
```

La suite charge le TOC de production pour les tests d’intégration. Elle vérifie les calculs purs, un scan de 50 000 annonces, les événements simulés, la conservation des données, le panneau et les infobulles. Sur le poste de développement, la commande PowerShell suivante exécute aussi la suite avec le Lua 5.4 fourni par Wireshark, en mode inventaire local.

```powershell
& 'C:\applis\Wireshark\tshark.exe' -G folders -X lua_script:Tests/run.lua
```

## Validation manuelle dans Forever

- [ ] Confirmer le build avec `/dump GetBuildInfo()`. Activer les erreurs Lua avec `/console scriptErrors 1`, puis `/reload`. Vérifier le panneau en français et en anglais ainsi que son placement à l’échelle d’UI utilisée.
- [ ] Avant tout scan, survoler un objet revendable, une pile et un objet sans valeur. Comparer le prix unitaire au montant de rachat chez un marchand. Vérifier les lignes natives, le premier chargement d’un objet et l’absence de doublon.
- [ ] Ouvrir un HV de faction sans lancer de scan. Cliquer une fois, puis tenter un deuxième clic. Sur un bien empilable, comparer prix unitaire et quantité au catalogue natif. Sur un équipement, comparer le prix total d’achat immédiat. Contrôler les trois prix et le nombre d’annonces sur une variante avec peu d’offres.
- [ ] Tester un bien très échangé. En cas d’écart de quantité, vérifier le message et l’intégrité du précédent scan. Vérifier que la consultation native, un changement de recherche et la fermeture de l’HV restent possibles pendant l’attente, la lecture et la vérification.
- [ ] Après un succès, comparer deux équipements de même ID avec des suffixes différents. Vérifier un objet lié au ramassage et un exemplaire désormais lié d’un objet échangeable.
- [ ] Quitter l’HV et vérifier sacs, équipement, butin, récompenses de quête, lien du chat et résultat de l’HV. Tester une infobulle épinglée, un changement rapide d’objet et une comparaison d’équipement.
- [ ] Avec un autre addon qui scanne à l’ouverture, vérifier que le premier clic MarketSense reste disponible dès que le canal est prêt. Après une demande manuelle MarketSense, recharger l’interface, contrôler le temps local restant et vérifier que son expiration réactive le bouton sans déclencher de scan. Contrôler les prix et la date du dernier succès après reconnexion.
- [ ] Comparer un commissaire-priseur de capitale et un commissaire-priseur neutre, puis deux personnages sur des ensembles de règles ou factions différents. Contrôler le marché indiqué dans l’infobulle après reconnexion.
- [ ] Après un second scan validé, vérifier qu’une variante disparue affiche l’absence d’offre et que les autres marchés gardent leurs données.

Les contrats d’API, les hypothèses à confirmer et le modèle de données sont détaillés dans la [documentation technique](docs/architecture.md).
