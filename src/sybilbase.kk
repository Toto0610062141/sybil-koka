// SYBIL-Koka v6 — phase 3 : reseau distille SNN3 incremental.
// Base v5 (recherche) + contexte NN (slot cx 45) : accumulateur entretenu
// par add-piece/remove-piece, evaluate-v3, politique. Voir fin de fichier.
// v4 = evaluation classique (24/24) ; v5 ajoute : cles Zobrist fidele a
// Pomar (splitmix64 graine 20261203), coup nul, repetitions, SEE,
// generation tactique, et la recherche complete de Pomar v2 (negamax PVS,
// approfondissement iteratif + aspiration, quiescence, TT 64 Mo, RFP,
// razoring, NMP, IIR, futility, LMP, SEE pruning, LMR, extension
// singuliere, killers/contre-coup/historique). Voir fin de fichier.
// Base : prototype v1 exact (perft 577 249 005, ecart zero), conserve intact
// dans ~/workspace/sybil-koka/. Cette version ne change QUE la mecanique :
//  - boucles chaudes entierement en int64 natif (le `int` de Koka est en
//    precision arbitraire : chaque operation alloue/compte des references) ;
//  - decodage des coups par masques/decalages au lieu de divisions/modulos ;
//  - droits de roque par AND int64 direct (fini les iand4/ior4/bit-is en
//    arithmetique `int`) ;
//  - index d'attaques magiques en int64 de bout en bout (plus de conversion
//    int a chaque attaque) ;
//  - bit(sq) par table precalculee (plus de shl + conversion par appel).
// Logique de generation/jouer/annuler strictement identique a la v1.

import std/num/int64
import std/num/float64
import std/time/chrono
import std/time/instant
import std/time/duration
import std/os/env

pub extern ca-alloc64( n : int64 ) : int64
  c inline "((int64_t)(uintptr_t)calloc((size_t)(#1), sizeof(int64_t)))"

pub extern ca-get64( p : int64, i : int64 ) : int64
  c inline "(((const int64_t*)(uintptr_t)(#1))[(#2)])"

pub extern ca-set64( p : int64, i : int64, x : int64 ) : ()
  c inline "(((int64_t*)(uintptr_t)(#1))[(#2)] = (#3), kk_Unit)"

// Division tronquee (vers zero, semantique C/Pomar) : le `/` de
// std/num/int64 en Koka 3.2.9 est une division plancher (floor), qui
// differe de 1 des que le dividende est negatif et non divisible.
// A utiliser partout ou Pomar divise une valeur pouvant etre negative
// (taper d'eval, historiques, fenetre d'aspiration...). Diviseur > 0.
pub fun tdiv( a : int64, b : int64 ) : int64
  if a >= 0.int64 then a / b
  else 0.int64 - ((0.int64 - a) / b)

// acces froids (int) — FEN, construction des tables, controles : hors boucles.
pub fun gb(arr : int64, i : int) : int64
  ca-get64(arr, int64(i))

pub fun sb(arr : int64, i : int, x : int64) : ()
  ca-set64(arr, int64(i), x)

pub fun gi(arr : int64, i : int) : int
  int(ca-get64(arr, int64(i)))

pub fun si(arr : int64, i : int, x : int) : ()
  ca-set64(arr, int64(i), int64(x))

// ---- constantes ----------------------------------------------------
// pieces : couleur*6 + type ; types 0=pion 1=cavalier 2=fou 3=tour
// 4=dame 5=roi ; vide = 12. Cases : a1=0 .. h8=63.
// drapeaux : 0 calme, 1 double, 2 petit roque, 3 grand roque,
// 4 capture, 5 en passant, 8..11 promotion, 12..15 promotion+capture.
// droits de roque : 1=K 2=Q 4=k 8=q.
// meta : 0 trait, 1 roques, 2 ep (-1), 3 demi-coups, 4 coup, 5 hist.

pub struct tables
  knight : int64
  kinga  : int64
  pawn   : int64
  rmask  : int64
  rmagic : int64
  rshift : int64
  rtable : int64
  bmask  : int64
  bmagic : int64
  bshift : int64
  btable : int64
  cmask  : int64
  bitb   : int64
  pmg    : int64
  peg    : int64
  pstmg  : int64
  psteg  : int64
  filebb : int64
  adjf   : int64
  pmask  : int64
  ffile  : int64
  ospan  : int64
  kdist  : int64
  kpk    : int64
  light  : int64
  eflags : int64
  phinc  : int64
  zp     : int64
  zc     : int64
  ze     : int64
  zs     : int64
  sm     : int64

pub struct state
  pieces  : int64   // 0..11 pieces, 12 occ blancs, 13 occ noirs, 14 occ tout
  board   : int64   // 64 cases -> piece ou 12
  meta    : int64
  umove   : int64
  ucap    : int64
  ucastle : int64
  uep     : int64
  uhalf   : int64
  ukey    : int64
  mstack  : int64   // coups par ply : ply*256 + i
  bitb    : int64

pub fun nth64(xs : list<int64>, i : int) : int64
  match xs
    Nil -> 0.int64
    Cons(x, rest) -> if i == 0 then x else nth64(rest, i - 1)

pub fun nth-str(xs : list<string>, i : int) : string
  match xs
    Nil -> ""
    Cons(x, rest) -> if i == 0 then x else nth-str(rest, i - 1)

pub fun has-arg(args : list<string>, w : string) : bool
  match args
    Nil -> False
    Cons(x, rest) -> if x == w then True else has-arg(rest, w)

pub fun str-int0(cs : list<char>, acc : int) : int
  match cs
    Nil -> acc
    Cons(c, rest) ->
      if c >= '0' && c <= '9' then str-int0(rest, acc * 10 + (c.int - '0'.int))
      else acc

pub fun str-int(s : string) : int
  str-int0(s.list, 0)

pub fun join-from(args : list<string>, i : int, acc : string) : string
  match args
    Nil -> acc
    Cons(x, rest) ->
      if i > 0 then join-from(rest, i - 1, acc)
      else join-from(rest, 0, if acc == "" then x else acc ++ " " ++ x)

// ---- attaques de base (construction des tables, froid) ---------------

pub fun set-if(bb : int64, f : int, r : int) : int64
  if f >= 0 && f <= 7 && r >= 0 && r <= 7 then bb.or((1.int64).shl(r * 8 + f)) else bb

pub fun kdf(k : int) : int
  match k
    0 -> 1
    1 -> 2
    2 -> 2
    3 -> 1
    4 -> -1
    5 -> -2
    6 -> -2
    _ -> -1

pub fun kdr(k : int) : int
  match k
    0 -> 2
    1 -> 1
    2 -> -1
    3 -> -2
    4 -> -2
    5 -> -1
    6 -> 1
    _ -> 2

pub fun gdf(k : int) : int
  match k
    0 -> 1
    1 -> 1
    2 -> 1
    3 -> 0
    4 -> -1
    5 -> -1
    6 -> -1
    _ -> 0

pub fun gdr(k : int) : int
  match k
    0 -> 1
    1 -> 0
    2 -> -1
    3 -> -1
    4 -> -1
    5 -> 0
    6 -> 1
    _ -> 1

pub fun ray-att(sq : int, occ : int64, df : int, dr : int) : div int64
  var a := 0.int64
  var f := (sq % 8) + df
  var r := (sq / 8) + dr
  var go := True
  while{ go }
    if f < 0 || f > 7 || r < 0 || r > 7 then go := False
    if go then
      val s2 = r * 8 + f
      a := a.or((1.int64).shl(s2))
      if occ.and((1.int64).shl(s2)) != 0.int64 then go := False
      if occ.and((1.int64).shl(s2)) == 0.int64 then f := f + df
      if occ.and((1.int64).shl(s2)) == 0.int64 then r := r + dr
  a

pub fun ray-msk(sq : int, df : int, dr : int) : div int64
  var a := 0.int64
  var f := (sq % 8) + df
  var r := (sq / 8) + dr
  var go := True
  while{ go }
    val nf = f + df
    val nr = r + dr
    if f < 0 || f > 7 || r < 0 || r > 7 || nf < 0 || nf > 7 || nr < 0 || nr > 7 then go := False
    if go then
      a := a.or((1.int64).shl(r * 8 + f))
      f := nf
      r := nr
  a

pub fun slide-attacks(sq : int, occ : int64, rook : bool) : div int64
  if rook then
    ray-att(sq, occ, 1, 0).or(ray-att(sq, occ, -1, 0)).or(ray-att(sq, occ, 0, 1)).or(ray-att(sq, occ, 0, -1))
  else
    ray-att(sq, occ, 1, 1).or(ray-att(sq, occ, 1, -1)).or(ray-att(sq, occ, -1, 1)).or(ray-att(sq, occ, -1, -1))

pub fun slide-msk(sq : int, rook : bool) : div int64
  if rook then
    ray-msk(sq, 1, 0).or(ray-msk(sq, -1, 0)).or(ray-msk(sq, 0, 1)).or(ray-msk(sq, 0, -1))
  else
    ray-msk(sq, 1, 1).or(ray-msk(sq, 1, -1)).or(ray-msk(sq, -1, 1)).or(ray-msk(sq, -1, -1))

pub fun build-for(t : tables, sq : int, rook : bool, magic : int64)
  val msk = slide-msk(sq, rook)
  val shift = 64 - msk.popcount
  var sub := 0.int64
  var done := False
  while{ !done }
    val att = slide-attacks(sq, sub, rook)
    val idx = (sub * magic).shr(shift)
    if rook then sb(t.rtable, sq * 4096 + int(idx), att)
    if !rook then sb(t.btable, sq * 512 + int(idx), att)
    sub := (sub - msk).and(msk)
    if sub == 0.int64 then done := True
  if rook then
    sb(t.rmask, sq, msk)
    sb(t.rmagic, sq, magic)
    si(t.rshift, sq, shift)
  if !rook then
    sb(t.bmask, sq, msk)
    sb(t.bmagic, sq, magic)
    si(t.bshift, sq, shift)
pub fun rook-magics() : list<int64>
  [ 36029347315843098.int64,
    144150926503051280.int64,
    -8034386548708864000.int64,
    1261025488320070016.int64,
    72062026444312832.int64,
    -8827048671435554432.int64,
    1188951401170993280.int64,
    108104674732687488.int64,
    7080503178743005440.int64,
    2323998420097835008.int64,
    18437023299801088.int64,
    1747959674231193634.int64,
    -9223231265006419839.int64,
    -9222668272095196160.int64,
    95701526508613633.int64,
    -9061101711698951936.int64,
    2305878743345791104.int64,
    36170084800020481.int64,
    1229482835845578784.int64,
    -9151031868193243103.int64,
    1155174404016048144.int64,
    2534374336103424.int64,
    301742278840680960.int64,
    6345574073996943425.int64,
    756745623062986760.int64,
    -8930567621462458239.int64,
    12420087646785792.int64,
    6755468429033984.int64,
    2419739226154729600.int64,
    288234776345837696.int64,
    281496451678220.int64,
    594547280493757188.int64,
    703962479067168.int64,
    9007542864707873.int64,
    4611826824643616768.int64,
    866944028049932800.int64,
    4612811952710811664.int64,
    1125908505166976.int64,
    4612337238615818498.int64,
    566969237569.int64,
    4622311701350481920.int64,
    4616189755497922560.int64,
    288247968874659968.int64,
    291045401067388937.int64,
    -9141744224343556088.int64,
    6192466675925248.int64,
    -6881218747055407100.int64,
    81065070670512164.int64,
    22555106746564736.int64,
    308536431788198144.int64,
    2454462346943266944.int64,
    40550008160256128.int64,
    149534185390464.int64,
    6917669773719634048.int64,
    2315694641988763904.int64,
    -3455385697404280320.int64,
    576602873056731650.int64,
    4611971960740790402.int64,
    4765160386918940877.int64,
    74835526951305.int64,
    4611967546062538753.int64,
    281552421126149.int64,
    4505869786093604.int64,
    6919781927570391170.int64 ]

pub fun bishop-magics() : list<int64>
  [ 47323564583429249.int64,
    4920183865295044768.int64,
    3472284976383328260.int64,
    2310497302064039938.int64,
    9306541312329728.int64,
    72919894890512388.int64,
    -9115136026044257151.int64,
    -9056667345869586432.int64,
    -9223367226357104384.int64,
    4402375164432.int64,
    2522024658354603008.int64,
    144135256394563600.int64,
    9025376096485381.int64,
    71485473460232.int64,
    1391804891136.int64,
    37396500976256.int64,
    54114801257939500.int64,
    9013955372552963.int64,
    18085076633919616.int64,
    81206664685961232.int64,
    4756931927554916352.int64,
    2322280231346180.int64,
    88141336676352.int64,
    2324006976805404930.int64,
    2310419181037831200.int64,
    290490972126611616.int64,
    290484379353227776.int64,
    162134259845365856.int64,
    20409137049437192.int64,
    1191503367675855108.int64,
    -8861957032882204160.int64,
    2305990412575244421.int64,
    4506013501821952.int64,
    4617390714265931777.int64,
    5188709935433646464.int64,
    -9002550382005321472.int64,
    12402508342263848.int64,
    1166449915002503748.int64,
    18581750804400144.int64,
    -8933979468322553756.int64,
    38335641219502146.int64,
    -4029027850043489279.int64,
    5765034134754033920.int64,
    288230659655731200.int64,
    1196272980599040.int64,
    81104393026405408.int64,
    4504703451022370.int64,
    2594356251919909124.int64,
    -9078541545461759674.int64,
    1189095441475585024.int64,
    -9186141471076236672.int64,
    306245325591937088.int64,
    1411807340396800.int64,
    17601581351168.int64,
    578722177274218496.int64,
    -9222804615403536320.int64,
    720858068258194432.int64,
    18050961969844240.int64,
    612491818475193344.int64,
    -4602535329681864688.int64,
    58551193470896264.int64,
    4415378432256.int64,
    11005048521216.int64,
    590622530797338752.int64 ]


pub fun make-tables()
  val t = Tables(
    knight = ca-alloc64(64.int64),
    kinga  = ca-alloc64(64.int64),
    pawn   = ca-alloc64(128.int64),
    rmask  = ca-alloc64(64.int64),
    rmagic = ca-alloc64(64.int64),
    rshift = ca-alloc64(64.int64),
    rtable = ca-alloc64(262144.int64),
    bmask  = ca-alloc64(64.int64),
    bmagic = ca-alloc64(64.int64),
    bshift = ca-alloc64(64.int64),
    btable = ca-alloc64(32768.int64),
    cmask  = ca-alloc64(64.int64),
    bitb   = ca-alloc64(64.int64),
    pmg    = ca-alloc64(493.int64),
    peg    = ca-alloc64(493.int64),
    pstmg  = ca-alloc64(768.int64),
    psteg  = ca-alloc64(768.int64),
    filebb = ca-alloc64(8.int64),
    adjf   = ca-alloc64(8.int64),
    pmask  = ca-alloc64(128.int64),
    ffile  = ca-alloc64(128.int64),
    ospan  = ca-alloc64(128.int64),
    kdist  = ca-alloc64(4096.int64),
    kpk    = ca-alloc64(196608.int64),
    light  = ca-alloc64(1.int64),
    eflags = ca-alloc64(7.int64),
    phinc  = ca-alloc64(6.int64),
    zp     = ca-alloc64(768.int64),
    zc     = ca-alloc64(16.int64),
    ze     = ca-alloc64(8.int64),
    zs     = ca-alloc64(1.int64),
    sm     = ca-alloc64(1.int64))
  var sq := 0
  var ka := 0.int64
  var ga := 0.int64
  var k := 0
  while{ sq < 64 }
    val f = sq % 8
    val r = sq / 8
    ka := 0.int64
    ga := 0.int64
    k := 0
    while{ k < 8 }
      ka := set-if(ka, f + kdf(k), r + kdr(k))
      ga := set-if(ga, f + gdf(k), r + gdr(k))
      k := k + 1
    sb(t.knight, sq, ka)
    sb(t.kinga, sq, ga)
    sb(t.pawn, sq, set-if(set-if(0.int64, f - 1, r + 1), f + 1, r + 1))
    sb(t.pawn, 64 + sq, set-if(set-if(0.int64, f - 1, r - 1), f + 1, r - 1))
    si(t.cmask, sq, 15)
    sb(t.bitb, sq, (1.int64).shl(sq))
    sq := sq + 1
  val rm = rook-magics()
  val bm = bishop-magics()
  var s2 := 0
  while{ s2 < 64 }
    build-for(t, s2, True, nth64(rm, s2))
    build-for(t, s2, False, nth64(bm, s2))
    s2 := s2 + 1
  si(t.cmask, 4, 12)
  si(t.cmask, 7, 14)
  si(t.cmask, 0, 13)
  si(t.cmask, 60, 3)
  si(t.cmask, 63, 11)
  si(t.cmask, 56, 7)
  build-eval(t)
  zobrist-init(t)
  t

