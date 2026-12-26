# SYBIL-Koka — Phase 2 : la recherche (portage de SYBIL-Pomar v2)

Date : 25 décembre 2026. Version produite : **sybil-koka-v5** (nouvelle version,
la v4 est préservée intacte — voir §7). Base : sybil-koka-v4 (évaluation
classique 24/24, perft 577 249 005 écart zéro). Référence : SYBIL-Pomar v2,
binaire relancé en direct pour toutes les valeurs de comparaison.

## 1. Porte écrite (avant de coder)

À profondeur égale et réglages par défaut de Pomar v2, la version Koka doit
donner, sur un jeu de positions de référence : **même score, même meilleur
coup, même nombre de nœuds**. Ancre : position après 1.e4 e5 à profondeur 12
(référence Pomar v2 revérifiée en direct : **cp 21, 183 537 nœuds, g1f3**).
Zéro coup illégal, aucun plantage (mats, pats, KPK inclus). Non-régressions :
évaluation 24/24 écart zéro, perft complet 577 249 005 écart zéro. Vitesse de
recherche mesurée et dite honnêtement, sans seuil d'arrêt.

**Verdict : porte franchie, écart zéro partout** (détail §4). Un écart réel a
existé pendant le chantier ; sa cause a été trouvée, prouvée et corrigée
(§5) — ce n'est pas un écart « assumé », c'est un écart éliminé.

## 2. Inventaire de la recherche de Pomar v2 et de son portage

Source de vérité : `search/search.pmr`, `search/tt.pmr`, `chess/board.pmr`,
`chess/chess.pmr` de SYBIL-Pomar v2. Tout ce que contient l'original a été
porté ; rien n'a été abandonné ni ajouté (sauf le crochet de débogage §6,
hors recherche proprement dite).

