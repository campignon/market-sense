# MarketSense — Conception V0.3.0 : désenchantement

> **Statut :** conception technique retenue, prête pour le développement local. Changement de licence proposé ; vérification des droits de redistribution requise avant toute publication des données tierces. Ce document ne constate pas une implémentation ni une validation en jeu.
>
> **Base :** V0.2.0, branche `develop`, commit `c68bcba` d'après Codex. **Client de référence :** WoW Forever 1.60.1, build 71139, interface 16001. **Référentiel retenu :** DisenchantBuddy v2.9.0, commit abrégé `4585da0` (empreinte complète à relever lors de l'import).

## 1. Objectifs et périmètre

La V0.3.0 étend MarketSense, addon autonome d'analyse des prix de l'hôtel des ventes (HV), pour aider le joueur à choisir entre vendre au marchand, vendre à l'HV et désenchanter un équipement.

La fonctionnalité fournit les résultats possibles du désenchantement (matériaux, probabilités et quantités), leur valeur nette estimée à l'HV et une recommandation unique. Elle exploite la base de prix MarketSense existante et ne dépend d'aucun autre addon installé.

| Inclus | Exclu |
|---|---|
| Tables embarquées des résultats de désenchantement | Dépendance à DisenchantBuddy, Auctionator ou un service en jeu |
| Résolution générique des équipements et restrictions connues | Liste exhaustive d'équipements autorisés |
| Estimation et recommandation de désenchantement | Désenchantement ou vente automatique |
| Retrait de la médiane des recommandations économiques | Modification du scanner, du calcul ou de l'affichage des prix HV |
| Deux options natives, FR/EN, préférences persistantes | Catalogue, complétude, scores de confiance, messages techniques |
| Script de maintenance reproductible et tests | Historique, recherche d'opportunités d'achat, collecte communautaire |
| Documentation et notices de redistribution | Fusion de fournisseurs, correction statistique, bonus de camping |

**Principes :** le minimum sert aux calculs économiques ; la médiane et le maximum restent informatifs. Le moteur de désenchantement est un consommateur des prix existants, jamais un nouveau collecteur.

## 2. Référentiel et justification

### 2.1. Décision

Utiliser **DisenchantBuddy v2.9.0 comme référentiel unique des matériaux, probabilités et quantités**, en important ses tables Forever lors du développement, et non en appelant son API pendant le jeu. Écrire un résolveur MarketSense propre, fondé sur les caractéristiques natives de l'objet et les restrictions connues de Forever.

Le tag étudié déclare l'interface 16001. Selon Codex, l'API publique de DisenchantBuddy a été ajoutée après ce tag ; elle n'est pas nécessaire pour l'approche retenue. L'import porte sur les définitions des matériaux et les quatre familles de résultats, pas sur son interface, ses prix ou son intégration Auctionator.

### 2.2. Résultats de l'étude comparative

Les chiffres ci-dessous proviennent des investigations de Codex ; ils n'ont pas été reproduits indépendamment dans cette revue. Les mesures portent sur 3 536 identifiants candidats du build étudié, dont 2 656 de niveau d'objet 5–60. Elles mesurent la possibilité de produire des résultats, pas leur exactitude en jeu ni la fréquence de rencontre des objets.

| Approche | Tous les candidats (3 536) | Niveaux d'objet 5–60 (2 656) | Décision |
|---|---:|---:|---|
| CMaNGOS, première proposition prudente | 2 888 (81,7 %) | 2 304 (86,7 %) | Écartée |
| ProfessionsForever | 3 202 | 2 527 | Écartée |
| DisenchantForever, contrôle du prix marchand inclus | 3 127 | 2 277 | Écartée |
| DisenchantBuddy, résultats complets | 3 498 (98,9 %) | 2 656 (100 %) | Retenue |
| Everloot, résultats publiés lors de l'étude | 952 | 952 | Écartée |

L'ancienne mesure de 3 536 résultats pour DisenchantBuddy incluait 38 équipements dont la règle renvoyait des matériaux sans identifiant en mode Forever. La mesure corrigée est 3 498. La prise en charge annoncée de 100 % des niveaux 5–60 ne concerne que l'échantillon étudié.

L'export Everloot étudié comportait 54 tranches, dont sept avec des résultats publiés ; deux reposaient sur 6 et 10 désenchantements. Il ne sera ni source principale ni source complémentaire de validation ou de correction.

Le choix de DisenchantBuddy tient à sa couverture, à ses règles spécifiques à Forever, à son organisation par tranches et à ses versions identifiables. Les probabilités sont des estimations historiques entretenues par les auteurs ; elles ne sont pas des taux officiels confirmés par Blizzard. Leur provenance primaire et leur nombre d'observations ne sont pas toujours connus.

### 2.3. Exclusions et limites