pub fun make-state(t : tables)
  val s = State(
    pieces  = ca-alloc64(15.int64),
    board   = ca-alloc64(64.int64),
    meta    = ca-alloc64(8.int64),
    umove   = ca-alloc64(4096.int64),
    ucap    = ca-alloc64(4096.int64),
    ucastle = ca-alloc64(4096.int64),
    uep     = ca-alloc64(4096.int64),
    uhalf   = ca-alloc64(4096.int64),
    ukey    = ca-alloc64(4096.int64),
    mstack  = ca-alloc64(65536.int64),
    bitb    = t.bitb)
  var i := 0
  while{ i < 64 }
    si(s.board, i, 12)
    i := i + 1
  var j := 0
  while{ j < 4096 }
    si(s.ucap, j, 12)
    si(s.uep, j, -1)
    j := j + 1
  si(s.meta, 2, -1)
  si(s.meta, 4, 1)
  s


// ---- contexte chaud : un seul tableau C de pointeurs -----------------
// Les fonctions chaudes ne recoivent plus les structures `tables`/`state`
// (chaque passage coutait des dup/drop de compteurs de references dans le
// code C genere, mesures dans le code genere de la v2) mais un unique
// int64 : l'adresse d'un tableau C qui regroupe tous les pointeurs.
// Slots : 0 knight, 1 kinga, 2 pawn, 3 rmask, 4 rmagic, 5 rshift,
// 6 rtable, 7 bmask, 8 bmagic, 9 bshift, 10 btable, 11 cmask, 12 bitb,
// 16 pieces, 17 board, 18 meta, 19 umove, 20 ucap, 21 ucastle, 22 uep,
// 23 uhalf, 24 mstack, 25..38 evaluation, 39 ukey, 40 zp, 41 zc, 42 ze,
// 43 zs, 44 scx (contexte de recherche, pose par le mode search).

pub fun make-cx(t : tables, s : state) : int64
  val cx = ca-alloc64(64.int64)
  ca-set64(cx, 0.int64, t.knight)
  ca-set64(cx, 1.int64, t.kinga)
  ca-set64(cx, 2.int64, t.pawn)
  ca-set64(cx, 3.int64, t.rmask)
  ca-set64(cx, 4.int64, t.rmagic)
  ca-set64(cx, 5.int64, t.rshift)
  ca-set64(cx, 6.int64, t.rtable)
  ca-set64(cx, 7.int64, t.bmask)
  ca-set64(cx, 8.int64, t.bmagic)
  ca-set64(cx, 9.int64, t.bshift)
  ca-set64(cx, 10.int64, t.btable)
  ca-set64(cx, 11.int64, t.cmask)
  ca-set64(cx, 12.int64, t.bitb)
  ca-set64(cx, 16.int64, s.pieces)
  ca-set64(cx, 17.int64, s.board)
  ca-set64(cx, 18.int64, s.meta)
  ca-set64(cx, 19.int64, s.umove)
  ca-set64(cx, 20.int64, s.ucap)
  ca-set64(cx, 21.int64, s.ucastle)
  ca-set64(cx, 22.int64, s.uep)
  ca-set64(cx, 23.int64, s.uhalf)
  ca-set64(cx, 24.int64, s.mstack)
  ca-set64(cx, 25.int64, t.pmg)
  ca-set64(cx, 26.int64, t.peg)
  ca-set64(cx, 27.int64, t.pstmg)
  ca-set64(cx, 28.int64, t.psteg)
  ca-set64(cx, 29.int64, t.filebb)
  ca-set64(cx, 30.int64, t.adjf)
  ca-set64(cx, 31.int64, t.pmask)
  ca-set64(cx, 32.int64, t.ffile)
  ca-set64(cx, 33.int64, t.ospan)
  ca-set64(cx, 34.int64, t.kdist)
  ca-set64(cx, 35.int64, t.kpk)
  ca-set64(cx, 36.int64, t.light)
  ca-set64(cx, 37.int64, t.eflags)
  ca-set64(cx, 38.int64, t.phinc)
  ca-set64(cx, 39.int64, s.ukey)
  ca-set64(cx, 40.int64, t.zp)
  ca-set64(cx, 41.int64, t.zc)
  ca-set64(cx, 42.int64, t.ze)
  ca-set64(cx, 43.int64, t.zs)
  cx


// ---- reseau distille SNN3 (phase 3) : contexte NN ---------------------
// cx slot 45 -> tableau nn (int64) : 0 loaded, 1 blend, 2 kind, 3 ver,
// 4 outb, 5 policy loaded, 6 policy enabled, 7 ftw, 8 ftb, 9 outw,
// 10 accw, 11 accb, 12 policy, 13 scratch w, 14 scratch b.
// L'accumulateur est entretenu par add-piece/remove-piece (donc par
// do-move/unmake-move) des que loaded = 1 ; nn-refresh le recalcule
// depuis le plateau (pose d'une position, et preuve de l'incremental).

pub fun make-nn() : int64
  val nn = ca-alloc64(16.int64)
  ca-set64(nn, 1.int64, 65.int64)
  ca-set64(nn, 6.int64, 1.int64)
  ca-set64(nn, 7.int64, ca-alloc64(98304.int64))
  ca-set64(nn, 8.int64, ca-alloc64(128.int64))
  ca-set64(nn, 9.int64, ca-alloc64(256.int64))
  ca-set64(nn, 10.int64, ca-alloc64(128.int64))
  ca-set64(nn, 11.int64, ca-alloc64(128.int64))
  ca-set64(nn, 12.int64, ca-alloc64(49152.int64))
  ca-set64(nn, 13.int64, ca-alloc64(128.int64))
  ca-set64(nn, 14.int64, ca-alloc64(128.int64))
  nn

pub fun nn-feat(persp : int64, pc : int64, sq : int64) : int64
  val c = pc / 6.int64
  val pt = pc % 6.int64
  val relc = if persp == 0.int64 then c else 1.int64 - c
  val relsq = if persp == 0.int64 then sq else sq.xor(56.int64)
  (relc * 6.int64 + pt) * 64.int64 + relsq

pub extern nn-acc-upd( ftw : int64, accw : int64, accb : int64, iw : int64, ib : int64, sign : int64 ) : ()
  c inline "(((#6) > 0) ? ({ const int64_t* w=(const int64_t*)(uintptr_t)(#1); int64_t* a=(int64_t*)(uintptr_t)(#2); int64_t* b=(int64_t*)(uintptr_t)(#3); for(int h=0;h<128;h++){ a[h]+=w[(#4)+h]; b[h]+=w[(#5)+h]; } kk_Unit; }) : ({ const int64_t* w=(const int64_t*)(uintptr_t)(#1); int64_t* a=(int64_t*)(uintptr_t)(#2); int64_t* b=(int64_t*)(uintptr_t)(#3); for(int h=0;h<128;h++){ a[h]-=w[(#4)+h]; b[h]-=w[(#5)+h]; } kk_Unit; }))"

pub fun nn-acc-add(nn : int64, pc : int64, sq : int64)
  nn-acc-upd(ca-get64(nn, 7.int64), ca-get64(nn, 10.int64), ca-get64(nn, 11.int64), nn-feat(0.int64, pc, sq) * 128.int64, nn-feat(1.int64, pc, sq) * 128.int64, 1.int64)

pub fun nn-acc-sub(nn : int64, pc : int64, sq : int64)
  nn-acc-upd(ca-get64(nn, 7.int64), ca-get64(nn, 10.int64), ca-get64(nn, 11.int64), nn-feat(0.int64, pc, sq) * 128.int64, nn-feat(1.int64, pc, sq) * 128.int64, 0.int64)

pub noinline fun nn-refresh-into(cx : int64, nn : int64, accw : int64, accb : int64)
  val ftb = ca-get64(nn, 8.int64)
  val ftw = ca-get64(nn, 7.int64)
  val pieces = ca-get64(cx, 16.int64)
  var h := 0.int64
  while{ h < 128.int64 }
    ca-set64(accw, h, ca-get64(ftb, h))
    ca-set64(accb, h, ca-get64(ftb, h))
    h := h + 1.int64
  var pc := 0.int64
  var bb := 0.int64
  var sq := 0.int64
  var iw := 0.int64
  var ib := 0.int64
  while{ pc < 12.int64 }
    bb := ca-get64(pieces, pc)
    while{ bb != 0.int64 }
      sq := int64(bb.ctz)
      bb := bb.and(bb - 1.int64)
      iw := nn-feat(0.int64, pc, sq) * 128.int64
      ib := nn-feat(1.int64, pc, sq) * 128.int64
      h := 0.int64
      while{ h < 128.int64 }
        ca-set64(accw, h, ca-get64(accw, h) + ca-get64(ftw, iw + h))
        ca-set64(accb, h, ca-get64(accb, h) + ca-get64(ftw, ib + h))
        h := h + 1.int64
    pc := pc + 1.int64

pub fun nn-refresh(cx : int64)
  val nn = ca-get64(cx, 45.int64)
  if nn != 0.int64 then nn-refresh-into(cx, nn, ca-get64(nn, 10.int64), ca-get64(nn, 11.int64))

// Nombre d'ecarts elementaires entre l'accumulateur entretenu et un
// recalcul complet (0 attendu) ; sert a la preuve de l'incremental.
pub noinline fun nn-check(cx : int64) : div int64
  val nn = ca-get64(cx, 45.int64)
  if nn == 0.int64 || ca-get64(nn, 0.int64) == 0.int64 then return 0.int64
  nn-refresh-into(cx, nn, ca-get64(nn, 13.int64), ca-get64(nn, 14.int64))
  val accw = ca-get64(nn, 10.int64)
  val accb = ca-get64(nn, 11.int64)
  val sw = ca-get64(nn, 13.int64)
  val sb2 = ca-get64(nn, 14.int64)
  var bad := 0.int64
  var h := 0.int64
  while{ h < 128.int64 }
    if ca-get64(accw, h) != ca-get64(sw, h) then bad := bad + 1.int64
    if ca-get64(accb, h) != ca-get64(sb2, h) then bad := bad + 1.int64
    h := h + 1.int64
  bad

pub fun nn-screlu(x : int64) : int64
  if x <= 0.int64 then 0.int64
  else
    val v = if x >= 255.int64 then 255.int64 else x
    v * v

// Sortie reseau pure (centipions, point de vue du camp au trait),
// fidelement nnue_eval de Pomar v3 (divisions tronquees via tdiv).
pub noinline fun nn-eval-acc(cx : int64) : div int64
  val nn = ca-get64(cx, 45.int64)
  val outw = ca-get64(nn, 9.int64)
  val accw = ca-get64(nn, 10.int64)
  val accb = ca-get64(nn, 11.int64)
  val side = ca-get64(ca-get64(cx, 18.int64), 0.int64)
  var sum := 0.int64
  var h := 0.int64
  while{ h < 128.int64 }
    if side == 0.int64 then
      sum := sum + nn-screlu(ca-get64(accw, h)) * ca-get64(outw, h) + nn-screlu(ca-get64(accb, h)) * ca-get64(outw, 128.int64 + h)
    if side == 1.int64 then
      sum := sum + nn-screlu(ca-get64(accb, h)) * ca-get64(outw, h) + nn-screlu(ca-get64(accw, h)) * ca-get64(outw, 128.int64 + h)
    h := h + 1.int64
  val out = tdiv(sum, 255.int64) + ca-get64(nn, 4.int64)
  tdiv(out * 400.int64, 16320.int64)

pub fun pos-phase(cx : int64) : div int64
  val pieces = ca-get64(cx, 16.int64)
  val phinc = ca-get64(cx, 38.int64)
  var ph := 0.int64
  var pc := 0.int64
  while{ pc < 12.int64 }
    ph := ph + ca-get64(phinc, pc % 6.int64) * int64(ca-get64(pieces, pc).popcount)
    pc := pc + 1.int64
  ph

// ---- attaques magiques (chaud, cx) -----------------------------------

pub fun rook-attacks(rmask : int64, rmagic : int64, rshift : int64, rtable : int64, sq : int64, occ : int64) : int64
  val idx = ((occ.and(ca-get64(rmask, sq))) * ca-get64(rmagic, sq)).shr(int(ca-get64(rshift, sq)))
  ca-get64(rtable, sq * 4096.int64 + idx)

pub fun bishop-attacks(bmask : int64, bmagic : int64, bshift : int64, btable : int64, sq : int64, occ : int64) : int64
  val idx = ((occ.and(ca-get64(bmask, sq))) * ca-get64(bmagic, sq)).shr(int(ca-get64(bshift, sq)))
  ca-get64(btable, sq * 512.int64 + idx)

pub fun queen-attacks(cx : int64, sq : int64, occ : int64) : int64
  rook-attacks(ca-get64(cx, 3.int64), ca-get64(cx, 4.int64), ca-get64(cx, 5.int64), ca-get64(cx, 6.int64), sq, occ).or(bishop-attacks(ca-get64(cx, 7.int64), ca-get64(cx, 8.int64), ca-get64(cx, 9.int64), ca-get64(cx, 10.int64), sq, occ))

// ---- position (chaud, cx) ---------------------------------------------

pub noinline fun add-piece(cx : int64, pc : int64, sq : int64)
  val pieces = ca-get64(cx, 16.int64)
  val b = ca-get64(ca-get64(cx, 12.int64), sq)
  if pc % 6.int64 == 0.int64 then
    val meta0 = ca-get64(cx, 18.int64)
    ca-set64(meta0, 7.int64, ca-get64(meta0, 7.int64).xor(ca-get64(ca-get64(cx, 40.int64), pc * 64.int64 + sq)))
  ca-set64(ca-get64(cx, 17.int64), sq, pc)
  ca-set64(pieces, pc, ca-get64(pieces, pc).or(b))
  val occi = 12.int64 + (pc / 6.int64)
  ca-set64(pieces, occi, ca-get64(pieces, occi).or(b))
  ca-set64(pieces, 14.int64, ca-get64(pieces, 14.int64).or(b))
  val nna = ca-get64(cx, 45.int64)
  if nna != 0.int64 && ca-get64(nna, 0.int64) == 1.int64 then nn-acc-add(nna, pc, sq)

pub noinline fun remove-piece(cx : int64, pc : int64, sq : int64)
  val pieces = ca-get64(cx, 16.int64)
  val nb = ca-get64(ca-get64(cx, 12.int64), sq).not
  if pc % 6.int64 == 0.int64 then
    val meta0 = ca-get64(cx, 18.int64)
    ca-set64(meta0, 7.int64, ca-get64(meta0, 7.int64).xor(ca-get64(ca-get64(cx, 40.int64), pc * 64.int64 + sq)))
  ca-set64(ca-get64(cx, 17.int64), sq, 12.int64)
  ca-set64(pieces, pc, ca-get64(pieces, pc).and(nb))
  val occi = 12.int64 + (pc / 6.int64)
  ca-set64(pieces, occi, ca-get64(pieces, occi).and(nb))
  ca-set64(pieces, 14.int64, ca-get64(pieces, 14.int64).and(nb))
  val nnr = ca-get64(cx, 45.int64)
  if nnr != 0.int64 && ca-get64(nnr, 0.int64) == 1.int64 then nn-acc-sub(nnr, pc, sq)

