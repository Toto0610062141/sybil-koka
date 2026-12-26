# SYBIL-Koka — Rapport phase 6 : finalisation « SYBIL-Koka 1.0 »

Date : 25–26 décembre 2026. Périmètre : nom de sortie, trois binaires,
épreuves par plateforme, paquet livrable. **Aucune publication GitHub**
(livraison locale seulement, sur le mot explicite de Thomas).

## 1. Livrables

Nom de sortie : **SYBIL-Koka 1.0** (nom UCI + noms de fichiers ; base
interne v8 identifiable). Archive :
`~/workspace/your_files/SYBIL-Koka-1.0.zip` — 71 989 585 octets,
md5 `3ff5449232ccee6e0c8d860cb45c6a50`, 11 fichiers.

| Binaire | Taille | md5 |
|---|---|---|
| `sybil-koka-1.0-linux-x86-64` | 83 852 736 | `127f63bcd8dcdc57ed0134b88e2ab301` |
| `sybil-koka-1.0-windows-x86-64.exe` | 87 572 334 | `24d693c2f72235e6c581273ab7f1e9dc` |
| `sybil-koka-1.0-android-arm64-musl` | 91 679 128 | `2851e7168dbdba6263851b82599eca9e` |

Poids réseau inclus : `elite-leela-v2-corrige.snn`, 295 704 octets,
md5 `3372a67a97eff654f7542e4034fd26fd` (inchangé depuis la phase 3).

Contenu complet du zip : les 3 binaires, `src/` (4 sources Koka :
`sybil-koka.kk`, `sybilbase.kk`, `sybilengine.kk`, `sybiluci.kk`),
le `.snn`, `winpoll.c` (adaptation Windows), `README.md`, `LICENSE`
(GPLv3 — portage de SYBIL-Pomar, mêmes obligations que le dépôt
sybil-pomar). Test de fumée depuis une extraction fraîche du zip :
binaire Linux revérifié (md5 conforme) et session témoin **ALL_OK**.

## 2. Construction

La reconstruction Koka complète a été **tuée par OOM** (exit 137 après
16 min, machine partagée à 8 Go) ; conformément à la consigne, la voie
retenue après échec n'est pas un abandon : la 1.0 est dérivée du **C
généré de la v8** (Koka 3.2.9, arbre `gcc-drelease-583ac9`), recette gcc
exacte du compilateur capturée par sonde `-v3`, puis compilations
croisées du même C. Les sources `.kk` livrées portent le même changement
de nom (un futur build Koka complet le reproduit).

Correctifs appliqués au C généré :
- **Nom** (toutes plateformes) : littéraux « SYBIL-Koka v8 » →
  « SYBIL-Koka 1.0 » dans `sybiluci.c` (nom UCI + info string) et le
  module principal, **longueurs des littéraux Koka corrigées**
  (21→22, 114→115, 253→254) — sans cela le nom sortait tronqué,
  attrapé par le harnais témoin.
