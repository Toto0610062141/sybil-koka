# SYBIL-Koka — Phase 4 : UCI complet

Date : 25 décembre 2026. Version produite : **sybil-koka-v7** (nouveau
dossier `~/workspace/sybil-koka-v7/` ; la v6 est préservée intacte —
empreintes revérifiées identiques avant/après : binaire
`dec3adec4db495a61e31f0ed0820fa05`, sources `c733ec00480493bbab77b1cba0aa0a66`
/ `a87b16ee549b3d2df46330e72d7b1557`). Base : v6 (réseau distillé SNN3
incrémental, phases 0–3 au même endroit).

**Verdict : porte franchie.** Les sessions UCI scriptées rejouées à
l'identique contre Pomar v3 sont **ligne pour ligne identiques** (hors
champs dépendants du temps — `nps`, `time`, `Time:`/`NPS:` du perft — et
hors les deux lignes de nom, voir §2) : ancre classique, recherche réseau
aux deux mélanges, commandes annexes, messages d'erreur. Gestion du
temps, `stop`, `ponder` conformes au comportement observable de la
référence. Robustesse : partie complète en auto-jeu vérifiée par
python-chess, session longue sans croissance mémoire, Hash extrêmes
traités (mieux que la référence sur un point, voir §6).

## 1. Inventaire de la surface UCI de référence (sources relues)

Source de vérité : `uci/uci.pmr` de Pomar **v2** (399 lignes) et **v3**
(420 lignes) — le diff des deux fichiers tient en 21 lignes : la v3
ajoute les options `LeelaWeights`, `LeelaBlend`, `PolicyOrdering`,
`UCI_ShowWDL`, la ligne « Eval v3 » de la commande `d`, et change le nom
(`SYBIL-Pomar v2` → `v3`) et la ligne de description. Tout le reste est
commun. Binaires v3 relancés en direct pour toutes les références.

**Commandes acceptées** : `uci`, `isready`, `ucinewgame`, `position`
(`startpos` | `fen …`, `moves …`), `go`, `stop`, `ponderhit`,
`setoption`, `debug` et `register` (ignorées silencieusement), plus les
commandes non standard `d` (plateau + évaluations), `perft N`,
`go perft N`, `tbprobe`, `polykey`, `quit`. Ligne vide ignorée ;
commande inconnue → `info string commande inconnue : X` **sur stderr**
(`eprintln`) ; FEN invalide → `info string FEN invalide, retour a la
position initiale` (stderr, position réinitialisée, coups non appliqués) ;
coup illégal dans `moves` → `info string coup illegal ignore : X`
(stderr, arrêt de la liste). Si l'historique dépasse `MAXHIST − 512`
(3584), la position est re-posée depuis son FEN avant le coup suivant.

**Options déclarées par `uci`** (ordre et bornes exacts) : Hash (spin,
64, 1–8192), Clear Hash (button), Ponder (check, false), OwnBook (check,
false), BookFile (string, `book.bin`), SyzygyPath (string, `<empty>`),
LeelaWeights (string, `<empty>`), LeelaBlend (spin, 65, 0–100),
PolicyOrdering (check, true), UCI_ShowWDL (check, true), Threads (spin,
1, 1–64), Move Overhead (spin, 30, 0–5000). Non déclarées mais acceptées
par `setoption` : les 21 interrupteurs `dev_*` de recherche
(`dev_aspiration`, `dev_nullmove`, `dev_rfp`, `dev_razoring`, `dev_iir`,
`dev_futility`, `dev_lmp`, `dev_lmr`, `dev_seeprune`, `dev_qsee`,
`dev_singular`, `dev_timestab`, `dev_capthist`, `dev_conthist`,
`dev_corrhist`, `dev_lmr2`, `dev_probcut`, `dev_singular2`,
`dev_threadskip`, `dev_histcopy`, `dev_rep3`), les 7 interrupteurs
`dev_*` d'évaluation (`dev_backward`, `dev_rookpass`, `dev_candidate`,
`dev_holes`, `dev_drawish`, `dev_kingact`, `dev_kpk` — défaut : seul
`dev_kpk` actif), les 15 paramètres `dev_p_*` (`rfp_margin`,
`rfp_improving`, `razor_base`, `razor_depth`, `nmp_base`, `nmp_div`,
`nmp_evaldiv`, `fut_base`, `fut_depth`, `lmp_base`, `see_depth`,
`lmr_base`, `lmr_div`, `asp_delta`, `qs_delta`), et `dev_noasm` (accepté,
sans effet). Toute autre option → `info string option inconnue : <nom>`
sur stderr. `Hash` redimensionne la TT (puissance de 2 ≤ Mo×65536
entrées, âge remis à zéro) ; `Clear Hash` = `search_clear` (historiques
+ TT) ; `Threads` est accepté sans effet (recherche mono-fil des deux
côtés) ; `SyzygyPath` : les tables ne sont **pas portées chez Pomar**
(`tb_max = 0` en dur) — message `info string aucune table Syzygy
trouvee dans : X` si le chemin est non vide ; `tbprobe` répond toujours
`TB wdl: -1`.

