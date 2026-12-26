# SYBIL-Koka — Phase 3 : réseau distillé SNN3 en incrémental

Date : 25 décembre 2026. Décision de Thomas : lancer la phase 3 directement
(le conseil « phase vitesse de recherche d'abord » a été écarté par lui, choix
non rouvert). Version produite : **sybil-koka-v6** (la v5 est préservée
intacte — empreintes revérifiées identiques avant/après : binaire v5
`44f6e664…`, sources `2de580aa…` / `17fe9163…`). Base : v5 (recherche
identique à Pomar v2), rapports des phases précédentes au même endroit.

**Verdict : porte franchie, écart zéro partout — et, fait notable, la
recherche complète avec réseau actif est elle aussi identique à Pomar v3
(score, nœuds, meilleur coup), ce qui n'était pas exigé par la porte.**

## 1. Inventaire du réseau de Pomar v3 (sources relues, pas les rapports)

Source de vérité : `~/workspace/sybil-pomar-v3-integration/src/`
(`chess/nnue.pmr`, `chess/eval.pmr` → `evaluate_v3`, `chess/policy.pmr`,
`search/search.pmr`, `uci/uci.pmr`), binaire `sybil-pomar-v3` relancé en
direct pour toutes les références.

- **Architecture** : NNUE 768 → 128 → 1, SCReLU quantifié. Entrées : une
  par (pièce, case) pour 12 pièces × 64 cases, **deux perspectives**
  (blanche : couleurs et cases telles quelles ; noire : couleurs inversées,
  cases en miroir vertical `sq ^ 56`). Accumulateur i16 par perspective,
  initialisé aux biais FT_B. Sortie : somme des SCReLU(acc) × OUT_W
  (première moitié OUT_W pour le camp au trait, seconde pour l'adversaire),
  `out = somme/255 + OUT_B`, résultat `out × 400 / (255 × 64)` centipions,
  point de vue du camp au trait. QA = 255, QB = 64, SCALE = 400.
- **Format `.snn` (SNN3)** : en-tête 20 octets (magique, version, hidden=128,
  qa=255, kind) ; FT_W 98 304 i16 ; FT_B 128 i16 ; OUT_W 256 i16 ; OUT_B en
  **i32 en version 4** (i16 en v3, avec le risque d'écrêtage historique) ;
  puis, si le fichier est assez long, la **table de politique** :
  49 152 i16 indexés [pièce][départ][arrivée].
- **Fichier utilisé** : `elite-leela-v2-corrige.snn` (295 704 octets,
  md5 `3372a67a…`, format v4, kind=1, OUT_B = 910, politique présente :
  98 304 octets exactement). C'est le fichier de la v3 corrigée
  (distillation refaite sur 50 000 positions, poids écrêtés), celui chargé
  dans les preuves du rapport de reconstruction 0.1.2.
- **Mélange (`evaluate_v3`)** : si pas de `.snn` chargé ou blend = 0 →
  évaluation classique pure (repli strict). Sinon : priorité à la base KPK
  exacte (3 pièces, un seul pion → classique) ; blend effectif réduit d'un
  quart en phase ≤ 4 (`eff = blend×3/4`) ; `blended = (hce×(100−eff) +
  nn×eff)/100` ; facteur d'échelle des finales nulles seulement si
  `dev_drawish` actif — **inactif par défaut**, donc jamais appliqué dans la
  configuration de référence (porté quand même, derrière le même drapeau).
- **Le point « 25 % contre 65 % », tranché par les sources** : le défaut du
  moteur est **65** (constante `NN_BLEND = 65`, option UCI `LeelaBlend`
  défaut 65 — confirmé par le binaire reconstruit). Le 25 % de la « v3
  corrigée » est un **réglage explicite** des scripts de porte et de match
  (`check_gate_v3.py`, `run_match_v3_corrige.py` passent
  `LeelaBlend value 25`), pas un défaut. La parité ci-dessous est donc
  vérifiée **aux deux blends** : 65 (défaut du moteur) et 25 (configuration
  corrigée publiée).
- **Politique** : prior ajouté au score d'ordonnancement des coups calmes
  (`score_moves`, branche historique) et modulation LMR
  (prior ≥ 2800 → −1 ; ≤ −1200 → +1), seulement si table chargée et
  `PolicyOrdering` actif (défaut vrai). Sans `.snn` : 0 partout, repli strict.
- **Chargement** : option UCI `LeelaWeights` ; succès → message explicite
  `info string LeelaNets SNN3 charge : … (format v…, kind=…, blend=…%,
  policy=…)` ; échec → `info string echec chargement SNN3 : … (repli HCE v2)`
  et repli silencieux côté évaluation mais **signalé** côté UCI. Reproduit
  tel quel dans le CLI v6.
- **Chez Pomar v3, l'accumulateur est recalculé à chaque évaluation**
  (`nnue_refresh` dans `evaluate_v3` ; les `nnue_add/sub` existent mais ne
  sont « pas branchés dans la recherche », note d'intégration) — d'où son
  coût ~×4 en recherche. C'est ce que cette phase fait mieux en Koka.

## 2. Porte écrite (avant de coder)

1. Parité d'évaluation réseau : sur les 24 positions de la phase 1,
   évaluation finale (mélange inclus) identique au binaire Pomar v3 chargé
   du même `.snn`, écart zéro position par position ; sortie réseau pure
   vérifiée séparément.
2. Preuve de l'incrémental : accumulateur entretenu coup par coup identique
   à un recalcul complet, sur un grand nombre de positions/coups, zéro écart.
3. Repli sans poids : retour exact à la v5 (ancre p12 : cp 21, 183 537
   nœuds, g1f3 ; évaluation classique 24/24).
4. Non-régression : perft complet 577 249 005 écart zéro.
5. Vitesse mesurée et dite : éval/s hybride ; recherche avec réseau comparée
   dans la même fenêtre à Pomar v3 (même `.snn`) et à la v5 classique.

## 3. Ce qui a été construit (v6)

- Contexte NN dans un tableau C attaché au contexte chaud (slot 45) :
  poids, accumulateurs des deux perspectives, table de politique.
  L'accumulateur est entretenu **dans `add-piece`/`remove-piece`** — donc
  par `do-move`/`unmake-move`, promotions, roques et prises en passant
  compris, sans cas particulier — et recalculé à la pose d'une position
  (`nn-refresh`). La boucle de mise à jour (128 par perspective) est une
  extern C inline : c'est aussi ce qui a débloqué la compilation (voir §7).
- `evaluate-v3` : portage ligne à ligne de celui de Pomar (repli, priorité
  KPK, blend effectif, drawish derrière son drapeau), divisions signées par
  le helper `tdiv` (troncature C) partout où Pomar divise un signé :
  `somme/255`, sortie `×400/16320`, mélange `/100`, blend effectif `/4`.
- Politique portée aux deux points exacts de la recherche v3 (ordonnancement
  des calmes, delta LMR avant l'ajustement d'historique).
- Chargeur `.snn` : lecture binaire via stdio C (le `std/os/file` de Koka
  ne lit que du texte), validations d'en-tête identiques à Pomar
  (magique, version 3 ou 4, hidden 128, qa 255, taille minimale), OUT_B i32
  si v4 / i16 si v3, politique si la queue de fichier suffit, messages de
  chargement/échec repris de l'UCI Pomar.
- Modes CLI de banc (pas d'UCI — phase 4) : `nneval`, `evalsuite3`,
  `nnproof`, `evalbench3`, `search3 <prof> <snn|none> <blend|d> <FEN en 6
  champs> [coups…]` ; les modes v5 restent inchangés.

## 4. Parité d'évaluation — 24/24 aux deux blends, écart zéro

Références Pomar obtenues en direct (UCI, commande `d`, `.snn` corrigé) ;
sortie réseau pure de Pomar non exposée par son CLI : elle est vérifiée par
un **recalcul indépendant en Python** (arithmétique entière exacte, aucun
code partagé avec le portage Koka) — la colonne « NN pur » est identique
entre Koka et Python sur les 24 positions, et les mélanges Koka = Pomar aux
deux blends contraignent le reste. Journaux :
`hidden_files/phase3/pomar-v3-blend65.txt`, `pomar-v3-blend25.txt`,
`koka-eval3-65.txt`, `koka-eval3-25.txt`, `nnue_py.py`, `pomar_ref.py`.

| # | FEN | Phase | HCE | NN pur | Koka b65 | Pomar b65 | Koka b25 | Pomar b25 |
|---|---|---|---|---|---|---|---|---|
| 1 | rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1 | 24 | 10 | -31 | -16 | -16 | 0 | 0 |
| 2 | rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1 | 24 | -42 | 19 | -2 | -2 | -26 | -26 |
| 3 | r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1 | 24 | 31 | 55 | 46 | 46 | 37 | 37 |
| 4 | 8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1 | 4 | -1 | 35 | 16 | 16 | 5 | 5 |
| 5 | r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1 | 24 | 126 | 358 | 276 | 276 | 184 | 184 |
| 6 | rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8 | 24 | 68 | 51 | 56 | 56 | 63 | 63 |
| 7 | r4rk1/1pp1qppp/p1np1n2/2b1p1B1/2B1P3/P1NP1N2/1PP1QPPP/R4RK1 w - - 0 10 | 23 | 395 | 195 | 265 | 265 | 345 | 345 |
| 8 | r1bqkb1r/pppp1ppp/2n2n2/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 4 4 | 24 | 5 | 32 | 22 | 22 | 11 | 11 |
| 9 | 2r3k1/pp3ppp/2n1b3/3p4/3P4/2N1B3/PP3PPP/2R3K1 w - - 0 1 | 8 | 10 | -11 | -3 | -3 | 4 | 4 |
| 10 | 6k1/5ppp/8/3pP3/3P4/8/5PPP/6K1 w - - 0 1 | 0 | 127 | -46 | 43 | 43 | 95 | 95 |
| 11 | 8/4k3/8/3P4/8/8/8/4K3 w - - 0 1 | 0 | 0 | 271 | 0 | 0 | 0 | 0 |
| 12 | 8/8/4k3/8/3P4/8/8/4K3 b - - 0 1 | 0 | 0 | 22 | 0 | 0 | 0 | 0 |
| 13 | 8/P7/8/8/8/8/k6K/8 w - - 0 1 | 0 | 508 | 407 | 508 | 508 | 508 | 508 |
| 14 | 8/8/8/8/8/5k2/5p2/5K2 b - - 0 1 | 0 | 406 | 771 | 406 | 406 | 406 | 406 |
| 15 | 4k3/8/8/8/8/8/8/4K2R w K - 0 1 | 2 | 531 | 476 | 504 | 504 | 521 | 521 |
| 16 | 3qk3/8/8/8/8/8/8/3QK3 w - - 0 1 | 8 | 4 | -5 | -1 | -1 | 1 | 1 |
| 17 | 8/2P5/8/8/8/7k/8/6K1 w - - 0 1 | 0 | 436 | 220 | 436 | 436 | 436 | 436 |
| 18 | r1bqk2r/pppp1ppp/2n2n2/2B1p3/2B1P3/5N2/PPPP1PPP/RNBQK2R b KQkq - 4 4 | 24 | -770 | -172 | -381 | -381 | -620 | -620 |
| 19 | 4k3/1P6/8/8/8/8/6p1/4K3 w - - 0 1 | 0 | 38 | -103 | -29 | -29 | 12 | 12 |
| 20 | 8/8/3k4/8/8/3K4/3P4/8 b - - 0 1 | 0 | 0 | -110 | 0 | 0 | 0 | 0 |
| 21 | 5rk1/1pp1qppp/p1np1n2/2b1p1B1/2B1P3/P1NP1N2/1PP1QPPP/R4RK1 b - - 0 1 | 21 | -854 | -301 | -494 | -494 | -715 | -715 |
| 22 | 8/8/8/2k5/8/2K5/2P5/8 w - - 0 1 | 0 | 0 | 226 | 0 | 0 | 0 | 0 |
| 23 | k7/8/8/8/8/8/P7/K7 w - - 0 1 | 0 | 0 | 224 | 0 | 0 | 0 | 0 |
| 24 | 7k/8/8/8/8/8/7P/7K b - - 0 1 | 0 | 0 | 132 | 0 | 0 | 0 | 0 |

Les positions 11–14, 17, 20, 22–24 sont des KPK (3 pièces, un pion) :
l'évaluation finale y vaut l'évaluation classique des deux côtés
(priorité KPK), pendant que la sortie réseau pure continue d'être calculée
et vérifiée (colonne NN pur). Les positions 4, 10 et 15 (phase ≤ 4) exercent le
blend effectif réduit. **Total : 24/24 identiques à Pomar aux deux blends,
24/24 NN pur identiques au recalcul indépendant.**

## 5. Preuve de l'incrémental

Méthode (`nnproof`) : parcours d'arbres de coups jouer/annuler depuis six
positions (départ profondeur 4 ; Kiwipete, positions 3, 4, 5, 6 de la suite
perft, profondeur 3 — roques, promotions, prises en passant et captures
couverts par ces arbres). À **chaque nœud visité et après chaque
annulation** (y compris après un coup pseudo-légal rejeté), les 256 valeurs
des deux accumulateurs entretenus sont comparées à un recalcul complet
depuis le plateau.

Résultat : **943 155 contrôles, 466 574 coups joués, 0 écart élémentaire.**
Journal : `hidden_files/phase3/nnproof.log`.

## 6. Repli, non-régressions, et bonus : la recherche réseau identique

- **Repli sans poids** (`search3 … none …`, protocole ancre : position de
  départ + coups e2e4 e7e5, profondeur 12) : **cp 21, 183 537 nœuds, g1f3**
  — identique à Pomar v2 et à la v5 relancée dans la même session
  (183 537 nœuds, 37 018 nœuds/s contre 37 304 pour la v6 : la recherche
  classique n'a pas bougé). Évaluation classique : **24/24** (`evalsuite`).
  Chemin de fichier inexistant : message d'échec explicite et repli,
  comme Pomar.
- **Perft complet : 577 249 005 nœuds, tous contrôles OK** (259,8 s,
  2 222 137 nœuds/s — contre 2 289 298 pour la v5 en phase 2 : le crochet
  d'accumulateur, inactif sans réseau, coûte ~3 % en génération pure).
  Journal : `hidden_files/phase3/perft-full-v6.log`.
- **Bonus hors porte** : la recherche **avec** réseau actif est identique à
  Pomar v3 au nœud près (politique comprise), profondeur 12, blend 65 :
  départ **cp 29, 177 962 nœuds, d2d4** des deux côtés ; ancre après
  1.e4 e5 **cp 49, 229 300, d2d4** des deux côtés ; Kiwipete **cp −81,
  688 728, e2a6** des deux côtés ; départ blend 25 : cp 11, d2d4 des deux
  côtés. Le portage n'est donc pas seulement fidèle en évaluation : il
  l'est en recherche complète, classique (phase 2) comme hybride (phase 3).

## 7. Vitesse mesurée (même fenêtre, mesures enchaînées)

- **Évaluation** (24 positions en boucle, 48 000 évaluations) : hybride
  **80 536 éval/s** ; classique **109 839 éval/s** dans la même fenêtre —
  l'hybride coûte ~27 % de plus par évaluation, là où Pomar v3 paie un
  recalcul complet d'accumulateur à chaque appel.
- **Recherche avec réseau, profondeur 12** : Koka v6 ≈ **30 200–32 800
  nœuds/s** (départ 32 082 ; ancre 32 538 ; Kiwipete 30 249) ; Pomar v3,
  même `.snn`, même fenêtre : **158 401–164 255 nœuds/s**, soit Koka à
  **≈ 19–20 % de Pomar v3**. À comparer au classique : Koka v6 sans réseau
  37 304 nœuds/s (ancre) contre 955 921–981 481 pour Pomar v2 en phase 2.
  Lecture honnête : en Koka, le réseau ne coûte que ~11–13 % de vitesse de
  recherche (37,3k → 32,5k sur l'ancre) grâce à l'incrémental, contre ~×4
  chez Pomar (641 737 → 164 255 nœuds/s entre ses recherches classique et
  hybride sur l'ancre) ; mais l'écart de fond de la recherche Koka (~4 % de
  Pomar, connu depuis la phase 2 et assumé pour cette phase) demeure le
  facteur dominant. Aucun seuil n'était fixé ; les trois chiffres demandés
  sont là.

## 8. Limites honnêtes et frictions

- **Compilation** : deux tentatives tuées par manque de mémoire (le
  spécialiseur de Koka 3.2.9, machine partagée) avant réussite ; le passage
  de la mise à jour d'accumulateur en extern C inline et des `noinline` sur
  `add/remove-piece` ont ramené le pic dans les limites. Compilation finale
  ~7–13 minutes selon la charge. Conséquence assumée : `add/remove-piece`
  ne sont plus inlinés par Koka (gcc peut encore le faire dans le C généré) ;
  le perft s'en ressent d'environ 3 %.
- **Démarrage** : ~1,5–3 s par invocation (tables + KPK), plus la lecture
  du `.snn` (~0,1 s) quand il est chargé.
- **Non exercé** : le facteur d'échelle `dev_drawish` de `evaluate_v3`
  (inactif par défaut chez Pomar comme ici, porté derrière le même
  drapeau) ; le format `.snn` v3 (chargeur porté, seul un fichier v4
  existe ici) ; `cp_to_wdl` de Pomar v3 (cosmétique d'affichage UCI, phase
  4) ; les options UCI complètes (phase 4).
- **Piège de banc trouvé et corrigé pendant la phase** (traçabilité) : la
  première version de `evalbench3` partageait un seul contexte NN entre les
  24 positions — somme de contrôle fausse (1 140 000 au lieu de
  3 304 000) sans effet sur les autres portes ; corrigé par un contexte par
  position et re-vérifié (somme exacte 2000 × Σv3). De même, le harnais
  Python indépendant a eu son propre bug (cases vides comptées comme pions
  dans le test KPK), corrigé avant le verdict final : les écarts affichés
  pendant le chantier venaient des bancs, pas du moteur, dans les deux cas.
- **Protocole de l'ancre** : les coups du CLI se donnent en arguments
  séparés après les 6 champs du FEN (comme le banc de la phase 2) ; un FEN
  entre guillemets en un seul argument décale les indices et les coups sont
  ignorés — comportement déjà présent dans le CLI v5, inchangé.

## 9. Livrables et empreintes

- Binaire : `~/workspace/sybil-koka-v6/sybil-koka-v6`
  (md5 `dec3adec4db495a61e31f0ed0820fa05`).
- Sources : `sybil-koka-v6.kk` (md5 `c733ec00480493bbab77b1cba0aa0a66`) et
  `sybilbase-v6.kk` (md5 `a87b16ee549b3d2df46330e72d7b1557`) dans les
  fichiers de ce goal ; copies de travail dans `~/workspace/sybil-koka-v6/`.
- Journaux et harnais : `hidden_files/phase3/` (parités, preuve, perft,
  scripts de référence).
- La v5 est intacte (voir en-tête). Rien d'autre n'a été lancé : pas d'UCI
  (phase 4), pas de Polyglot (phase 5), pas de match de force.
