# Architecture de MarketSense 0.1

## Client et contrats retenus

Le répertoire de travail contenait le cahier des charges. L’installation locale de Forever identifie `wowf` **1.60.1.71139** dans `.build.info` et dans la version de `_forever_/Wow.exe`. Le TOC d’Auctionator 351 installé déclare l’interface 16001. Les noms des fonctions de réplication et de leurs événements sont présents dans cet exécutable. Les signatures viennent du code d’interface de la branche Forever. Ces constats sont statiques. [Sources d’interface Forever](https://github.com/Gethe/wow-ui-source/tree/forever/Interface/AddOns)

| Source | Contrat utilisé |
|---|---|
| `C_AuctionHouse.ReplicateItems()`, `REPLICATE_ITEM_LIST_UPDATE` | Demande de réplication globale et notification de disponibilité. L’événement ne contient aucun identifiant de requête. |
| `GetNumReplicateItems()`, `GetReplicateItemInfo(i)`, `GetReplicateItemLink(i)` | Indices de 0 à N−1. Le tuple fournit la quantité en position 3, l’achat immédiat en 10, l’ID en 17 et la complétude de la fiche en 18. Le lecteur Forever d’Auctionator divise la valeur 10 par la quantité. |
| `SendBrowseQuery`, `RequestMoreBrowseResults`, `HasFullBrowseResults`, `GetBrowseResults` | Le catalogue toutes catégories fournit `itemKey.itemID` et `totalQuantity`. Les notifications `AUCTION_HOUSE_BROWSE_RESULTS_UPDATED` et `_ADDED` rythment les pages. |
| `C_Item.GetItemInfo` | Le retour 11 contient le rachat marchand d’une unité et le retour 14 le type de liaison. `RequestLoadItemDataByID` et `ITEM_DATA_LOAD_RESULT` servent au chargement du cache. |
| `TooltipDataProcessor`, `Enum.TooltipDataType.Item` | Le traitement natif efface les lignes au début d’une passe principale. MarketSense ajoute ses lignes à la fin de cette passe. Le type `SellPrice` et son champ `price` permettent de reconnaître le prix marchand natif. |

Le lecteur local de référence est `Auctionator/Source_ModernAH/FullScan/Mixins/Frame.lua` (version 351). La même division du montant du lot est utilisée par Arbitrage pour Forever. [API de l’HV](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua) · [Normalisation dans Arbitrage](https://github.com/derek-etherton/Arbitrage/blob/master/ScanData.lua) · [API des objets](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ItemDocumentation.lua) · [Traitement natif des infobulles](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua) · [Règles de prix du client](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_SharedXMLGame/Tooltip/TooltipDataRules.lua)

## Organisation

Le [TOC](../MarketSense/MarketSense.toc) donne l’ordre de chargement. Les modules partagent la table privée reçue de WoW. Les deux variables de sauvegarde sont les seuls noms globaux créés.

| Module | Responsabilité |
|---|---|
| Core, Locales, Events | Validation numérique, formatage, repli sur enUS et branchement des événements |
| Pricing/Identity, Pricing/Statistics | Clés et distributions pondérées en Lua pur |
| AuctionHouse/Client | Traduction des tuples, résolution des objets et du marché |
| AuctionHouse/Scanner, AuctionHouse/Catalog | Clic manuel, réplication, pages de contrôle, délais et publication |
| Database/Storage | Validation du schéma et remplacement de l’instantané |
| UI/AuctionHousePanel, UI/Tooltips | Contrôles natifs, lecture des agrégats et rachat marchand |

## Cycle et complétude

1. À l’ouverture, le panneau détermine la disponibilité. Un clic manuel crée une demande en attente. Le retour normal de `ReplicateItems()` date l’appel dans `lastManualRequestAt`. Un appel qui lève une erreur laisse cette date intacte. Le hook global détecte les appels concurrents. L’heure d’un appel externe reste en mémoire de session jusqu’à sa notification et sert uniquement à détecter un chevauchement dans la fenêtre d’attente de 120 secondes. Si deux demandes sont en attente, leur notification sans identifiant ne permet pas d’attribuer la réponse. Le scan est alors écarté.
2. À la première notification attendue, le scanner fixe la date et le nombre de lignes. Il parcourt chaque indice une fois et redemande les fiches manquantes par ID. Seuls les indices en attente sont relus. Deux lots identiques à des indices différents comptent comme deux annonces.
3. En parallèle de la lecture, le scanner demande le catalogue complet, à raison d’une page en vol et uniquement lorsque `IsThrottledMessageSystemReady()` le permet. Une recherche filtrée déjà ouverte est préservée. Une recherche concurrente prend la priorité. Le projet n’exécute aucune série de recherches par objet. Blizzard réserve la réplication à la lecture globale et documente une limite de 100 recherches détaillées par minute dans les contrats de recherche.
4. Le scanner rapproche les quantités **pour chaque ID, dans les deux sens**. Les lots au seul prix d’enchère entrent dans ce contrôle de volume et sont exclus de tous les indicateurs. Un achat immédiat nul représente une absence d’achat immédiat. Une ligne positive illisible ou une quantité incohérente invalide la tentative.
5. La médiane, la vérification du catalogue et la validation avant publication utilisent la même coroutine que la lecture. Elle rend la main après environ 3 ms ou 200 points de contrôle. Le compte d’indices résolus est la seule progression chiffrée. L’interface cesse de tourner à la fermeture de l’HV.
6. Une seule affectation remplace le marché à la fin. Une réponse vide confirmée par un catalogue vide efface les anciennes offres. Fermeture, changement de marché, nouvelle réplication, erreur d’API, volume divergent ou expiration abandonnent les données temporaires. Les événements hors tentative sont ignorés.

Le délai local de 15 minutes commence à l’appel manuel de MarketSense, même si la récupération échoue ensuite. Son décompte utilise `GetServerTime()` pour rester valable après rechargement. La date `scannedAt` n’est publiée qu’avec l’instantané validé. Les durées de travail et les expirations de 120 secondes (réplication ou catalogue) et 45 secondes (fiches) utilisent `GetTime()` dans la session. Aucun de ces délais ne déclenche de nouvel essai.

`AUCTION_HOUSE_DISABLED` signale une désactivation explicite de l’HV. `IsThrottledMessageSystemReady()` renseigne sur le canal des requêtes. La limite de réplication éventuellement consommée par un autre addon et sa durée restante ne sont pas exposées. Une expiration est affichée comme une absence de réponse. [Contrats d’API de Forever](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua)

**Limite de l’API.** Des scans sur Forever ont présenté des déficits de quantité pour les marchandises empilables. Un catalogue complet peut détecter ces écarts. Ses totaux et son minimum ne permettent pas de reconstruire la distribution ni le nombre de lots manquants. Les deux lectures peuvent aussi observer des instants légèrement différents. L’égalité des quantités est un contrôle de cohérence, sans garantie de transaction atomique côté serveur. Une correction du flux de réplication ou une API donnant chaque lot avec son identifiant et une même génération de données permettrait une garantie plus forte. Publier seulement les agrégats du catalogue réclamerait de renoncer à plusieurs indicateurs demandés. [Constat et mesures sur Forever](https://github.com/mooreatv/AuctionDB/pull/82)

## Marchés et variantes

La clé est `région/ensemble de règles/maison`. `GetCurrentRegionName()` donne la région. `C_GameRules.IsGameRuleActive` distingue Normal, PvP, RP, RP-PvP et Hardcore. Pendant l’interaction, `UnitFactionGroup("npc")` identifie la maison Alliance ou Horde. Le traitement d’un PNJ présent sans groupe de faction comme maison neutre reprend celui d’AuctionDB. L’absence de PNJ ou de région empêche le scan. La maison hors HV est gardée par personnage et contrôlée par rapport à sa région, ses règles et sa faction. La correspondance avec les commissaires-priseurs effectivement rencontrés reste à valider sur le build 71139. [Règles de Forever chez Blizzard](https://worldofwarcraft.blizzard.com/fr-fr/news/24302070/) · [Identification des maisons dans AuctionDB](https://github.com/mooreatv/AuctionDB/blob/master/AuctionDB/Scan.lua)

Un lien de réplication et un lien d’infobulle passent par le même décodeur. La clé conserve l’ID, le niveau effectif des armes et armures, l’enchantement, les gemmes, le suffixe historique et les identifiants de bonus triés. Par exemple, le bonus 12751 distingue une cape « of the Bandit » sur Forever. Le numéro d’exemplaire, le niveau du lecteur, sa spécialisation et le nom traduit sont ignorés. Les modificateurs de contexte ne sont pas utilisés comme identifiants indépendants. Il reste à confirmer en jeu que le niveau effectif et les bonus distinguent toutes les variantes pertinentes. Un lien incomplet ne bascule jamais vers les prix d’une variante voisine. [Lien observé sur Forever](https://github.com/mooreatv/AuctionDB/issues/77)

## Calcul et stockage

Le prix d’une unité est le quotient en cuivre du montant du lot par sa quantité. Pour chaque prix distinct, le calculateur additionne les quantités. Un tas minimum permet de lire les prix par ordre croissant jusqu’aux rangs centraux de la distribution. Pour N unités, ils valent `floor((N+1)/2)` et `floor(N/2)+1`. Leur moyenne couvre les populations paires et impaires. Aucun filtrage des extrêmes. Pour A annonces et P prix distincts, le coût est en O(A + P log P), avec O(P) poids. Le stockage retient les fractions. L’affichage utilise `floor(cuivre + 0.5)` puis les icônes de `C_CurrencyInfo.GetCoinTextureString`.

| Donnée | Contenu persistant |
|---|---|
| `MarketSenseDB` | `schemaVersion = 1`, dictionnaire `markets` et `lastManualRequestAt` facultatif en secondes serveur. L’ancien `lastRequestAt` est écarté au chargement car il mélangeait les demandes de tous les addons. |
| `markets[market]` | `scannedAt` en secondes serveur, `duration` en secondes, `itemCount` en IDs distincts, `listings` avec achat immédiat, dictionnaire `items` |
| `items[variantKey]` | `min`, `median`, `max`, `quantity`, `listings`. La date est commune à tout l’instantané. |
| `MarketSenseLastHouse` | Dernière clé de marché identifiée par ce personnage |

Au chargement, une base absente est initialisée, un marché corrompu est écarté individuellement et une version de schéma inconnue reste intacte en lecture seule. Une migration future pourra être introduite dans `Storage.open`. Les listes d’annonces, index en attente et distributions sont libérés à la fin de la tentative.

## Infobulles

La consultation lit un seul agrégat par clé. Le marchand utilise le prix unitaire du client. MarketSense respecte le signal `hasNoValue` des sacs et vérifie la ligne de rachat du client lorsque le contexte la masque. Une ligne de pile peut être complétée par la valeur d’une unité. Une valeur nulle est connue et sans montant à afficher. Une fiche absente déclenche le chargement de l’objet et la reconstruction de l’infobulle encore visible pour cet objet. Le client décide des restrictions propres à l’exemplaire. La liaison au ramassage ou au compte écarte le bloc HV. Pour un équipement échangeable devenu lié, le bloc décrit les exemplaires échangeables. Les cadres interdits et passages secondaires sont ignorés.

Le [protocole de validation en jeu](../README.md#validation-manuelle-dans-forever) couvre les comportements que les tests Lua et les contrats d’API ne permettent pas de vérifier.
