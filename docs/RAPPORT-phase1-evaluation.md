# SYBIL-Koka — rapport de la phase 1 : évaluation classique

Date : vendredi 25 décembre 2026. Suite des rapports `RAPPORT-prototype.md`
et `RAPPORT-phase-vitesse.md` : Thomas a choisi de lancer la phase 1 du
plan en six phases le 25 décembre. Périmètre tenu : **évaluation
classique seulement** — pas de recherche (phase 2), pas de réseau
distillé (phase 3), pas d'UCI (phase 4), pas de Polyglot (phase 5).

Nouvelle version : **sybil-koka-v4** (source `sybil-koka-v4.kk`, copie
dans les fichiers de ce goal ; binaire et source dans
`~/workspace/sybil-koka-v2/`). La v3b est restée intacte (empreintes
revérifiées identiques avant/après : source
`ae08f810d9633c6c1dac4d1bb6195127`, binaire
`31075f2149e2c1eba89da92492cd2acf`).

## La porte (écrite avant de commencer)

- **Exactitude évaluation** : identique à SYBIL-Pomar v2 sur les 24
  positions de référence — **24/24, écart zéro sur chaque position**.
  Convention Pomar, explicitée : valeur en **centipions**, du **point
  de vue du camp au trait** (c'est ce que renvoie `evaluate()` de Pomar
  et ce qu'affiche son mode `evalfen`).
- **Non-régression génération** : perft exact — au minimum le banc
  complet 312 751 014 nœuds aux totaux connus, et si possible la suite
  complète 577 249 005 à écart zéro.
- **Vitesse** : banc perft remesuré après ajout, même fenêtre avec
  Pomar v2 encadrant ; coût de l'évaluation mesuré et dit (pas de seuil
  d'arrêt à ce stade).

## Verdict : porte franchie

- **Évaluation : 24/24 identiques, écart zéro partout** (tableau
  ci-dessous ; journal `hidden_files/evalsuite-v4.log`).
- **Perft : suite complète revalidée — 577 249 005 nœuds, écart zéro,
  0 échec**, contrôles de cohérence OK (journal
  `hidden_files/bench-phase1-v4.log`).
- **Vitesse perft** : 2 940 218 nœuds/s pour la v4 contre 7 350 444 et
  7 381 386 pour Pomar v2 dans la même fenêtre, soit **39,9 %** —
  voir l'analyse honnête plus bas avant de comparer au 44,3 % de la v3b.
- **Coût de l'évaluation** : **92 077 évaluations/s** (480 000
  évaluations des 24 positions en boucle, 5,213 s ; somme de contrôle
  20 560 000 = 20 000 × 1 028, la somme des 24 valeurs de référence).

## D'où viennent les valeurs de référence

Le jeu des 24 positions et ses valeurs sont ceux du banc d'évaluation
de SYBIL-Pomar v2 (`~/workspace/sybil-pomar-v2/logs/eval_compare_v2.txt` :
v2 = v1 = Fortran 0.6.0, écarts 0/24). Elles ont été **revérifiées le
25 décembre en relançant le binaire Pomar v2 lui-même** (`evalfen` sur
chacune des 24 positions) : les 24 valeurs obtenues sont identiques au
journal d'origine (journal de la revérification :
`hidden_files/pomar-evalfen-live.txt`). Aucune valeur n'est recopiée
de mémoire.

## Les 24 positions

| # | Position (FEN) | Pomar v2 | Koka v4 | Écart |
|---|---|---|---|---|
| 1 | rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1 | 10 | 10 | 0 |
| 2 | rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1 | -42 | -42 | 0 |
| 3 | r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1 | 31 | 31 | 0 |
| 4 | 8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1 | -1 | -1 | 0 |
| 5 | r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1 | 126 | 126 | 0 |
| 6 | rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8 | 68 | 68 | 0 |
| 7 | r4rk1/1pp1qppp/p1np1n2/2b1p1B1/2B1P3/P1NP1N2/1PP1QPPP/R4RK1 w - - 0 10 | 395 | 395 | 0 |
| 8 | r1bqkb1r/pppp1ppp/2n2n2/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 4 4 | 5 | 5 | 0 |
| 9 | 2r3k1/pp3ppp/2n1b3/3p4/3P4/2N1B3/PP3PPP/2R3K1 w - - 0 1 | 10 | 10 | 0 |
| 10 | 6k1/5ppp/8/3pP3/3P4/8/5PPP/6K1 w - - 0 1 | 127 | 127 | 0 |
| 11 | 8/4k3/8/3P4/8/8/8/4K3 w - - 0 1 | 0 | 0 | 0 |
| 12 | 8/8/4k3/8/3P4/8/8/4K3 b - - 0 1 | 0 | 0 | 0 |
| 13 | 8/P7/8/8/8/8/k6K/8 w - - 0 1 | 508 | 508 | 0 |
| 14 | 8/8/8/8/8/5k2/5p2/5K2 b - - 0 1 | 406 | 406 | 0 |
| 15 | 4k3/8/8/8/8/8/8/4K2R w K - 0 1 | 531 | 531 | 0 |
| 16 | 3qk3/8/8/8/8/8/8/3QK3 w - - 0 1 | 4 | 4 | 0 |
| 17 | 8/2P5/8/8/8/7k/8/6K1 w - - 0 1 | 436 | 436 | 0 |
| 18 | r1bqk2r/pppp1ppp/2n2n2/2B1p3/2B1P3/5N2/PPPP1PPP/RNBQK2R b KQkq - 4 4 | -770 | -770 | 0 |
| 19 | 4k3/1P6/8/8/8/8/6p1/4K3 w - - 0 1 | 38 | 38 | 0 |
| 20 | 8/8/3k4/8/8/3K4/3P4/8 b - - 0 1 | 0 | 0 | 0 |
| 21 | 5rk1/1pp1qppp/p1np1n2/2b1p1B1/2B1P3/P1NP1N2/1PP1QPPP/R4RK1 b - - 0 1 | -854 | -854 | 0 |
| 22 | 8/8/8/2k5/8/2K5/2P5/8 w - - 0 1 | 0 | 0 | 0 |
| 23 | k7/8/8/8/8/8/P7/K7 w - - 0 1 | 0 | 0 | 0 |
| 24 | 7k/8/8/8/8/8/7P/7K b - - 0 1 | 0 | 0 | 0 |