pub fun king-sq(cx : int64, c : int64) : int64
  int64(ca-get64(ca-get64(cx, 16.int64), c * 6.int64 + 5.int64).ctz)

pub fun is-attacked(cx : int64, sq : int64, by : int64) : bool
  val pieces = ca-get64(cx, 16.int64)
  val b6 = by * 6.int64
  if ca-get64(ca-get64(cx, 2.int64), (1.int64 - by) * 64.int64 + sq).and(ca-get64(pieces, b6)) != 0.int64 then return True
  if ca-get64(ca-get64(cx, 0.int64), sq).and(ca-get64(pieces, b6 + 1.int64)) != 0.int64 then return True
  if ca-get64(ca-get64(cx, 1.int64), sq).and(ca-get64(pieces, b6 + 5.int64)) != 0.int64 then return True
  val occ = ca-get64(pieces, 14.int64)
  if bishop-attacks(ca-get64(cx, 7.int64), ca-get64(cx, 8.int64), ca-get64(cx, 9.int64), ca-get64(cx, 10.int64), sq, occ).and(ca-get64(pieces, b6 + 2.int64).or(ca-get64(pieces, b6 + 4.int64))) != 0.int64 then return True
  if rook-attacks(ca-get64(cx, 3.int64), ca-get64(cx, 4.int64), ca-get64(cx, 5.int64), ca-get64(cx, 6.int64), sq, occ).and(ca-get64(pieces, b6 + 3.int64).or(ca-get64(pieces, b6 + 4.int64))) != 0.int64 then return True
  False

// ---- jouer / annuler (fidele a Pomar, Zobrist incremental) ------------

pub noinline fun do-move(cx : int64, m : int64) : div bool
  val meta = ca-get64(cx, 18.int64)
  val board = ca-get64(cx, 17.int64)
  val umove = ca-get64(cx, 19.int64)
  val ucap = ca-get64(cx, 20.int64)
  val ucastle = ca-get64(cx, 21.int64)
  val uep = ca-get64(cx, 22.int64)
  val uhalf = ca-get64(cx, 23.int64)
  val cmask = ca-get64(cx, 11.int64)
  val pawn = ca-get64(cx, 2.int64)
  val pieces = ca-get64(cx, 16.int64)
  val ukey = ca-get64(cx, 39.int64)
  val zp = ca-get64(cx, 40.int64)
  val zc = ca-get64(cx, 41.int64)
  val ze = ca-get64(cx, 42.int64)
  val zs = ca-get64(cx, 43.int64)
  val from = m.and(63.int64)
  val to = m.shr(6).and(63.int64)
  val flag = m.shr(12).and(15.int64)
  val us = ca-get64(meta, 0.int64)
  val them = 1.int64 - us
  val pc = ca-get64(board, from)
  val h = ca-get64(meta, 5.int64)
  ca-set64(meta, 5.int64, h + 1.int64)
  ca-set64(umove, h, m)
  ca-set64(ucastle, h, ca-get64(meta, 1.int64))
  ca-set64(uep, h, ca-get64(meta, 2.int64))
  ca-set64(uhalf, h, ca-get64(meta, 3.int64))
  ca-set64(ucap, h, 12.int64)
  ca-set64(ukey, h, ca-get64(meta, 6.int64))
  var key := ca-get64(meta, 6.int64)
  if ca-get64(meta, 2.int64) >= 0.int64 then key := key.xor(ca-get64(ze, ca-get64(meta, 2.int64).and(7.int64)))
  ca-set64(meta, 2.int64, -1.int64)
  ca-set64(meta, 3.int64, ca-get64(meta, 3.int64) + 1.int64)
  if flag == 5.int64 then
    val capsq = if us == 0.int64 then to - 8.int64 else to + 8.int64
    val cp = ca-get64(board, capsq)
    remove-piece(cx, cp, capsq)
    key := key.xor(ca-get64(zp, cp * 64.int64 + capsq))
    ca-set64(ucap, h, cp)
    ca-set64(meta, 3.int64, 0.int64)
  if flag == 4.int64 || flag >= 12.int64 then
    val cp2 = ca-get64(board, to)
    remove-piece(cx, cp2, to)
    key := key.xor(ca-get64(zp, cp2 * 64.int64 + to))
    ca-set64(ucap, h, cp2)
    ca-set64(meta, 3.int64, 0.int64)
  remove-piece(cx, pc, from)
  key := key.xor(ca-get64(zp, pc * 64.int64 + from))
  val newpc = if flag >= 8.int64 then us * 6.int64 + flag.and(3.int64) + 1.int64 else pc
  add-piece(cx, newpc, to)
  key := key.xor(ca-get64(zp, newpc * 64.int64 + to))
  if pc % 6.int64 == 0.int64 then ca-set64(meta, 3.int64, 0.int64)
  if flag == 2.int64 || flag == 3.int64 then
    val rf = if flag == 2.int64 then from + 3.int64 else from - 4.int64
    val rt = if flag == 2.int64 then from + 1.int64 else from - 1.int64
    remove-piece(cx, us * 6.int64 + 3.int64, rf)
    add-piece(cx, us * 6.int64 + 3.int64, rt)
    key := key.xor(ca-get64(zp, (us * 6.int64 + 3.int64) * 64.int64 + rf)).xor(ca-get64(zp, (us * 6.int64 + 3.int64) * 64.int64 + rt))
  if flag == 1.int64 then
    val epsq = (from + to) / 2.int64
    if ca-get64(pawn, us * 64.int64 + epsq).and(ca-get64(pieces, them * 6.int64)) != 0.int64 then
      ca-set64(meta, 2.int64, epsq)
      key := key.xor(ca-get64(ze, epsq.and(7.int64)))
  val newc = ca-get64(meta, 1.int64).and(ca-get64(cmask, from)).and(ca-get64(cmask, to))
  if newc != ca-get64(meta, 1.int64) then key := key.xor(ca-get64(zc, ca-get64(meta, 1.int64))).xor(ca-get64(zc, newc))
  ca-set64(meta, 1.int64, newc)
  ca-set64(meta, 0.int64, them)
  key := key.xor(ca-get64(zs, 0.int64))
  if us == 1.int64 then ca-set64(meta, 4.int64, ca-get64(meta, 4.int64) + 1.int64)
  ca-set64(meta, 6.int64, key)
  val legal = !is-attacked(cx, king-sq(cx, us), them)
  if !legal then unmake-move(cx)
  legal

pub noinline fun unmake-move(cx : int64) : div ()
  val meta = ca-get64(cx, 18.int64)
  val board = ca-get64(cx, 17.int64)
  val umove = ca-get64(cx, 19.int64)
  val ucap = ca-get64(cx, 20.int64)
  val ucastle = ca-get64(cx, 21.int64)
  val uep = ca-get64(cx, 22.int64)
  val uhalf = ca-get64(cx, 23.int64)
  val ukey2 = ca-get64(cx, 39.int64)
  val h = ca-get64(meta, 5.int64) - 1.int64
  val m = ca-get64(umove, h)
  val from = m.and(63.int64)
  val to = m.shr(6).and(63.int64)
  val flag = m.shr(12).and(15.int64)
  ca-set64(meta, 0.int64, 1.int64 - ca-get64(meta, 0.int64))
  val us = ca-get64(meta, 0.int64)
  val pc = ca-get64(board, to)
  remove-piece(cx, pc, to)
  val orig = if flag >= 8.int64 then us * 6.int64 else pc
  add-piece(cx, orig, from)
  if flag == 2.int64 then
    remove-piece(cx, us * 6.int64 + 3.int64, from + 1.int64)
    add-piece(cx, us * 6.int64 + 3.int64, from + 3.int64)
  if flag == 3.int64 then
    remove-piece(cx, us * 6.int64 + 3.int64, from - 1.int64)
    add-piece(cx, us * 6.int64 + 3.int64, from - 4.int64)
  val cp = ca-get64(ucap, h)
  if cp != 12.int64 then
    if flag == 5.int64 then
      val capsq = if us == 0.int64 then to - 8.int64 else to + 8.int64
      add-piece(cx, cp, capsq)
    if flag != 5.int64 then add-piece(cx, cp, to)
  ca-set64(meta, 1.int64, ca-get64(ucastle, h))
  ca-set64(meta, 2.int64, ca-get64(uep, h))
  ca-set64(meta, 3.int64, ca-get64(uhalf, h))
  ca-set64(meta, 6.int64, ca-get64(ukey2, h))
  if us == 1.int64 then ca-set64(meta, 4.int64, ca-get64(meta, 4.int64) - 1.int64)
  ca-set64(meta, 5.int64, h)

// ---- generation des coups pseudo-legaux (fidele a Pomar) ----------------

pub noinline fun gen-moves(cx : int64, ply : int64) : div int64
  val pieces = ca-get64(cx, 16.int64)
  val board = ca-get64(cx, 17.int64)
  val meta = ca-get64(cx, 18.int64)
  val mstack = ca-get64(cx, 24.int64)
  val pawn = ca-get64(cx, 2.int64)
  val knight = ca-get64(cx, 0.int64)
  val kinga = ca-get64(cx, 1.int64)
  val bitb = ca-get64(cx, 12.int64)
  val rmask = ca-get64(cx, 3.int64)
  val rmagic = ca-get64(cx, 4.int64)
  val rshift = ca-get64(cx, 5.int64)
  val rtable = ca-get64(cx, 6.int64)
  val bmask = ca-get64(cx, 7.int64)
  val bmagic = ca-get64(cx, 8.int64)
  val bshift = ca-get64(cx, 9.int64)
  val btable = ca-get64(cx, 10.int64)
  val base = ply * 256.int64
  var n := 0.int64
  var tt := 0.int64
  var bb := 0.int64
  var tg := 0.int64
  var att := 0.int64
  var b := 0.int64
  var from := 0.int64
  var to := 0.int64
  var tto := 0.int64
  var pt := 0.int64
  val us = ca-get64(meta, 0.int64)
  val them = 1.int64 - us
  val u6 = us * 6.int64
  val mine = ca-get64(pieces, 12.int64 + us)
  val enemy = ca-get64(pieces, 12.int64 + them)
  val occ = ca-get64(pieces, 14.int64)
  val fwd = if us == 0.int64 then 8.int64 else -8.int64
  val start-rank = if us == 0.int64 then 1.int64 else 6.int64
  val promo-rank = if us == 0.int64 then 7.int64 else 0.int64
  val castle = ca-get64(meta, 1.int64)
  val epsq0 = ca-get64(meta, 2.int64)
  // pions
  b := ca-get64(pieces, u6)
  while{ b != 0.int64 }
    from := int64(b.ctz)
    b := b.and(b - 1.int64)
    to := from + fwd
    if ca-get64(board, to) == 12.int64 then
      if to.shr(3) == promo-rank then
        ca-set64(mstack, base + n, from + to * 64.int64 + 11.int64 * 4096.int64)
        n := n + 1.int64
        ca-set64(mstack, base + n, from + to * 64.int64 + 8.int64 * 4096.int64)
        n := n + 1.int64
        ca-set64(mstack, base + n, from + to * 64.int64 + 10.int64 * 4096.int64)
        n := n + 1.int64
        ca-set64(mstack, base + n, from + to * 64.int64 + 9.int64 * 4096.int64)
        n := n + 1.int64
      if to.shr(3) != promo-rank then
        ca-set64(mstack, base + n, from + to * 64.int64)
        n := n + 1.int64
        if from.shr(3) == start-rank then
          if ca-get64(board, to + fwd) == 12.int64 then
            ca-set64(mstack, base + n, from + (to + fwd) * 64.int64 + 4096.int64)
            n := n + 1.int64
    tt := ca-get64(pawn, us * 64.int64 + from).and(enemy)
    while{ tt != 0.int64 }
      tto := int64(tt.ctz)
      tt := tt.and(tt - 1.int64)
      if tto.shr(3) == promo-rank then
        ca-set64(mstack, base + n, from + tto * 64.int64 + 15.int64 * 4096.int64)
        n := n + 1.int64
        ca-set64(mstack, base + n, from + tto * 64.int64 + 12.int64 * 4096.int64)
        n := n + 1.int64
        ca-set64(mstack, base + n, from + tto * 64.int64 + 14.int64 * 4096.int64)
        n := n + 1.int64
        ca-set64(mstack, base + n, from + tto * 64.int64 + 13.int64 * 4096.int64)
        n := n + 1.int64
      if tto.shr(3) != promo-rank then
        ca-set64(mstack, base + n, from + tto * 64.int64 + 4.int64 * 4096.int64)
        n := n + 1.int64
    if epsq0 >= 0.int64 then
      if ca-get64(pawn, us * 64.int64 + from).and(ca-get64(bitb, epsq0)) != 0.int64 then
        ca-set64(mstack, base + n, from + epsq0 * 64.int64 + 5.int64 * 4096.int64)
        n := n + 1.int64
  // pieces
  pt := 1.int64
  while{ pt <= 5.int64 }
    bb := ca-get64(pieces, u6 + pt)
    while{ bb != 0.int64 }
      from := int64(bb.ctz)
      bb := bb.and(bb - 1.int64)
      att := 0.int64
      if pt == 1.int64 then att := ca-get64(knight, from)
      if pt == 2.int64 then att := bishop-attacks(bmask, bmagic, bshift, btable, from, occ)
      if pt == 3.int64 then att := rook-attacks(rmask, rmagic, rshift, rtable, from, occ)
      if pt == 4.int64 then att := rook-attacks(rmask, rmagic, rshift, rtable, from, occ).or(bishop-attacks(bmask, bmagic, bshift, btable, from, occ))
      if pt == 5.int64 then att := ca-get64(kinga, from)
      tg := att.and(mine.not)
      while{ tg != 0.int64 }
        to := int64(tg.ctz)
        tg := tg.and(tg - 1.int64)
        if enemy.and(ca-get64(bitb, to)) != 0.int64 then
          ca-set64(mstack, base + n, from + to * 64.int64 + 4.int64 * 4096.int64)
          n := n + 1.int64
        if enemy.and(ca-get64(bitb, to)) == 0.int64 then
          ca-set64(mstack, base + n, from + to * 64.int64)
          n := n + 1.int64
    pt := pt + 1.int64
  // roques
  if us == 0.int64 then
    if castle.and(1.int64) != 0.int64 then
      if ca-get64(board, 5.int64) == 12.int64 && ca-get64(board, 6.int64) == 12.int64 then
        if !is-attacked(cx, 4.int64, them) && !is-attacked(cx, 5.int64, them) then
          ca-set64(mstack, base + n, 4.int64 + 6.int64 * 64.int64 + 2.int64 * 4096.int64)
          n := n + 1.int64
    if castle.and(2.int64) != 0.int64 then
      if ca-get64(board, 1.int64) == 12.int64 && ca-get64(board, 2.int64) == 12.int64 && ca-get64(board, 3.int64) == 12.int64 then
        if !is-attacked(cx, 4.int64, them) && !is-attacked(cx, 3.int64, them) then
          ca-set64(mstack, base + n, 4.int64 + 2.int64 * 64.int64 + 3.int64 * 4096.int64)
          n := n + 1.int64
  if us == 1.int64 then
    if castle.and(4.int64) != 0.int64 then
      if ca-get64(board, 61.int64) == 12.int64 && ca-get64(board, 62.int64) == 12.int64 then
        if !is-attacked(cx, 60.int64, them) && !is-attacked(cx, 61.int64, them) then
          ca-set64(mstack, base + n, 60.int64 + 62.int64 * 64.int64 + 2.int64 * 4096.int64)
          n := n + 1.int64
    if castle.and(8.int64) != 0.int64 then
      if ca-get64(board, 57.int64) == 12.int64 && ca-get64(board, 58.int64) == 12.int64 && ca-get64(board, 59.int64) == 12.int64 then
        if !is-attacked(cx, 60.int64, them) && !is-attacked(cx, 59.int64, them) then
          ca-set64(mstack, base + n, 60.int64 + 58.int64 * 64.int64 + 3.int64 * 4096.int64)
          n := n + 1.int64
  n