Dans l'étude initiale, 5 210 armes et armures inhabituelles, rares ou épiques possédaient les caractéristiques nécessaires dans les exports publics. Parmi elles, 1 615 étaient interdites de désenchantement, 30 avaient un butin propre et 29 étaient hors tranche standard ; il restait 3 536 candidats.

| Groupe précédemment écarté | Nombre | Décision finale |
|---|---:|---|
| Identifiant historique Classic avec `DisenchantID = 0` | 334 | 296 repris ; 38 verts de niveau 90 restent sans résultats complets |
| Boucliers et objets verts tenus en main gauche | 155 | Repris selon leur classe native, pas leur emplacement |
| Rares de haut niveau | 83 | Repris lorsque la règle Forever est complète |
| Armes inhabituelles de niveau 21–30 | 67 | Reprises ; branche Forever spécifique de DisenchantBuddy |
| Rares de niveau 5–15 | 9 | Repris ; résultat historique estimé |

DisenchantBuddy est trop permissif sur certaines restrictions : selon Codex, il produit des résultats pour 1 608 des 1 615 objets explicitement interdits et pour les 30 objets à butin propre de cet échantillon. MarketSense doit appliquer les restrictions natives connues avant toute règle générique.

L'export public `ItemSparse` ne couvre pas tous les équipements. Codex a identifié 11 159 identifiants d'armes ou armures sans ligne correspondante. Parmi eux, 4 712 ont un équivalent désenchantable dans Classic, dont 3 535 de niveau historique 5–60. Une règle générique pourrait tous les résoudre si leurs caractéristiques Forever sont compatibles et qu'aucune restriction particulière ne s'applique ; ce n'est pas une validation en jeu ni une mesure additionnable au total de 3 498.

## 3. Sources et cycle de vie des données

| Donnée | Source | Mise à jour |
|---|---|---|
| ID, classe, sous-classe, qualité, niveau d'objet | API native WoW | Au survol, selon les données du client |
| État de liaison, quantité, prix marchand | Mécanismes existants MarketSense et API WoW | Au survol |
| Nom et icône des matériaux | API `C_Item` | Au chargement des informations |
| Connaissance du sort et compétence d'enchantement | API de grimoire et de métier | Selon l'état du personnage |
| Tranches natives et compétence requise | `ItemDisenchantLoot` Forever | Régénération lors des changements pertinents de build |
| Interdictions et butins propres connus | Données `ItemSparse` Forever | Régénération des restrictions connues |
| Exceptions spécifiques | DisenchantBuddy, tag retenu | Mise à jour du référentiel |
| Matériaux, probabilités, quantités | DisenchantBuddy, mode Forever | Mise à jour du référentiel |
| Prix des matériaux et de l'équipement | Base MarketSense, même marché | Scan existant |
| Commission HV | Règles existantes MarketSense | Correctif si les règles du jeu changent |

Le client ne fournit pas directement une table Lua de probabilités de désenchantement. Les tables embarquées complètent ses informations. Un changement côté serveur peut ne laisser aucune trace dans les DB2 et ne sera pas automatiquement détecté. Un nouvel objet standard peut être résolu sans mise à jour de MarketSense s'il relève d'une règle connue ; une nouvelle tranche ou une nouvelle restriction peut nécessiter une release.

## 4. Résolution des objets

### 4.1. Caractéristiques natives

Consulter les informations de l'objet depuis le lien ou le contexte réel de l'infobulle : ID, classe, qualité et niveau d'objet. Utiliser le niveau de référence attendu par les règles natives de désenchantement (`ItemSparse.ItemLevel`), pas le niveau requis pour équiper l'objet. Vérifier la différence entre niveau effectif et `sparseItemLevel` de `C_Item.GetDetailedItemLevelInfo` sur une variante en jeu.

Réutiliser la logique de MarketSense V0.2.0 pour la clé de prix de l'équipement, son exemplaire lié ou non et sa quantité. Ne pas modifier l'identification économique des variantes utilisée par le scanner.

### 4.2. Ordre de décision

1. Attendre les données natives nécessaires si elles sont en cours de chargement, sans bloquer l'infobulle.
2. Appliquer les interdictions et butins propres connus du build Forever et les exceptions explicites de DisenchantBuddy. Un butin propre inconnu ne doit jamais être remplacé par un résultat standard.
3. Déterminer la tranche native de classe, qualité et niveau d'objet ; chercher la règle correspondante de DisenchantBuddy en mode Forever.
4. Accepter la règle si tous ses matériaux et données nécessaires sont exploitables. L'absence d'une ligne individuelle `ItemSparse` ne constitue pas un veto ; en revanche, une tranche inexistante, une interdiction connue ou un résultat incomplet exclut la section.
5. Afficher les résultats indépendamment de la connaissance du métier. Évaluer séparément la capacité réelle à désenchanter pour autoriser la recommandation.

Une règle générique est une estimation raisonnable, pas une preuve que tout objet correspondant est désenchantable. Une restriction encore inconnue côté serveur peut subsister. Ne pas introduire de confirmation individuelle exhaustive, de contrôle de complétude ou de score de confiance.