Les positions 11–14, 17, 19, 20, 22–24 sont des finales roi+pion
contre roi : elles exercent la base KPK exacte (gains à 508, 406, 436
et nulles à 0, tous reproduits).

## Ce qui a été porté

Portage ligne à ligne de `eval.pmr`, `pst.pmr`, `data.pmr` et
`kpk.pmr` de SYBIL-Pomar v2, dans la discipline de la v3b (état et
tables dans les tableaux C bruts, tout en `int64` dans les boucles) :

- **Paramètres** : les 493 valeurs PMG et les 493 valeurs PEG,
  extraites **mécaniquement** de `data.pmr` par script (aucune recopie
  à la main), indices identiques à Pomar (indices Fortran base 1
  moins 1). Tables pièce-case PST MG/EG (768 entrées) reconstruites
  par la formule `pst_index` de Pomar.
- **Termes de `evaluate()`** : matériel/PST, mobilité des 4 types de
  pièces (tables MOBN/MOBB/MOBR/MOBQ), menaces (pion et pièces
  mineures), avant-postes cavalier/fou, tours sur colonnes ouvertes /
  semi-ouvertes et en 7e, attaques sur le roi (pondération KATT,
  seuil ≥ 2 attaquants), paire de fous, pions passés (bonus par rangée,
  chemin libre, distances des deux rois), abri du roi (bouclier de
  pions, colonnes semi-ouvertes près du roi), tempo, mélange MG/EG par
  la phase (plafonnée à 24), facteurs d'échelle de finale (fou de
  couleur opposée à 32, camp fort sans pion à 8), matériel insuffisant.
- **Termes de pions** (`pawn_terms`) : doublés, isolés, connectés par
  rangée, pions passés — plus les termes conditionnels ci-dessous.
- **KPK exacte** : portage complet de `kpk.pmr` (analyse rétrograde
  au démarrage, table de 196 608 entrées, `kpk_probe` avec retournements
  de plateau identiques), active par défaut comme chez Pomar.
- **Tables auxiliaires** d'`eval_init` : masques de colonnes et de
  colonnes adjacentes, cases claires, masques de pion passé / colonne
  frontale / couloir d'avant-poste (128), distances de rois (4 096).
- **Fonctions optionnelles `dev_*`** : portées aussi, avec les mêmes
  valeurs par défaut que Pomar v2 — `dev_backward`, `dev_candidate`
  (dans les termes de pions), `dev_rookpass`, `dev_holes`,
  `dev_kingact`, `dev_drawish` (avec `drawish_scale` au complet) à
  **faux**, `dev_kpk` à **vrai**. Elles vivent dans une table de
  drapeaux (`eflags`) qui suit les défauts de Pomar. Limite honnête :
  aucun réglage de ces drapeaux n'est exposé en ligne de commande dans
  cette phase (chez Pomar ils se règlent par options UCI — l'UCI est
  la phase 4) ; les termes conditionnels sont donc compilés et fidèles
  au texte, mais **non exercés** par la porte des 24 positions, qui
  juge la configuration par défaut — exactement celle des valeurs de
  référence.

Modes ajoutés au binaire : `evalfen <FEN>` (comme Pomar),
`evalsuite` (les 24 positions contre les valeurs attendues),
`evalbench N` (N passages sur les 24 positions, évaluations/s et
somme de contrôle).

## Choix d'implémentation, justifiés