// ---- perft (boucle en recursion explicite : pas de cellules kk_ref) -----

pub noinline fun perft(cx : int64, depth : int64, ply : int64) : <exn,div> int64
  if depth == 0.int64 then return 1.int64
  val n = gen-moves(cx, ply)
  perft-loop(cx, ca-get64(cx, 24.int64), depth, ply, ply * 256.int64, 0.int64, n, 0.int64)

pub noinline fun perft-loop(cx : int64, mstack : int64, depth : int64, ply : int64, base : int64, i : int64, n : int64, nodes : int64) : <exn,div> int64
  if i >= n then return nodes
  val m = ca-get64(mstack, base + i)
  var add := 0.int64
  if do-move(cx, m) then
    add := (if depth == 1.int64 then 1.int64 else perft(cx, depth - 1.int64, ply + 1.int64))
    unmake-move(cx)
  perft-loop(cx, mstack, depth, ply, base, i + 1.int64, n, nodes + add)
pub fun consistent(s : state)
  var ok := True
  var o0 := 0.int64
  var o1 := 0.int64
  var sq := 0
  while{ sq < 64 && ok }
    val pc = gi(s.board, sq)
    if pc != 12 then
      if gb(s.pieces, pc).and((1.int64).shl(sq)) == 0.int64 then ok := False
      if pc < 6 then o0 := o0.or((1.int64).shl(sq))
      if pc >= 6 then o1 := o1.or((1.int64).shl(sq))
    sq := sq + 1
  if o0 != gb(s.pieces, 12) then ok := False
  if o1 != gb(s.pieces, 13) then ok := False
  if o0.or(o1) != gb(s.pieces, 14) then ok := False
  var pc2 := 0
  var b := 0.int64
  while{ pc2 < 12 && ok }
    b := gb(s.pieces, pc2)
    while{ b != 0.int64 && ok }
      val q = b.ctz
      if gi(s.board, q) != pc2 then ok := False
      b := b.and(b - 1.int64)
    pc2 := pc2 + 1
  ok

pub fun verify(t : tables, s : state, depth : int, ply : int) : <exn,div> bool
  val cx = make-cx(t, s)
  verify-cx(cx, s, depth, ply)

pub fun verify-cx(cx : int64, s : state, depth : int, ply : int) : <exn,div> bool
  if !consistent(s) then return False
  if depth == 0 then return True
  val snapb = ca-alloc64(64.int64)
  val snapp = ca-alloc64(15.int64)
  var c := 0
  while{ c < 64 }
    si(snapb, c, gi(s.board, c))
    c := c + 1
  var c2 := 0
  while{ c2 < 15 }
    sb(snapp, c2, gb(s.pieces, c2))
    c2 := c2 + 1
  val n = gen-moves(cx, int64(ply))
  var ok := True
  var i := 0.int64
  var q := 0
  var q2 := 0
  while{ i < n && ok }
    val m = ca-get64(ca-get64(cx, 24.int64), int64(ply) * 256.int64 + i)
    if do-move(cx, m) then
      if !verify-cx(cx, s, depth - 1, ply + 1) then ok := False
      unmake-move(cx)
      q := 0
      while{ q < 64 && ok }
        if gi(s.board, q) != gi(snapb, q) then ok := False
        q := q + 1
      q2 := 0
      while{ q2 < 15 && ok }
        if gb(s.pieces, q2) != gb(snapp, q2) then ok := False
        q2 := q2 + 1
    i := i + 1.int64
  ok
// Parametres PMG/PEG extraits mecaniquement de data.pmr (SYBIL-Pomar v2,
// lui-meme genere depuis sybil_weights.inc du Fortran 0.6.0) : 493 valeurs
// chacun, indices = valeurs Fortran (base 1) moins 1 (voir pst.pmr).
pub fun pmg-list() : list<int64>
  [ 82.int64, 82.int64, 82.int64, 82.int64, 82.int64, 82.int64, 82.int64, 82.int64,
    180.int64, 216.int64, 143.int64, 177.int64, 150.int64, 208.int64, 116.int64, 71.int64,
    76.int64, 89.int64, 108.int64, 113.int64, 147.int64, 138.int64, 107.int64, 62.int64,
    68.int64, 95.int64, 88.int64, 103.int64, 105.int64, 94.int64, 99.int64, 59.int64,
    55.int64, 80.int64, 77.int64, 94.int64, 99.int64, 88.int64, 92.int64, 57.int64,
    56.int64, 78.int64, 78.int64, 72.int64, 85.int64, 85.int64, 115.int64, 70.int64,
    47.int64, 81.int64, 62.int64, 59.int64, 67.int64, 106.int64, 120.int64, 60.int64,
    82.int64, 82.int64, 82.int64, 82.int64, 82.int64, 82.int64, 82.int64, 82.int64,
    170.int64, 248.int64, 303.int64, 288.int64, 398.int64, 240.int64, 322.int64, 230.int64,
    264.int64, 296.int64, 409.int64, 373.int64, 360.int64, 399.int64, 344.int64, 320.int64,
    290.int64, 397.int64, 374.int64, 402.int64, 421.int64, 466.int64, 410.int64, 381.int64,
    328.int64, 354.int64, 356.int64, 390.int64, 374.int64, 406.int64, 355.int64, 359.int64,
    324.int64, 341.int64, 353.int64, 350.int64, 365.int64, 356.int64, 358.int64, 329.int64,
    314.int64, 328.int64, 349.int64, 347.int64, 356.int64, 354.int64, 362.int64, 321.int64,
    308.int64, 284.int64, 325.int64, 334.int64, 336.int64, 355.int64, 323.int64, 318.int64,
    232.int64, 316.int64, 279.int64, 304.int64, 320.int64, 309.int64, 318.int64, 314.int64,
    336.int64, 369.int64, 283.int64, 328.int64, 340.int64, 323.int64, 372.int64, 357.int64,
    339.int64, 381.int64, 347.int64, 352.int64, 395.int64, 424.int64, 383.int64, 318.int64,
    349.int64, 402.int64, 408.int64, 405.int64, 400.int64, 415.int64, 402.int64, 363.int64,
    361.int64, 370.int64, 384.int64, 415.int64, 402.int64, 402.int64, 372.int64, 363.int64,
    359.int64, 378.int64, 378.int64, 391.int64, 399.int64, 377.int64, 375.int64, 369.int64,
    365.int64, 380.int64, 380.int64, 380.int64, 379.int64, 392.int64, 383.int64, 375.int64,
    369.int64, 380.int64, 381.int64, 365.int64, 372.int64, 386.int64, 398.int64, 366.int64,
    332.int64, 362.int64, 351.int64, 344.int64, 352.int64, 353.int64, 326.int64, 344.int64,
    537.int64, 547.int64, 537.int64, 556.int64, 568.int64, 514.int64, 536.int64, 548.int64,
    532.int64, 537.int64, 563.int64, 567.int64, 585.int64, 572.int64, 531.int64, 549.int64,
    500.int64, 524.int64, 531.int64, 541.int64, 522.int64, 550.int64, 566.int64, 521.int64,
    481.int64, 494.int64, 512.int64, 531.int64, 529.int64, 540.int64, 497.int64, 485.int64,
    469.int64, 479.int64, 493.int64, 504.int64, 514.int64, 498.int64, 511.int64, 482.int64,
    460.int64, 480.int64, 489.int64, 488.int64, 508.int64, 505.int64, 500.int64, 472.int64,
    461.int64, 489.int64, 485.int64, 496.int64, 504.int64, 516.int64, 499.int64, 434.int64,
    486.int64, 492.int64, 506.int64, 522.int64, 521.int64, 512.int64, 468.int64, 479.int64,
    997.int64, 1025.int64, 1054.int64, 1037.int64, 1084.int64, 1069.int64, 1068.int64, 1070.int64,
    1001.int64, 986.int64, 1020.int64, 1026.int64, 1009.int64, 1082.int64, 1053.int64, 1079.int64,
    1012.int64, 1008.int64, 1032.int64, 1033.int64, 1054.int64, 1081.int64, 1072.int64, 1082.int64,
    998.int64, 998.int64, 1009.int64, 1009.int64, 1024.int64, 1042.int64, 1023.int64, 1026.int64,
    1016.int64, 999.int64, 1016.int64, 1015.int64, 1023.int64, 1021.int64, 1028.int64, 1022.int64,
    1011.int64, 1027.int64, 1014.int64, 1023.int64, 1020.int64, 1027.int64, 1039.int64, 1030.int64,
    990.int64, 1017.int64, 1036.int64, 1027.int64, 1033.int64, 1040.int64, 1022.int64, 1026.int64,
    1024.int64, 1007.int64, 1016.int64, 1035.int64, 1010.int64, 1000.int64, 994.int64, 975.int64,
    -65.int64, 23.int64, 16.int64, -15.int64, -56.int64, -34.int64, 2.int64, 13.int64,
    29.int64, -1.int64, -20.int64, -7.int64, -8.int64, -4.int64, -38.int64, -29.int64,
    -9.int64, 24.int64, 2.int64, -16.int64, -20.int64, 6.int64, 22.int64, -22.int64,
    -17.int64, -20.int64, -12.int64, -27.int64, -30.int64, -25.int64, -14.int64, -36.int64,
    -49.int64, -1.int64, -27.int64, -39.int64, -46.int64, -44.int64, -33.int64, -51.int64,
    -14.int64, -14.int64, -22.int64, -46.int64, -44.int64, -30.int64, -15.int64, -27.int64,
    1.int64, 7.int64, -8.int64, -64.int64, -43.int64, -16.int64, 9.int64, 8.int64,
    -15.int64, 36.int64, 12.int64, -54.int64, 8.int64, -28.int64, 24.int64, 14.int64,
    -16.int64, -12.int64, -8.int64, -4.int64, 0.int64, 4.int64, 8.int64, 12.int64,
    16.int64, -30.int64, -25.int64, -20.int64, -15.int64, -10.int64, -5.int64, 0.int64,
    5.int64, 10.int64, 15.int64, 20.int64, 25.int64, 30.int64, 35.int64, -14.int64,
    -12.int64, -10.int64, -8.int64, -6.int64, -4.int64, -2.int64, 0.int64, 2.int64,
    4.int64, 6.int64, 8.int64, 10.int64, 12.int64, 14.int64, -14.int64, -13.int64,
    -12.int64, -11.int64, -10.int64, -9.int64, -8.int64, -7.int64, -6.int64, -5.int64,
    -4.int64, -3.int64, -2.int64, -1.int64, 0.int64, 1.int64, 2.int64, 3.int64,
    4.int64, 5.int64, 6.int64, 7.int64, 8.int64, 9.int64, 10.int64, 11.int64,
    12.int64, 13.int64, 0.int64, 5.int64, 10.int64, 15.int64, 25.int64, 45.int64,
    70.int64, 0.int64, 0.int64, 0.int64, 0.int64, 5.int64, 10.int64, 20.int64,
    30.int64, 0.int64, 0.int64, 0.int64, -5.int64, -12.int64, 0.int64, 0.int64,
    5.int64, 8.int64, 12.int64, 20.int64, 30.int64, 0.int64, 25.int64, 12.int64,
    10.int64, 20.int64, 15.int64, 40.int64, 30.int64, 8.int64, -15.int64, 20.int64,
    20.int64, 40.int64, 80.int64, 30.int64, 10.int64 ]

pub fun peg-list() : list<int64>
  [ 94.int64, 94.int64, 94.int64, 94.int64, 94.int64, 94.int64, 94.int64, 94.int64,
    272.int64, 267.int64, 252.int64, 228.int64, 241.int64, 226.int64, 259.int64, 281.int64,
    188.int64, 194.int64, 179.int64, 161.int64, 150.int64, 147.int64, 176.int64, 178.int64,
    126.int64, 118.int64, 107.int64, 99.int64, 92.int64, 98.int64, 111.int64, 111.int64,
    107.int64, 103.int64, 91.int64, 87.int64, 87.int64, 86.int64, 97.int64, 93.int64,
    98.int64, 101.int64, 88.int64, 95.int64, 94.int64, 89.int64, 93.int64, 86.int64,
    107.int64, 102.int64, 102.int64, 104.int64, 107.int64, 94.int64, 96.int64, 87.int64,
    94.int64, 94.int64, 94.int64, 94.int64, 94.int64, 94.int64, 94.int64, 94.int64,
    223.int64, 243.int64, 268.int64, 253.int64, 250.int64, 254.int64, 218.int64, 182.int64,
    256.int64, 273.int64, 256.int64, 279.int64, 272.int64, 256.int64, 257.int64, 229.int64,
    257.int64, 261.int64, 291.int64, 290.int64, 280.int64, 272.int64, 262.int64, 240.int64,
    264.int64, 284.int64, 303.int64, 303.int64, 303.int64, 292.int64, 289.int64, 263.int64,
    263.int64, 275.int64, 297.int64, 306.int64, 297.int64, 298.int64, 285.int64, 263.int64,
    258.int64, 278.int64, 280.int64, 296.int64, 291.int64, 278.int64, 261.int64, 259.int64,
    239.int64, 261.int64, 271.int64, 276.int64, 279.int64, 261.int64, 258.int64, 237.int64,
    252.int64, 230.int64, 258.int64, 266.int64, 259.int64, 263.int64, 231.int64, 217.int64,
    283.int64, 276.int64, 286.int64, 289.int64, 290.int64, 288.int64, 280.int64, 273.int64,
    289.int64, 293.int64, 304.int64, 285.int64, 294.int64, 284.int64, 293.int64, 283.int64,
    299.int64, 289.int64, 297.int64, 296.int64, 295.int64, 303.int64, 297.int64, 301.int64,
    294.int64, 306.int64, 309.int64, 306.int64, 311.int64, 307.int64, 300.int64, 299.int64,
    291.int64, 300.int64, 310.int64, 316.int64, 304.int64, 307.int64, 294.int64, 288.int64,
    285.int64, 294.int64, 305.int64, 307.int64, 310.int64, 300.int64, 290.int64, 282.int64,
    283.int64, 279.int64, 290.int64, 296.int64, 301.int64, 288.int64, 282.int64, 270.int64,
    274.int64, 288.int64, 274.int64, 292.int64, 288.int64, 281.int64, 292.int64, 280.int64,
    538.int64, 535.int64, 543.int64, 540.int64, 537.int64, 537.int64, 533.int64, 530.int64,
    536.int64, 538.int64, 538.int64, 536.int64, 522.int64, 528.int64, 533.int64, 528.int64,
    532.int64, 532.int64, 532.int64, 530.int64, 529.int64, 522.int64, 520.int64, 522.int64,
    529.int64, 528.int64, 538.int64, 526.int64, 527.int64, 526.int64, 524.int64, 527.int64,
    528.int64, 530.int64, 533.int64, 529.int64, 520.int64, 519.int64, 517.int64, 514.int64,
    521.int64, 525.int64, 520.int64, 524.int64, 518.int64, 513.int64, 517.int64, 509.int64,
    519.int64, 519.int64, 525.int64, 527.int64, 516.int64, 516.int64, 514.int64, 522.int64,
    516.int64, 527.int64, 528.int64, 524.int64, 520.int64, 512.int64, 529.int64, 505.int64,
    927.int64, 958.int64, 958.int64, 963.int64, 963.int64, 955.int64, 946.int64, 956.int64,
    919.int64, 956.int64, 968.int64, 977.int64, 994.int64, 961.int64, 966.int64, 936.int64,
    916.int64, 942.int64, 945.int64, 985.int64, 983.int64, 971.int64, 955.int64, 945.int64,
    939.int64, 958.int64, 960.int64, 981.int64, 993.int64, 976.int64, 993.int64, 972.int64,
    918.int64, 964.int64, 955.int64, 983.int64, 967.int64, 970.int64, 975.int64, 959.int64,
    920.int64, 909.int64, 951.int64, 942.int64, 945.int64, 953.int64, 946.int64, 941.int64,
    914.int64, 913.int64, 906.int64, 920.int64, 920.int64, 913.int64, 900.int64, 904.int64,
    903.int64, 908.int64, 914.int64, 893.int64, 931.int64, 904.int64, 916.int64, 895.int64,
    -74.int64, -35.int64, -18.int64, -18.int64, -11.int64, 15.int64, 4.int64, -17.int64,
    -12.int64, 17.int64, 14.int64, 17.int64, 17.int64, 38.int64, 23.int64, 11.int64,
    10.int64, 17.int64, 23.int64, 15.int64, 20.int64, 45.int64, 44.int64, 13.int64,
    -8.int64, 22.int64, 24.int64, 27.int64, 26.int64, 33.int64, 26.int64, 3.int64,
    -18.int64, -4.int64, 21.int64, 24.int64, 27.int64, 23.int64, 9.int64, -11.int64,
    -19.int64, -3.int64, 11.int64, 21.int64, 23.int64, 16.int64, 7.int64, -9.int64,
    -27.int64, -11.int64, 4.int64, 13.int64, 14.int64, 4.int64, -5.int64, -17.int64,
    -53.int64, -34.int64, -21.int64, -11.int64, -28.int64, -14.int64, -24.int64, -43.int64,
    -16.int64, -12.int64, -8.int64, -4.int64, 0.int64, 4.int64, 8.int64, 12.int64,
    16.int64, -30.int64, -25.int64, -20.int64, -15.int64, -10.int64, -5.int64, 0.int64,
    5.int64, 10.int64, 15.int64, 20.int64, 25.int64, 30.int64, 35.int64, -28.int64,
    -24.int64, -20.int64, -16.int64, -12.int64, -8.int64, -4.int64, 0.int64, 4.int64,
    8.int64, 12.int64, 16.int64, 20.int64, 24.int64, 28.int64, -28.int64, -26.int64,
    -24.int64, -22.int64, -20.int64, -18.int64, -16.int64, -14.int64, -12.int64, -10.int64,
    -8.int64, -6.int64, -4.int64, -2.int64, 0.int64, 2.int64, 4.int64, 6.int64,
    8.int64, 10.int64, 12.int64, 14.int64, 16.int64, 18.int64, 20.int64, 22.int64,
    24.int64, 26.int64, 0.int64, 10.int64, 20.int64, 35.int64, 60.int64, 100.int64,
    150.int64, 0.int64, 0.int64, 0.int64, 5.int64, 10.int64, 20.int64, 40.int64,
    60.int64, 0.int64, -3.int64, 5.int64, -10.int64, -15.int64, 0.int64, 0.int64,
    3.int64, 6.int64, 10.int64, 20.int64, 40.int64, 0.int64, 10.int64, 6.int64,
    20.int64, 10.int64, 5.int64, 30.int64, 20.int64, 0.int64, 0.int64, 0.int64,
    0.int64, 0.int64, 0.int64, 50.int64, 10.int64 ]

