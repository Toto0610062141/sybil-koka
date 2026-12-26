# SYBIL-Koka — rapport de la phase vitesse bornée (Option A)

Date : vendredi 25 décembre 2026. Suite du rapport du prototype
(`RAPPORT-prototype.md`) : Thomas a choisi l'option A le 25 décembre —
une phase vitesse bornée, objectif chiffré, arrêt net si l'objectif
n'est pas atteint. Aucune évaluation, aucune recherche, aucun UCI n'ont
été touchés : périmètre vitesse du prototype seulement.

## La porte (écrite avant de commencer)

- **Vitesse** : ≥ 40 % de SYBIL-Pomar v2 sur le même banc
  (perft 6 position initiale + perft 5 Kiwipete = 312 751 014 nœuds),
  même machine, mesures enchaînées dans les mêmes conditions.
- **Exactitude non négociable** : si la vitesse est atteinte, revalider
  la suite perft complète — 577 249 005 nœuds, écart zéro, 0 échec.
  Une vitesse sans exactitude = échec.
- **Arrêt net** si l'objectif n'est pas atteint après les pistes
  prévues : rapporter le meilleur chiffre et où ça bloque.

## Verdict : porte franchie

- **Vitesse : 44,3 % de Pomar v2** dans la fenêtre de confirmation
  (Koka v3b : 2 382 556 nœuds/s ; Pomar v2 mesuré juste avant et juste
  après dans la même fenêtre : 5 444 084 et 5 317 704, moyenne
  5 380 894). Une deuxième fenêtre, plus chargée, donne le même
  rapport : **44,5 %** (Koka 1 460 150 ; Pomar 3 193 521 et 3 367 082).
- **Exactitude revalidée après optimisation** : suite perft complète
  sur le binaire optimisé — **577 249 005 nœuds, écart zéro, 0 échec**,
  contrôles de cohérence plateau/bitboards + restauration OK partout
  (349,6 s sous charge machine ; journal
  `hidden_files/suite-full-v3b.log`).

Conditions de mesure, dites honnêtement : la machine virtuelle est
partagée et d'autres chantiers tournaient pendant une partie des
mesures (étiquetage Stockfish, épreuve qemu d'un autre moteur, et la
machine a été remplacée une fois en cours de phase). Les chiffres
absolus varient donc d'une fenêtre à l'autre ; ce qui est comparé est
le **rapport** Koka/Pomar mesuré dans la même fenêtre, Pomar encadrant
chaque mesure Koka (dérive de Pomar entre ses deux passages : −2 à
+5 %). Dans la fenêtre la plus calme de la phase, Pomar v2 tournait à
7,42–7,66 M nœuds/s et Koka v3 (étape intermédiaire) à 2 809 603, soit
37,3 %.

## D'où on partait

Prototype v1 (rapport précédent) : **874 224 nœuds/s, ≈ 13 % de
Pomar v2**. Il fallait multiplier la vitesse par ~3,1 pour franchir
la porte.

## Ce qui a été fait, piste par piste (mesuré à chaque pas)

### 1. Profilage — méthode détournée, diagnostic quand même

`perf` n'est pas installé sur la machine ; un build gprof (`-pg` via
Koka) n'a produit aucun `gmon.out` exploitable (le chaînage Koka ne
propage pas l'instrumentation). Le diagnostic a donc été fait en
lisant le **code C généré** par Koka, puis chaque hypothèse a été
validée ou rejetée par une mesure. Trois coupables identifiés dans
le code généré de la v1, par ordre d'importance mesurée :

- le type `int` de Koka (précision arbitraire) partout dans les
  boucles chaudes : chaque opération passe par la représentation
  allouée/comptée de `kk_integer_t` ;
- les passages des structures `tables`/`state` à chaque appel :
  le code généré les entoure de `dup`/`drop` de compteurs de
  références (1 132 occurrences de motifs dup/drop dans le C de la
  v2, avant correction) ;