### 4.3. Familles et exceptions

Les quatre familles du référentiel sont les armes inhabituelles, les armures inhabituelles, les équipements rares et les équipements épiques. Les familles rares et épiques sont communes aux armes et aux armures. Un bouclier de classe armure suit la table armure ; une arme tenue en main gauche reste une arme.

Les armes vertes 21–30 suivent la branche Forever de DisenchantBuddy. Codex a relevé une observation indépendante de 22 désenchantements corroborant l'identité de l'essence, mais non chaque pourcentage ; cette observation ne constitue pas une seconde source à maintenir.

Le référentiel étudié contient des branches d'extensions sans identifiant de matériau en mode Forever, notamment à partir de 66 pour les verts, 87 pour les rares et 93 pour les épiques. La présence d'un résultat incomplet invalide la règle entière, sans invention de matériau ni renormalisation des probabilités. Ces limites sont celles de la révision retenue et doivent être vérifiées lors d'une mise à jour.

Cas de référence : 6266 et 9770 (objets ordinaires absents d'`ItemSparse`), 11287 et 11290 (baguettes exclues), 4614 (restriction native), 276538 (butin propre), boucliers, main gauche de classe armure et véritable arme secondaire.

### 4.4. Capacité du personnage

Vérifier la connaissance du sort `13262` via l'API de grimoire compatible Forever (par exemple `C_SpellBook.IsSpellKnown`) et, si la tranche l'exige, la compétence de la profession Enchantement (ligne 333). Codex indique que les 54 tranches natives examinées ont `SkillRequired = 0` ; cela doit être confronté au comportement du client. Une capacité inconnue ne permet pas de recommander le désenchantement. Ne pas appeler une action de désenchantement pour tester l'éligibilité.

## 5. Calcul de la valeur

### 5.1. Espérance brute et nette

Pour un équipement, pour chaque matériau i :

`E_i = p_i × E[Q_i | obtention] × minPrice_i`

La valeur brute attendue est la somme des contributions. La valeur nette estimée est cette espérance multipliée par `1 - commissionRate` (0,05 ou 0,15 suivant le marché, d'après les règles actuelles). Pour q équipements, multiplier l'espérance par q.

Lorsque la source fournit des résultats de quantité avec leurs probabilités propres, utiliser ces résultats directement. Si elle ne fournit que des bornes, utiliser leur demi-somme pour le modèle uniforme historique lorsque cette hypothèse est raisonnable et documentée. Ne pas présenter une distribution uniforme comme confirmée pour Forever.

Ne pas confondre une quantité moyenne conditionnelle avec une quantité déjà moyennée par désenchantement. Ne pas appliquer la probabilité deux fois. Ne pas imposer une somme de 100 % aux probabilités marginales de matériaux pouvant être obtenus simultanément.

Si un même matériau apparaît dans plusieurs issues, le regrouper correctement pour l'affichage et le calcul, sans supposer que toutes les lignes sont indépendantes. Exemple propre au référentiel : un cristal à 33 % et deux cristaux à 67 %, issues mutuellement exclusives, donnent une ligne `1–2 cristaux, 100 %` et une moyenne de 1,67 cristal par équipement. Pour des tirages simultanés, ne pas inventer une probabilité d'union ou des bornes si le référentiel ne les établit pas.

### 5.2. Exemple fictif

| Matériau | Probabilité | Quantité moyenne si obtenu | Minimum unitaire | Contribution |
|---|---:|---:|---:|---:|
| Poussière | 75 % | 2,5 | 1 000 pc | 1 875 pc |
| Essence | 20 % | 1,5 | 3 000 pc | 900 pc |
| Éclat | 5 % | 1 | 4 500 pc | 225 pc |
| **Total brut** | | | | **3 000 pc** |

Valeur nette estimée sur un marché à 5 % : **2 850 pc (28 pa 50 pc)**, hors effets d'arrondi par vente.

Conserver la précision pendant les calculs et comparer les valeurs avant leur arrondi d'affichage. La commission de la vente directe conserve la méthode entière existante de la V0.2.0. Pour le désenchantement, la commission proportionnelle sur l'espérance est une approximation : la répartition des futures ventes des matériaux en lots et leurs arrondis exacts ne sont pas connus.

### 5.3. Prix et données manquantes

- Utiliser exclusivement les prix minimums des matériaux et de l'équipement, dans la base MarketSense du marché actif.
- Utiliser la date réelle de chaque prix (`row.at` ou le mécanisme de repli `scannedAt` déjà prévu). Respecter la durée maximale configurée, par défaut 24 h ; un timestamp futur ou invalide n'est pas une donnée fraîche.
- Un prix inconnu, invalide ou périmé pour un matériau nécessaire rend la valeur totale indisponible, sans l'assimiler à zéro. Les résultats possibles restent visibles s'ils sont connus.
- Ne pas sauvegarder une seconde base de valeurs de désenchantement ; calculer à la demande.
- L'espérance suppose les prix observés et la vente des matériaux après commission. Elle n'est ni un résultat garanti d'un désenchantement ni une garantie de vente. Le dépôt, le risque d'invendu et les bonus de camping restent hors périmètre.

## 6. Moteur de recommandation

### 6.1. Paramètres et comparaison

Conserver les quatre préférences de la V0.2.0 : recommandations activées par défaut, gain minimum absolu 100 pc (1 pa), gain relatif minimum 20 %, ancienneté maximale 24 h. Les deux seuils sont indépendamment désactivables par zéro. Ils sont combinés par ET, avec gain strictement positif et comparaison inclusive pour les seuils non nuls.

Pour q objets survolés (une unité si quantité inconnue) :

- `V` = prix marchand unitaire connu × q.
- `A` = minimum unitaire HV × q, avec arrondi et commission existants de la V0.2.0.
- `D` = valeur nette attendue du désenchantement pour q objets.
- Pour chaque alternative admissible `X` : `gain = X - V` ; elle est rentable si `gain > 0`, `gain >= minAbsoluteGain` si ce seuil est actif et `gain / V × 100 >= minRelativeGain` si ce seuil est actif et `V > 0`.

Un prix marchand connu de zéro signifie que le seuil relatif est non applicable, et non qu'une vente au marchand est possible. Un prix marchand inconnu empêche une recommandation économique définitive. Appliquer le seuil absolu à la quantité réellement survolée, sans agréger tout l'inventaire.

Choisir la valeur nette la plus élevée parmi les alternatives réalisables et suffisamment rentables. En cas d'égalité entre HV et désenchantement, privilégier la vente directe. La médiane et le maximum ne participent plus à aucun calcul de recommandation. Conserver leur calcul et leur affichage.

### 6.2. Tableau de décision

| Situation | Résultat |
|---|---|
| Recommandations globalement désactivées | Aucune recommandation |
| Prix marchand inconnu ou éligibilité de l'objet indéterminée | Aucune recommandation si la décision ne peut pas être établie |
| Objet échangeable, minimum HV absent, invalide ou trop ancien | Aucune recommandation, même si les prix des matériaux sont connus |
| Objet échangeable, minimum récent, HV et désenchantement admissibles | Choisir la meilleure valeur nette parmi celles franchissant les seuils ; HV en cas d'égalité |
| Objet échangeable, désenchantement impossible, désactivé ou non évaluable | Appliquer les règles marchand/HV sur le minimum seulement |
| Objet lié ou autrement non vendable à l'HV, désenchantement admissible et rentable | À désenchanter |
| Objet non vendable à l'HV, désenchantement non admissible ou insuffisamment rentable | Marchand s'il achète l'objet, sinon aucune recommandation |
| Aucune alternative connue et réalisable ne franchit les seuils, comparaison possible | Marchand s'il achète l'objet, sinon aucune recommandation |

Ne recommander aucune action impossible. Ne pas recommander la destruction d'un équipement échangeable dont le minimum HV est inconnu ou périmé. L'information de désenchantement peut être affichée indépendamment de cette recommandation.

### 6.3. Exemples chiffrés

Montants nets en pa, seuils par défaut, pour une unité et données récentes :

| Marchand | HV | Désenchantement | Recommandation |
|---:|---:|---:|---|
| 10 | 30 | 20 | HV |
| 10 | 20 | 30 | Désenchantement |
| 10 | 8 | 9 | Marchand |
| 10 | 11 | 11,5 | Marchand |
| 10 | Impossible (lié) | 30 | Désenchantement |
| 10 | Impossible (lié) | 5 | Marchand |
| 10 | 30 | 30 | HV |

La comparaison des alternatives reste fondée sur les seuils par rapport au marchand, sans seuil additionnel entre HV et désenchantement. Le désenchantement étant irréversible et aléatoire, la documentation utilisateur précise la nature estimative de la recommandation. Il n'y a pas de nouvel avertissement technique en jeu.

## 7. Interface et options

### 7.1. Infobulles

Conserver sans modification le bloc de prix existant. Ajouter la section après les informations économiques et avant la recommandation unique. Les matériaux sont exprimés par équipement désenchanté. La valeur nette correspond à la quantité survolée, précisée si supérieure à un. Utiliser les icônes et le format monétaire natifs existants.

Exemple fictif en français :

```text
Désenchantement
1–2 × Poussière étrange                  80 %
1–2 × Essence de magie inférieure        20 %
Valeur nette estimée              19 pa 95 pc
À désenchanter
```

Cet exemple suppose des minima de matériaux de 10 et 30 pa, des quantités moyennes de 1,5 et une commission de 5 %.

Exemple en anglais si un prix de matériau est périmé mais que la vente directe reste rentable :

```text
Disenchanting
1–2 × Strange Dust                       80%
1–2 × Lesser Magic Essence               20%
Sell on the Auction House
```

| Action | Français | Anglais | Couleur |
|---|---|---|---|
| Marchand | À vendre au marchand | Sell to a vendor (libellé existant à conserver) | Doré |
| HV | À vendre à l'hôtel des ventes | Sell on the Auction House (libellé existant à conserver) | Vert |
| Désenchantement | À désenchanter | Disenchant | Violet |

Un objet non concerné ou au résultat inconnu n'affiche aucune section. Une valeur non calculable n'affiche pas de ligne de valeur. Une recommandation indisponible n'affiche rien. Ne pas réintroduire « À vérifier à l'hôtel des ventes », les messages de complétude ou les détails des sources dans les infobulles.

### 7.2. Options natives

Ajouter une section « Désenchantement » / « Disenchanting » dans la page MarketSense existante.

| Réglage FR | Réglage EN | Défaut |
|---|---|---|
| Afficher les informations de désenchantement | Show disenchanting information | Activé |
| Inclure le désenchantement dans les recommandations | Include disenchanting in recommendations | Activé |

Les cases sont indépendantes : masquer les informations n'empêche pas une recommandation violette ; exclure le désenchantement des recommandations n'empêche pas l'affichage des informations et de leur valeur. La désactivation globale masque toutes les recommandations, pas la section informative.

Appliquer les modifications et la restauration des défauts sans nouveau scan ni rechargement, y compris pour les infobulles ouvertes. Utiliser les préférences de compte et les mécanismes déjà présents. Conserver un vocabulaire joueur dans les localisations et le README ; ne pas employer de jargon comme `stack` dans les explications publiques lorsqu'une formulation « quantité d'objets » est plus claire.

## 8. Architecture et persistance

| Fichier | Intervention |
|---|---|
| `MarketSense/Data/DisenchantYields.lua` | Tables normalisées des rendements et métadonnées |
| `MarketSense/Data/DisenchantRules.lua` | Tranches natives, restrictions et exceptions connues |
| `MarketSense/Pricing/Disenchant.lua` | Résolution et valorisation testables hors jeu |
| `MarketSense/Pricing/Recommendation.lua` | Comparaison des trois actions, retrait du recours à la médiane, partage des commissions |
| `MarketSense/UI/Tooltips.lua` | Section et recommandation ; chargement asynchrone des matériaux |
| `MarketSense/Events.lua` (si nécessaire) | Événements de rafraîchissement natifs |
| `MarketSense/Database/Storage.lua` | Initialisation des deux booléens manquants, sans migration du prix |
| `MarketSense/UI/Options.lua` | Deux cases natives |
| `MarketSense/Locales/frFR.lua`, `enUS.lua` | Traductions |
| `MarketSense/MarketSense.toc` | Ordre de chargement des nouveaux modules ; version maintenue pendant le développement |
| `scripts/update_disenchant.py` et petit lecteur Lua de développement | Import, vérification et génération reproductible |
| `Tests/DisenchantSpec.lua` et tests existants | Validation métier et intégration |
| `Tests/test_update_disenchant.py` | Tests de maintenance |
| `README.md`, `CHANGELOG.md`, `docs/architecture.md`, `docs/testing/manual-validation.md`, `docs/disenchanting-data.md` | Usage, architecture, maintenance, provenance et limites |

Organisation indicative issue du plan de Codex, à adapter à l'arborescence réelle sans refonte générale. Le flux est : objet survolé → restrictions → règle → prix de quelques matériaux du marché actif → estimation → recommandation unique. Le scanner, le lecteur d'annonces, la collecte, `Pricing/Statistics.lua`, les règles de publication et la présentation des prix HV sont hors périmètre.

Ne pas changer le schéma des statistiques. Les SavedVariables de la V0.2.0 doivent être lisibles et les nouvelles préférences initialisées sans perte des données. Aucune requête HV au survol, aucun parcours global de l'inventaire ou du marché. Gérer plusieurs chargements de matériaux en attente par infobulle, vérifier que l'objet représenté est toujours le même avant de reconstruire l'affichage, éviter les doublons et réutiliser les événements natifs compatibles (`ITEM_DATA_LOAD_RESULT`, à confirmer dans Forever).

## 9. Maintenance du référentiel

### 9.1. Structure des tables

Deux fichiers de données suffisent. Les rendements sont partagés entre tranches identiques et référencés par identifiant interne. Le format conserve la sémantique des résultats : ID du matériau, probabilité, quantité ou plage, et informations nécessaires pour distinguer des issues exclusives d'obtentions simultanées. Les règles natives contiennent les tranches et leurs restrictions connues ; les exceptions incluent leur provenance.

Métadonnées : tag et SHA complet de DisenchantBuddy, build Forever, empreintes des entrées, version du générateur, provenance, licences, transformations, date de vérification et limitations. Ne pas incorporer les noms ou icônes : le client les fournit.

### 9.2. Import reproductible

Les commandes proposées par Codex sont des commandes **à implémenter**, non des commandes déjà disponibles :

```bash
python scripts/update_disenchant.py --check --tag v2.9.0 --build 1.60.1.71139
python scripts/update_disenchant.py --write --tag v2.9.0 --build 1.60.1.71139
```

`--check` récupère les données de référence dans un espace de travail local, vérifie le SHA du tag, les entrées et leur structure, évalue les définitions des matériaux et les quatre familles en mode Forever dans un environnement Lua de développement isolé, puis présente les différences (tranches, matériaux, probabilités, quantités et exceptions). Ne pas exécuter de code tiers arbitraire avec accès aux secrets, au réseau ou au système de fichiers ; limiter le lecteur aux entrées nécessaires.

`--write` utilise exactement les mêmes entrées examinées (empreintes vérifiées) et écrit les nouvelles tables de façon déterministe et atomique après validation explicite. La même entrée et les mêmes métadonnées fixes produisent les mêmes fichiers. Un tag déplacé, un téléchargement échoué, un format inattendu, une perte inexpliquée de catégories ou une règle précédemment valide devenue incomplète préserve les fichiers précédents et demande un examen. Ne pas bloquer une modification justifiée après validation ; ne pas convertir ces contrôles de maintenance en restrictions supplémentaires dans le client.

Le script n'est pas exécuté en jeu ni distribué comme fichier nécessaire à l'installation. Il fait cependant partie du dépôt source et de la forme source à fournir si la licence applicable l'exige. Documenter ses dépendances, ses commandes et la procédure de reproduction.

### 9.3. Fréquence de mise à jour

- Nouveau tag DisenchantBuddy : examiner les changements de rendements.
- Nouveau build Forever : examiner les tranches et restrictions.
- Avant une release MarketSense ou après un signalement concret : vérifier les données pertinentes.
- En cas d'écart réel documenté : revoir la règle concernée dans une mise à jour, sans mécanisme automatique d'apprentissage ou de comparaison avec d'autres fournisseurs.

Une indisponibilité du fournisseur n'empêche pas l'addon déjà installé de fonctionner. Ne pas désactiver toutes les règles à chaque patch. Si une règle est connue comme erronée et qu'aucune correction suffisamment établie n'existe, suspendre cette règle précise en attendant sa correction. Aucun service distant, télémétrie ou système de mise à jour des tables dans WoW.

## 10. Licence et distribution

### 10.1. Orientation proposée

MarketSense V0.1.0 et V0.2.0 sont publiés sous MIT. Il est recommandé de passer la distribution de la V0.3.0 sous **GNU GPLv3**, de préférence `GPL-3.0-only` pour éviter de présumer la compatibilité de versions futures avec des composants tiers. Cette orientation doit être confirmée par le responsable du projet. Elle ne constitue pas une modification rétroactive des versions MIT déjà distribuées.

La MIT est compatible avec la GPLv3 pour la combinaison de code, sous réserve de conserver les mentions MIT existantes. Si MarketSense dispose des droits nécessaires sur son code, il peut distribuer une nouvelle version combinée sous GPLv3. La GPL donne déjà l'autorisation de modifier et redistribuer les éléments qu'elle couvre légalement ; aucune autorisation individuelle supplémentaire de BreakBB n'est requise pour ces éléments lorsque ses conditions sont respectées.

### 10.2. Droits tiers : distinction nécessaire

DisenchantBuddy v2.9.0 est publié sous GPLv3. Les tickets #1 (quantités) et #7 (armes) citent respectivement Wowpedia et Wowhead. Ces références ne prouvent ni que l'intégralité des tables est une copie protégée, ni que tous les droits de réutilisation sont acquis. Wowpedia indique généralement CC BY-SA 3.0 ; vérifier les conditions des contenus effectivement utilisés. CC BY-SA 4.0 permet une compatibilité unidirectionnelle avec GPLv3 pour certaines adaptations ; ce n'est pas une compatibilité directe générale de CC BY-SA 3.0. Une éventuelle adaptation sous une version ultérieure doit être applicable à l'élément concerné, et non simplement présumée à partir d'une conversion de format.

Distinguer les faits numériques, les expressions ou structures protégées et les éventuels droits sur les bases de données. Les conditions applicables aux données numériques des fichiers du client Forever doivent aussi être vérifiées : accès public ne signifie pas automatiquement libre redistribution. Ne pas embarquer les textes ou illustrations du client.

Il n'existe pas de conclusion établie, à ce stade, selon laquelle les droits tiers bloquent effectivement la distribution du référentiel retenu. Il n'existe pas non plus de confirmation complète de leur compatibilité. Ne pas transformer ce doute en nouvelle recherche de fournisseurs ni en changement d'architecture. Vérifier les notices et éléments réellement réutilisés ; si une incompatibilité précise demeure, isoler ce point pour résolution avant diffusion. Une autorisation additionnelle n'est à envisager que si les droits déjà accordés sont insuffisants pour un élément nécessaire.

### 10.3. Développer maintenant, publier après vérification

Le développement indépendant, les tests avec fixtures fictives et l'intégration locale des données dans le cadre des droits déjà accordés peuvent commencer. Il n'est pas nécessaire d'attendre une réponse de l'auteur de DisenchantBuddy pour écrire le moteur. Tant qu'une incertitude importante subsiste sur la redistribution des données tierces, ne pas les pousser dans le dépôt public ni publier le ZIP qui les inclut. Une branche Git sur un dépôt public est également une mise à disposition des fichiers.

Si le changement de licence est confirmé, prévoir dans un commit distinct :

- Le texte intégral officiel de la GPLv3 à la racine (`LICENSE`), l'identifiant SPDX approprié et les métadonnées publiques cohérentes.
- La conservation des mentions de copyright et licences d'origine, notamment MIT pour les portions réutilisées qui en relèvent, et les notices de DisenchantBuddy.
- Un document de provenance et d'attribution (par exemple `THIRD_PARTY_NOTICES.md`), avec sources, révisions, licences, modifications datées et conditions tierces vérifiées.
- La distribution des notices nécessaires dans le ZIP de l'addon et l'accès à la forme source correspondante, y compris les entrées et scripts nécessaires à la génération selon les obligations applicables. Un lien vers un dépôt générique sans la révision correspondante n'est pas une garantie suffisante.
- La vérification de la cohérence du packaging et de la release, sans modifier les anciens tags, archives ou releases MIT.

Ne pas attribuer la GPLv3 à des éléments sur lesquels le projet ne possède pas les droits nécessaires. La présente revue n'est pas un avis juridique individualisé et ne certifie pas la chaîne des droits de l'ensemble des données.

## 11. Tests et validation

### 11.1. Tests automatisés

| Domaine | Cas prioritaires |
|---|---|
| Données et import | SHA et empreintes, format, déterminisme, résultats complets, bornes inclusives, exceptions, quantités, plusieurs issues pour un matériau, échec sans écrasement |
| Résolution | 6266, 9770, 11287, 11290, 4614, butin propre 276538 ; bouclier, main gauche, vraie arme secondaire ; qualités et bornes 20/21/25/26/30/31, rares 86/87, épiques 92/93 |
| Valorisation | Cas 3 000 pc brut / 2 850 pc net ; cristal moyen 1,67 ; commission neutre ; arrondis ; plusieurs unités ; prix manquant, invalide, futur, ancien ; marchés distincts |
| Recommandations | Retrait de la médiane ; trois décisions et absence de décision ; seuils ET et zéro ; égalité HV/D ; prix marchand nul ou inconnu ; objet lié ; métier connu ou non ; minimum HV ancien/absent ; option désactivée |
| Interface | FR/EN, une seule recommandation, aucun texte technique, prix existants inchangés ; plusieurs matériaux chargés dans le désordre ; infobulle réutilisée ; pas de doublon |
| Préférences | Deux réglages indépendants, réglage global, restauration, effet immédiat, rechargement, SavedVariables V0.2.0 préservées |
| Régression | Tests existants conservés sauf ceux adaptant explicitement le recours à la médiane ; scanner et présentation des statistiques inchangés |

Codex indique 60 tests réussis sous Lua 5.4 à la base V0.2.0. Il s'agit d'un point de départ rapporté, pas du résultat de tests de la V0.3.0. Utiliser la commande existante `lua Tests/run.lua`, compléter par les tests du générateur (commande à documenter une fois créée) et vérifier la compatibilité avec la version de Lua du client.

### 11.2. Validation manuelle dans Forever

1. Vérifier un non-enchanteur et un enchanteur débutant : informations identiques, recommandation uniquement si l'action est possible.
2. Vérifier les objets 6266 et 9770, sans ligne publique ItemSparse, ainsi qu'une baguette exclue, un objet interdit, un butin propre et une variante.
3. Vérifier un bouclier, une arme de niveau 21–30 et un rare de niveau élevé ; confirmer les matériaux lorsqu'un test en jeu est possible et souhaité, sans désenchanter un objet utile uniquement pour tester.
4. Comparer les valeurs nettes avec des prix minimums connus sur les marchés pertinents ; vérifier les cas HV, marchand, désenchantement, égalité et absence de données.
5. Tester une infobulle de comparaison, un cache froid, un matériau périmé, la quantité, les deux options, le réglage global et la persistance après `/reload`.
6. Vérifier la lisibilité FR/EN et l'identité du bloc HV avec celui de la V0.2.0.

Quelques essais en jeu peuvent révéler une contradiction de matériau ou d'éligibilité ; ils ne démontrent pas statistiquement les probabilités exactes.

## 12. Plan d'implémentation et critères d'acceptation

| Étape | Travail | Critère d'acceptation |
|---|---|---|
| 1. Socle et licence | Confirmer l'orientation GPLv3, examiner les notices ; développer localement le modèle de données et les tests | Aucun changement de fournisseur ; aucune publication prématurée des données ; règles économiques maîtrisées |
| 2. Import des données | Importer la révision identifiée de DisenchantBuddy et les restrictions Forever ; écrire le script et les tables locales | Génération reproductible, résultats complets, exceptions connues appliquées, rapport et préservation en cas d'erreur |
| 3. Résolution et valorisation | Implémenter les fonctions pures et les tests | Cas de référence corrects, absence de double pondération, aucune dépendance aux API de scan |
| 4. Recommandations | Étendre le moteur existant et retirer la médiane de la décision | Tableau métier respecté ; minimum exclusivement ; options et éligibilité correctes |
| 5. Interface et préférences | Section de désenchantement, recommandations, options, localisation | Une seule recommandation, infobulle lisible, V0.2.0 préservée |
| 6. Validation et publication | Tests, validation en jeu, vérification finale des droits et du packaging | Feu vert fonctionnel et redistribution conforme avant push/release |

Les étapes 1 à 5 peuvent être conduites localement, sans attendre une éventuelle réponse d'un auteur tiers, dans le cadre des droits existants. En cas de blocage juridique identifié, poursuivre les composants indépendants et ne pas diffuser les éléments concernés. Le changement de licence doit être explicitement validé ; il ne doit pas être entrepris silencieusement par Codex.

### 12.1. Conditions de fin de développement

- La source unique et sa maintenance sont opérationnelles et documentées.
- Les résultats sont disponibles pour les objets relevant des règles retenues, avec exclusions justifiées ; aucune promesse de couverture absolue du jeu.
- Les estimations et les recommandations sont correctes selon les règles définies.
- Les données et préférences V0.2.0 sont conservées.
- Le scanner et le bloc des statistiques HV ne sont pas modifiés.
- La suite automatisée passe et la validation manuelle est effectuée par le joueur.
- Le README, l'architecture, la procédure de maintenance, la checklist et le changelog Unreleased sont à jour.

### 12.2. Conditions de publication supplémentaires

- Orientation GPLv3 confirmée et notices complètes ; droits tiers effectivement applicables vérifiés, ou problème précis résolu.
- ZIP installable contenant uniquement l'addon et les mentions de licence nécessaires ; forme source correspondante accessible selon les licences.
- Release notes `docs/releases/v0.3.0.md` finalisées après validation réelle, alignées exactement avec les notes GitHub ; version TOC et changelog cohérents.
- Aucune ressource privée de développement publiée. Pas de modification des anciens tags.
- Les commits, le merge, le tag et la release restent des opérations explicitement autorisées par le responsable du projet.

## 13. Références et état de vérification

Le document consolide les deux réponses de Codex (plan initial et révision du référentiel). Les décisions de la seconde proposition remplacent celles de la première concernant CMaNGOS, les exclusions et le générateur. Les chiffres, références d'API, exemples d'objets et résultats d'analyse du client sont issus de Codex ; ils n'ont pas tous été vérifiés indépendamment. Les limites de couverture et la redistribution restent à contrôler dans le cadre défini ci-dessus.

Sources utiles :

- [DisenchantBuddy — dépôt source](https://github.com/BreakBB/DisenchantBuddy) ; [fiche CurseForge et licence](https://www.curseforge.com/wow/addons/disenchantbuddy).
- [DisenchantBuddy — ticket #1, quantités](https://github.com/BreakBB/DisenchantBuddy/issues/1) et [ticket #7, armes 21–30](https://github.com/BreakBB/DisenchantBuddy/issues/7).
- [Sources de l'interface Forever](https://github.com/Gethe/wow-ui-source/tree/forever) ; [Wago Tools](https://wago.tools/), pour identifier les données du client et vérifier leurs conditions d'utilisation.
- [GNU GPLv3, texte officiel](https://www.gnu.org/licenses/gpl-3.0.html) ; [FAQ GPL](https://www.gnu.org/licenses/gpl-faq.html) ; [liste des licences et compatibilités GNU](https://www.gnu.org/licenses/license-list.html).
- [Creative Commons — licences compatibles avec BY-SA](https://creativecommons.org/compatible-licenses/).
- [Directive européenne 96/9/CE relative aux bases de données](https://eur-lex.europa.eu/legal-content/EN/ALL/?uri=celex%3A31996L0009).

**Décision finale de conception :** référentiel DisenchantBuddy unique, résolution native générique avec restrictions connues, prix minimums MarketSense, espérance nette, recommandation unique, maintenance versionnée et aucune modification du scanner. La vérification de redistribution constitue un critère de publication, non un motif pour retarder l'ensemble du développement local.