// ---- KPK (portage fidele de kpk.pmr, analyse retrograde au demarrage) --
// Convention Pomar : camp fort = Blanc, pion sur colonnes a-d,
// stm 0 = camp fort au trait. Resultats : 0 invalide, 1 inconnu,
// 2 nulle, 4 gain du camp fort. Table stockee en int64 (valeurs 0..4).

pub fun kpk-idx(stm : int64, wk : int64, bk : int64, psq : int64) : int64
  stm + 2.int64 * (wk + 64.int64 * (bk + 64.int64 * ((psq / 8.int64 - 1.int64) * 4.int64 + psq % 8.int64)))

pub fun kpk-dist(a : int64, b : int64) : int64
  val dr = a / 8.int64 - b / 8.int64
  val df = a % 8.int64 - b % 8.int64
  val adr = if dr < 0.int64 then 0.int64 - dr else dr
  val adf = if df < 0.int64 then 0.int64 - df else df
  if adr > adf then adr else adf

pub fun kpk-pawn-attacks(p : int64, s : int64) : bool
  val df = s % 8.int64 - p % 8.int64
  (s / 8.int64) == (p / 8.int64 + 1.int64) && (df == 1.int64 || df == -1.int64)

pub fun kpk-initial(stm : int64, wk : int64, bk : int64, psq : int64) : div int64
  var d := 0.int64
  var dr := 0.int64
  var df := 0.int64
  var nf := 0.int64
  var nr := 0.int64
  var s := 0.int64
  if wk == bk || wk == psq || bk == psq || kpk-dist(wk, bk) <= 1.int64 then return 0.int64
  if stm == 0.int64 && kpk-pawn-attacks(psq, bk) then return 0.int64
  if stm == 0.int64 && (psq / 8.int64) == 6.int64 then
    val prom = psq + 8.int64
    if prom != wk && prom != bk then
      if kpk-dist(bk, prom) > 1.int64 || kpk-dist(wk, prom) == 1.int64 then return 4.int64
  if stm == 1.int64 then
    if kpk-dist(bk, psq) == 1.int64 && kpk-dist(wk, psq) > 1.int64 then return 2.int64
    d := 0.int64
    dr := -1.int64
    while{ dr <= 1.int64 }
      df := -1.int64
      while{ df <= 1.int64 }
        if !(dr == 0.int64 && df == 0.int64) then
          nf := (bk % 8.int64) + df
          nr := (bk / 8.int64) + dr
          if nf >= 0.int64 && nf <= 7.int64 && nr >= 0.int64 && nr <= 7.int64 then
            s := nr * 8.int64 + nf
            if !(kpk-dist(wk, s) <= 1.int64 || kpk-pawn-attacks(psq, s)) then d := d + 1.int64
        df := df + 1.int64
      dr := dr + 1.int64
    if d == 0.int64 then return 2.int64
  1.int64

pub fun kpk-classify(kpk : int64, stm : int64, wk : int64, bk : int64, psq : int64) : div int64
  var acc := 0.int64
  var dr := 0.int64
  var df := 0.int64
  var nf := 0.int64
  var nr := 0.int64
  var s := 0.int64
  if stm == 0.int64 then
    dr := -1.int64
    while{ dr <= 1.int64 }
      df := -1.int64
      while{ df <= 1.int64 }
        if !(dr == 0.int64 && df == 0.int64) then
          nf := (wk % 8.int64) + df
          nr := (wk / 8.int64) + dr
          if nf >= 0.int64 && nf <= 7.int64 && nr >= 0.int64 && nr <= 7.int64 then
            s := nr * 8.int64 + nf
            if !(s == psq || kpk-dist(s, bk) <= 1.int64) then
              acc := acc.or(ca-get64(kpk, kpk-idx(1.int64, s, bk, psq)))
        df := df + 1.int64
      dr := dr + 1.int64
    if (psq / 8.int64) < 6.int64 then
      if (psq + 8.int64) != wk && (psq + 8.int64) != bk then
        acc := acc.or(ca-get64(kpk, kpk-idx(1.int64, wk, bk, psq + 8.int64)))
        if (psq / 8.int64) == 1.int64 && (psq + 16.int64) != wk && (psq + 16.int64) != bk then
          acc := acc.or(ca-get64(kpk, kpk-idx(1.int64, wk, bk, psq + 16.int64)))
    if acc.and(4.int64) != 0.int64 then return 4.int64
    if acc.and(1.int64) != 0.int64 then return 1.int64
    return 2.int64
  dr := -1.int64
  while{ dr <= 1.int64 }
    df := -1.int64
    while{ df <= 1.int64 }
      if !(dr == 0.int64 && df == 0.int64) then
        nf := (bk % 8.int64) + df
        nr := (bk / 8.int64) + dr
        if nf >= 0.int64 && nf <= 7.int64 && nr >= 0.int64 && nr <= 7.int64 then
          s := nr * 8.int64 + nf
          if !(s == psq || kpk-dist(s, wk) <= 1.int64 || kpk-pawn-attacks(psq, s)) then
            acc := acc.or(ca-get64(kpk, kpk-idx(0.int64, wk, s, psq)))
      df := df + 1.int64
    dr := dr + 1.int64
  if acc.and(2.int64) != 0.int64 then return 2.int64
  if acc.and(1.int64) != 0.int64 then return 1.int64
  4.int64

pub fun kpk-init(kpk : int64)
  var stm := 0.int64
  var wk := 0.int64
  var bk := 0.int64
  var f := 0.int64
  var r := 0.int64
  var psq := 0.int64
  var i := 0.int64
  var it := 0.int64
  var changed := 1.int64
  var v := 0.int64
  stm := 0.int64
  while{ stm < 2.int64 }
    wk := 0.int64
    while{ wk < 64.int64 }
      bk := 0.int64
      while{ bk < 64.int64 }
        f := 0.int64
        while{ f < 4.int64 }
          r := 1.int64
          while{ r < 7.int64 }
            psq := r * 8.int64 + f
            ca-set64(kpk, kpk-idx(stm, wk, bk, psq), kpk-initial(stm, wk, bk, psq))
            r := r + 1.int64
          f := f + 1.int64
        bk := bk + 1.int64
      wk := wk + 1.int64
    stm := stm + 1.int64
  it := 0.int64
  changed := 1.int64
  while{ changed != 0.int64 && it < 200.int64 }
    changed := 0.int64
    stm := 0.int64
    while{ stm < 2.int64 }
      wk := 0.int64
      while{ wk < 64.int64 }
        bk := 0.int64
        while{ bk < 64.int64 }
          f := 0.int64
          while{ f < 4.int64 }
            r := 1.int64
            while{ r < 7.int64 }
              psq := r * 8.int64 + f
              i := kpk-idx(stm, wk, bk, psq)
              if ca-get64(kpk, i) == 1.int64 then
                v := kpk-classify(kpk, stm, wk, bk, psq)
                ca-set64(kpk, i, v)
                if v != 1.int64 then changed := 1.int64
              r := r + 1.int64
            f := f + 1.int64
          bk := bk + 1.int64
        wk := wk + 1.int64
      stm := stm + 1.int64
    it := it + 1.int64
  i := 0.int64
  while{ i < 196608.int64 }
    if ca-get64(kpk, i) == 1.int64 then ca-set64(kpk, i, 2.int64)
    i := i + 1.int64

pub fun flip-rank(sq : int64) : int64
  (7.int64 - sq / 8.int64) * 8.int64 + sq % 8.int64

pub fun flip-file(sq : int64) : int64
  (7.int64 - sq % 8.int64) + (sq / 8.int64) * 8.int64

// true si le camp fort (celui du pion) gagne. strong/stm/wk/bk/pp facon Pomar.
pub fun kpk-probe(kpk : int64, strong : int64, stm : int64, wk0 : int64, bk0 : int64, p0 : int64) : bool
  var wk := wk0
  var bk := bk0
  var pp := p0
  if strong == 1.int64 then
    wk := flip-rank(wk)
    bk := flip-rank(bk)
    pp := flip-rank(pp)
  val us = if stm == strong then 0.int64 else 1.int64
  if (pp % 8.int64) > 3.int64 then
    wk := flip-file(wk)
    bk := flip-file(bk)
    pp := flip-file(pp)
  ca-get64(kpk, kpk-idx(us, wk, bk, pp)) == 4.int64

// ---- construction des tables d'evaluation (froid, facon eval_init /
// evaltab_init de Pomar) ---------------------------------------------------

pub fun absi64(x : int64) : int64
  if x < 0.int64 then 0.int64 - x else x

pub fun build-eval(t : tables)
  val lp = pmg-list()
  val lg = peg-list()
  var i := 0
  var pt := 0
  var sq := 0
  var idx := 0
  var f := 0
  var r := 0
  var fb := 0.int64
  var aj := 0.int64
  var lightv := 0.int64
  var a := 0
  var b := 0
  var dr := 0
  var df := 0
  var adr := 0
  var adf := 0
  var mx := 0
  var c := 0
  var s2 := 0
  var pm := 0.int64
  var ff := 0.int64
  var os := 0.int64
  i := 0
  while{ i < 493 }
    sb(t.pmg, i, nth64(lp, i))
    sb(t.peg, i, nth64(lg, i))
    i := i + 1
  pt := 0
  while{ pt < 6 }
    sq := 0
    while{ sq < 64 }
      idx := (7 - sq / 8) * 8 + (sq % 8)
      sb(t.pstmg, pt * 64 + sq, gb(t.pmg, pt * 64 + idx))
      sb(t.psteg, pt * 64 + sq, gb(t.peg, pt * 64 + idx))
      sb(t.pstmg, (pt + 6) * 64 + sq, 0.int64 - gb(t.pmg, pt * 64 + sq))
      sb(t.psteg, (pt + 6) * 64 + sq, 0.int64 - gb(t.peg, pt * 64 + sq))
      sq := sq + 1
    pt := pt + 1
  f := 0
  while{ f < 8 }
    fb := 0.int64
    r := 0
    while{ r < 8 }
      fb := fb.or((1.int64).shl(r * 8 + f))
      r := r + 1
    sb(t.filebb, f, fb)
    f := f + 1
  f := 0
  while{ f < 8 }
    aj := 0.int64
    if f > 0 then aj := aj.or(gb(t.filebb, f - 1))
    if f < 7 then aj := aj.or(gb(t.filebb, f + 1))
    sb(t.adjf, f, aj)
    f := f + 1
  lightv := 0.int64
  sq := 0
  while{ sq < 64 }
    if ((sq / 8 + (sq % 8)) % 2) == 1 then lightv := lightv.or((1.int64).shl(sq))
    sq := sq + 1
  sb(t.light, 0, lightv)
  a := 0
  while{ a < 64 }
    b := 0
    while{ b < 64 }
      dr := a / 8 - b / 8
      df := (a % 8) - (b % 8)
      adr := (if dr < 0 then 0 - dr else dr)
      adf := (if df < 0 then 0 - df else df)
      mx := (if adr > adf then adr else adf)
      si(t.kdist, a * 64 + b, mx)
      b := b + 1
    a := a + 1
  c := 0
  while{ c < 2 }
    sq := 0
    while{ sq < 64 }
      pm := 0.int64
      ff := 0.int64
      os := 0.int64
      f := sq % 8
      s2 := 0
      while{ s2 < 64 }
        val ahead = if c == 0 then (s2 / 8) > (sq / 8) else (s2 / 8) < (sq / 8)
        if ahead then
          if (s2 % 8) == f then ff := ff.or((1.int64).shl(s2))
          if absi64(int64((s2 % 8) - f)) == 1.int64 then os := os.or((1.int64).shl(s2))
          if absi64(int64((s2 % 8) - f)) <= 1.int64 then pm := pm.or((1.int64).shl(s2))
        s2 := s2 + 1
      sb(t.pmask, c * 64 + sq, pm)
      sb(t.ffile, c * 64 + sq, ff)
      sb(t.ospan, c * 64 + sq, os)
      sq := sq + 1
    c := c + 1
  si(t.phinc, 0, 0)
  si(t.phinc, 1, 1)
  si(t.phinc, 2, 1)
  si(t.phinc, 3, 2)
  si(t.phinc, 4, 4)
  si(t.phinc, 5, 0)
  si(t.eflags, 6, 1)
  kpk-init(t.kpk)