| Mécanisme de Pomar v2 | Portage v5 |
|---|---|
| Clés Zobrist splitmix64 (graine 20261203, incrément et multiplicateurs d'origine, ordre pièces → camp → roques [0]=0 puis 1..15 → prises en passant) | Porté à l'identique ; `do-move`/`unmake-move`/`do-null` entretiennent `key` et `pawn_key` ; règle SYBIL reproduite : la case de prise en passant n'entre dans la clé que si un pion adverse peut réellement la capturer |
| Approfondissement itératif + fenêtre d'aspiration (à partir de la profondeur 5) | Porté |
| Negamax PVS (fenêtre nulle dès le 2e coup, re-recherche réduite puis pleine fenêtre) | Porté |
| Quiescence : stand-pat, élagage delta, SEE sur les captures, promotions dame seules en génération tactique | Portée |
| Table de transposition 64 Mo (4 194 304 entrées, regroupement de 4 emplacements, règle du plus mauvais emplacement, âge, `base = key & (tt_mask − 1)` reproduit tel quel) | Portée |
| Élagages : RFP (reverse futility), razoring, NMP (forme exacte `r = base + depth/div + min((eval−beta)/evaldiv, 3)`), futility, LMP, SEE pruning | Portés |
| Réductions : LMR (table `int(0,75 + ln d · ln m / 2,25)`, terme d'historique `hsum/8000`, ajustements killers/contre-coup/TT) | Portée |
| IIR (réduction si pas de coup TT en profondeur ≥ 4) | Portée |
| Extension singulière (+ double extension conditionnelle, drapeau séparé) | Portée |
| ProbCut | Porté (derrière son drapeau, **inactif par défaut** chez Pomar) |
| Tri des coups : coup TT, SEE/MVV-LVA, killers (2 par pli), contre-coup, historique principal, historique de capture, historiques de continuation (1 et 2 plis), historique de correction | Porté ; les historiques de capture/continuation/correction sont, comme chez Pomar, **derrière des drapeaux inactifs par défaut** |
| Mises à jour d'historique : bonus/malus quadratique en profondeur, formule `h + bonus − h·|bonus|/16384` | Portée |
| Répétitions (balayage de l'historique par pas de 2 depuis le dernier coup irréversible), règle des 50 coups, mat/pat par génération légale | Portés |
| Préparation de racine : killers remis à zéro, historique divisé par 2, comptage des coups légaux | Portée |
| Paramètres SPSA (15 valeurs) | Vérifiés identiques un par un : `[80, 60, 200, 150, 3, 3, 200, 100, 110, 3, 90, 75, 225, 20, 200]` |
| Syzygy | Coquille inactive chez Pomar v2 (`tb_max = 0`) : reproduite comme telle, aucun code de tablebase ajouté |

Constantes vérifiées : INF 32000, MATE 31000, MATE_BOUND 30872,
VICTIM/SEE `[100, 320, 330, 500, 900, 20000]` (roi : 0 en victime, 20000 en
SEE), drapeaux de coups (promo = 8, promo-capture = 12, en passant = 5).

Discipline gardée de la base : état chaud en tableaux C bruts pilotés par
Koka, `int64` partout dans les boucles chaudes, `noinline` sur le cycle
récursif (sans lui, le spécialiseur de Koka 3.2.9 explose en mémoire).

## 3. Interface livrée

CLI de banc (pas d'UCI — phase 4) :

```
sybil-koka-v5 search <profondeur> <FEN en 6 champs> [coups UCI...] [f<idx>=<val> | p<idx>=<val>]
```

Sortie : lignes `info depth … score … nodes … pv …` puis une ligne
`RESULT depth … score … nodes … bestmove … time_ms … nps …`. Une seule
recherche par processus (TT et historiques vierges, comme une session neuve
de Pomar). En position de pat, le meilleur coup rendu est `0000`, comme
Pomar. Les modes `perft-suite`, `evalsuite`, `evalfen`, `bench` de la base
restent disponibles inchangés.

## 4. Résultats de la porte (Pomar v2 contre Koka v5, processus neufs des deux côtés)

Ancre — après 1.e4 e5 (historique e2e4 e7e5 présent des deux côtés),
identité **ligne par ligne aux profondeurs 1 à 12**, dont :

| Prof. | Pomar v2 | Koka v5 | Écart |
|---|---|---|---|
| 4 | cp 30, 687 nœuds, d2d4 | cp 30, 687, d2d4 | 0 |
| 5 | cp 36, 1 600, g1f3 | cp 36, 1 600, g1f3 | 0 |
| 6 | cp 55, 3 326, d1h5 | cp 55, 3 326, d1h5 | 0 |
| 10 | cp 19, 65 993, g1f3 | cp 19, 65 993, g1f3 | 0 |
| **12** | **cp 21, 183 537, g1f3** | **cp 21, 183 537, g1f3** | **0** |

Batterie élargie (score / nœuds / meilleur coup, tout identique) :

| Position | Prof. | Pomar | Koka |
|---|---|---|---|
| Départ | 3 | 12 / 287 / d2d4 | idem |
| Départ | 4 | 10 / 1 044 / g1f3 | idem |
| Départ | 5 | 22 / 1 336 / g1f3 | idem |
| Kiwipete | 4 | 18 / 2 198 / e2a6 | idem |
| Kiwipete | 5 | 18 / 3 564 / e2a6 | idem |
| Kiwipete | 8 | −114 / 37 084 / e2a6 | idem |
| Finale perft n° 3 (KP…) | 4 | 68 / 589 / b4f4 | idem |
| Finale perft n° 3 | 5 | 68 / 880 / b4f4 | idem |
| Position perft n° 4 (promotions) | 3 | −348 / 2 170 / c4c5 | idem |
| Position perft n° 4 | 4 | −348 / 2 506 / c4c5 | idem |
| Position perft n° 5 (pion passé d7) | 6 | 254 / 1 242 / d7c8q | idem |
| Position perft n° 6 | 6 | 389 / 925 / c3d5 | idem |
| Milieu tactique (4rrk1…) | 5 | 794 / 977 / c3b5 | idem |
| Milieu (r2q1rk1…) | 5 | 696 / 731 / d5c6 | idem |
| Tours + roques (r3k2r…R3K2R) | 4 | 1 076 / 309 / a1a8 | idem |
| Tours + roques | 5 | 1 128 / 715 / a1a8 | idem |
| KPK (pion a7 contre roi) | 8 | 1 015 / 10 006 / a7a8q | idem |
| Finale K contre K+pion | 6 | 1 026 / 128 / g3f3 | idem |
| Après 1.e4 c5 2.Cf3 (FEN) | 8 | −41 / 12 644 / b8c6 | idem |
| Italienne (r1bqk2r…) | 7 | −10 / 6 962 / d2d3 | idem |
| Mat en 1 (7k/5Q2/6K1, blanc au trait) | 1–4 | mate 1, 58/84/110/136 nœuds, f7g7 | idem, ligne par ligne |
| Pat (même position, noir au trait) | 4 | aucun coup légal, `bestmove 0000`, pas de ligne info | score 0, 0 nœud, `bestmove 0000`, aucun plantage |

Total : **plus de 30 comparaisons position × profondeur, toutes à écart
zéro** (score, nœuds, meilleur coup — et lignes PV complètes sur l'ancre et
le mat en 1). Aucun coup illégal retourné ; aucun plantage, y compris pat,
mat et finales KPK.

Trois « écarts » apparus pendant les tests venaient de mon banc, pas du
moteur, et sont dits pour la traçabilité : (1) une FEN illégale (roi adverse
en échec) refusée par les deux moteurs — Pomar cherchait alors la position
par défaut, ce qui a faussé une ligne du tableau avant correction du cas ;
(2) un cas où les coups e2e4/e7e5 étaient rejoués par-dessus la FEN déjà
avancée ; (3) l'affichage initial du coup nul en `a1a1` au lieu de `0000`,
corrigé dans le CLI.

Non-régressions sur le binaire v5 final :
- **Évaluation : 24/24 identique à Pomar v2, écart zéro** (`evalsuite`).
- **Perft complet : 577 249 005 nœuds, tous les contrôles OK** (252 s,
  2 289 298 nœuds/s en perft).

## 5. L'écart traqué jusqu'à sa cause : la division plancher de Koka

Pendant le chantier, la recherche divergeait dès la profondeur 3–4
(ancre profondeur 12 : 61 920 nœuds contre 183 537). La bisection par
mécanismes (coupure un par un des drapeaux des deux côtés) montrait un
écart « lié à LMR » sans qu'aucun mécanisme unique ne l'explique, et un
résidu persistait LMR coupé. La percée est venue d'une position de perft
divergente dès la profondeur 1, avec un score décalé d'**exactement 1 cp** :
l'évaluation statique elle-même différait de 1 cp sur certaines positions
creuses (par exemple une tour noire seule contre les rois : Koka −527,
Pomar −526), alors que la suite des 24 positions passait — leurs sommes
tombaient juste.

**Cause prouvée** : en Koka 3.2.9, la division `/` de `std/num/int64` est
une **division plancher** (floor), pas la troncature vers zéro du C dont
Pomar hérite. Vérifié par un programme minimal : `(−7)/2 = −4` en Koka
(−3 en C), `(−808038)/1536 = −527` (exactement la valeur fautive ci-dessus,
−526 en troncature). Toute division d'une valeur négative non divisible
était donc fausse de 1 dans le portage.

Sites corrigés (helper `tdiv`, troncature vers zéro, ajouté à la base) :
la formule finale d'évaluation `(mg·ph·64 + eg·sf·(24−ph)) / 1536`
(sommes souvent négatives), le terme LMR `hsum/8000` et sa variante
continuation `/12000` (historiques souvent négatifs — c'était le faux
« écart LMR »), la mise à jour d'historique `h·|bonus|/16384`, la division
par 2 de l'historique à la préparation de racine, l'historique de capture
`/16`, l'historique de correction `/256` (lecture et mise à jour), et le
recentrage d'aspiration `(alpha+beta)/2`. Les autres divisions du code ont
été auditées une à une : dividende toujours ≥ 0 (cases, pièces, compteurs),
donc plancher = troncature, rien à changer.

Après correction : identité totale (§4). Leçon durable pour la suite du
projet Koka : **toute division int64 portée depuis un code C doit passer
par `tdiv`** tant que l'opérande peut être négatif.

## 6. Crochet de débogage (ajout assumé, hors périmètre de recherche)

Le CLI accepte des réglages `f<idx>=<val>` (21 drapeaux `dev_*` de Pomar) et
`p<idx>=<val>` (15 paramètres SPSA) pour comparer mécanisme par mécanisme
contre les `setoption name dev_*` de Pomar. C'est l'outil qui a permis la
bisection du §5. Il ne change aucun défaut : sans réglage, la recherche est
celle de Pomar aux valeurs par défaut. Aucun mécanisme de recherche n'a été
ajouté ni retiré.

## 7. Intégrité de la v4 et livrables

Empreintes md5 de la v4, identiques avant et après la phase :
- source `sybil-koka-v4.kk` : `7f6afd123ec3c999d084ba857fb12761`
- binaire `sybil-koka-v4` : `961e33f132ff1dcec260a15e78fc2aa6`

Livrables de la phase (dans ce dossier) :
- `sybil-koka-v5.kk` (1 293 lignes — recherche + CLI,
  md5 `2de580aa5396def8427746a3cbbfc5dd`)
- `sybilbase.kk` (2 092 lignes — base v4 + Zobrist + `tdiv`,
  md5 `17fe916305effb320e34e1296526b43b`)
- binaire compilé : `~/workspace/sybil-koka-v2/sybil-koka-v5`
  (md5 `44f6e664fdd4ec9f402c65828c26dc39`), Koka 3.2.9,
  `-O2 --ccopts="-O3 -march=native"`.

Le découpage en deux modules (`sybilbase` importé par `sybil-koka-v5`) est
une nécessité d'outillage, pas un choix d'architecture : le fichier unique
(~3 300 lignes) fait exploser la mémoire de l'optimiseur de Koka 3.2.9 sur
cette machine (8 Go partagés). Voir limites §9.

## 8. Vitesse de recherche (mesurée, Pomar encadrant dans la même fenêtre)

Temps moteur contre moteur, processus neufs des deux côtés, Pomar relancé
avant et après Koka dans la même fenêtre (encadrant) :

| Banc | Pomar v2 | Koka v5 | Rapport |
|---|---|---|---|
| Ancre prof. 12 (183 537 nœuds) | 955 921 puis 981 481 nœuds/s (192 puis 187 ms) | 37 418 nœuds/s (4 905 ms) | **≈ 3,9 % de Pomar** |
| Kiwipete prof. 8 (37 084 nœuds) | 862 418 nœuds/s (43 ms) | 38 548 nœuds/s (962 ms) | ≈ 4,5 % de Pomar |

Dit honnêtement : **la recherche Koka tourne à environ 37–39 000 nœuds/s,
soit ~4 % de Pomar v2 (~25 fois plus lente)**. C'est très en dessous du
perft (2,29 M nœuds/s, ~43 % de Pomar) : le coût est dans la récursion
negamax/quiescence elle-même (appels de fonctions Koka, accès aux tableaux
C par externs à chaque nœud), pas dans la génération de coups ni
l'évaluation. Aucun seuil n'était fixé pour cette phase ; l'identité de
recherche était la porte, elle est franchie. Une phase vitesse recherche
aurait des leviers connus (regrouper l'état de recherche, réduire les
appels extern dans la boucle) mais ce n'est pas le périmètre de la phase 2.

## 9. Limites honnêtes

- **Temps de compilation** : ~15–25 minutes pour les deux modules sur
  cette machine partagée (l'optimiseur de Koka est gourmand en mémoire ;
  trois tentatives ont été tuées par manque de mémoire pendant que
  l'étiquetage NNUE occupait la machine, avant une compilation réussie —
  le binaire final est bien un `-O2` complet, aucun repli d'optimisation
  n'a été consenti).
- **Démarrage** : ~1,5 s avant la première réponse (initialisation du
  runtime Koka et des tables), à comparer aux ~2 s déjà connus de la base.
  Les temps `time_ms` du CLI mesurent la recherche seule.
- **Non exercé dans cette phase** : pas d'UCI (phase 4), pas de gestion du
  temps de partie (la recherche est à profondeur fixe uniquement), pas de
  multithread (Pomar v2 est mono-thread dans la configuration comparée),
  pas de Syzygy réel (coquille inactive des deux côtés), pas de livre
  Polyglot (phase 5), pas de parties ni de mesure d'Elo (hors périmètre).
- Les mécanismes derrière des drapeaux inactifs par défaut (ProbCut,
  historiques de capture/continuation/correction, LMR2, singular2,
  timestab, threadskip, histcopy, rep3) sont portés et compilés, mais —
  exactement comme chez Pomar par défaut — ils ne s'exercent pas dans la
  configuration de référence ; leur identité propre n'a été testée que là
  où la bisection les a activés ponctuellement des deux côtés (coupures
  par drapeaux pendant le débogage du §5).
- La batterie couvre ouvertures, milieux tactiques, finales, KPK, mat et
  pat jusqu'à la profondeur 12 ; elle ne couvre pas de recherche en temps
  limité ni de position avec historique long de partie (au-delà des deux
  coups de l'ancre et des répétitions en arbre).

## 10. Conclusion de phase

La recherche de SYBIL-Pomar v2 est portée fidèlement dans sybil-koka-v5 :
**identité complète et mesurée** (score, meilleur coup, nombre de nœuds)
sur plus de 30 comparaisons dont l'ancre à profondeur 12, évaluation 24/24,
perft 577 249 005 écart zéro, aucun coup illégal ni plantage. Le seul écart
rencontré a été traqué jusqu'à une cause d'outillage prouvée (division
plancher de Koka) et corrigé à la racine. La vitesse de recherche, elle,
est faible : ~4 % de Pomar — chiffre dit tel quel, sans seuil caché.
Arrêt en fin de phase 2, comme prévu ; la suite (phase 3) attend le mot de
Thomas.
