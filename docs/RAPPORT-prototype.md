# SYBIL-Koka — rapport du prototype bitboards + perft

Date : vendredi 25 décembre 2026. Chantier borné au prototype, comme convenu :
bitboards magiques, plateau, FEN, règles complètes, génération des coups
légaux, perft. Aucune évaluation, aucune recherche, aucun UCI — et rien de
plus ne sera lancé sans le mot de Thomas.

## Verdict

**La porte d'exactitude est franchie : écart zéro sur la suite complète.**

- Suite perft de référence SYBIL-Pomar (6 positions, toutes profondeurs) :
  **577 249 005 nœuds, exactement le total attendu, 0 échec**, contrôle de
  cohérence plateau/bitboards + restauration après annulation OK partout
  (profondeur 3, comme le `verify` de Pomar).
- **La porte de vitesse n'est pas franchie** : sur le même banc que Pomar
  (perft 6 position initiale + perft 5 Kiwipete = 312 751 014 nœuds),
  Koka tourne à **874 224 nœuds/s contre 6 771 530 pour Pomar v2** et
  6 621 294 pour Pomar v3, soit **≈ 13 % de la vitesse de Pomar
  (Pomar ≈ 7,7× plus rapide)**, mesuré sur cette machine, à machine libre,
  dans les mêmes conditions pour les trois.

Conclusion honnête : faisable et exact, oui ; compétitif en vitesse, non à
ce stade. Le détail et la proposition pour la suite sont en fin de rapport.

## Environnement et installation

- Koka **3.2.9** (release GitHub officielle `koka-v3.2.9-linux-x64.tar.gz`),
  installé dans `~/workspace/tools/koka-3.2.9/`. Installation sans problème,
  compilation vers C par gcc 13.3.0 (Ubuntu 24.04, x86-64).
- Compilation du prototype : `koka -O2`. Binaire de 27 Mo (runtime
  mimalloc lié statiquement). Temps de compilation complet : ~1 à 3 minutes
  par construction — un vrai coût d'itération, à noter.
- Machine : la VM habituelle (CPU partagés) ; les trois benchs ont été
  enchaînés à machine libre, sans charge concurrente.

## Ce qui a été construit

Source unique `sybil-koka.kk` (~950 lignes, copie dans les fichiers du
goal ; original et binaire dans `~/workspace/sybil-koka/`), logique copiée
fidèlement de SYBIL-Pomar v2 (elle-même portage de SYBIL Fortran 0.6.0) :

- bitboards magiques : les 128 constantes de Pomar reprises telles quelles
  (extraction automatique depuis `bb.pmr`, aucune recopie à la main),
  tables tour 262 144 et fou 32 768 entrées construites au démarrage par
  énumération des occupations ;