// ---- evaluation classique (portage fidele de eval.pmr / pst.pmr) --------
// Convention Pomar : centipions, valeur finale du point de vue du camp au
// trait. mg/eg/phase sont recalcules depuis le plateau : chez Pomar ils
// sont maintenus en incremental par add/remove_piece, et son controle
// `verify` les recalcule exactement ainsi (sommes case par case) — chemins
// identiques par construction. Le cache de pions de Pomar (cle pawn_key)
// est une pure memoisation : ev-pawn-terms est appele directement, le
// resultat est le meme. Les fonctions optionnelles dev_* sont portees
// aussi, avec les memes defauts que Pomar (toutes a faux sauf dev_kpk) :
// eflags 0=backward 1=rookpass 2=candidate 3=holes 4=drawish 5=kingact 6=kpk.
// Indices des parametres (pst.pmr) : MOBN 384, MOBB 393, MOBR 407,
// MOBQ 422, PASS 450, PASSFREE 458, PASS_KOWN 466, PASS_KENEMY 467,
// DOUBLED 468, ISOLATED 469, CONNECTED 470, ROOK_OPEN 478, ROOK_SEMI 479,
// ROOK7 480, OUTPOST_N 481, OUTPOST_B 482, THREAT_PAWN 483,
// THREAT_MINOR 484, SHIELD 485, KING_SEMIOPEN 486, KATT 487, BPAIR 491,
// TEMPO 492.

pub fun ev-insufficient(cx : int64) : bool
  val pieces = ca-get64(cx, 16.int64)
  val light = ca-get64(ca-get64(cx, 36.int64), 0.int64)
  val heavy = ca-get64(pieces, 0.int64).or(ca-get64(pieces, 6.int64)).or(ca-get64(pieces, 3.int64)).or(ca-get64(pieces, 9.int64)).or(ca-get64(pieces, 4.int64)).or(ca-get64(pieces, 10.int64))
  if heavy != 0.int64 then return False
  if int64(ca-get64(pieces, 14.int64).popcount) <= 3.int64 then return True
  if ca-get64(pieces, 1.int64).or(ca-get64(pieces, 7.int64)) != 0.int64 then return False
  val bishops = ca-get64(pieces, 2.int64).or(ca-get64(pieces, 8.int64))
  bishops.and(light) == 0.int64 || bishops.and(light.not) == 0.int64

// Termes ne dependant que des pions (point de vue des Blancs).
// Retourne (mg, eg, passers blancs, passers noirs).
pub fun ev-pawn-terms(cx : int64) : div (int64, int64, int64, int64)
  val pieces = ca-get64(cx, 16.int64)
  val pmg = ca-get64(cx, 25.int64)
  val peg = ca-get64(cx, 26.int64)
  val filebb = ca-get64(cx, 29.int64)
  val adjf = ca-get64(cx, 30.int64)
  val pmask = ca-get64(cx, 31.int64)
  val ffile = ca-get64(cx, 32.int64)
  val ospan = ca-get64(cx, 33.int64)
  val pawn = ca-get64(cx, 2.int64)
  val bitb = ca-get64(cx, 12.int64)
  val eflags = ca-get64(cx, 37.int64)
  var mg := 0.int64
  var eg := 0.int64
  var pass0 := 0.int64
  var pass1 := 0.int64
  var c := 0.int64
  var s := 0.int64
  var them := 0.int64
  var own := 0.int64
  var enemy := 0.int64
  var bb := 0.int64
  var sq := 0.int64
  var f := 0.int64
  var rr := 0.int64
  var msk2 := 0.int64
  var nopp := 0.int64
  var nsup := 0.int64
  c := 0.int64
  while{ c < 2.int64 }
    s := 1.int64 - 2.int64 * c
    them := 1.int64 - c
    own := ca-get64(pieces, c * 6.int64)
    enemy := ca-get64(pieces, them * 6.int64)
    bb := own
    while{ bb != 0.int64 }
      sq := int64(bb.ctz)
      bb := bb.and(bb - 1.int64)
      f := sq % 8.int64
      rr := sq / 8.int64
      if c == 1.int64 then rr := 7.int64 - rr
      if int64(ca-get64(filebb, f).and(own).popcount) > 1.int64 then
        mg := mg + s * ca-get64(pmg, 468.int64)
        eg := eg + s * ca-get64(peg, 468.int64)
      if ca-get64(adjf, f).and(own) == 0.int64 then
        mg := mg + s * ca-get64(pmg, 469.int64)
        eg := eg + s * ca-get64(peg, 469.int64)
      if ca-get64(adjf, f).and(own) != 0.int64 then
        msk2 := ca-get64(adjf, f).and((255.int64).shl(int(sq / 8.int64 * 8.int64)))
        if msk2.and(own) != 0.int64 || ca-get64(pawn, them * 64.int64 + sq).and(own) != 0.int64 then
          mg := mg + s * ca-get64(pmg, 470.int64 + rr)
          eg := eg + s * ca-get64(peg, 470.int64 + rr)
      if ca-get64(eflags, 0.int64) == 1.int64 && rr < 6.int64 && ca-get64(adjf, f).and(own) != 0.int64 then
        if ca-get64(adjf, f).and(ca-get64(pmask, c * 64.int64 + sq).not).and(own) == 0.int64 then
          if ca-get64(pawn, c * 64.int64 + sq + 8.int64 * s).and(enemy) != 0.int64 then
            mg := mg - s * 8.int64
            eg := eg - s * 10.int64
      if ca-get64(eflags, 2.int64) == 1.int64 && ca-get64(pmask, c * 64.int64 + sq).and(enemy) != 0.int64 && ca-get64(ffile, c * 64.int64 + sq).and(enemy) == 0.int64 then
        nopp := int64(ca-get64(ospan, c * 64.int64 + sq).and(enemy).popcount)
        nsup := int64(ca-get64(adjf, f).and(ca-get64(ffile, c * 64.int64 + sq).not).and(own).popcount) - int64(ca-get64(ospan, c * 64.int64 + sq).and(own).popcount)
        if nsup >= nopp then
          mg := mg + s * (3.int64 * rr)
          eg := eg + s * (6.int64 * rr)
      if ca-get64(pmask, c * 64.int64 + sq).and(enemy) == 0.int64 then
        if c == 0.int64 then pass0 := pass0.or(ca-get64(bitb, sq))
        if c == 1.int64 then pass1 := pass1.or(ca-get64(bitb, sq))
        mg := mg + s * ca-get64(pmg, 450.int64 + rr)
        eg := eg + s * ca-get64(peg, 450.int64 + rr)
    c := c + 1.int64
  (mg, eg, pass0, pass1)

// Finales souvent nulles (seulement si dev_drawish, defaut faux).
pub fun ev-drawish(cx : int64, strong : int64, npm0 : int64, npm1 : int64) : int64
  val pieces = ca-get64(cx, 16.int64)
  val filebb = ca-get64(cx, 29.int64)
  val kdist = ca-get64(cx, 34.int64)
  val light = ca-get64(ca-get64(cx, 36.int64), 0.int64)
  val bitb = ca-get64(cx, 12.int64)
  var sf := 64.int64
  val weak = 1.int64 - strong
  val spawns = ca-get64(pieces, strong * 6.int64)
  val ps = int64(spawns.popcount)
  val pw = int64(ca-get64(pieces, weak * 6.int64).popcount)
  val npm-strong = if strong == 0.int64 then npm0 else npm1
  val npm-weak = if strong == 0.int64 then npm1 else npm0
  if npm-strong == 3.int64 && int64(ca-get64(pieces, strong * 6.int64 + 2.int64).popcount) == 1.int64 && npm-weak == 0.int64 && ps > 0.int64 then
    if spawns.and(ca-get64(filebb, 0.int64).not) == 0.int64 || spawns.and(ca-get64(filebb, 7.int64).not) == 0.int64 then
      val prom = if spawns.and(ca-get64(filebb, 0.int64)) != 0.int64 then (if strong == 0.int64 then 56.int64 else 0.int64) else (if strong == 0.int64 then 63.int64 else 7.int64)
      val wk = int64(ca-get64(pieces, weak * 6.int64 + 5.int64).ctz)
      val slight = ca-get64(pieces, strong * 6.int64 + 2.int64).and(light) != 0.int64
      val plight = light.and(ca-get64(bitb, prom)) != 0.int64
      if slight != plight then
        if ca-get64(kdist, wk * 64.int64 + prom) <= 1.int64 then return 0.int64
  if int64(ca-get64(pieces, 2.int64).popcount) == 1.int64 && int64(ca-get64(pieces, 8.int64).popcount) == 1.int64 then
    val wdark = ca-get64(pieces, 2.int64).and(light) == 0.int64
    val bdark = ca-get64(pieces, 8.int64).and(light) == 0.int64
    if wdark != bdark then sf := 48.int64
  if npm-strong == npm-weak && (ps - pw) == 1.int64 then
    val allp = spawns.or(ca-get64(pieces, weak * 6.int64))
    val left = ca-get64(filebb, 0.int64).or(ca-get64(filebb, 1.int64)).or(ca-get64(filebb, 2.int64)).or(ca-get64(filebb, 3.int64))
    val right = ca-get64(filebb, 4.int64).or(ca-get64(filebb, 5.int64)).or(ca-get64(filebb, 6.int64)).or(ca-get64(filebb, 7.int64))
    if allp.and(left) == 0.int64 || allp.and(right) == 0.int64 then
      if sf > 40.int64 then sf := 40.int64
  sf

pub fun ev-attacks(cx : int64, pt : int64, sq : int64, occ : int64) : int64
  if pt == 1.int64 then return ca-get64(ca-get64(cx, 0.int64), sq)
  if pt == 2.int64 then return bishop-attacks(ca-get64(cx, 7.int64), ca-get64(cx, 8.int64), ca-get64(cx, 9.int64), ca-get64(cx, 10.int64), sq, occ)
  if pt == 3.int64 then return rook-attacks(ca-get64(cx, 3.int64), ca-get64(cx, 4.int64), ca-get64(cx, 5.int64), ca-get64(cx, 6.int64), sq, occ)
  rook-attacks(ca-get64(cx, 3.int64), ca-get64(cx, 4.int64), ca-get64(cx, 5.int64), ca-get64(cx, 6.int64), sq, occ).or(bishop-attacks(ca-get64(cx, 7.int64), ca-get64(cx, 8.int64), ca-get64(cx, 9.int64), ca-get64(cx, 10.int64), sq, occ))

// Une case est un "trou" si aucun pion propre ne la defend (dev_holes).
pub fun ev-is-hole(cx : int64, c : int64, f : int64, rr : int64) : bool
  val pieces = ca-get64(cx, 16.int64)
  val pmask = ca-get64(cx, 31.int64)
  val adjf = ca-get64(cx, 30.int64)
  val hsq : int64 = if c == 0.int64 then rr * 8.int64 + f else (7.int64 - rr) * 8.int64 + f
  var owndef := ca-get64(adjf, f).and(ca-get64(pieces, c * 6.int64))
  owndef := owndef.and(ca-get64(pmask, c * 64.int64 + hsq).not)
  owndef := owndef.and((255.int64).shl(int(hsq / 8.int64 * 8.int64)).not)
  owndef == 0.int64