- **Windows seulement** :
  - `winpoll.c` : les `poll`/`read` POSIX de la boucle UCI sont
    remplacés par un **fil lecteur + tampon** (détail §4) ;
  - horloge : `clock_gettime` de l'inline d'origine suppose
    `long` = 64 bits ; sous Windows LLP64 il écrivait 16 octets dans
    une structure de 8 → **corruption de pile à chaque appel**, crash
    de la recherche sous Wine (page fault). Remplacé par
    `GetTickCount64` (ms monotone, sémantique identique) dans le seul
    arbre Windows. L'identité de recherche à profondeur fixe est
    inchangée (vérifiée au nœud près) ;
  - liaison **statique** (sinon dépendance à `libwinpthread-1.dll`,
    absent chez l'utilisateur) ; dépendances restantes : DLL système
    uniquement (KERNEL32, msvcrt, ADVAPI32, SHELL32) ;
  - en-têtes : shim `Windows.h`/`Psapi.h` → minuscules mingw.
- **Android** : `zig cc -target aarch64-linux-musl -static`. ELF ARM64
  statique vérifié : **aucune section dynamique, aucun INTERP** —
  base musl, jamais glibc (règle dure de la maison).

## 3. Épreuves par plateforme (binaires exacts livrés)

Harnais : `~/workspace/sybil-koka-1.0/tests/uci_witness.py` — 3 sessions
en processus neufs, 12 contrôles (nom, poignées de main, ancre classique,
réseau mélanges 65 et 25, coup de livre). Journaux dans
`~/workspace/sybil-koka-1.0/tests/` (`<plateforme>.log/.json`).

| Contrôle | Linux | Windows (Wine) | Android (qemu) |
|---|---|---|---|
| Témoin UCI 12/12 | **ALL_OK** | **ALL_OK** | **ALL_OK** |
| Ancre classique p12 | cp 21 / 183 537 / g1f3 | idem | idem |
| Réseau mélange 65 | cp 49 / 229 300 / d2d4 | idem | idem |
| Réseau mélange 25 | cp 17 / 122 293 / d2d4 | idem | idem |
| Livre (MASTER, 52 029 entrées) | bestmove e2e4 | idem | idem |
| Éval classique 24 pos. | 24/24 = Pomar v2 | 24/24, lignes identiques | 24/24, lignes identiques |
| Éval réseau 24 pos. ×2 mélanges | référence | identiques à Linux | identiques à Linux |
| Perft | **complet : 577 249 005, écart zéro** (574 s, machine chargée) | réduit exact : dép. 5 = 4 865 609 ; Kiwipete 4 = 4 085 603 | réduit exact : mêmes totaux |
| Codes de sortie | 0 / 0 / 0 | 0 / 0 / 0 | 0 / 0 / 0 |
| Démarrage spawn→uciok | **2,38 s** | **2,90 s** (sous Wine) | **12,01 s** (sous qemu ; ~2,5 s attendus en natif) |

Note de méthode (phase 4 confirmée) : la recherche réseau témoin exige
un **processus neuf** — après une recherche classique dans le même
processus, la persistance TT/historiques change les comptes de nœuds
(308 602 observés contre 229 300) ; comportement normal du moteur,
pas un écart.

## 4. Incident Windows : la boucle UCI sur tuyau anonyme

Trois pièges enchaînés, chacun prouvé par un programme témoin minimal
avant correctif :
1. `PeekNamedPipe` : non supporté sous Wine (erreur 50) sur le handle
   stdin, et **bloquant** après vidange du tuyau (trace WINEDEBUG :
   le 5ᵉ `NtFsControlFile` FSCTL_PIPE_PEEK ne revenait jamais).
2. `WaitForSingleObject` seul : peut rester **signale à tort** tuyau
   vide, et le `read` CRT est bloquant → le moteur se garait dans
   `read()` en attente d'un octet de plus ; les commandes n'étaient
   traitées qu'à la fermeture du tuyau (EOF).
3. Correctif final : fil lecteur bloqué sur `ReadFile` + tampon ;
   `poll` et `read` ne consultent que le tampon. Vérifié en mode
   interactif (tuyau ouvert) : bannière, `readyok`, recherches,
   `quit` propre — puis témoin complet ALL_OK.

## 5. Préservation de la v8

Empreintes avant/après **identiques** (rien touché) : binaire
`9f12d3af3c6cc8ba4336fa6925dc501c` ; `sybil-koka-v8.kk` `ba958ce1…` ;
`sybilbase.kk` `a87b16ee…` ; `sybilengine.kk` `1656ea61…` ;
`sybiluci.kk` `e60d2f2a…`.

## 6. Limites (reprises dans le README du paquet)

- Recherche ~**4 %** de Pomar v2 en classique, ~**19–20 %** de Pomar v3
  en réseau (identité de jeu, pas de vitesse).
- Démarrage ~**2,5 s** (friction n° 1 pour Fritz) — mesuré, documenté,
  sémantique inchangée.
- Défaut du livre Pomar **reproduit à l'identique** (sonde ~49,7 % des
  positions de MASTER) ; correctif = chantier Pomar v4, séparé.
- **Elo non mesuré** : aucune partie jouée ; l'estimation ~2 550–2 650
  (échelle maison) reste étiquetée estimation.
- Interruption d'environnement pendant la phase : redémarrage de la VM
  (wine/mingw/qemu système perdus, puis restaurés par la plateforme ;
  qemu-aarch64-static pris dans `~/workspace/tools/`). Aucun livrable
  perdu ; seuls les journaux des premiers essais Windows l'ont été.

## 7. Portes finales restantes (chez Thomas, NON acquises)

- **Essai du .exe sous Fritz réel** (ici : Wine seulement).
- **Essai du binaire Android sur vrai téléphone** (ici : qemu seulement).

Aucune publication GitHub faite ni préparée : la mise en ligne attendra
le mot explicite de Thomas.
