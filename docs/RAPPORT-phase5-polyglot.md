# SYBIL-Koka — Phase 5 : Polyglot et livre d'ouvertures (v8)

Date : 25 décembre 2026. Version livrée : **SYBIL-Koka v8** (nom UCI « SYBIL-Koka v8 »).
Base : v7 préservée intacte (empreintes revérifiées après travaux, §7).
Référence : SYBIL-Pomar v3 (binaire relancé en direct pour chaque épreuve).

## 1. Inventaire du comportement livre de Pomar (sources relues + binaire vivant)

Sources : `src/uci/book.pmr`, `src/uci/uci.pmr`, `src/chess/pgkey.pmr` et
`src/chess/data.pmr` de SYBIL-Pomar v3 (identiques en v2 pour `book.pmr` et
`pgkey.pmr`, diff vérifié).

- **Clé Polyglot** : constantes `PG_RANDOM` (781 valeurs) standard. Pièce :
  `kind = 2*(pc mod 6) + (pc<6 ? 1 : 0)`, index `64*kind + case`. Roques :
  indices 768–771 (K, Q, k, q). Prise en passant : indice 772+colonne,
  **seulement si le drapeau ep est posé**, et Pomar ne pose ep que si un pion
  peut réellement capturer. Trait blanc : indice 780.
- **Format d'entrée** : 16 octets gros-boutistes — clé (8), coup (2),
  poids (2), learn (4, ignoré). Fichier valide si taille ≥ 16 et multiple
  de 16.
- **Chargement** : déclenché par `BookFile` si OwnBook est actif, ou par
  `OwnBook true` si pas encore chargé. Messages exacts, sur **stdout** :
  `info string livre charge : <fichier> (<N> entrees)` /
  `info string livre introuvable ou invalide : <fichier>`.
- **Sonde** : recherche binaire (borne inférieure) sur les clés, balayage
  des entrées de même clé ; candidats = poids > 0 et coup légal (max 64) ;
  **sélection = tirage pondéré** par un xorshift64 maison (décalages
  13/7/17), graine initiale **2463534242**, état avancé **une seule fois par
  sonde fructueuse** (jamais si 0 candidat) ; `pick = rng mod total`,
  parcours cumulatif des poids.
- **Décodage du coup** : from=(pm>>6)&63, to=pm&63, promo=(pm>>12)&7
  (1–4 = n, b, r, q) ; roque codé « le roi prend sa tour » (e1→h1 donne g1,
  e1→a1 donne c1, idem e8) ; légalité tranchée par génération + do/unmake
  (`parse_move`).
- **Conditions d'usage** (dans `cmd_go`) : OwnBook actif + livre chargé +
  ni `infinite` ni `ponder`. Un `go` sans aucune limite pose le drapeau
  infini **avant** le test → pas de coup de livre sur `go` nu. Réponse :
  `info string livre : N coup(s) connu(s)` puis `bestmove X`.
- **Commande `polykey`** : `Polyglot key: 0x...` au format de `Hex.from`
  de Pomar, qui **supprime les zéros de tête** (une clé 0x0e2a… s'affiche
  `0xe2a…`). La commande `d`, elle, affiche la clé Zobrist au format paddé.

## 2. Porte (écrite avant de coder)

Clés identiques à Pomar v3 sur ≥ 24 positions d'évaluation + lignes
d'ouverture variées, roques et ep possibles/impossibles, écart zéro, et clé
initiale = valeur publique du standard. Chargement : messages et comptages
identiques sur les livres réels ; absent/invalide → même message, repli
propre. Coups de livre : même règle de sélection que Pomar, prouvée coup
pour coup si elle est déterministe à graine égale. Sortie de livre et
OwnBook désactivé = identité v7. Partie témoin vérifiée par un lecteur
indépendant. Non-régressions : sessions UCI phase 4, évaluations 24/24,
perft complet 577 249 005 écart zéro.

## 3. Résultats — clés Polyglot

**51/51 identiques à Pomar v3, écart zéro** (harnais `keys_test.py`) :
24 FEN d'évaluation + 12 FEN roques/ep + 15 lignes d'ouverture.
Repères : position initiale `0x463b96181691fc9c` (= valeur publique du
standard Polyglot, confirmée par python-chess 1.11.2) ; après 1.e4
`0x823c9b50fd114196`. Les 4 seuls « écarts » du contrôle python-chess sont
son format paddé à 16 chiffres contre le format sans zéros de tête de
Pomar — valeurs identiques, Pomar fait foi et son format est reproduit.