// Evaluation complete, du point de vue du camp au trait (comme Pomar).
pub noinline fun evaluate(cx : int64) : div int64
  val pieces = ca-get64(cx, 16.int64)
  val board = ca-get64(cx, 17.int64)
  val meta = ca-get64(cx, 18.int64)
  val pmg = ca-get64(cx, 25.int64)
  val peg = ca-get64(cx, 26.int64)
  val pstmg = ca-get64(cx, 27.int64)
  val psteg = ca-get64(cx, 28.int64)
  val filebb = ca-get64(cx, 29.int64)
  val pmask = ca-get64(cx, 31.int64)
  val ffile = ca-get64(cx, 32.int64)
  val ospan = ca-get64(cx, 33.int64)
  val kdist = ca-get64(cx, 34.int64)
  val kpk = ca-get64(cx, 35.int64)
  val light = ca-get64(ca-get64(cx, 36.int64), 0.int64)
  val eflags = ca-get64(cx, 37.int64)
  val phinc = ca-get64(cx, 38.int64)
  val pawn = ca-get64(cx, 2.int64)
  val kinga = ca-get64(cx, 1.int64)
  val bitb = ca-get64(cx, 12.int64)
  var mg := 0.int64
  var eg := 0.int64
  var phase := 0.int64
  var sq := 0.int64
  var pc := 0.int64
  var c := 0.int64
  var s := 0.int64
  var them := 0.int64
  var ownp := 0.int64
  var enemyp := 0.int64
  var pt := 0.int64
  var bb := 0.int64
  var att := 0.int64
  var mob := 0.int64
  var z := 0.int64
  var attackers := 0.int64
  var kc1 := 0.int64
  var kc2 := 0.int64
  var kc3 := 0.int64
  var kc4 := 0.int64
  var cnt := 0.int64
  var rr := 0.int64
  var f := 0.int64
  var unitsmg := 0.int64
  var unitseg := 0.int64
  var w := 0.int64
  var sqf := 0.int64
  var kk := 0.int64
  var r2 := 0.int64
  var rank1 := 0.int64
  var rank2 := 0.int64
  var kf := 0.int64
  var kend := 0.int64
  var sf := 64.int64
  var npm0 := 0.int64
  var npm1 := 0.int64
  var strong := 0.int64
  var ph := 0.int64
  var v := 0.int64
  var fr := 0.int64
  var sqp := 0.int64
  var holes := 0.int64
  var ksum := 0.int64
  var hsq := 0.int64
  if ev-insufficient(cx) then return 0.int64
  // KPK exacte : roi + un seul pion contre roi (dev_kpk, defaut vrai)
  if ca-get64(eflags, 6.int64) == 1.int64 && int64(ca-get64(pieces, 14.int64).popcount) == 3.int64 then
    if int64(ca-get64(pieces, 0.int64).or(ca-get64(pieces, 6.int64)).popcount) == 1.int64 then
      val kc : int64 = if ca-get64(pieces, 0.int64) != 0.int64 then 0.int64 else 1.int64
      val ksq2 : int64 = if kc == 0.int64 then int64(ca-get64(pieces, 0.int64).ctz) else int64(ca-get64(pieces, 6.int64).ctz)
      val side0 = ca-get64(meta, 0.int64)
      val wk = int64(ca-get64(pieces, kc * 6.int64 + 5.int64).ctz)
      val bk = int64(ca-get64(pieces, (1.int64 - kc) * 6.int64 + 5.int64).ctz)
      if !kpk-probe(kpk, kc, side0, wk, bk, ksq2) then return 0.int64
  // materiel + PST + phase, depuis le plateau
  sq := 0.int64
  while{ sq < 64.int64 }
    pc := ca-get64(board, sq)
    if pc != 12.int64 then
      mg := mg + ca-get64(pstmg, pc * 64.int64 + sq)
      eg := eg + ca-get64(psteg, pc * 64.int64 + sq)
      phase := phase + ca-get64(phinc, pc % 6.int64)
    sq := sq + 1.int64
  val occ = ca-get64(pieces, 14.int64)
  val wp = ca-get64(pieces, 0.int64)
  val bp = ca-get64(pieces, 6.int64)
  val pawnatt0 = wp.and(ca-get64(filebb, 0.int64).not).shl(7).or(wp.and(ca-get64(filebb, 7.int64).not).shl(9))
  val pawnatt1 = bp.and(ca-get64(filebb, 0.int64).not).shr(9).or(bp.and(ca-get64(filebb, 7.int64).not).shr(7))
  val ksq0 = int64(ca-get64(pieces, 5.int64).ctz)
  val ksq1 = int64(ca-get64(pieces, 11.int64).ctz)
  val (pmg2, peg2, pass0, pass1) = ev-pawn-terms(cx)
  mg := mg + pmg2
  eg := eg + peg2
  c := 0.int64
  while{ c < 2.int64 }
    s := 1.int64 - 2.int64 * c
    them := 1.int64 - c
    ownp := ca-get64(pieces, c * 6.int64)
    enemyp := ca-get64(pieces, them * 6.int64)
    val ksqc = if c == 0.int64 then ksq0 else ksq1
    val ksqt = if them == 0.int64 then ksq0 else ksq1
    val pawnattc = if c == 0.int64 then pawnatt0 else pawnatt1
    val pawnattt = if them == 0.int64 then pawnatt0 else pawnatt1
    val kzone = ca-get64(kinga, ksqt).or(ca-get64(bitb, ksqt))
    val eheavy = ca-get64(pieces, them * 6.int64 + 3.int64).or(ca-get64(pieces, them * 6.int64 + 4.int64))
    attackers := 0.int64
    kc1 := 0.int64
    kc2 := 0.int64
    kc3 := 0.int64
    kc4 := 0.int64
    pt := 1.int64
    while{ pt <= 4.int64 }
      bb := ca-get64(pieces, c * 6.int64 + pt)
      while{ bb != 0.int64 }
        sq := int64(bb.ctz)
        bb := bb.and(bb - 1.int64)
        att := ev-attacks(cx, pt, sq, occ)
        mob := int64(att.and(ca-get64(pieces, 12.int64 + c).or(pawnattt).not).popcount)
        if pt == 1.int64 then
          mg := mg + s * ca-get64(pmg, 384.int64 + mob)
          eg := eg + s * ca-get64(peg, 384.int64 + mob)
        if pt == 2.int64 then
          mg := mg + s * ca-get64(pmg, 393.int64 + mob)
          eg := eg + s * ca-get64(peg, 393.int64 + mob)
        if pt == 3.int64 then
          mg := mg + s * ca-get64(pmg, 407.int64 + mob)
          eg := eg + s * ca-get64(peg, 407.int64 + mob)
        if pt == 4.int64 then
          mg := mg + s * ca-get64(pmg, 422.int64 + mob)
          eg := eg + s * ca-get64(peg, 422.int64 + mob)
        z := int64(att.and(kzone).popcount)
        if z > 0.int64 then
          attackers := attackers + 1.int64
          if pt == 1.int64 then kc1 := kc1 + z
          if pt == 2.int64 then kc2 := kc2 + z
          if pt == 3.int64 then kc3 := kc3 + z
          if pt == 4.int64 then kc4 := kc4 + z
        if pt == 1.int64 || pt == 2.int64 then
          cnt := int64(att.and(eheavy).popcount)
          if cnt > 0.int64 then
            mg := mg + s * cnt * ca-get64(pmg, 484.int64)
            eg := eg + s * cnt * ca-get64(peg, 484.int64)
          rr := sq / 8.int64
          if c == 1.int64 then rr := 7.int64 - rr
          if rr >= 3.int64 && rr <= 5.int64 then
            if ca-get64(pawn, them * 64.int64 + sq).and(ownp) != 0.int64 && ca-get64(ospan, c * 64.int64 + sq).and(enemyp) == 0.int64 then
              if pt == 1.int64 then
                mg := mg + s * ca-get64(pmg, 481.int64)
                eg := eg + s * ca-get64(peg, 481.int64)
              if pt == 2.int64 then
                mg := mg + s * ca-get64(pmg, 482.int64)
                eg := eg + s * ca-get64(peg, 482.int64)
        if pt == 3.int64 then
          f := sq % 8.int64
          if ca-get64(filebb, f).and(ownp) == 0.int64 then
            if ca-get64(filebb, f).and(enemyp) == 0.int64 then
              mg := mg + s * ca-get64(pmg, 478.int64)
              eg := eg + s * ca-get64(peg, 478.int64)
            if ca-get64(filebb, f).and(enemyp) != 0.int64 then
              mg := mg + s * ca-get64(pmg, 479.int64)
              eg := eg + s * ca-get64(peg, 479.int64)
          rr := sq / 8.int64
          if c == 1.int64 then rr := 7.int64 - rr
          if rr == 6.int64 then
            mg := mg + s * ca-get64(pmg, 480.int64)
            eg := eg + s * ca-get64(peg, 480.int64)
      pt := pt + 1.int64
    if attackers >= 2.int64 then
      unitsmg := ca-get64(pmg, 487.int64) * kc1 + ca-get64(pmg, 488.int64) * kc2 + ca-get64(pmg, 489.int64) * kc3 + ca-get64(pmg, 490.int64) * kc4
      unitseg := ca-get64(peg, 487.int64) * kc1 + ca-get64(peg, 488.int64) * kc2 + ca-get64(peg, 489.int64) * kc3 + ca-get64(peg, 490.int64) * kc4
      mg := mg + s * unitsmg * attackers / 4.int64
      eg := eg + s * unitseg * attackers / 4.int64
    cnt := int64(pawnattc.and(ca-get64(pieces, 12.int64 + them).and(enemyp.or(ca-get64(pieces, them * 6.int64 + 5.int64)).not)).popcount)
    if cnt > 0.int64 then
      mg := mg + s * cnt * ca-get64(pmg, 483.int64)
      eg := eg + s * cnt * ca-get64(peg, 483.int64)
    if int64(ca-get64(pieces, c * 6.int64 + 2.int64).popcount) >= 2.int64 then
      mg := mg + s * ca-get64(pmg, 491.int64)
      eg := eg + s * ca-get64(peg, 491.int64)
    bb := (if c == 0.int64 then pass0 else pass1)
    while{ bb != 0.int64 }
      sq := int64(bb.ctz)
      bb := bb.and(bb - 1.int64)
      rr := sq / 8.int64
      if c == 1.int64 then rr := 7.int64 - rr
      if ca-get64(ffile, c * 64.int64 + sq).and(occ) == 0.int64 then
        mg := mg + s * ca-get64(pmg, 458.int64 + rr)
        eg := eg + s * ca-get64(peg, 458.int64 + rr)
      w := rr - 2.int64
      if w < 0.int64 then w := 0.int64
      if w > 0.int64 then
        sqf := sq + 8.int64 * s
        mg := mg + s * ca-get64(kdist, ksqc * 64.int64 + sqf) * w * ca-get64(pmg, 466.int64)
        eg := eg + s * ca-get64(kdist, ksqc * 64.int64 + sqf) * w * ca-get64(peg, 466.int64)
        mg := mg + s * ca-get64(kdist, ksqt * 64.int64 + sqf) * w * ca-get64(pmg, 467.int64)
        eg := eg + s * ca-get64(kdist, ksqt * 64.int64 + sqf) * w * ca-get64(peg, 467.int64)
    // abri du roi
    kk := ksqc
    f := kk % 8.int64
    rr := kk / 8.int64
    if c == 1.int64 then rr := 7.int64 - rr
    if rr <= 1.int64 then
      rank1 := (255.int64).shl(int((kk / 8.int64 + s) * 8.int64))
      r2 := (kk / 8.int64) + 2.int64 * s
      if r2 < 0.int64 then r2 := 0.int64
      if r2 > 7.int64 then r2 := 7.int64
      rank2 := (255.int64).shl(int(r2 * 8.int64))
      cnt := int64(ca-get64(pmask, c * 64.int64 + kk).and(ownp).and(rank1.or(rank2)).popcount)
      if cnt > 0.int64 then
        mg := mg + s * cnt * ca-get64(pmg, 485.int64)
        eg := eg + s * cnt * ca-get64(peg, 485.int64)
      kf := f - 1.int64
      if kf < 0.int64 then kf := 0.int64
      kend := f + 1.int64
      if kend > 7.int64 then kend := 7.int64
      while{ kf <= kend }
        if ca-get64(filebb, kf).and(ownp) == 0.int64 then
          mg := mg + s * ca-get64(pmg, 486.int64)
          eg := eg + s * ca-get64(peg, 486.int64)
        kf := kf + 1.int64
    c := c + 1.int64
  // dev_rookpass (defaut faux)
  if ca-get64(eflags, 1.int64) == 1.int64 then
    c := 0.int64
    while{ c < 2.int64 }
      s := 1.int64 - 2.int64 * c
      bb := ca-get64(pieces, c * 6.int64 + 3.int64)
      while{ bb != 0.int64 }
        sq := int64(bb.ctz)
        bb := bb.and(bb - 1.int64)
        fr := ca-get64(filebb, sq % 8.int64).and(pass0.or(pass1))
        while{ fr != 0.int64 }
          sqp := int64(fr.ctz)
          fr := fr.and(fr - 1.int64)
          if pass0.and(ca-get64(bitb, sqp)) != 0.int64 then
            if sq < sqp && rook-attacks(ca-get64(cx, 3.int64), ca-get64(cx, 4.int64), ca-get64(cx, 5.int64), ca-get64(cx, 6.int64), sq, occ).and(ca-get64(bitb, sqp)) != 0.int64 then
              mg := mg + s * 5.int64
              eg := eg + s * 20.int64
          if pass0.and(ca-get64(bitb, sqp)) == 0.int64 then
            if sq > sqp && rook-attacks(ca-get64(cx, 3.int64), ca-get64(cx, 4.int64), ca-get64(cx, 5.int64), ca-get64(cx, 6.int64), sq, occ).and(ca-get64(bitb, sqp)) != 0.int64 then
              mg := mg + s * 5.int64
              eg := eg + s * 20.int64
      c := c + 1.int64
  // dev_holes (defaut faux)
  if ca-get64(eflags, 3.int64) == 1.int64 then
    c := 0.int64
    while{ c < 2.int64 }
      s := 1.int64 - 2.int64 * c
      them := 1.int64 - c
      if ca-get64(pieces, them * 6.int64 + 1.int64).or(ca-get64(pieces, them * 6.int64 + 2.int64)) != 0.int64 then
        holes := 0.int64
        f := 2.int64
        while{ f < 6.int64 }
          rr := 2.int64
          while{ rr < 4.int64 }
            if ev-is-hole(cx, c, f, rr) then
              if c == 0.int64 then holes := holes.or(ca-get64(bitb, rr * 8.int64 + f))
              if c == 1.int64 then holes := holes.or(ca-get64(bitb, (7.int64 - rr) * 8.int64 + f))
            rr := rr + 1.int64
          f := f + 1.int64
        mg := mg - s * 4.int64 * int64(holes.popcount)
      c := c + 1.int64
  // dev_kingact (defaut faux)
  if ca-get64(eflags, 5.int64) == 1.int64 then
    c := 0.int64
    while{ c < 2.int64 }
      s := 1.int64 - 2.int64 * c
      val ksqc2 = if c == 0.int64 then ksq0 else ksq1
      bb := wp.or(bp)
      ksum := 0.int64
      cnt := 0.int64
      while{ bb != 0.int64 }
        sq := int64(bb.ctz)
        bb := bb.and(bb - 1.int64)
        ksum := ksum + ca-get64(kdist, ksqc2 * 64.int64 + sq)
        cnt := cnt + 1.int64
      if cnt > 0.int64 then eg := eg - s * (2.int64 * ksum / cnt)
      c := c + 1.int64
  // tempo
  if ca-get64(meta, 0.int64) == 0.int64 then
    mg := mg + ca-get64(pmg, 492.int64)
    eg := eg + ca-get64(peg, 492.int64)
  if ca-get64(meta, 0.int64) == 1.int64 then
    mg := mg - ca-get64(pmg, 492.int64)
    eg := eg - ca-get64(peg, 492.int64)
  // facteur d'echelle de finale
  sf := 64.int64
  npm0 := 3.int64 * int64(ca-get64(pieces, 1.int64).popcount) + 3.int64 * int64(ca-get64(pieces, 2.int64).popcount) + 5.int64 * int64(ca-get64(pieces, 3.int64).popcount) + 9.int64 * int64(ca-get64(pieces, 4.int64).popcount)
  npm1 := 3.int64 * int64(ca-get64(pieces, 7.int64).popcount) + 3.int64 * int64(ca-get64(pieces, 8.int64).popcount) + 5.int64 * int64(ca-get64(pieces, 9.int64).popcount) + 9.int64 * int64(ca-get64(pieces, 10.int64).popcount)
  if npm0 == 3.int64 && npm1 == 3.int64 && int64(ca-get64(pieces, 2.int64).popcount) == 1.int64 && int64(ca-get64(pieces, 8.int64).popcount) == 1.int64 then
    val wdark = ca-get64(pieces, 2.int64).and(light) == 0.int64
    val bdark = ca-get64(pieces, 8.int64).and(light) == 0.int64
    if wdark != bdark then sf := 32.int64
  strong := (if eg > 0.int64 then 0.int64 else 1.int64)
  val npmstrong = if strong == 0.int64 then npm0 else npm1
  val npmweak = if strong == 0.int64 then npm1 else npm0
  if ca-get64(pieces, strong * 6.int64) == 0.int64 && (npmstrong - npmweak) <= 3.int64 then sf := 8.int64
  if ca-get64(eflags, 4.int64) == 1.int64 && sf == 64.int64 then sf := ev-drawish(cx, strong, npm0, npm1)
  ph := (if phase < 24.int64 then phase else 24.int64)
  v := tdiv(mg * ph * 64.int64 + eg * sf * (24.int64 - ph), 24.int64 * 64.int64)
  if ca-get64(meta, 0.int64) == 1.int64 then v := 0.int64 - v
  v

// ---- banc d'evaluation : les 24 positions de reference ------------------
// Valeurs attendues : banc d'evaluation de SYBIL-Pomar v2
// (logs/eval_compare_v2.txt : v2 = v1 = Fortran 0.6.0, ecarts 0/24),
// reverifiees le 25 dec. 2026 en relancant le binaire v2 (`evalfen`).

pub fun eval-list() : list<(string, int64)>
  [ ("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", 10.int64),
    ("rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1", -42.int64),
    ("r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", 31.int64),
    ("8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1", -1.int64),
    ("r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1", 126.int64),
    ("rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8", 68.int64),
    ("r4rk1/1pp1qppp/p1np1n2/2b1p1B1/2B1P3/P1NP1N2/1PP1QPPP/R4RK1 w - - 0 10", 395.int64),
    ("r1bqkb1r/pppp1ppp/2n2n2/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 4 4", 5.int64),
    ("2r3k1/pp3ppp/2n1b3/3p4/3P4/2N1B3/PP3PPP/2R3K1 w - - 0 1", 10.int64),
    ("6k1/5ppp/8/3pP3/3P4/8/5PPP/6K1 w - - 0 1", 127.int64),
    ("8/4k3/8/3P4/8/8/8/4K3 w - - 0 1", 0.int64),
    ("8/8/4k3/8/3P4/8/8/4K3 b - - 0 1", 0.int64),
    ("8/P7/8/8/8/8/k6K/8 w - - 0 1", 508.int64),
    ("8/8/8/8/8/5k2/5p2/5K2 b - - 0 1", 406.int64),
    ("4k3/8/8/8/8/8/8/4K2R w K - 0 1", 531.int64),
    ("3qk3/8/8/8/8/8/8/3QK3 w - - 0 1", 4.int64),
    ("8/2P5/8/8/8/7k/8/6K1 w - - 0 1", 436.int64),
    ("r1bqk2r/pppp1ppp/2n2n2/2B1p3/2B1P3/5N2/PPPP1PPP/RNBQK2R b KQkq - 4 4", -770.int64),
    ("4k3/1P6/8/8/8/8/6p1/4K3 w - - 0 1", 38.int64),
    ("8/8/3k4/8/8/3K4/3P4/8 b - - 0 1", 0.int64),
    ("5rk1/1pp1qppp/p1np1n2/2b1p1B1/2B1P3/P1NP1N2/1PP1QPPP/R4RK1 b - - 0 1", -854.int64),
    ("8/8/8/2k5/8/2K5/2P5/8 w - - 0 1", 0.int64),
    ("k7/8/8/8/8/8/P7/K7 w - - 0 1", 0.int64),
    ("7k/8/8/8/8/8/7P/7K b - - 0 1", 0.int64) ]