1. **mg/eg/phase recalculés depuis le plateau** à chaque évaluation,
   au lieu de l'incrémental de Pomar (`add_piece`/`remove_piece`).
   Ce n'est pas un terme modifié : le propre contrôle `verify` de
   Pomar recalcule mg/eg/phase exactement ainsi (sommes case par case
   des PST et des `PHASE_INC`) et exige l'égalité avec l'incrémental.
   Les deux chemins sont identiques par construction ; la porte 24/24
   le confirme. L'incrémental deviendra nécessaire pour la recherche
   (phase 2), où jouer/annuler est dans la boucle la plus chaude.
2. **Cache de pions non porté** (`pawn_key`, tables `PH_*`) : c'est
   une pure mémoïsation sans contenu sémantique — `pawn_terms` est
   appelé directement, résultat identique, coût inclus dans la mesure
   d'évaluations/s ci-dessous. Corollaire : les clés Zobrist, toujours
   absentes de la base Koka (déjà vrai en v3b), restent à porter pour
   la phase 2 (table de transposition), où le `pawn_key` redeviendra
   utile.
3. Aucun autre écart : chaque terme de l'original est présent, avec
   ses paramètres d'origine.

## Vitesse, mesurée

Même fenêtre enchaînée, machine calme (journal
`hidden_files/bench-phase1-v4.log`) :

| Mesure | Résultat |
|---|---|
| Pomar v2, banc 312 751 014 nœuds (avant) | 7 350 444 nœuds/s |
| **Koka v4, même banc** | **2 940 218 nœuds/s (39,9 % de Pomar)** |
| Pomar v2 (après, dérive) | 7 381 386 nœuds/s (+0,4 %) |
| Koka v4, suite complète 577 249 005 | 3 106 846 nœuds/s, 185,8 s |
| Koka v4, évaluation | **92 077 éval/s** (24 positions en boucle) |

Lecture honnête du 39,9 % : il ne faut pas le comparer tel quel au
44,3 % de la v3b. Ce chiffre-ci est mesuré dans une fenêtre **calme**
(Pomar à 7,37 M nœuds/s, proche de son maximum connu 7,42–7,66 M),
celui de la v3b dans une fenêtre **chargée** (Pomar à 5,38 M). En
absolu, la v4 (2,94 M) est au-dessus de la v3b dans sa fenêtre de
confirmation (2,38 M). L'ajout de l'évaluation ne touche pas le chemin
chaud du perft (l'évaluation n'y est jamais appelée ; le temps de
démarrage est hors du banc, comme chez Pomar) : il n'y a donc pas de
régression attribuable à la phase 1, seulement des fenêtres de mesure
différentes. Le rapport à Pomar reste de l'ordre de **40–44 %** selon
la charge de la machine.

92 077 éval/s : c'est le coût complet d'une évaluation recalculée
(matériel/PST et termes de pions compris, sans cache). À titre de
repère interne, c'est ~32 fois moins que le débit perft — l'évaluation
sera, comme attendu, un poste de coût majeur de la recherche de la
phase 2, et l'incrémental + le cache de pions y auront leur rôle.

## Limites et frictions, dites nettement

- **Démarrage ~1,9 s** par invocation (construction des tables
  magiques, des tables d'évaluation et analyse rétrograde KPK),
  mesuré sur `evalsuite` (24 évaluations comprises). Chez Pomar,
  `engine_init` fait les mêmes familles de travaux ; en UCI ce coût
  est payé une fois par session, mais il existe.
- **Temps de compilation en forte hausse : 6 min 33 s** pour la v4
  (contre ~2 min pour la v3b). La friction Koka signalée dès le
  prototype s'aggrave avec la taille de la source (2 030 lignes) :
  chaque itération de mise au point coûte plusieurs minutes. Quatre
  erreurs de compilation ont dû être corrigées en route (parenthèses
  obligatoires autour des `if` en affectation, mot `mask` réservé,
  fuite de type d'état local dans une boucle triple — le bloc
  `dev_holes` a dû passer par une fonction auxiliaire —, annotations
  d'effets explicites). Rien de tout cela ne change le code produit,
  mais le coût d'itération suivra le projet.
- Les termes `dev_*` non-défaut ne sont pas exercés (voir plus haut).
- Android, Windows : non testés dans cette phase (le binaire est un
  Linux x86-64 issu de la compilation C de Koka, comme la v3b).

## Proposition pour la suite (rien n'est lancé)

La phase 1 est fermée par la mesure : évaluation exacte 24/24, perft
intact. La phase 2 du plan — **recherche** alpha-bêta + LMR + table de
transposition, jugée contre la recherche de Pomar v2 sur positions de
référence — suppose d'abord de porter les clés Zobrist (et, avec
elles, le `pawn_key` et l'incrémental mg/eg dans jouer/annuler, dont
le présent rapport a montré qu'ils sont équivalents au recalcul).
Elle partira sur le mot de Thomas, comme les suivantes.