## 4. Résultats — chargement et coups de livre

Livres réels utilisés : `SYBIL_MASTER_book.bin` (52 029 entrées,
832 464 octets) et `SYBIL_FUSION.bin` (117 976 entrées, 83 245 positions).

- Chargement : messages et comptages identiques sur les deux livres.
  Fichier absent, fichier de 17 octets, de 8 octets, vide → même message
  `livre introuvable ou invalide`, repli propre sur la recherche, aucun
  plantage (5 scénarios comparés ligne à ligne, tous identiques).
- **Preuve de la règle de sélection** : la graine et l'algorithme xorshift
  étant reproduits à l'identique, les séquences de tirages sont
  déterministes et comparées coup pour coup, processus frais des deux
  côtés (`book_seq_test.py`) :
  - MASTER, position initiale ×60 sondes : **121/121 lignes identiques**
    (premiers tirages : e2e4, c2c4, e2e4, … des deux côtés) ;
  - MASTER, positions variées (après e4 e5 : 8 candidats, etc.) :
    **34/34 lignes identiques** ;
  - FUSION, position initiale ×20 : **21/21 lignes identiques**.
- Sortie de livre : position hors livre → recherche normale identique ;
  OwnBook faux ou jamais activé → aucun coup de livre ; `BookFile` posé
  après `OwnBook` → chargement au `go`, identique ; `go` nu + `stop` →
  aucun coup de livre des deux côtés, `bestmove e2e4` des deux côtés.
- **Partie témoin** (auto-jeu UCI, coups revérifiés dans le fichier par
  python-chess) : depuis la position initiale, **e2e4 servi par le livre**
  (19 candidats, poids 65535, vérifié dans le fichier) puis sortie de
  livre au trait noir ; depuis 1.e4 e5, **d1h5 servi par le livre**
  (8 candidats, vérifié) puis sortie. Compteur publié : 1 coup de livre
  consécutif dans chaque auto-jeu — c'est la couverture réellement
  atteignable par la sonde de la référence (voir §5). Un balayage
  indépendant (python-chess) montre que les fichiers contiennent des
  lignes couvertes jusqu'à 10 demi-coups ; la sonde n'en atteint qu'une
  partie, à l'identique des deux côtés.

## 5. Défaut de la référence découvert et reproduit : `key_lt`

En cours d'épreuve, Pomar ne trouvait **aucun** coup dans SYBIL_FUSION à
la position initiale, alors que le fichier est trié et contient 19 entrées
pour cette position (vérifié par lecteur indépendant). Investigation :

- `key_lt(a, b)` de `book.pmr` bascule le bit de poids fort puis compare :
  le source suppose une comparaison **signée** après bascule (le tour
  classique), mais le binaire Pomar compare en **non signé** après
  bascule — ce qui n'est pas l'ordre des clés mais un ordre « pivoté »
  (les clés ≥ 2⁶³ passent avant les autres).
- Preuve par simulation : un simulateur de la recherche binaire avec la
  sémantique « bascule + non signé » reproduit **tous** les comportements
  observés du binaire (8 cas : MASTER OK, MASTER +100 entrées à clé
  maximale OK, +200 et +500 en échec, livre synthétique à clés hautes en
  échec, clés juste au-dessus de la cible OK, FUSION complet en échec,
  préfixes de FUSION à 60 000 / 100 000 / 110 000 / 117 673 entrées OK,
  échec à 117 674). La sémantique signée du source trouverait tout.
- Impact chiffré : positions du livre **atteignables** par la sonde de
  Pomar = **19 365 / 38 973 (49,7 %)** pour MASTER et
  **41 727 / 83 245 (50,1 %)** pour FUSION. Exemple : après 1.e4, MASTER
  contient 17 entrées (python-chess) ; la sonde n'en trouve aucune.
- **Décision (discipline des phases : identité à la référence, comme
  `tdiv` en phase 2)** : la v8 reproduit la sémantique observée du
  binaire, donc l'identité tient sur tous les livres, y compris les cas
  pièges ci-dessus — vérifié : MASTER+100, MASTER+500, FUSION complet et
  ses préfixes donnent des sorties **identiques** entre v8 et Pomar v3.