- les boucles `while` (fonction d'ordre supérieur) : leurs variables
  mutables deviennent des cellules allouées sur le tas (`kk_ref_t`)
  passées aux fonctions de boucle levées.

### 2. v2 — tout `int64`, décodage par masques — LE gros gain

Conversion complète des boucles chaudes en `int64` natif (coups,
indices, métadonnées, compteurs), décodage des coups par
masques/décalages au lieu de divisions/modulos, droits de roque par
AND `int64` direct (suppression des `iand4`/`ior4`/`bit-is` en
arithmétique `int`), index d'attaques magiques en `int64` de bout en
bout, `bit(sq)` par table précalculée.

**Mesure (même fenêtre, Pomar 6 876 485 / 6 965 418) : 2 219 808
nœuds/s, soit 32,1 % de Pomar — ×2,54 par rapport à la v1.**

### 3. Flags du compilateur C — petit gain, gardé

`--ccopts="-O3 -march=native"` par-dessus les défauts de Koka
(gcc −O2 −march=haswell) : perft 5 position initiale 2 147 ms contre
2 225 ms, **+3,6 %**. Gardé pour toutes les versions suivantes.

### 4. Réduction des `noinline` — rien donné, abandonné

Variante v2c : `noinline` retiré des petites fonctions d'accès
(add/remove-piece, attaques, is-attacked), gardé sur les fonctions
récursives. Perft 5 : 2 144–2 153 ms contre 2 119 ms pour la v2b —
**aucun gain mesurable**, variante non retenue. (Le `noinline` sur
les fonctions du cycle récursif, lui, est indispensable : voir
« Découverte » plus bas.)

### 5. v3 — contexte unique de pointeurs + boucle perft récursive

Les fonctions chaudes ne reçoivent plus les structures `tables` et
`state` mais un seul `int64` : l'adresse d'un tableau C de 25
pointeurs (tables + état). Plus aucun dup/drop de structures dans
les boucles. La boucle de `perft` est réécrite en récursion
explicite (`perft-loop`) : ses compteurs redeviennent de simples
paramètres, fini les cellules `kk_ref_t`.

**Mesure (fenêtre calme, Pomar 7 417 058 / 7 662 327) : 2 809 603
nœuds/s, soit 37,3 % de Pomar — +27 % par rapport à la v2.**

### 6. v3b — pointeurs remontés en variables locales — le pas qui franchit la porte

Dans `do-move`, `unmake-move`, `gen-moves` et `is-attacked`, les
pointeurs de tableaux (annulation, masques magiques, tables
d'attaques) étaient relus depuis le tableau de contexte à chaque
usage. Ils sont maintenant chargés une fois en variables locales à
l'entrée de chaque fonction, et les fonctions d'attaques magiques
reçoivent directement leurs quatre pointeurs. Gain surtout visible
sur Kiwipete (positions riches en pièces glissantes).

**Mesure : 44,5 % puis 44,3 % de Pomar v2 dans deux fenêtres
distinctes** (détails en tête de rapport). Version finale retenue :
`sybil-koka-v3b` (source `sybil-koka-v3b.kk`, copie dans les fichiers
de ce goal ; binaire et sources de toutes les étapes dans
`~/workspace/sybil-koka-v2/`).

### Non retenu / sans objet

- **Annotations `fip`** : sans objet ici — les fonctions chaudes ne
  construisent aucune donnée allouée (elles renvoient des `int64`/
  booléens et écrivent dans des tableaux C), et les opérations
  `int64` de la bibliothèque standard sont déjà déclarées `fip`.
- **Raccourci perft à profondeur 1** (compter les coups légaux sans
  jouer/annuler complètement) : écarté délibérément. Le `perft` de
  Pomar joue et annule chaque coup exactement comme le nôtre ; un
  raccourci propre au banc aurait gonflé le chiffre sans répondre à
  la question posée (« Koka peut-il faire tourner cette logique à
  vitesse crédible »).
- **`gen-moves` en récursion explicite** (supprimer ses cellules
  `kk_ref_t` restantes) : non tenté — la porte était franchie sans,
  et c'est la réécriture la plus risquée du lot. Reste une piste
  connue si un jour il faut aller au-delà de ~44 %.

## Découverte à retenir sur Koka 3.2.9

Sans `noinline` sur les fonctions du cycle récursif (`perft`,
`gen-moves`, `do-move`, `unmake-move`), le **spécialiseur du
compilateur explose** sur cette source tout-`int64` : plus de
28 000 avertissements `specInnerCalls`, mémoire qui grimpe sans fin
(processus tué à 3,6 Go, puis OOM à −O2 comme à −O1), compilation
impossible. La même source compilée sans optimisation Koka passe
mais produit la variante « debug » du code C (deux fois plus lente).
Avec `noinline` sur le cycle récursif, la compilation −O2 redevient
normale (~2 minutes) et gcc inline ensuite ce qu'il peut dans le C
généré. C'est un vrai coût d'usage du langage, à connaître pour la
suite : les temps de compilation resteront de l'ordre de 1 à
2 minutes par itération.

## Récapitulatif des mesures

| Version | Nœuds/s (fenêtre) | % de Pomar v2 (même fenêtre) |
|---|---|---|
| v1 (prototype) | 874 224 | ≈ 13 % |
| v2 (int64 + masques) | 2 219 808 | 32,1 % |
| v3 (contexte pointeurs + perft récursif) | 2 809 603 | 37,3 % |
| **v3b (pointeurs en locaux)** | **2 382 556** (fenêtre partagée) ; 1 460 150 (fenêtre chargée) | **44,3 % ; 44,5 %** |

Gain total v1 → v3b : **×2,7 en vitesse absolue** (fenêtre de
confirmation), rapport à Pomar multiplié par ~3,4 (13 % → 44 %).

Journaux : `hidden_files/bench-phase-vitesse.log` (v2),
`bench-phase-vitesse-v3.log`, `bench-phase-vitesse-v3b.log`,
`bench-phase-vitesse-v3b-confirm.log`, `suite-full-v3b.log`.

Le prototype v1 est resté intact, comme convenu (empreintes
vérifiées identiques à l'état d'avant phase : source
`6032f7125fb0fb39be93a604c2c918e9`, binaire
`963c4e5617262e6b8b8cfc1fe1771ca4`).

## Proposition pour la suite (à décider par Thomas — rien n'est lancé)

La condition posée au rapport du prototype est remplie : le banc est
franchi en exactitude **et** en vitesse crédible (44 % de Pomar sur
la génération de coups, le pire cas d'un moteur). Le plan en six
phases d'origine redevient donc défendable :

1. **Évaluation classique** de référence (les 24 positions de
   SYBIL-Pomar comme porte d'exactitude, écart zéro exigé).
2. **Recherche** alpha-bêta + LMR + table de transposition, jugée
   contre la recherche de Pomar v2 sur positions de référence.
3. **Réseau distillé incrémental** (le point qui avait coûté ~×5 à
   la v3 Pomar en recalcul complet — en Koka, l'accumulateur devra
   vivre dans les tableaux C, comme l'état du prototype).
4. **UCI** complet.
5. **Polyglot** et livre d'ouvertures.
6. **Finalisation** : binaires, tests Fritz/téléphone comme portes
   finales, nom de version distinct selon la règle habituelle.

Deux avertissements honnêtes avant de décider :

- 44 % de la vitesse de génération de Pomar, ce n'est pas la parité :
  à recherche égale, le moteur Koka restera derrière Pomar v2 en
  force, d'un écart que seule une mesure en parties pourra chiffrer.
  Ce que le prototype prouve, c'est que l'écart est devenu discutable
  (×2,3) au lieu d'être rédhibitoire (×7,7).
- Les frictions Koka trouvées (spécialiseur, `while` en cellules,
  compilation ~2 min) suivront le projet entier ; chacune des six
  phases devra garder la discipline « tableaux C pour l'état chaud,
  Koka pour l'orchestration » qui a fait ses preuves ici.

Dans les deux cas — lancer la phase 1 ou s'arrêter là — la question
posée le 18 décembre a maintenant une réponse complète et mesurée :
**Koka est exact, et sa vitesse, après optimisation bornée, est
crédible (44 % de Pomar).**