**`go`** : paramètres `depth`, `movetime`, `wtime`, `btime`, `winc`,
`binc`, `movestogo`, `nodes`, `mate` (→ profondeur 2×), `infinite`,
`ponder`, `perft N`. Aucun paramètre chiffré → `infinite`. Gestion du
temps de `set_limits` : movetime → dur = mou = movetime − overhead ;
horloge → dispo = temps − overhead, alloué = dispo/coups (30 par
défaut, `movestogo` plafonné à 40) + ¾ de l'incrément, dur = min(3×
alloué, dispo/3 + incr/2, dispo), mou = min(alloué, dur) ; arrêt doux à
55 % du min(mou, dur) à la fin d'une profondeur (facteur de stabilité
si `dev_timestab`), arrêt dur dans `check_stop` toutes les 2048 nœuds.
`ponder` : pas d'horloge tant que `ponderhit` n'arrive pas (l'horloge
redémarre alors) ; après la recherche, si `infinite` ou `ponder`,
attente de `stop`/`ponderhit` avant d'émettre le `bestmove`.

**Lignes `info`** : `info depth D seldepth S score cp|mate X [wdl w d l]
nodes N nps NPS hashfull H time MS pv …` — le bloc `wdl` (pour-mille,
`cp_to_wdl` de la v3) n'apparaît que si `UCI_ShowWDL` (défaut vrai) et
score non mat ; `tbhits` seulement si des tables existaient (jamais).
`bestmove X [ponder Y]` (ponder = 2ᵉ coup de la PV si elle en a un) ;
`bestmove 0000` sans aucune ligne info quand la position n'a aucun coup
légal (mat ou pat — vérifié sur la référence). Le perft divide imprime
`coup: n` par coup racine, ligne vide, `Nodes searched: T`,
`Time: S.mmm s   NPS: N`.

**Modèle d'exécution de la référence** : un fil de lecture lit stdin en
permanence, pose les drapeaux stop/ponderhit dès réception et met les
lignes en file ; le fil principal traite les commandes une à une, `go`
synchrone (un `isready` arrivé pendant la recherche est répondu après —
écart déjà documenté chez Pomar face au Fortran).

## 2. Choix du nom UCI