pub fun evalsuite-run(t : tables, xs : list<(string, int64)>, fails : int) : <console,exn,div> int
  match xs
    Nil -> fails
    Cons(x, rest) ->
      val (fen, exp) = x
      val s = make-state(t)
      if !parse-fen(t, s, fen) then
        println("ECHEC FEN invalide | " ++ fen)
        evalsuite-run(t, rest, fails + 1)
      else
        val got = evaluate(make-cx(t, s))
        val ecart = got - exp
        if ecart == 0.int64 then
          println("OK  koka=" ++ got.show ++ " pomar=" ++ exp.show ++ " ecart=0 | " ++ fen)
          evalsuite-run(t, rest, fails)
        else
          println("ECHEC koka=" ++ got.show ++ " pomar=" ++ exp.show ++ " ecart=" ++ ecart.show ++ " | " ++ fen)
          evalsuite-run(t, rest, fails + 1)

pub fun evalbench-run(t : tables, xs : list<(string, int64)>, reps : int64, acc : int64, cnt : int64) : <exn,div> (int64, int64)
  match xs
    Nil -> (acc, cnt)
    Cons(x, rest) ->
      val (fen, _exp) = x
      val s = make-state(t)
      if !parse-fen(t, s, fen) then evalbench-run(t, rest, reps, acc, cnt)
      else
        val cx = make-cx(t, s)
        var j := 0.int64
        var a2 := acc
        while{ j < reps }
          a2 := a2 + evaluate(cx)
          j := j + 1.int64
        evalbench-run(t, rest, reps, a2, cnt + reps)

// ---- FEN (fidele a Pomar) --------------------------------------------

pub fun fen-piece(c : char) : int
  match c
    'P' -> 0
    'N' -> 1
    'B' -> 2
    'R' -> 3
    'Q' -> 4
    'K' -> 5
    'p' -> 6
    'n' -> 7
    'b' -> 8
    'r' -> 9
    'q' -> 10
    'k' -> 11
    _ -> -1

pub fun fen-digit(c : char) : int
  if c >= '1' && c <= '8' then c.int - '0'.int else 0

pub fun ior4(a : int, b : int)
  // froid (FEN seulement) : OU bit a bit sur petits entiers par arithmetique.
  var r := 0
  var bitv := 1
  var k := 0
  var aa := a
  var bb2 := b
  while{ k < 4 }
    if aa % 2 == 1 || bb2 % 2 == 1 then r := r + bitv
    aa := aa / 2
    bb2 := bb2 / 2
    bitv := bitv * 2
    k := k + 1
  r

pub fun parse-fen(t : tables, s : state, fen : string)
  val cx = make-cx(t, s)
  si(s.meta, 6, 0)
  si(s.meta, 7, 0)
  val fv = fen.vector
  val n = fen.count
  var i := 0
  var r := 7
  var f := 0
  while{ i < n && fv[i] != ' ' }
    val c = fv[i]
    val is-slash = (c == '/')
    val d = if is-slash then 0 else fen-digit(c)
    val pc = if is-slash || d > 0 then -1 else fen-piece(c)
    if pc >= 0 then add-piece(cx, int64(pc), int64(r * 8 + f))
    r := (if is-slash then r - 1 else r)
    f := (if is-slash then 0 else if d > 0 then f + d else if pc >= 0 then f + 1 else f)
    i := i + 1
  if r != 0 || f != 8 then return False
  if gb(s.pieces, 5).popcount != 1 then return False
  if gb(s.pieces, 11).popcount != 1 then return False
  i := i + 1
  if i < n then
    if fv[i] == 'b' then si(s.meta, 0, 1)
    if fv[i] == 'w' then si(s.meta, 0, 0)
    if fv[i] != 'b' && fv[i] != 'w' then return False
  i := i + 2
  while{ i < n && fv[i] != ' ' }
    val c2 = fv[i]
    if c2 == 'K' then
      if gi(s.board, 4) == 5 && gi(s.board, 7) == 3 then si(s.meta, 1, ior4(gi(s.meta, 1), 1))
    if c2 == 'Q' then
      if gi(s.board, 4) == 5 && gi(s.board, 0) == 3 then si(s.meta, 1, ior4(gi(s.meta, 1), 2))
    if c2 == 'k' then
      if gi(s.board, 60) == 11 && gi(s.board, 63) == 9 then si(s.meta, 1, ior4(gi(s.meta, 1), 4))
    if c2 == 'q' then
      if gi(s.board, 60) == 11 && gi(s.board, 56) == 9 then si(s.meta, 1, ior4(gi(s.meta, 1), 8))
    i := i + 1
  i := i + 1
  if i < n then
    if fv[i] != '-' && i + 1 < n then
      val ef = fv[i].int - 'a'.int
      val er = fv[i + 1].int - '1'.int
      if ef >= 0 && ef <= 7 then
        if (gi(s.meta, 0) == 0 && er == 5) || (gi(s.meta, 0) == 1 && er == 2) then
          si(s.meta, 2, er * 8 + ef)
          if gb(t.pawn, (1 - gi(s.meta, 0)) * 64 + gi(s.meta, 2)).and(gb(s.pieces, gi(s.meta, 0) * 6)) == 0.int64 then si(s.meta, 2, -1)
  var j2 := i
  if j2 < n then j2 := (if fv[j2] == '-' then j2 + 2 else j2 + 3)
  var hm := 0
  var seen := False
  while{ j2 < n && fv[j2] >= '0' && fv[j2] <= '9' }
    hm := hm * 10 + (fv[j2].int - '0'.int)
    seen := True
    j2 := j2 + 1
  if seen then si(s.meta, 3, hm)
  j2 := j2 + 1
  var fm := 0
  var seen2 := False
  while{ j2 < n && fv[j2] >= '0' && fv[j2] <= '9' }
    fm := fm * 10 + (fv[j2].int - '0'.int)
    seen2 := True
    j2 := j2 + 1
  if seen2 then si(s.meta, 4, if fm < 1 then 1 else fm)
  ca-set64(ca-get64(cx, 18.int64), 6.int64, compute-key(cx))
  if is-attacked(cx, king-sq(cx, int64(1 - gi(s.meta, 0))), int64(gi(s.meta, 0))) then return False
  True
// ---- affichage des coups ----------------------------------------------

pub fun sq-name(sq : int) : string
  val f = sq % 8
  val r = sq / 8
  (97 + f).char.string ++ (49 + r).char.string

pub fun promo-char(k : int) : string
  match k
    0 -> "n"
    1 -> "b"
    2 -> "r"
    _ -> "q"

pub fun move-str(m : int64) : string
  val from = int(m.and(63.int64))
  val to = int(m.shr(6).and(63.int64))
  val flag = int(m.shr(12).and(15.int64))
  val base = sq-name(from) ++ sq-name(to)
  if flag >= 8 then base ++ promo-char(flag % 4) else base

pub fun suite-list() : list<(string, string, list<int64>)>
  [ ("Position initiale", "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1",
     [20.int64, 400.int64, 8902.int64, 197281.int64, 4865609.int64, 119060324.int64]),
    ("Kiwipete", "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1",
     [48.int64, 2039.int64, 97862.int64, 4085603.int64, 193690690.int64]),
    ("Position 3", "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1",
     [14.int64, 191.int64, 2812.int64, 43238.int64, 674624.int64, 11030083.int64]),
    ("Position 4", "r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1",
     [6.int64, 264.int64, 9467.int64, 422333.int64, 15833292.int64]),
    ("Position 5", "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8",
     [44.int64, 1486.int64, 62379.int64, 2103487.int64, 89941194.int64]),
    ("Position 6", "r4rk1/1pp1qppp/p1np1n2/2b1p1B1/2B1P3/P1NP1N2/1PP1QPPP/R4RK1 w - - 0 10",
     [47.int64, 1845.int64, 81467.int64, 3065277.int64, 131966677.int64]) ]


pub fun check-depths(cx : int64, exps : list<int64>, depth : int, limit : int64, acc : int64)
  match exps
    Nil -> (0, acc)
    Cons(e, rest) ->
      if e == 0.int64 || e > limit then (0, acc)
      else
        val got = perft(cx, int64(depth), 0.int64)
        val ok = (got == e)
        println("   perft " ++ depth.show ++ " = " ++ got.show ++ (if ok then "  OK" else "  ECHEC (attendu " ++ e.show ++ ")"))
        val rest2 = check-depths(cx, rest, depth + 1, limit, acc + got)
        (if ok then rest2.fst else rest2.fst + 1, rest2.snd)

pub fun run-pos(t : tables, name : string, fen : string, exps : list<int64>, limit : int64)
  val s = make-state(t)
  println("")
  println("== " ++ name ++ " : " ++ fen)
  if !parse-fen(t, s, fen) then
    println("   FEN invalide")
    (1, 0.int64)
  else
    val okv = verify(t, s, 3, 0)
    println("   controle coherence plateau/bitboards + restauration (prof. 3) : " ++ (if okv then "OK" else "ECHEC"))
    val cx = make-cx(t, s)
    val res = check-depths(cx, exps, 1, limit, 0.int64)
    (res.fst + (if okv then 0 else 1), res.snd)

pub fun run-suite(t : tables, xs : list<(string, string, list<int64>)>, limit : int64, fails : int, total : int64)
  match xs
    Nil -> (fails, total)
    Cons(x, rest) ->
      val (nm, fen, exps) = x
      val r = run-pos(t, nm, fen, exps, limit)
      run-suite(t, rest, limit, fails + r.fst, total + r.snd)

pub fun now-ms()
  instant/duration(now()).milli-seconds


// ---- Zobrist (splitmix64, graine fixe 20261203, fidele a chess.pmr) -----
// Ordre de generation : Z_PIECE[pc*64+sq] (pc 0..11, sq 0..63), Z_SIDE,
// Z_CASTLE[0]=0 puis [1..15], Z_EP[0..7]. pawn_key = XOR des z_piece des
// pions (maintenu par add/remove-piece, comme Pomar).

pub fun z-splitmix(sm : int64) : int64
  val st = ca-get64(sm, 0.int64) + (-7046029254386353131.int64)
  ca-set64(sm, 0.int64, st)
  var z := st
  z := (z.xor(z.shr(30))) * (-4658895280553007687.int64)
  z := (z.xor(z.shr(27))) * (-7723592293110705685.int64)
  z.xor(z.shr(31))

pub fun zobrist-init(t : tables)
  ca-set64(t.sm, 0.int64, 20261203.int64)
  var pc := 0
  var sq := 0
  var i := 1
  while{ pc < 12 }
    sq := 0
    while{ sq < 64 }
      sb(t.zp, pc * 64 + sq, z-splitmix(t.sm))
      sq := sq + 1
    pc := pc + 1
  sb(t.zs, 0, z-splitmix(t.sm))
  sb(t.zc, 0, 0.int64)
  while{ i < 16 }
    sb(t.zc, i, z-splitmix(t.sm))
    i := i + 1
  i := 0
  while{ i < 8 }
    sb(t.ze, i, z-splitmix(t.sm))
    i := i + 1

pub noinline fun compute-key(cx : int64) : div int64
  val board = ca-get64(cx, 17.int64)
  val meta = ca-get64(cx, 18.int64)
  val zp = ca-get64(cx, 40.int64)
  var key := 0.int64
  var sq := 0.int64
  while{ sq < 64.int64 }
    val pc = ca-get64(board, sq)
    if pc != 12.int64 then key := key.xor(ca-get64(zp, pc * 64.int64 + sq))
    sq := sq + 1.int64
  if ca-get64(meta, 0.int64) == 1.int64 then key := key.xor(ca-get64(ca-get64(cx, 43.int64), 0.int64))
  key := key.xor(ca-get64(ca-get64(cx, 41.int64), ca-get64(meta, 1.int64)))
  val ep = ca-get64(meta, 2.int64)
  if ep >= 0.int64 then key := key.xor(ca-get64(ca-get64(cx, 42.int64), ep.and(7.int64)))
  key

// ---- coup nul, repetitions, coup legal, SEE (fidele a board.pmr) --------

// ---- evaluation hybride v3 + politique (phase 3) -----------------------
// Portage ligne a ligne de evaluate_v3 / policy de Pomar v3 :
// repli strict sur evaluate() si pas de .snn charge ou blend = 0 ;
// priorite de la base KPK exacte ; blend reduit d'un quart en phase <= 4 ;
// facteur d'echelle des finales nulles seulement si dev_drawish actif.

pub noinline fun evaluate-v3(cx : int64) : div int64
  val hce = evaluate(cx)
  val nn = ca-get64(cx, 45.int64)
  if nn == 0.int64 || ca-get64(nn, 0.int64) == 0.int64 || ca-get64(nn, 1.int64) == 0.int64 then return hce
  val pieces = ca-get64(cx, 16.int64)
  val eflags = ca-get64(cx, 37.int64)
  if ca-get64(eflags, 6.int64) == 1.int64 && int64(ca-get64(pieces, 14.int64).popcount) == 3.int64 then
    if int64(ca-get64(pieces, 0.int64).or(ca-get64(pieces, 6.int64)).popcount) == 1.int64 then return hce
  val nnv = nn-eval-acc(cx)
  val b = ca-get64(nn, 1.int64)
  val phase = pos-phase(cx)
  val effb = if phase <= 4.int64 then tdiv(b * 3.int64, 4.int64) else b
  var blended := tdiv(hce * (100.int64 - effb) + nnv * effb, 100.int64)
  if ca-get64(eflags, 4.int64) == 1.int64 && phase <= 6.int64 then
    val npm0 = 3.int64 * int64(ca-get64(pieces, 1.int64).popcount) + 3.int64 * int64(ca-get64(pieces, 2.int64).popcount) + 5.int64 * int64(ca-get64(pieces, 3.int64).popcount) + 9.int64 * int64(ca-get64(pieces, 4.int64).popcount)
    val npm1 = 3.int64 * int64(ca-get64(pieces, 7.int64).popcount) + 3.int64 * int64(ca-get64(pieces, 8.int64).popcount) + 5.int64 * int64(ca-get64(pieces, 9.int64).popcount) + 9.int64 * int64(ca-get64(pieces, 10.int64).popcount)
    val side = ca-get64(ca-get64(cx, 18.int64), 0.int64)
    val strong = if blended > 0.int64 then side else 1.int64 - side
    val sf = ev-drawish(cx, strong, npm0, npm1)
    if sf < 64.int64 then blended := tdiv(blended * sf, 64.int64)
  blended

pub fun policy-move-prior(cx : int64, m : int64) : int64
  val nn = ca-get64(cx, 45.int64)
  if nn == 0.int64 || ca-get64(nn, 6.int64) == 0.int64 || ca-get64(nn, 5.int64) == 0.int64 then return 0.int64
  val board = ca-get64(cx, 17.int64)
  val from = m.and(63.int64)
  val to = m.shr(6).and(63.int64)
  val pc = ca-get64(board, from)
  if pc == 12.int64 then 0.int64
  else ca-get64(ca-get64(nn, 12.int64), (pc * 64.int64 + from) * 64.int64 + to)

pub fun policy-lmr-delta(cx : int64, m : int64) : int64
  val nn = ca-get64(cx, 45.int64)
  if nn == 0.int64 || ca-get64(nn, 6.int64) == 0.int64 || ca-get64(nn, 5.int64) == 0.int64 then return 0.int64
  val pr = policy-move-prior(cx, m)
  if pr >= 2800.int64 then -1.int64
  elif pr <= (0.int64 - 1200.int64) then 1.int64
  else 0.int64