- plateau double représentation (bitboards + tableau de 64 cases), FEN
  fidèle à Pomar (y compris ses règles : droits de roque seulement si roi
  et tour en place, case en passant seulement si un pion peut la prendre,
  rejet si le camp qui n'a pas le trait est en échec) ;
- génération pseudo-légale complète (promotions ×4, double pas, en
  passant, roques avec cases traversées non attaquées), légalité tranchée
  par jouer/annuler comme Pomar (roi laissé en échec ⇒ coup rejeté et
  position restaurée) ;
- perft avec comptage en masse à profondeur 1, comme Pomar ;
- contrôle de cohérence à chaque nœud jusqu'à profondeur 3 : occupations
  recalculées depuis le plateau = bitboards, et plateau + bitboards
  identiques après chaque annulation (équivalent du `verify` de Pomar,
  hors clés Zobrist, voir limites).

Modes : `perft-suite [full]`, `bench` (identique au bench Pomar),
`perft N [FEN]` (divide).

## Résultats mesurés

### Suite complète (Koka, `perft-suite full`)

| Position | Profondeurs vérifiées | Résultat |
|---|---|---|
| Position initiale | 1 à 6 (… 4 865 609 ; 119 060 324) | OK |
| Kiwipete | 1 à 5 (… 4 085 603 ; 193 690 690) | OK |
| Position 3 | 1 à 6 (… 674 624 ; 11 030 083) | OK |
| Position 4 | 1 à 5 (… 422 333 ; 15 833 292) | OK |
| Position 5 | 1 à 5 (… 2 103 487 ; 89 941 194) | OK |
| Position 6 | 1 à 5 (… 3 065 277 ; 131 966 677) | OK |

**Total : 577 249 005 nœuds en 665,7 s (867 180 nœuds/s), 0 échec.**
Journal complet : `hidden_files/suite-full-koka.log` du goal.

### Vitesse comparée (même banc, 312 751 014 nœuds)

| Moteur | Temps | Nœuds/s | Relatif |
|---|---|---|---|
| SYBIL-Pomar v2 | 46,19 s | 6 771 530 | 1,00 |
| SYBIL-Pomar v3 | 47,23 s | 6 621 294 | 0,98 |
| **SYBIL-Koka prototype** | **357,7 s** | **874 224** | **0,13** |

Journal : `hidden_files/bench-compare.log` du goal. La v3 fait le même
perft que la v2 (le réseau n'intervient pas en perft), l'écart v2/v3 est
du bruit de mesure.

## Limites honnêtes et frictions rencontrées

1. **Le coût du comptage de références (Perceus), crainte de départ, a été
   contourné — au prix de sortir du Koka idiomatique.** Les vecteurs Koka
   sont en copie-sur-écriture dès qu'ils sont partagés : écrire dans un
   vecteur via une variable locale copiée depuis un champ de structure
   modifie la copie, pas l'original (prouvé par un programme test de
   20 lignes : la mutation est silencieusement perdue). Impossible de
   porter un état de moteur mutable partagé de cette façon. Le prototype
   stocke donc tables et état dans des **tableaux C bruts** (`calloc`,
   accès par fonctions externes inline C) : mutation partagée réelle,
   aucun comptage de références dans les boucles chaudes. Ça marche et
   c'est rapide pour du Koka, mais il faut le dire nettement : **ce
   prototype est « Koka qui orchestre des tableaux C », pas une preuve
   que le style FBIP de Koka convient à un moteur d'échecs.**
2. **L'écart de vitesse restant (~7,7×) ne vient donc pas du comptage de
   références.** Causes probables, non profilées finement : appels de
   fonctions non alignés (inlining) entre le code Koka et la couche
   d'accès, codage des coups et des métadonnées en `int` (précision
   arbitraire — Koka n'a **aucune opération bit à bit sur `int`**, il a
   fallu ruser en arithmétique pour les droits de roque), et code C
   généré généraliste. Le perft est le pire cas (boucle la plus chaude) ;
   un moteur complet diluerait une partie de l'écart, mais partir avec
   ~7,7× de retard sur la génération de coups se paierait en force.
3. **Piège trouvé dans Koka lui-même** : la conversion d'un entier
   littéral vers `int64` **plafonne** à `0x7FFF…FF` au lieu de tronquer.
   Les constantes magiques dont le bit 63 est à 1 devenaient toutes
   identiques ; symptômes : attaques de tour limitées aux cases
   adjacentes, perft faux dès la profondeur 4. Corrigé en écrivant les
   constantes négatives en décimal signé. À retenir pour tout portage.
4. Autres frictions : `while` est une fonction d'ordre supérieur —
   `return` dans une boucle vise la boucle, pas la fonction ; une
   variable déclarée dans un corps de boucle contenant une boucle interne
   fait échouer la vérification de types (contourné en déclarant toutes
   les variables en tête de fonction) ; les fonctions récursives sur
   entiers exigent des annotations d'effets explicites.
5. **Non porté, hors périmètre du prototype** : clés Zobrist (le contrôle
   de cohérence ne les couvre pas), évaluation, recherche, réseau
   distillé, UCI, Polyglot. **Android non testé** : la compilation vers C
   le rend plausible, rien ne le prouve.
6. Maturité : Koka 3.2.9 est utilisable et son compilateur est solide,
   mais l'écosystème est petit ; les messages d'erreur d'effets sont
   parfois obscurs et la documentation des cas limites (copie-sur-
   écriture des vecteurs partagés) est mince.

## Proposition pour la suite (seulement sur le mot de Thomas)

Le plan en six phases d'origine (évaluation classique, recherche, réseau
distillé incrémental, UCI/Polyglot/finalisation) **ne devrait pas être
lancé tel quel sur cette base** : avec ~13 % de la vitesse de génération
de Pomar, le moteur complet arriverait loin derrière la v2 en force, et
les phases 2 à 6 coûteraient cher pour le constater.

Conseil motivé, deux options :

- **Option A (recommandée) — un « phase 0 bis » bornée vitesse** avant
  toute décision : profiler où passent les 357 s du bench, essayer le
  codage des coups en `int64`, l'inlining forcé des accès et les
  annotations `fip` de Koka, avec un objectif chiffré (par exemple
  ≥ 40 % de Pomar) et un arrêt net si l'objectif n'est pas atteint.
  Si ça passe, le plan en six phases redevient défendable.
- **Option B — clore le chantier Koka sur ce prototype** : la question
  posée le 18 décembre (« Koka est-il viable pour SYBIL ? ») a sa
  réponse mesurée : exactitude oui, vitesse non. Pomar reste la ligne
  principale, MoonBit reste le suppléant officiel si un jour un autre
  langage doit être essayé.

Dans les deux cas, rien n'est enchaîné sans le mot de Thomas.