Règle de Thomas (19 déc. 2026) : nom distinct par version, visible sous
Fritz. La référence affiche `SYBIL-Pomar v3` (sa version). La lignée
Koka incrémente à chaque phase (v5 phase 2, v6 phase 3) : le binaire de
cette phase est donc `sybil-koka-v7` et l'UCI annonce **`id name
SYBIL-Koka v7`**, `id author SYBIL project`, et la ligne de description
de la référence avec le nom substitué. C'est la **seule différence
textuelle** des sessions comparées (2 lignes sur 30 et 58). Le nom de
release final reste à fixer en phase 6, comme demandé.

## 3. Ce qui a été construit (v7)

- **Architecture** : le code est passé en 3 modules Koka —
  `sybilengine.kk` (moteur v6 + correctifs ci-dessous), `sybiluci.kk`
  (protocole), `sybil-koka-v7.kk` (dispatch : aucun argument ou `uci` →
  UCI ; sinon les modes de banc v6, inchangés). Le découpage n'est pas
  un choix d'esthétique : le module unique dépassait la mémoire du
  spécialiseur Koka (OOM répétés à la compilation, §7) ; à module égal,
  le pic repasse sous la limite. `sybilbase.kk` est **inchangé**
  (md5 identique à la v6).
- **Lecture stdin sans fil** : Pomar utilise un fil de lecture ; ici la
  recherche sonde stdin sans bloquer (`poll`/`read` bruts en extern C
  inline, déclarations manuelles faute d'en-têtes dans le C généré)
  toutes les 2048 nœuds via `check_stop`, exactement là où Pomar lit
  ses drapeaux atomiques. Les lignes reçues sont mises dans la même
  file (tampon de 1 Mo géré en tableaux C) ; `stop`/`quit`/`ponderhit`
  y posent les mêmes drapeaux dès réception, les autres lignes sont
  traitées après la recherche — comportement observable identique,
  y compris le `ponderhit` « en avance » qui reste en file. Hors
  recherche, la boucle principale attend en sondant (sommeil 1 ms).
  Horloge de recherche en `clock_gettime` C (effet total, appelable
  depuis le cœur `</exn,div>` de la recherche, là où `now-ms` de Koka
  traîne les effets temps/ndet).
- **Recherche UCI** : `main-search` gagne, seulement en mode UCI
  (contexte présent), la ligne info au format de la référence (wdl,
  nps, hashfull, time) et l'arrêt doux sur le temps (55 %, stabilité,
  coup unique) ; `check-stop` gagne le drapeau d'arrêt externe, l'arrêt
  dur sur l'horloge et la transition `ponderhit` (redémarrage
  d'horloge). Le mode banc garde ses lignes et ses résultats à
  l'identique (vérifié : `search` CLI v7 = v6 au nœud près, même nps).
- **État de session** : un seul contexte de recherche (TT 64 Mo par
  défaut), un seul contexte NN, une seule position **réutilisée**
  (remise à zéro explicite à chaque `position`, pas de réallocation —
  pas de fuite par commande) ; `ucinewgame` = `search_clear` +
  startpos, comme la référence. `Hash` : nouvelles tables `calloc`
  (l'ancien bloc est `free()`), âge remis à zéro ; le re-zéro explicite
  est omis car `calloc` livre des zéros — état identique, voir §6.
  `LeelaWeights` réutilise le chargeur de la phase 3 (messages exacts
  de la référence, succès comme échec) et rafraîchit l'accumulateur
  sur la position courante ; `LeelaBlend` borné 0–100 ;
  `PolicyOrdering` sur le drapeau NN existant ; les `dev_*` écrivent
  dans les mêmes tableaux que le banc v6 (`apply-setting`), avec
  recalcul de la table LMR pour `dev_p_lmr_base/div`, comme Pomar.
- **Commandes annexes** : `d` reproduit le plateau de la référence à
  l'espace près, `Fen:` (générateur de FEN écrit pour la commande et
  pour la re-pose d'historique), `Key: 0x…` (clé Zobrist, hex
  minuscule sur 16 chiffres — **identique à Pomar dans les sessions**),
  les deux lignes `Eval:` ; `perft`/`go perft` au format de la
  référence ; `tbprobe` → `TB wdl: -1`.
- **Aucune sortie parasite** : stdout ne porte que le protocole (les
  diagnostics vont sur stderr, comme la référence) ; vidage
  (`fflush`) après chaque réponse et chaque ligne info.

## 4. Porte et résultats — sessions comparées

Comparaison automatique ligne à ligne (script `compare.py`,
normalisation des seuls champs `nps`/`time`/`Time:`/`NPS:`), journaux
dans `hidden_files/phase4/`.

| Session | Pomar v3 | Koka v7 | Écart |
|---|---|---|---|
| Ancre classique (uci, isready, e4 e5, `go depth 12`) | 30 lignes | 30 lignes | 2 lignes de nom, **0 autre** |
| Réseau (.snn corrigé, blend 65 puis 25, `d`) | 58 lignes | 58 lignes | 2 lignes de nom, **0 autre** |
| Divers (options, FEN invalide, coup illégal, perft 3 et 4, `go nodes 5000`, commande inconnue) | 41 lignes | 41 lignes | **`polykey` seul** (§8) |
| Positions sans coup légal (pat, mat) | `bestmove 0000` ×2 | `bestmove 0000` ×2 | 0 |

Chiffres de la porte, reprouvés **par l'UCI** :
- classique, après 1.e4 e5, profondeur 12 : **cp 21, 183 537 nœuds,
  g1f3** (bestmove `g1f3 ponder g8f6`), et les 12 lignes info sont
  identiques à Pomar champ par champ (score, wdl, nœuds, PV) ;
- réseau blend 65, même ancre : **cp 49, 229 300 nœuds, d2d4** ;
  blend 25 depuis startpos : **cp 17, 122 293 nœuds, d2d4** — identiques
  à Pomar dans la même session (l'état de session compte : ces chiffres
  sont ceux de la session rejouée, pas des lancements isolés) ;
- `go nodes 5000` : mêmes lignes info et même bestmove que Pomar ;
- perft divide par l'UCI : `go perft 4` et `perft 3` → totaux
  identiques (90 et 522 sur la position de test).

## 5. Gestion du temps (tests réactifs, les deux moteurs)

Pilote `reactive_test.py` (les commandes réagissent aux sorties ;
journaux `reactive-pomar.log` / `reactive-koka.log`) :

| Test | Pomar v3 | Koka v7 |
|---|---|---|
| `go infinite` + `stop` | bestmove 0,00 s après stop | bestmove **0,04 s** après stop |
| `go ponder` (60 s) + `ponderhit` | bestmove 1,13 s après le hit | bestmove 5,13 s après le hit |
| `go movetime 800` | 0,46 s | **0,82 s** |
| `go wtime 30000 winc 500` | 1,07 s | **1,00 s** |
| `go nodes 20000` | 0,02 s | 0,68 s (à 26k nps, cohérent) |

Le délai ponder plus long chez Koka est mécanique, pas un écart de
protocole : après `ponderhit`, l'arrêt doux n'est testé qu'en fin de
profondeur, et une profondeur Koka dure ~40× celle de Pomar (écart de
vitesse connu depuis la phase 2). Le plafond dur (6 s ici) n'a pas été
atteint. `movetime` est coupé par l'arrêt dur en cours de profondeur
(0,82 s pour 800 ms demandés, overhead de 30 ms déduit comme chez
Pomar).

## 6. Robustesse d'hôte

- **Auto-jeu complet** (`selfplay.py`, python-chess 1.11.2 comme
  contrôleur indépendant, Hash 256, `go movetime 100`) : partie 1
  menée à son terme, **110 demi-coups, résultat 0-1**, tous les coups
  vérifiés légaux ; partie 2 après `ucinewgame` : 120 demi-coups
  (plafond du test) tous légaux ; puis 5 recherches successives
  profondeur 9 sur Kiwipete dans le même processus. **RSS : 267 Mo →
  274 Mo sur toute la session** (TT de 256 Mo incluse) — pas de fuite
  qui croisse. `quit` propre, rc=0.
- **Hash extrêmes** (session `ref7`) : Hash 1 → recherche OK ; Hash
  1024 → OK ; Clear Hash → OK ; **Hash 8192 → recherche profondeur 6
  OK, processus vivant, retour à Hash 64 OK**. Point notable : sur
  cette machine de 8 Go, **Pomar v3 est tué par l'OOM killer (rc −9)
  sur le même Hash 8192** (vérifié séparément, `ref8`) — il rend ses
  8,6 Go résidents dès le `setoption`. Koka survit parce que ses
  tables `calloc` ne deviennent résidentes qu'au fil des accès ; l'état
  logique est le même. À Hash réellement utilisé au-delà de la RAM,
  les deux moteurs resteraient à la merci de la machine ; la borne
  déclarée (8192) est honorée en acceptation et en service léger.
- **Options et erreurs** : OwnBook/BookFile (messages exacts, comptage
  d'entrées réel : fichier de 1600 octets → « 100 entrees » ; fichier
  absent → « introuvable ou invalide »), `LeelaWeights` sur chemin
  inexistant → message d'échec exact et repli classique fonctionnel,
  Threads et Move Overhead acceptés. Voir §8 pour la sonde du livre.

## 7. Non-régressions et mesures

- Évaluation classique : **24/24** (`evalsuite`). Évaluation réseau :
  **24/24 aux blends 65 et 25** (`evalsuite3`, comparée aux tables
  vérifiées de la phase 3).
- **Perft complet par les modes de banc : 577 249 005 nœuds, tous les
  tests réussis, écart zéro** (448 s, 1 288 522 nœuds/s sous la charge
  partagée du moment — la même machine donnait 2,22 M nœuds/s à la v6
  en phase 3 et 26k nps de recherche aux deux binaires v6/v7 ce même
  jour : l'écart est celui de la machine, pas du code ; le banc
  `search` v7 = v6 à nœuds et nps égaux à 0,1 % près).
- Modes de banc v6 tous présents et inchangés (`perft-suite`, `perft`,
  `bench`, `evalfen`, `evalsuite(s)`, `search`, `search3`, `nneval`,
  `nnproof`, `evalbench(3)`).
- **Démarrage** : temps jusqu'à `uciok`, 5 lancements — Pomar
  **0,30 s** de moyenne ; Koka v7 **2,49 s** (2,37–2,57), construction
  des tables et de la base KPK avant l'ouverture de la boucle (hérité
  des phases précédentes, ~1,5–1,9 s annoncés ; mesuré ici à 2,5 s
  sous charge partagée). `isready` est ensuite répondu immédiatement
  (même horodatage que `uciok` dans les sessions). **Effet concret :
  une interface qui impose un délai de chargement inférieur à ~3 s
  déclarerait le moteur en échec** ; les délais usuels (plusieurs
  secondes) passent, mais c'est le point de friction n° 1 à garder en
  tête pour la phase 6 (Fritz réel).
- Compilation : ~3–9 minutes selon la charge, avec les recettes des
  phases précédentes (`noinline` systématique sur la section UCI,
  accumulateur en extern C) **plus le découpage en modules** du §3 —
  sans lui, le spécialiseur dépassait la mémoire partagée à chaque
  tentative (4 OOM documentés pendant le chantier). Le cache `.kki`
  de `sybilbase` de la v6 a été réutilisé (source inchangée).

## 8. Différences assumées face à la référence (toutes listées)

1. **Nom UCI** : `SYBIL-Koka v7` au lieu de `SYBIL-Pomar v3` (voulu,
   §2) — 2 lignes par session.
2. **`polykey`** : non implémenté (répond « commande inconnue » sur
   stderr). La clé Polyglot relève du livre/Polyglot, **phase 5** par
   le périmètre fixé ; la commande `d` affiche en revanche la clé
   Zobrist, identique à la référence.
3. **Livre (OwnBook/BookFile)** : options déclarées et acceptées,
   chargement réel (validation taille %16 comme Pomar, comptage
   d'entrées, messages exacts), mais **pas de sonde de coup** — un
   `go` avec OwnBook actif part en recherche au lieu de répondre le
   coup du livre. C'est le périmètre « pas de livre en phase 4 » ;
   la sonde Polyglot arrive en phase 5 avec `polykey`.
4. **Syzygy** : parité stricte avec la référence — accepté, signalé,
   jamais de table (`tb_max = 0` des deux côtés, `tbprobe` → −1).
5. **Threads** : accepté sans effet des deux côtés (Pomar cherche
   aussi sur un seul fil).
6. **Champs temps des lignes info et du perft** (`nps`, `time`,
   `Time:`/`NPS:`) : formules portées, valeurs par nature différentes
   d'une exécution à l'autre ; la résolution d'horloge du perft est
   la milliseconde chez Koka (Pomar descend sous la ms), donc son
   `NPS:` diverge davantage sur les perfts très courts.
7. **Démarrage ~2,5 s** contre 0,3 s (§7) : pas un écart de protocole,
   mais un effet hôte réel, dit ici plutôt que découvert sous Fritz.

## 9. Limites honnêtes

- **Non exercé** : Fritz réel, vrai téléphone, binaires Windows/Android
  — portes de la phase 6, comme prévu. Le comportement « interface
  graphique » est prouvé par sessions scriptées et auto-jeu, pas par
  une GUI réelle.
- Le `go` pendant une recherche déjà en cours n'existe pas (boucle
  synchrone, comme la référence) ; un `isready` pendant la recherche
  est répondu après, comme chez Pomar.
- Une session infinie à Hash 8192 sur machine 8 Go finirait par rendre
  la TT résidente au fil des accès ; non testé au-delà d'une recherche
  profondeur 6 (§6).
- Le chargeur `.snn` alloue un tampon de lecture non libéré (~3 Mo par
  chargement) : négligeable aux fréquences réelles (un chargement par
  partie), dit pour exhaustivité.
- Vitesse de recherche : inchangée (~26k nps mesurés ce jour sur
  l'ancre, machine partagée), soit l'écart de fond connu depuis la
  phase 2 ; la phase 4 n'avait pas d'objectif de vitesse.

## 10. Livrables et empreintes

- Binaire : `~/workspace/sybil-koka-v7/sybil-koka-v7`
  (md5 `9897232692d3e75fb957aeef6945231e`, 77 Mo, Linux x86-64).
- Sources dans les fichiers de ce goal : `sybil-koka-v7.kk` (dispatch
  et bancs, md5 `4f2e4888223ae52f9ff25a7b806f3f22`), `sybilengine.kk`
  (moteur, `1656ea616e59f4cc96439bce004988c2`), `sybiluci.kk`
  (protocole, `60f11b47ea89b13995b22c72cc3ff1fc`), `sybilbase-v7.kk`
  (= `sybilbase.kk` de la v6, inchangé, `a87b16ee549b3d2df46330e72d7b1557`).
  Copies de travail dans `~/workspace/sybil-koka-v7/`.
- Journaux et harnais : `hidden_files/phase4/` (sessions de référence
  et Koka, comparateur, tests réactifs, auto-jeu, scripts de session).
- La v6 est intacte (voir en-tête). Rien d'autre n'a été lancé : pas
  de Polyglot ni de sonde de livre (phase 5), pas de binaires
  Windows/Android ni de publication (phase 6), pas de match de force.