- Correctif Pomar possible (une ligne dans `book.pmr` : comparer les
  valeurs basculées en signé, ou comparer les clés brutes en non signé)
  → rendrait ~100 % des positions atteignables. **À la main de Thomas** :
  hors périmètre de cette phase, rien n'a été touché côté Pomar.

## 6. Non-régressions

- Sessions UCI phase 4 contre Pomar v3 (`regress.py`) : ancre classique
  profondeur 12 : **30/30 lignes identiques** ; réseau blend 65 : 31/31 ;
  blend 25 : 31/31 ; session diverse (perft divide, `d`, erreurs) :
  61/62, la seule ligne différente étant un temps mur (`Time:/NPS:` du
  perft, 0,004 s contre 0,001 s — bruit de mesure, nombres de nœuds
  identiques).
- Évaluations : `evalsuite` **24/24 identiques à Pomar v2** ;
  `evalsuite3` : hce = référence v3 sur **24/24** (deux mélanges revérifiés
  par les sessions UCI ci-dessus).
- Perft : suite limitée (≤ 6 M nœuds/position) : 15 726 745 nœuds,
  **tous tests réussis** ; suite complète : **577 249 005 nœuds, écart
  zéro** (voir journal `perft-v8-full.log`).

## 7. Construction, pièges rencontrés, empreintes

- Tout le code de la phase vit dans `sybiluci.kk` (chargement, sonde,
  `polykey`, consultation dans `cmd_go`) ; `sybilbase.kk` et
  `sybilengine.kk` sont **octet pour octet identiques à la v7**. Les
  constantes Polyglot sont embarquées en une chaîne hexadécimale unique
  analysée au démarrage (table dans un slot du contexte UCI) : les
  tentatives de les mettre en tableaux de source dans la base faisaient
  exploser la mémoire du compilateur Koka (OOM à ~5,5 Go).
- Piège Koka n° 1 (vérifié par mini-programme) : un littéral hexadécimal
  ≥ 2⁶³ est **saturé à int64-max** (`0x8000000000000000.int64` vaut
  9223372036854775807). Les grandes constantes s'écrivent en décimal
  négatif, comme le splitmix de la base. C'est la cause d'un premier
  échec de la sonde, corrigé.
- Piège Koka n° 2 : les `var` doivent être déclarés en tête de fonction ;
  un `var` déclaré dans un bloc `if` contenant une boucle fait échouer
  le typage (« abstract type(s) escape(s) into the context »).
- Au rechargement d'un livre, les anciens tableaux ne sont pas libérés
  (Pomar ne libère pas non plus — son arène) : fuite bornée à la taille
  du livre, seulement sur rechargement explicite.
- Empreintes v7 revérifiées **inchangées** après travaux : binaire
  `9897232692d3e75fb957aeef6945231e`, `sybil-koka-v7.kk`
  `4f2e4888223ae52f9ff25a7b806f3f22`, `sybilbase-v7.kk`
  `a87b16ee549b3d2df46330e72d7b1557`, `sybilengine.kk`
  `1656ea616e59f4cc96439bce004988c2`, `sybiluci.kk` (v7)
  `60f11b47ea89b13995b22c72cc3ff1fc`.
- v8 : binaire `9f12d3af3c6cc8ba4336fa6925dc501c`, sources
  `sybil-koka-v8.kk`, `sybiluci-v8.kk`, `sybilbase-v8.kk` (= v7) rangées
  dans les fichiers du goal ; projet complet dans
  `~/workspace/sybil-koka-v8/`.

## 8. Limites honnêtes

- L'identité au livre est une identité **au binaire Pomar v3**, défaut
  `key_lt` inclus (§5) : sur les positions que sa sonde ne peut pas
  atteindre, la v8 cherche, exactement comme lui. Si Thomas fait corriger
  Pomar, la v8 devra suivre (un seul comparateur à changer, `pg-key-lt`).
- Pas de création/fusion de livres, pas de Syzygy, pas de binaires
  Windows/Android, pas de mesure d'Elo : hors périmètre (phase 6 et
  décisions séparées).
- Vitesse : inchangée par construction (mêmes modules de recherche) ;
  le démarrage reste celui de la v7 (~2,5 s, chargement des constantes
  Polyglot inclus, non remesuré isolément).

**Porte phase 5 : franchie** — clés 51/51, chargements et messages
identiques, séquences de coups de livre identiques coup pour coup sur les
deux livres réels et sur les cas pièges, partie témoin vérifiée,
non-régressions vertes, perft complet à écart zéro.
