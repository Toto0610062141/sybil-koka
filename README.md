# SYBIL-Koka 1.0

Moteur d'échecs UCI écrit en **Koka** — portage fidèle de SYBIL-Pomar v3
(lignée SYBIL Fortran 0.6.0). « Fidèle » veut dire : à configuration égale,
il joue exactement les mêmes coups que la référence, au nœud près. Toutes
les identités ci-dessous ont été mesurées sur les binaires de cette archive.

Première version publiée de la lignée Koka (base interne : v8).

## Contenu de l'archive

| Fichier | Rôle |
|---|---|
| `sybil-koka-1.0-windows-x86-64.exe` | Windows 64 bits (pour Fritz et les interfaces UCI) |
| `sybil-koka-1.0-linux-x86-64` | Linux x86-64 |
| `sybil-koka-1.0-android-arm64-musl` | Android ARM64, **statique musl** (aucune bibliothèque requise, pas de glibc) |
| `elite-leela-v2-corrige.snn` | Poids du réseau distillé (à renseigner dans l'option `LeelaWeights`) |
| `src/*.kk` | Sources Koka du moteur (4 modules) |
| `winpoll.c` | Adaptation Windows (voir « Construction ») |
| `LICENSE` | Licence GPLv3 |

## Installation

### Fritz (Windows)
1. Décompresser l'archive dans un dossier durable.
2. Dans Fritz : *Moteur → Installer un moteur UCI*, choisir
   `sybil-koka-1.0-windows-x86-64.exe`. Le nom affiché est **SYBIL-Koka 1.0**.
3. Pour utiliser le réseau : dans les paramètres du moteur, renseigner
   `LeelaWeights` avec le chemin complet de `elite-leela-v2-corrige.snn`.
4. Pour le livre d'ouvertures : cocher `OwnBook` et renseigner `BookFile`
   avec le chemin d'un livre Polyglot `.bin` (le livre n'est pas fourni).

### Android
Le binaire est statique musl : il se copie tel quel (par exemple via une
application d'échecs qui importe un moteur externe, ou dans un terminal).
Aucune dépendance, aucune bibliothèque système requise. Nom du moteur
une fois chargé : **SYBIL-Koka 1.0**.

### Linux
`chmod +x sybil-koka-1.0-linux-x86-64` puis le déclarer comme moteur UCI
dans votre interface (ou le lancer en console pour un dialogue UCI direct).

## Options importantes

| Option | Défaut | Effet |
|---|---|---|
| `Hash` | 64 (1–8192) | Taille de la table de transposition, en Mo |
| `LeelaWeights` | *(vide)* | Chemin du `.snn`. **Vide = évaluation classique seule** (repli exact type v2). À renseigner pour activer le réseau |
| `LeelaBlend` | 65 (0–100) | Part du réseau dans l'évaluation hybride (65 = réglage de référence) |
| `OwnBook` | **false** | Livre d'ouvertures Polyglot ; désactivé par défaut |
| `BookFile` | `book.bin` | Fichier du livre (si `OwnBook` est coché) |
| `SyzygyPath` | *(vide)* | Bases de finales Syzygy (optionnel) |
| `PolicyOrdering` | true | Ordonnancement des coups par le réseau de politique |
| `Threads` | 1 | Un seul fil fait foi pour l'identité de jeu |
| `Move Overhead` | 30 ms | Marge de gestion du temps |
| `Ponder` | false | Réflexion sur le temps adverse |

## Limites connues (dites franchement)

- **Vitesse de recherche** : environ **4 % de SYBIL-Pomar v2** en évaluation
  classique (~37 000 nœuds/s contre ~950 000) et **19–20 % de SYBIL-Pomar v3**
  avec le réseau (~31 000 nœuds/s contre ~160 000). Le comptage de nœuds et
  les coups sont identiques ; il explore simplement moins loin à temps égal.
- **Démarrage lent : ~2,5 s** avant le `uciok` (construction des tables).
  Sous Fritz, prévoir ce délai à l'ouverture du moteur.
- **Défaut du livre reproduit à l'identique** : la sonde Polyglot héritée de
  Pomar trie mal ses clés et n'atteint qu'environ la moitié des positions
  d'un gros livre (mesuré : 49,7 % sur un livre de 52 029 entrées). Le
  défaut est conservé volontairement dans cette 1.0 pour rester strictement
  identique à la référence ; un correctif existe côté Pomar (v4).
- **Elo non mesuré** : aucune partie de classement n'a été jouée avec cette
  version. À profondeur égale, le jeu est celui de Pomar v3 ; à temps égal,
  la lenteur ci-dessus coûte des points. Toute estimation serait indicative
  seulement (~2 550–2 650 sur l'échelle maison, non mesuré).

## Vérifications faites sur ces binaires exacts

- Session UCI témoin identique sur les 3 plateformes (12/12 contrôles) :
  nom `SYBIL-Koka 1.0` ; position après 1.e4 e5, profondeur 12 →
  **cp 21, 183 537 nœuds, bestmove g1f3** ; recherche réseau (mélanges 65
  et 25) identique au nœud près ; coup de livre `e2e4` sur le livre témoin.
- Évaluations : 24/24 identiques à Pomar v2 en classique, et 24/24 aux deux
  mélanges réseau, sur chaque plateforme.
- Perft : suite complète **577 249 005 nœuds, écart zéro** (Linux) ;
  perft réduits exacts sur Windows et Android (départ prof. 5 = 4 865 609 ;
  Kiwipete prof. 4 = 4 085 603).
- Démarrages mesurés : Linux 2,38 s ; Windows 2,90 s (sous Wine) ;
  Android 12,0 s (sous émulation qemu — un vrai téléphone sera bien plus
  rapide ; la valeur native attendue est ~2,5 s).
- Android : ELF ARM64 statique, **aucune section dynamique** (base musl
  vérifiée — un binaire glibc statique serait tué par Android).

## Restant à valider par l'utilisateur (portes finales)

- [ ] Essai du `.exe` sous **Fritz réel** (ici : Wine seulement).
- [ ] Essai du binaire Android sur **vrai téléphone** (ici : qemu seulement).

## Construction

Compilateur Koka 3.2.9 (Koka → C, puis gcc/mingw/zig selon la cible).
Adaptations propres à la cible Windows, sans effet sur le jeu :
- `winpoll.c` : `poll`/`read` POSIX de la boucle UCI remplacés par un fil
  lecteur + tampon (les appels natifs se bloquent sur les tuyaux anonymes) ;
- horloge de recherche : `GetTickCount64` remplace un `clock_gettime` dont
  la structure supposait `long` = 64 bits (corruption de pile sous Windows).
Les sources `.kk` livrées sont la référence unique des trois binaires.

## Licence

Portage de SYBIL-Pomar — **GNU GPL v3** (voir `LICENSE`), mêmes obligations
que le dépôt sybil-pomar. Les poids `.snn` proviennent des réseaux
LeelaNets distillés du projet SYBIL.
