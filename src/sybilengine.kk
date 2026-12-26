import sybilbase
import std/num/int64
import std/num/float64
import std/time/chrono
import std/time/instant
import std/time/duration
import std/os/env

noinline fun do-null(cx : int64)
  val meta = ca-get64(cx, 18.int64)
  val h = ca-get64(meta, 5.int64)
  ca-set64(meta, 5.int64, h + 1.int64)
  ca-set64(ca-get64(cx, 19.int64), h, 0.int64)
  ca-set64(ca-get64(cx, 21.int64), h, ca-get64(meta, 1.int64))
  ca-set64(ca-get64(cx, 22.int64), h, ca-get64(meta, 2.int64))
  ca-set64(ca-get64(cx, 23.int64), h, ca-get64(meta, 3.int64))
  ca-set64(ca-get64(cx, 39.int64), h, ca-get64(meta, 6.int64))
  ca-set64(ca-get64(cx, 20.int64), h, 12.int64)
  if ca-get64(meta, 2.int64) >= 0.int64 then ca-set64(meta, 6.int64, ca-get64(meta, 6.int64).xor(ca-get64(ca-get64(cx, 42.int64), ca-get64(meta, 2.int64).and(7.int64))))
  ca-set64(meta, 2.int64, -1.int64)
  ca-set64(meta, 3.int64, 0.int64)
  ca-set64(meta, 0.int64, 1.int64 - ca-get64(meta, 0.int64))
  ca-set64(meta, 6.int64, ca-get64(meta, 6.int64).xor(ca-get64(ca-get64(cx, 43.int64), 0.int64)))

noinline fun undo-null(cx : int64)
  val meta = ca-get64(cx, 18.int64)
  val h = ca-get64(meta, 5.int64) - 1.int64
  ca-set64(meta, 0.int64, 1.int64 - ca-get64(meta, 0.int64))
  ca-set64(meta, 1.int64, ca-get64(ca-get64(cx, 21.int64), h))
  ca-set64(meta, 2.int64, ca-get64(ca-get64(cx, 22.int64), h))
  ca-set64(meta, 3.int64, ca-get64(ca-get64(cx, 23.int64), h))
  ca-set64(meta, 6.int64, ca-get64(ca-get64(cx, 39.int64), h))
  ca-set64(meta, 5.int64, h)

noinline fun is-repetition(cx : int64) : div bool
  val meta = ca-get64(cx, 18.int64)
  val ukey = ca-get64(cx, 39.int64)
  val hist = ca-get64(meta, 5.int64)
  var lo := hist - ca-get64(meta, 3.int64)
  if lo < 0.int64 then lo := 0.int64
  var k := hist - 2.int64
  var found := False
  while{ k >= lo && !found }
    if ca-get64(ukey, k) == ca-get64(meta, 6.int64) then found := True
    k := k - 2.int64
  found

noinline fun is-repetition-ply(cx : int64, ply : int64) : div bool
  val meta = ca-get64(cx, 18.int64)
  val ukey = ca-get64(cx, 39.int64)
  val hist = ca-get64(meta, 5.int64)
  var lo := hist - ca-get64(meta, 3.int64)
  if lo < 0.int64 then lo := 0.int64
  var cnt := 0.int64
  var k := hist - 2.int64
  var found := False
  while{ k >= lo && !found }
    if ca-get64(ukey, k) == ca-get64(meta, 6.int64) then
      if (hist - k) < ply then found := True
      if !found then
        cnt := cnt + 1.int64
        if cnt >= 2.int64 then found := True
    k := k - 2.int64
  found

noinline fun has-legal-move(cx : int64, ply : int64) : <exn,div> bool
  val n = gen-moves(cx, ply)
  val mstack = ca-get64(cx, 24.int64)
  var i := 0.int64
  var found := False
  while{ i < n && !found }
    val ok = do-move(cx, ca-get64(mstack, ply * 256.int64 + i))
    if ok then unmake-move(cx)
    if ok then found := True
    i := i + 1.int64
  found

noinline fun attackers-to(cx : int64, sq : int64, occ : int64) : div int64
  val pieces = ca-get64(cx, 16.int64)
  val pawn = ca-get64(cx, 2.int64)
  val bq = ca-get64(pieces, 2.int64).or(ca-get64(pieces, 4.int64)).or(ca-get64(pieces, 8.int64)).or(ca-get64(pieces, 10.int64))
  val rq = ca-get64(pieces, 3.int64).or(ca-get64(pieces, 4.int64)).or(ca-get64(pieces, 9.int64)).or(ca-get64(pieces, 10.int64))
  var a := ca-get64(pawn, 64.int64 + sq).and(ca-get64(pieces, 0.int64)).or(ca-get64(pawn, sq).and(ca-get64(pieces, 6.int64)))
  a := a.or(ca-get64(ca-get64(cx, 0.int64), sq).and(ca-get64(pieces, 1.int64).or(ca-get64(pieces, 7.int64))))
  a := a.or(ca-get64(ca-get64(cx, 1.int64), sq).and(ca-get64(pieces, 5.int64).or(ca-get64(pieces, 11.int64))))
  a := a.or(bishop-attacks(ca-get64(cx, 7.int64), ca-get64(cx, 8.int64), ca-get64(cx, 9.int64), ca-get64(cx, 10.int64), sq, occ).and(bq))
  a := a.or(rook-attacks(ca-get64(cx, 3.int64), ca-get64(cx, 4.int64), ca-get64(cx, 5.int64), ca-get64(cx, 6.int64), sq, occ).and(rq))
  a

fun sv-val(t : int64) : int64
  if t == 0.int64 then 100.int64
  elif t == 1.int64 then 320.int64
  elif t == 2.int64 then 330.int64
  elif t == 3.int64 then 500.int64
  elif t == 4.int64 then 900.int64
  elif t == 5.int64 then 20000.int64
  else 0.int64

fun victim-val(pc : int64) : int64
  if pc >= 12.int64 then 0.int64
  elif pc % 6.int64 == 5.int64 then 0.int64
  else sv-val(pc % 6.int64)

noinline fun see-ge(cx : int64, m : int64, thr : int64) : <exn,div> bool
  val board = ca-get64(cx, 17.int64)
  val pieces = ca-get64(cx, 16.int64)
  val meta = ca-get64(cx, 18.int64)
  val bitb = ca-get64(cx, 12.int64)
  val from = m.and(63.int64)
  val to = m.shr(6).and(63.int64)
  val flag = m.shr(12).and(15.int64)
  if flag == 2.int64 || flag == 3.int64 then return 0.int64 >= thr
  var victim := 6.int64
  if flag == 5.int64 then victim := 0.int64
  if flag != 5.int64 && ca-get64(board, to) != 12.int64 then victim := ca-get64(board, to) % 6.int64
  var swap := sv-val(victim) - thr
  var mover := sv-val(ca-get64(board, from) % 6.int64)
  if flag >= 8.int64 then
    swap := swap + sv-val(flag.and(3.int64) + 1.int64) - sv-val(0.int64)
    mover := sv-val(flag.and(3.int64) + 1.int64)
  if swap < 0.int64 then return False
  swap := mover - swap
  if swap <= 0.int64 then return True
  var occ := ca-get64(pieces, 14.int64).xor(ca-get64(bitb, from)).xor(ca-get64(bitb, to))
  if flag == 5.int64 then
    val capsq = if ca-get64(meta, 0.int64) == 0.int64 then to - 8.int64 else to + 8.int64
    occ := occ.xor(ca-get64(bitb, capsq))
  val bq = ca-get64(pieces, 2.int64).or(ca-get64(pieces, 4.int64)).or(ca-get64(pieces, 8.int64)).or(ca-get64(pieces, 10.int64))
  val rq = ca-get64(pieces, 3.int64).or(ca-get64(pieces, 4.int64)).or(ca-get64(pieces, 9.int64)).or(ca-get64(pieces, 10.int64))
  var stm := ca-get64(meta, 0.int64)
  var att := attackers-to(cx, to, occ)
  var res := 1.int64
  var go := True
  while{ go }
    stm := 1.int64 - stm
    att := att.and(occ)
    val stmatt = att.and(ca-get64(pieces, 12.int64 + stm))
    if stmatt == 0.int64 then go := False
    if stmatt != 0.int64 then
      res := res.xor(1.int64)
      val s6 = stm * 6.int64
      val p0 = stmatt.and(ca-get64(pieces, s6))
      val p1 = stmatt.and(ca-get64(pieces, s6 + 1.int64))
      val p2 = stmatt.and(ca-get64(pieces, s6 + 2.int64))
      val p3 = stmatt.and(ca-get64(pieces, s6 + 3.int64))
      val p4 = stmatt.and(ca-get64(pieces, s6 + 4.int64))
      if p0 != 0.int64 then
        swap := sv-val(0.int64) - swap
        if swap < res then go := False
        if go then
          occ := occ.xor(p0.and(0.int64 - p0))
          att := att.or(bishop-attacks(ca-get64(cx, 7.int64), ca-get64(cx, 8.int64), ca-get64(cx, 9.int64), ca-get64(cx, 10.int64), to, occ).and(bq))
      elif p1 != 0.int64 then
        swap := sv-val(1.int64) - swap
        if swap < res then go := False
        if go then occ := occ.xor(p1.and(0.int64 - p1))
      elif p2 != 0.int64 then
        swap := sv-val(2.int64) - swap
        if swap < res then go := False
        if go then
          occ := occ.xor(p2.and(0.int64 - p2))
          att := att.or(bishop-attacks(ca-get64(cx, 7.int64), ca-get64(cx, 8.int64), ca-get64(cx, 9.int64), ca-get64(cx, 10.int64), to, occ).and(bq))
      elif p3 != 0.int64 then
        swap := sv-val(3.int64) - swap
        if swap < res then go := False
        if go then
          occ := occ.xor(p3.and(0.int64 - p3))
          att := att.or(rook-attacks(ca-get64(cx, 3.int64), ca-get64(cx, 4.int64), ca-get64(cx, 5.int64), ca-get64(cx, 6.int64), to, occ).and(rq))
      elif p4 != 0.int64 then
        swap := sv-val(4.int64) - swap
        if swap < res then go := False
        if go then
          occ := occ.xor(p4.and(0.int64 - p4))
          att := att.or(bishop-attacks(ca-get64(cx, 7.int64), ca-get64(cx, 8.int64), ca-get64(cx, 9.int64), ca-get64(cx, 10.int64), to, occ).and(bq)).or(rook-attacks(ca-get64(cx, 3.int64), ca-get64(cx, 4.int64), ca-get64(cx, 5.int64), ca-get64(cx, 6.int64), to, occ).and(rq))
      else
        if att.and(ca-get64(pieces, 12.int64 + stm).not) != 0.int64 then res := res.xor(1.int64)
        go := False
  res != 0.int64

// ---- generation tactique (quiescence, fidele a gen_moves(tactical)) -----
// Prises, prise en passant, promotions en dame seulement ; pas de roque.

noinline fun gen-moves-tac(cx : int64, ply : int64) : div int64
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
  val enemy = ca-get64(pieces, 12.int64 + them)
  val occ = ca-get64(pieces, 14.int64)
  val fwd = if us == 0.int64 then 8.int64 else -8.int64
  val promo-rank = if us == 0.int64 then 7.int64 else 0.int64
  val epsq0 = ca-get64(meta, 2.int64)
  b := ca-get64(pieces, u6)
  while{ b != 0.int64 }
    from := int64(b.ctz)
    b := b.and(b - 1.int64)
    to := from + fwd
    if ca-get64(board, to) == 12.int64 then
      if to.shr(3) == promo-rank then
        ca-set64(mstack, base + n, from + to * 64.int64 + 11.int64 * 4096.int64)
        n := n + 1.int64
    tt := ca-get64(pawn, us * 64.int64 + from).and(enemy)
    while{ tt != 0.int64 }
      tto := int64(tt.ctz)
      tt := tt.and(tt - 1.int64)
      if tto.shr(3) == promo-rank then
        ca-set64(mstack, base + n, from + tto * 64.int64 + 15.int64 * 4096.int64)
        n := n + 1.int64
      if tto.shr(3) != promo-rank then
        ca-set64(mstack, base + n, from + tto * 64.int64 + 4.int64 * 4096.int64)
        n := n + 1.int64
    if epsq0 >= 0.int64 then
      if ca-get64(pawn, us * 64.int64 + from).and(ca-get64(bitb, epsq0)) != 0.int64 then
        ca-set64(mstack, base + n, from + epsq0 * 64.int64 + 5.int64 * 4096.int64)
        n := n + 1.int64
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
      tg := att.and(enemy)
      while{ tg != 0.int64 }
        to := int64(tg.ctz)
        tg := tg.and(tg - 1.int64)
        ca-set64(mstack, base + n, from + to * 64.int64 + 4.int64 * 4096.int64)
        n := n + 1.int64
    pt := pt + 1.int64
  n

// ---- contexte de recherche (scx) ----------------------------------------
// Slots : 0 ttK, 1 ttD, 2 killers(256), 3 history(768), 4 counter(768),
// 5 pvtab(16641), 6 pvlen(129), 7 seval(129), 8 excluded(129), 9 mpc(129),
// 10 mto(129), 11 dext(129), 12 capthist(4608), 13 cont(589824),
// 14 corr(32768), 15 sp(15), 16 lmrtab(4096), 17 sflags(32),
// 18 sglob(32), 19 scratch(1048576), 20 probe-out(4).
// sglob : 0 nodes, 1 seldepth, 2 stopped, 3 root_best, 4 tt_age,
// 5 lim_depth, 6 lim_nodes, 7 scratch_ptr, 8 last_score, 9 tt_mask,
// 10 best_move.
// sflags : 0 ASP, 1 NMP, 2 RFP, 3 RAZOR, 4 IIR, 5 FUT, 6 LMP, 7 LMR,
// 8 SEEP, 9 QSEE, 10 SING, 11 TSTAB, 12 CAPH, 13 CONTH, 14 CORR,
// 15 LMR2, 16 PROBCUT, 17 SING2, 18 TSKIP, 19 HCOPY, 20 REP3.
// Defauts Pomar : 0..10 vrais ; 11..20 faux. SP defauts :
// [80,60,200,150,3,3,200,100,110,3,90,75,225,20,200].

pub extern i64-to-f64( x : int64 ) : float64
  c inline "((double)(#1))"

pub extern f64-to-i64( x : float64 ) : int64
  c inline "((int64_t)(#1))"

fun sp-list() : list<int64>
  [ 80.int64, 60.int64, 200.int64, 150.int64, 3.int64, 3.int64, 200.int64,
    100.int64, 110.int64, 3.int64, 90.int64, 75.int64, 225.int64, 20.int64,
    200.int64 ]

fun sp-at(scx : int64, i : int64) : int64
  ca-get64(ca-get64(scx, 15.int64), i)

pub fun flag-at(scx : int64, i : int64) : bool
  ca-get64(ca-get64(scx, 17.int64), i) != 0.int64

pub fun lmr-init(scx : int64) : div ()
  val sp = ca-get64(scx, 15.int64)
  val tab = ca-get64(scx, 16.int64)
  val base = i64-to-f64(ca-get64(sp, 11.int64)) / 100.0
  val divi = i64-to-f64(ca-get64(sp, 12.int64)) / 100.0
  var d := 1.int64
  var m := 1.int64
  while{ d < 64.int64 }
    m := 1.int64
    while{ m < 64.int64 }
      val v = base + ln(i64-to-f64(d)) * ln(i64-to-f64(m)) / divi
      ca-set64(tab, d * 64.int64 + m, f64-to-i64(v))
      m := m + 1.int64
    d := d + 1.int64

pub fun make-search() : <div> int64
  val scx = ca-alloc64(24.int64)
  ca-set64(scx, 0.int64, ca-alloc64(4194304.int64))
  ca-set64(scx, 1.int64, ca-alloc64(4194304.int64))
  ca-set64(scx, 2.int64, ca-alloc64(256.int64))
  ca-set64(scx, 3.int64, ca-alloc64(768.int64))
  ca-set64(scx, 4.int64, ca-alloc64(768.int64))
  ca-set64(scx, 5.int64, ca-alloc64(16641.int64))
  ca-set64(scx, 6.int64, ca-alloc64(129.int64))
  ca-set64(scx, 7.int64, ca-alloc64(129.int64))
  ca-set64(scx, 8.int64, ca-alloc64(129.int64))
  ca-set64(scx, 9.int64, ca-alloc64(129.int64))
  ca-set64(scx, 10.int64, ca-alloc64(129.int64))
  ca-set64(scx, 11.int64, ca-alloc64(129.int64))
  ca-set64(scx, 12.int64, ca-alloc64(4608.int64))
  ca-set64(scx, 13.int64, ca-alloc64(589824.int64))
  ca-set64(scx, 14.int64, ca-alloc64(32768.int64))
  ca-set64(scx, 15.int64, ca-alloc64(15.int64))
  ca-set64(scx, 16.int64, ca-alloc64(4096.int64))
  ca-set64(scx, 17.int64, ca-alloc64(32.int64))
  ca-set64(scx, 18.int64, ca-alloc64(32.int64))
  ca-set64(scx, 19.int64, ca-alloc64(1048576.int64))
  ca-set64(scx, 20.int64, ca-alloc64(4.int64))
  ca-set64(scx, 21.int64, 4194304.int64)
  val spl = sp-list()
  var i := 0
  while{ i < 15 }
    sb(ca-get64(scx, 15.int64), i, nth64(spl, i))
    i := i + 1
  i := 0
  while{ i <= 10 }
    sb(ca-get64(scx, 17.int64), i, 1.int64)
    i := i + 1
  sb(ca-get64(scx, 18.int64), 9, 4194303.int64)
  lmr-init(scx)
  scx

// ---- table de transposition (fidele a tt.pmr, Hash 64 Mo par defaut) ----

pub fun tt-clear(scx : int64) : div ()
  val ttk = ca-get64(scx, 0.int64)
  val ttd = ca-get64(scx, 1.int64)
  val ttn = ca-get64(scx, 21.int64)
  var i := 0.int64
  while{ i < ttn }
    ca-set64(ttk, i, 0.int64)
    ca-set64(ttd, i, 0.int64)
    i := i + 1.int64
  ca-set64(ca-get64(scx, 18.int64), 4.int64, 0.int64)

pub fun tt-new-search(scx : int64)
  val sg = ca-get64(scx, 18.int64)
  ca-set64(sg, 4.int64, (ca-get64(sg, 4.int64) + 1.int64) % 32.int64)

noinline fun tt-probe(scx : int64, key : int64) : div bool
  val ttk = ca-get64(scx, 0.int64)
  val ttd = ca-get64(scx, 1.int64)
  val out = ca-get64(scx, 20.int64)
  val tmask = ca-get64(ca-get64(scx, 18.int64), 9.int64)
  val base = key.and(tmask - 1.int64)
  var d := 0.int64
  var e := 0.int64
  while{ e < 2.int64 }
    val dd = ca-get64(ttd, base + e)
    val kk = ca-get64(ttk, base + e)
    if dd != 0.int64 && kk.xor(dd) == key then
      if d == 0.int64 then d := dd
    e := e + 1.int64
  if d != 0.int64 then
    ca-set64(out, 0.int64, d.and(65535.int64))
    ca-set64(out, 1.int64, d.shr(16).and(65535.int64) - 32768.int64)
    ca-set64(out, 2.int64, d.shr(32).and(255.int64) - 1.int64)
    ca-set64(out, 3.int64, d.shr(40).and(3.int64))
    return True
  ca-set64(out, 0.int64, 0.int64)
  ca-set64(out, 1.int64, 0.int64)
  ca-set64(out, 2.int64, -1.int64)
  ca-set64(out, 3.int64, 0.int64)
  False

noinline fun tt-store(scx : int64, key : int64, move : int64, score : int64, depth : int64, bound : int64)
  val ttk = ca-get64(scx, 0.int64)
  val ttd = ca-get64(scx, 1.int64)
  val age = ca-get64(ca-get64(scx, 18.int64), 4.int64)
  val tmask = ca-get64(ca-get64(scx, 18.int64), 9.int64)
  val base = key.and(tmask - 1.int64)
  val dd0 = ca-get64(ttd, base)
  val kk0 = ca-get64(ttk, base)
  val dd1 = ca-get64(ttd, base + 1.int64)
  val kk1 = ca-get64(ttk, base + 1.int64)
  var same := False
  var slot := base
  var val0 := 0.int64
  var val1 := 0.int64
  if dd0 != 0.int64 && kk0.xor(dd0) == key then
    same := True
    slot := base
  if !same && dd1 != 0.int64 && kk1.xor(dd1) == key then
    same := True
    slot := base + 1.int64
  if !same then
    if dd0 == 0.int64 then val0 := -1000.int64
    if dd0 != 0.int64 then
      val0 := dd0.shr(32).and(255.int64) - 1.int64
      if dd0.shr(42).and(31.int64) != age then val0 := val0 - 100.int64
    if dd1 == 0.int64 then val1 := -1000.int64
    if dd1 != 0.int64 then
      val1 := dd1.shr(32).and(255.int64) - 1.int64
      if dd1.shr(42).and(31.int64) != age then val1 := val1 - 100.int64
    slot := base + (if val1 < val0 then 1.int64 else 0.int64)
  val d = ca-get64(ttd, slot)
  val old-depth = d.shr(32).and(255.int64) - 1.int64
  val old-age = d.shr(42).and(31.int64)
  if same && old-age == age && depth < (old-depth - 2.int64) && bound != 1.int64 then return ()
  var mv := move
  if mv == 0.int64 && same then mv := d.and(65535.int64)
  var dc := depth
  if dc < -1.int64 then dc := -1.int64
  if dc > 250.int64 then dc := 250.int64
  val nd = mv.or((score + 32768.int64).and(65535.int64).shl(16)).or((dc + 1.int64).shl(32)).or(bound.shl(40)).or(age.shl(42))
  ca-set64(ttd, slot, nd)
  ca-set64(ttk, slot, key.xor(nd))

pub fun tt-hashfull(scx : int64) : div int64
  val ttd = ca-get64(scx, 1.int64)
  val age = ca-get64(ca-get64(scx, 18.int64), 4.int64)
  var n := 0.int64
  var i := 0.int64
  while{ i < 1000.int64 }
    val d = ca-get64(ttd, i)
    if d != 0.int64 && d.shr(42).and(31.int64) == age then n := n + 1.int64
    i := i + 1.int64
  n

// ---- utilitaires de recherche -------------------------------------------

fun sret(sg : int64, fr0 : int64, x : int64) : int64
  ca-set64(sg, 7.int64, fr0)
  x

fun check-stop(scx : int64)
  val sg = ca-get64(scx, 18.int64)
  if ca-get64(sg, 6.int64) > 0.int64 && ca-get64(sg, 0.int64) >= ca-get64(sg, 6.int64) then ca-set64(sg, 2.int64, 1.int64)
  val ucx = ca-get64(scx, 22.int64)
  if ucx != 0.int64 && ca-get64(sg, 0.int64) % 2048.int64 == 0.int64 then
    drain-stdin(ucx)
    if ca-get64(ucx, 0.int64) != 0.int64 || ca-get64(ucx, 1.int64) != 0.int64 then ca-set64(sg, 2.int64, 1.int64)
    if ca-get64(ucx, 3.int64) != 0.int64 && ca-get64(ucx, 2.int64) == 0.int64 then
      ca-set64(ucx, 3.int64, 0.int64)
      ca-set64(ucx, 7.int64, now-ms-c())
    if ca-get64(ucx, 4.int64) != 0.int64 && ca-get64(ucx, 3.int64) == 0.int64 then
      if now-ms-c() - ca-get64(ucx, 7.int64) >= ca-get64(ucx, 5.int64) then ca-set64(sg, 2.int64, 1.int64)

fun hist-upd(h : int64, bonus : int64) : int64
  h + bonus - tdiv(h * absi64(bonus), 16384.int64)

fun i16wrap(x : int64) : int64
  var y := x % 65536.int64
  if y > 32767.int64 then y := y - 65536.int64
  if y < -32768.int64 then y := y + 65536.int64
  y

noinline fun cont-score(scx : int64, ply : int64, pc : int64, to : int64) : int64
  val mpc = ca-get64(scx, 9.int64)
  val mto = ca-get64(scx, 10.int64)
  val cont = ca-get64(scx, 13.int64)
  var total := 0.int64
  if ply >= 1.int64 then
    if ca-get64(mpc, ply - 1.int64) >= 0.int64 then total := total + ca-get64(cont, ((ca-get64(mpc, ply - 1.int64) * 64.int64 + ca-get64(mto, ply - 1.int64)) * 12.int64 + pc) * 64.int64 + to)
  if ply >= 2.int64 then
    if ca-get64(mpc, ply - 2.int64) >= 0.int64 then total := total + ca-get64(cont, ((ca-get64(mpc, ply - 2.int64) * 64.int64 + ca-get64(mto, ply - 2.int64)) * 12.int64 + pc) * 64.int64 + to)
  total

noinline fun cont-update(scx : int64, ply : int64, pc : int64, to : int64, bonus : int64)
  val mpc = ca-get64(scx, 9.int64)
  val mto = ca-get64(scx, 10.int64)
  val cont = ca-get64(scx, 13.int64)
  var k := 1.int64
  while{ k <= 2.int64 }
    if ply >= k && ca-get64(mpc, ply - k) >= 0.int64 then
      val idx = ((ca-get64(mpc, ply - k) * 64.int64 + ca-get64(mto, ply - k)) * 12.int64 + pc) * 64.int64 + to
      ca-set64(cont, idx, i16wrap(hist-upd(ca-get64(cont, idx), bonus)))
    k := k + 1.int64

noinline fun cap-type(cx : int64, m : int64) : int64
  val board = ca-get64(cx, 17.int64)
  val to = m.shr(6).and(63.int64)
  if m.shr(12).and(15.int64) == 5.int64 || ca-get64(board, to) == 12.int64 then 0.int64
  else ca-get64(board, to) % 6.int64

noinline fun pick-move(scx : int64, fr : int64, n : int64, i : int64) : div ()
  val scr = ca-get64(scx, 19.int64)
  var b := i
  var j := i + 1.int64
  while{ j < n }
    if ca-get64(scr, fr + 256.int64 + j) > ca-get64(scr, fr + 256.int64 + b) then b := j
    j := j + 1.int64
  if b != i then
    val t1 = ca-get64(scr, fr + i)
    ca-set64(scr, fr + i, ca-get64(scr, fr + b))
    ca-set64(scr, fr + b, t1)
    val t2 = ca-get64(scr, fr + 256.int64 + i)
    ca-set64(scr, fr + 256.int64 + i, ca-get64(scr, fr + 256.int64 + b))
    ca-set64(scr, fr + 256.int64 + b, t2)

noinline fun score-moves(cx : int64, scx : int64, fr : int64, n : int64, ttmove : int64, ply : int64, cm : int64) : <exn,div> ()
  val board = ca-get64(cx, 17.int64)
  val scr = ca-get64(scx, 19.int64)
  val killers = ca-get64(scx, 2.int64)
  val history = ca-get64(scx, 3.int64)
  val capthist = ca-get64(scx, 12.int64)
  var i := 0.int64
  var sc := 0.int64
  var vic := 0.int64
  while{ i < n }
    val m = ca-get64(scr, fr + i)
    val from = m.and(63.int64)
    val to = m.shr(6).and(63.int64)
    val flag = m.shr(12).and(15.int64)
    sc := 0.int64
    if m == ttmove then sc := 2000000.int64
    elif flag.and(4.int64) != 0.int64 then
      vic := 100.int64
      if flag != 5.int64 then vic := victim-val(ca-get64(board, to))
      val seeok = see-ge(cx, m, 0.int64)
      if seeok then sc := 1000000.int64 + 10.int64 * vic - (ca-get64(board, from) % 6.int64)
      if !seeok then sc := -200000.int64 + 10.int64 * vic - (ca-get64(board, from) % 6.int64)
      if flag-at(scx, 12.int64) then sc := sc + tdiv(ca-get64(capthist, (ca-get64(board, from) * 64.int64 + to) * 6.int64 + cap-type(cx, m)), 16.int64)
      if flag >= 12.int64 then sc := sc + 5000.int64 * (flag.and(3.int64) - 2.int64)
    elif flag >= 8.int64 then
      sc := 950000.int64 + 1000.int64 * flag.and(3.int64)
      if flag.and(3.int64) != 3.int64 then sc := -300000.int64
    elif m == ca-get64(killers, ply * 2.int64) then sc := 900000.int64
    elif m == ca-get64(killers, ply * 2.int64 + 1.int64) then sc := 800000.int64
    elif m == cm then sc := 700000.int64
    else
      sc := ca-get64(history, ca-get64(board, from) * 64.int64 + to)
      if flag-at(scx, 13.int64) then sc := sc + cont-score(scx, ply, ca-get64(board, from), to)
      sc := sc + policy-move-prior(cx, m)
    ca-set64(scr, fr + 256.int64 + i, sc)
    i := i + 1.int64

fun score-to-tt(s : int64, ply : int64) : int64
  var r := s
  if s >= 30872.int64 then r := s + ply
  if s <= (0.int64 - 30872.int64) then r := s - ply
  r

fun score-from-tt(s : int64, ply : int64) : int64
  var r := s
  if s >= 30872.int64 then r := s - ply
  if s <= (0.int64 - 30872.int64) then r := s + ply
  r

noinline fun has-non-pawn(cx : int64, c : int64) : div bool
  val pieces = ca-get64(cx, 16.int64)
  val c6 = c * 6.int64
  ca-get64(pieces, c6 + 1.int64).or(ca-get64(pieces, c6 + 2.int64)).or(ca-get64(pieces, c6 + 3.int64)).or(ca-get64(pieces, c6 + 4.int64)) != 0.int64

noinline fun in-check(cx : int64) : div bool
  val meta = ca-get64(cx, 18.int64)
  is-attacked(cx, king-sq(cx, ca-get64(meta, 0.int64)), 1.int64 - ca-get64(meta, 0.int64))


// ---- quiescence (fidele a qsearch de search.pmr) -------------------------

noinline fun qsearch(cx : int64, scx : int64, alpha_in : int64, beta : int64, ply : int64) : <exn,div> int64
  val meta = ca-get64(cx, 18.int64)
  val board = ca-get64(cx, 17.int64)
  val sg = ca-get64(scx, 18.int64)
  val qfr0 = ca-get64(sg, 7.int64)
  val pvlen = ca-get64(scx, 6.int64)
  val scr = ca-get64(scx, 19.int64)
  val mstack = ca-get64(cx, 24.int64)
  var alpha := alpha_in
  ca-set64(sg, 0.int64, ca-get64(sg, 0.int64) + 1.int64)
  ca-set64(pvlen, ply, ply)
  check-stop(scx)
  if ca-get64(sg, 2.int64) != 0.int64 then return sret(sg, qfr0, 0.int64)
  if ply > ca-get64(sg, 1.int64) then ca-set64(sg, 1.int64, ply)
  if ply >= 127.int64 then return sret(sg, qfr0, evaluate-v3(cx))
  val chk = in-check(cx)
  var best := 0.int64
  var n := 0.int64
  if chk then
    best := 0.int64 - 32000.int64
    n := gen-moves(cx, ply)
  if !chk then
    best := evaluate-v3(cx)
    if best >= beta then return sret(sg, qfr0, best)
    if best > alpha then alpha := best
    n := gen-moves-tac(cx, ply)
  val fr = ca-get64(sg, 7.int64)
  ca-set64(sg, 7.int64, fr + 512.int64)
  var ci := 0.int64
  while{ ci < n }
    ca-set64(scr, fr + ci, ca-get64(mstack, ply * 256.int64 + ci))
    ci := ci + 1.int64
  score-moves(cx, scx, fr, n, 0.int64, ply, 0.int64)
  var legal := 0.int64
  var i := 0.int64
  var skip := False
  var vic := 100.int64
  var qexit := False
  var qrval := 0.int64
  while{ i < n && !qexit }
    pick-move(scx, fr, n, i)
    val m = ca-get64(scr, fr + i)
    skip := False
    if !chk then
      val flag = m.shr(12).and(15.int64)
      if flag < 8.int64 then
        vic := 100.int64
        if flag != 5.int64 then vic := victim-val(ca-get64(board, m.shr(6).and(63.int64)))
        if best + vic + sp-at(scx, 14.int64) <= alpha then skip := True
      if !skip && flag-at(scx, 9.int64) && ca-get64(scr, fr + 256.int64 + i) < 0.int64 then skip := True
    if !skip then
      val ok = do-move(cx, m)
      if ok then
        legal := legal + 1.int64
        val score = 0.int64 - qsearch(cx, scx, 0.int64 - beta, 0.int64 - alpha, ply + 1.int64)
        unmake-move(cx)
        if ca-get64(sg, 2.int64) != 0.int64 then
          qexit := True
          qrval := 0.int64
        if !qexit then
          if score > best then
            best := score
            if score > alpha then
              alpha := score
              if alpha >= beta then
                qrval := best
                qexit := True
    i := i + 1.int64
  if qexit then return sret(sg, qfr0, qrval)
  if chk && legal == 0.int64 then best := 0.int64 - 31000.int64 + ply
  sret(sg, qfr0, best)

// ---- negamax PVS (fidele a negamax de search.pmr) ------------------------
// Syzygy : tb_max() vaut toujours 0 chez Pomar v2 (module syzygy.pmr =
// interface sans tables, syzygy_wdl retourne -1) : la sonde est donc un
// no-op par construction, comme chez Pomar.

noinline fun negamax(cx : int64, scx : int64, alpha_in : int64, beta_in : int64, depth_in : int64, ply : int64, null_ok : bool) : <exn,div> int64
  var hb0 := 0.int64
  var hv := 0.int64
  var heterm := 0.int64
  var hpci := 0.int64
  var hpi := 0.int64
  var hw := 0.int64
  var hnv := 0.int64
  var rexit := False
  var rval := 0.int64
  var pexit := False
  var prval := 0.int64
  var rbeta := 0.int64
  var alpha := alpha_in
  var beta := beta_in
  var depth := depth_in
  var xskip := False
  var xext := 0.int64
  var xr := 0.int64
  var xscore := 0.int64
  var xpscore := 0.int64
  var xk := 0.int64
  var xk2 := 0.int64
  var xk3 := 0.int64
  var ttmove := 0.int64
  var ttscore := 0.int64
  var ttdepth := -1.int64
  var ttbound := 0.int64
  var seval := 0.int64
  var eval := 0.int64
  var improving := False
  var cm := 0.int64
  var prev := 0.int64
  var prev-to := 0.int64
  var ci2 := 0.int64
  var best := 0.int64 - 32000.int64
  var bestmove := 0.int64
  var legal := 0.int64
  var nquiets := 0.int64
  var ncaps := 0.int64
  var i := 0.int64
  var done := False
  var bound := 3.int64
  val fr0 = ca-get64(ca-get64(scx, 18.int64), 7.int64)
  val meta = ca-get64(cx, 18.int64)
  val board = ca-get64(cx, 17.int64)
  val umove = ca-get64(cx, 19.int64)
  val sg = ca-get64(scx, 18.int64)
  val pvtab = ca-get64(scx, 5.int64)
  val pvlen = ca-get64(scx, 6.int64)
  val sevalA = ca-get64(scx, 7.int64)
  val exclA = ca-get64(scx, 8.int64)
  val mpcA = ca-get64(scx, 9.int64)
  val mtoA = ca-get64(scx, 10.int64)
  val dextA = ca-get64(scx, 11.int64)
  val killers = ca-get64(scx, 2.int64)
  val history = ca-get64(scx, 3.int64)
  val counter = ca-get64(scx, 4.int64)
  val capthist = ca-get64(scx, 12.int64)
  val corrA = ca-get64(scx, 14.int64)
  val scr = ca-get64(scx, 19.int64)
  val mstack = ca-get64(cx, 24.int64)
  alpha := alpha_in
  beta := beta_in
  depth := depth_in
  xskip := False
  xext := 0.int64
  xr := 0.int64
  xscore := 0.int64
  xpscore := 0.int64
  xk := 0.int64
  xk2 := 0.int64
  xk3 := 0.int64
  ca-set64(pvlen, ply, ply)
  val pvnode = (beta - alpha) > 1.int64
  val excl = ca-get64(exclA, ply)
  if ply > 0.int64 then
    ca-set64(sg, 0.int64, ca-get64(sg, 0.int64) + 1.int64)
    check-stop(scx)
    if ca-get64(sg, 2.int64) != 0.int64 then return sret(ca-get64(scx, 18.int64), fr0, 0.int64)
    val rep = if flag-at(scx, 20.int64) then is-repetition-ply(cx, ply) else is-repetition(cx)
    if rep || ev-insufficient(cx) then return sret(ca-get64(scx, 18.int64), fr0, 0.int64)
    if ca-get64(meta, 3.int64) >= 100.int64 then
      hb0 := 0.int64
      if in-check(cx) then
        if !has-legal-move(cx, ply) then hb0 := 0.int64 - 31000.int64 + ply
      return sret(ca-get64(scx, 18.int64), fr0, hb0)
    if alpha < (0.int64 - 31000.int64 + ply) then alpha := 0.int64 - 31000.int64 + ply
    if beta > (31000.int64 - ply - 1.int64) then beta := 31000.int64 - ply - 1.int64
    if alpha >= beta then return sret(ca-get64(scx, 18.int64), fr0, alpha)
  val chk = in-check(cx)
  if chk then depth := depth + 1.int64
  if depth <= 0.int64 then return sret(ca-get64(scx, 18.int64), fr0, qsearch(cx, scx, alpha, beta, ply))
  if ply >= 127.int64 then return sret(ca-get64(scx, 18.int64), fr0, evaluate-v3(cx))
  if ply > ca-get64(sg, 1.int64) then ca-set64(sg, 1.int64, ply)
  val key = ca-get64(meta, 6.int64)
  val hit = tt-probe(scx, key)
  val pout = ca-get64(scx, 20.int64)
  ttmove := 0.int64
  ttscore := 0.int64
  ttdepth := -1.int64
  ttbound := 0.int64
  if hit then
    ttmove := ca-get64(pout, 0.int64)
    ttscore := score-from-tt(ca-get64(pout, 1.int64), ply)
    ttdepth := ca-get64(pout, 2.int64)
    ttbound := ca-get64(pout, 3.int64)
  if hit && !pvnode && ply > 0.int64 && ttdepth >= depth && excl == 0.int64 then
    if ttbound == 1.int64 || (ttbound == 2.int64 && ttscore >= beta) || (ttbound == 3.int64 && ttscore <= alpha) then return sret(ca-get64(scx, 18.int64), fr0, ttscore)
  seval := 0.int64
  eval := 0.int64
  improving := False
  if chk then
    seval := 0.int64 - 32000.int64
    eval := 0.int64 - 32000.int64
  if !chk then
    seval := evaluate-v3(cx)
    if flag-at(scx, 14.int64) then
      val ci = ca-get64(meta, 7.int64).and(16383.int64)
      hv := seval + tdiv(ca-get64(corrA, ca-get64(meta, 0.int64) * 16384.int64 + ci), 256.int64)
      if hv < (1.int64 - 30872.int64) then hv := 1.int64 - 30872.int64
      if hv > (30872.int64 - 1.int64) then hv := 30872.int64 - 1.int64
      seval := hv
    eval := seval
    if hit && ttscore < 30872.int64 && ttscore > (0.int64 - 30872.int64) then
      if ttbound == 1.int64 || (ttbound == 2.int64 && ttscore > eval) || (ttbound == 3.int64 && ttscore < eval) then eval := ttscore
    improving := True
    if ply >= 2.int64 then
      val impc = seval > ca-get64(sevalA, ply - 2.int64)
      improving := impc
  ca-set64(sevalA, ply, seval)
  if !pvnode && !chk && ply > 0.int64 && excl == 0.int64 then
    if flag-at(scx, 2.int64) && depth <= 8.int64 && beta < 30872.int64 && beta > (0.int64 - 30872.int64) then
      val margin = sp-at(scx, 0.int64) * depth - (if improving then sp-at(scx, 1.int64) else 0.int64)
      if eval - margin >= beta then return sret(ca-get64(scx, 18.int64), fr0, eval)
    if flag-at(scx, 3.int64) && depth <= 3.int64 && (eval + sp-at(scx, 2.int64) + sp-at(scx, 3.int64) * depth) < alpha then
      val sc1 = qsearch(cx, scx, alpha, beta, ply)
      if ca-get64(sg, 2.int64) != 0.int64 then return sret(ca-get64(scx, 18.int64), fr0, 0.int64)
      if sc1 <= alpha then return sret(ca-get64(scx, 18.int64), fr0, sc1)
    if flag-at(scx, 1.int64) && null_ok && depth >= 3.int64 && eval >= beta && beta < 30872.int64 && beta > (0.int64 - 30872.int64) && has-non-pawn(cx, ca-get64(meta, 0.int64)) then
      val nmpdiv = if sp-at(scx, 5.int64) > 1.int64 then sp-at(scx, 5.int64) else 1.int64
      val nmpediv = if sp-at(scx, 6.int64) > 1.int64 then sp-at(scx, 6.int64) else 1.int64
      heterm := (eval - beta) / nmpediv
      if heterm > 3.int64 then heterm := 3.int64
      val r0 = sp-at(scx, 4.int64) + depth / nmpdiv + heterm
      do-null(cx)
      ca-set64(mpcA, ply, -1.int64)
      ca-set64(dextA, ply + 1.int64, ca-get64(dextA, ply))
      val sc2 = 0.int64 - negamax(cx, scx, 0.int64 - beta, 0.int64 - beta + 1.int64, depth - 1.int64 - r0, ply + 1.int64, False)
      undo-null(cx)
      if ca-get64(sg, 2.int64) != 0.int64 then return sret(ca-get64(scx, 18.int64), fr0, 0.int64)
      if sc2 >= beta then
        if sc2 >= 30872.int64 then return sret(ca-get64(scx, 18.int64), fr0, beta)
        return sret(ca-get64(scx, 18.int64), fr0, sc2)
  if flag-at(scx, 16.int64) && !pvnode && !chk && ply > 0.int64 && excl == 0.int64 && depth >= 5.int64 && beta < 30872.int64 && beta > (0.int64 - 30872.int64) then
    rbeta := beta + 200.int64
    if rbeta > (30872.int64 - 1.int64) then rbeta := 30872.int64 - 1.int64
    val skip0 = hit && ttdepth >= depth - 3.int64 && ttscore < rbeta
    if !skip0 then
      val pfr = ca-get64(sg, 7.int64)
      ca-set64(sg, 7.int64, pfr + 512.int64)
      val pn = gen-moves-tac(cx, ply)
      hpci := 0.int64
      while{ hpci < pn }
        ca-set64(scr, pfr + hpci, ca-get64(mstack, ply * 256.int64 + hpci))
        hpci := hpci + 1.int64
      score-moves(cx, scx, pfr, pn, ttmove, ply, 0.int64)
      hpi := 0.int64
      while{ hpi < pn && !pexit }
        pick-move(scx, pfr, pn, hpi)
        val pm = ca-get64(scr, pfr + hpi)
        if see-ge(cx, pm, rbeta - eval) then
          val pcm2 = ca-get64(board, pm.and(63.int64))
          val pok = do-move(cx, pm)
          if pok then
            ca-set64(mpcA, ply, pcm2)
            ca-set64(mtoA, ply, pm.shr(6).and(63.int64))
            ca-set64(dextA, ply + 1.int64, ca-get64(dextA, ply))
            xpscore := 0.int64 - qsearch(cx, scx, 0.int64 - rbeta, 0.int64 - rbeta + 1.int64, ply + 1.int64)
            if xpscore >= rbeta then xpscore := 0.int64 - negamax(cx, scx, 0.int64 - rbeta, 0.int64 - rbeta + 1.int64, depth - 4.int64, ply + 1.int64, True)
            unmake-move(cx)
            if ca-get64(sg, 2.int64) != 0.int64 then
              pexit := True
              prval := 0.int64
            if !pexit then
              if xpscore >= rbeta then
                tt-store(scx, key, pm, score-to-tt(xpscore, ply), depth - 3.int64, 2.int64)
                prval := xpscore
                pexit := True
        hpi := hpi + 1.int64
      ca-set64(sg, 7.int64, pfr)
  if pexit then return sret(ca-get64(scx, 18.int64), fr0, prval)
  if flag-at(scx, 4.int64) && depth >= 4.int64 && ttmove == 0.int64 then depth := depth - 1.int64
  cm := 0.int64
  prev := 0.int64
  prev-to := 0.int64
  if ca-get64(meta, 5.int64) > 0.int64 then
    prev := ca-get64(umove, ca-get64(meta, 5.int64) - 1.int64)
    if prev != 0.int64 then
      prev-to := prev.shr(6).and(63.int64)
      cm := ca-get64(counter, ca-get64(board, prev-to) * 64.int64 + prev-to)
  val fr = ca-get64(sg, 7.int64)
  ca-set64(sg, 7.int64, fr + 1024.int64)
  val n = gen-moves(cx, ply)
  ci2 := 0.int64
  while{ ci2 < n }
    ca-set64(scr, fr + ci2, ca-get64(mstack, ply * 256.int64 + ci2))
    ci2 := ci2 + 1.int64
  score-moves(cx, scx, fr, n, ttmove, ply, cm)
  best := 0.int64 - 32000.int64
  bestmove := 0.int64
  legal := 0.int64
  nquiets := 0.int64
  ncaps := 0.int64
  i := 0.int64
  done := False
  while{ i < n && !done }
    pick-move(scx, fr, n, i)
    val m = ca-get64(scr, fr + i)
    val iscore = ca-get64(scr, fr + 256.int64 + i)
    if m != excl then
      val flag = m.shr(12).and(15.int64)
      val quiet = (flag.and(4.int64) == 0.int64) && (flag < 8.int64)
      xskip := False
      if ply > 0.int64 && best > (0.int64 - 30872.int64) && !chk then
        if quiet then
          if flag-at(scx, 6.int64) && depth <= 6.int64 then
            val lmp-lim = (sp-at(scx, 9.int64) + depth * depth) / (if improving then 1.int64 else 2.int64)
            if nquiets >= lmp-lim then xskip := True
          if !xskip && flag-at(scx, 5.int64) && depth <= 6.int64 && !pvnode && (eval + sp-at(scx, 7.int64) + sp-at(scx, 8.int64) * depth) <= alpha then xskip := True
        if !quiet && flag-at(scx, 8.int64) && depth <= 6.int64 && iscore < 0.int64 then
          if !see-ge(cx, m, 0.int64 - sp-at(scx, 10.int64) * depth) then xskip := True
      if !xskip then
        xext := 0.int64
        if flag-at(scx, 10.int64) && m == ttmove && ply > 0.int64 && depth >= 8.int64 && excl == 0.int64 && hit && (ttbound == 2.int64 || ttbound == 1.int64) && ttdepth >= depth - 3.int64 && ttscore < 30872.int64 && ttscore > (0.int64 - 30872.int64) then
          val sbeta = ttscore - 2.int64 * depth
          ca-set64(exclA, ply, m)
          val sc3 = negamax(cx, scx, sbeta - 1.int64, sbeta, (depth - 1.int64) / 2.int64, ply, False)
          ca-set64(exclA, ply, 0.int64)
          if ca-get64(sg, 2.int64) != 0.int64 then
            rexit := True
            rval := 0.int64
            done := True
          if !rexit then
            if sc3 < sbeta then
              xext := 1.int64
              if flag-at(scx, 17.int64) && !pvnode && sc3 < sbeta - 25.int64 && ca-get64(dextA, ply) < 8.int64 then xext := 2.int64
            if sc3 >= sbeta then
              if sbeta >= beta then
                rval := sbeta
                rexit := True
                done := True
              if flag-at(scx, 17.int64) && ttscore >= beta then xext := 0.int64 - 1.int64
        if !rexit then
          val pcm = ca-get64(board, m.and(63.int64))
          val okm = do-move(cx, m)
          if okm then
            legal := legal + 1.int64
            ca-set64(mpcA, ply, pcm)
            ca-set64(mtoA, ply, m.shr(6).and(63.int64))
            ca-set64(dextA, ply + 1.int64, ca-get64(dextA, ply))
            if xext >= 2.int64 then ca-set64(dextA, ply + 1.int64, ca-get64(dextA, ply) + 1.int64)
            val gives = in-check(cx)
            if quiet then
              ca-set64(scr, fr + 512.int64 + nquiets, m)
              nquiets := nquiets + 1.int64
            if !quiet && flag.and(4.int64) != 0.int64 then
              ca-set64(scr, fr + 768.int64 + ncaps, m)
              ncaps := ncaps + 1.int64
            val new-depth = depth - 1.int64 + xext
            xscore := 0.int64
            if legal == 1.int64 then
              xscore := 0.int64 - negamax(cx, scx, 0.int64 - beta, 0.int64 - alpha, new-depth, ply + 1.int64, True)
            if legal > 1.int64 then
              xr := 0.int64
              if flag-at(scx, 7.int64) && depth >= 3.int64 && legal > (1.int64 + (if pvnode then 1.int64 else 0.int64)) && quiet then
                val dd = if depth < 63.int64 then depth else 63.int64
                val ll = if legal < 63.int64 then legal else 63.int64
                xr := ca-get64(ca-get64(scx, 16.int64), dd * 64.int64 + ll)
                if pvnode then xr := xr - 1.int64
                if m == ca-get64(killers, ply * 2.int64) || m == ca-get64(killers, ply * 2.int64 + 1.int64) || m == cm then xr := xr - 1.int64
                if !improving then xr := xr + 1.int64
                if gives then xr := xr - 1.int64
                xr := xr + policy-lmr-delta(cx, m)
                val hsum = ca-get64(history, pcm * 64.int64 + ca-get64(mtoA, ply))
                if flag-at(scx, 13.int64) then xr := xr - tdiv(hsum + cont-score(scx, ply, pcm, ca-get64(mtoA, ply)), 12000.int64)
                if !flag-at(scx, 13.int64) then xr := xr - tdiv(hsum, 8000.int64)
                if flag-at(scx, 15.int64) && ttmove != 0.int64 then
                  if ttmove.shr(12).and(15.int64).and(4.int64) != 0.int64 then xr := xr + 1.int64
                if xr < 0.int64 then xr := 0.int64
                if xr > new-depth - 1.int64 then xr := new-depth - 1.int64
              if flag-at(scx, 15.int64) && depth >= 3.int64 && legal > 3.int64 && !quiet && iscore < 0.int64 then
                val dd2 = if depth < 63.int64 then depth else 63.int64
                val ll2 = if legal < 63.int64 then legal else 63.int64
                xr := ca-get64(ca-get64(scx, 16.int64), dd2 * 64.int64 + ll2) / 2.int64
                if xr < 0.int64 then xr := 0.int64
                if xr > new-depth - 1.int64 then xr := new-depth - 1.int64
              xscore := 0.int64 - negamax(cx, scx, 0.int64 - alpha - 1.int64, 0.int64 - alpha, new-depth - xr, ply + 1.int64, True)
              if xscore > alpha && xr > 0.int64 then xscore := 0.int64 - negamax(cx, scx, 0.int64 - alpha - 1.int64, 0.int64 - alpha, new-depth, ply + 1.int64, True)
              if xscore > alpha && xscore < beta then xscore := 0.int64 - negamax(cx, scx, 0.int64 - beta, 0.int64 - alpha, new-depth, ply + 1.int64, True)
            unmake-move(cx)
            if ca-get64(sg, 2.int64) != 0.int64 then
              rexit := True
              rval := 0.int64
              done := True
            if !rexit then
              if xscore > best then
                best := xscore
                bestmove := m
                if xscore > alpha then
                  alpha := xscore
                  ca-set64(pvtab, ply * 129.int64 + ply, m)
                  xk := ply + 1.int64
                  while{ xk < ca-get64(pvlen, ply + 1.int64) }
                    ca-set64(pvtab, ply * 129.int64 + xk, ca-get64(pvtab, (ply + 1.int64) * 129.int64 + xk))
                    xk := xk + 1.int64
                  ca-set64(pvlen, ply, if ca-get64(pvlen, ply + 1.int64) > (ply + 1.int64) then ca-get64(pvlen, ply + 1.int64) else ply + 1.int64)
                  if ply == 0.int64 then ca-set64(sg, 3.int64, m)
                  if alpha >= beta then
                    val bonus0 = 16.int64 * depth * depth
                    val bonus = if bonus0 < 1600.int64 then bonus0 else 1600.int64
                    if flag-at(scx, 12.int64) then
                      xk2 := 0.int64
                      while{ xk2 < ncaps }
                        val cm2 = ca-get64(scr, fr + 768.int64 + xk2)
                        if cm2 != m then
                          val cpc = ca-get64(board, cm2.and(63.int64))
                          val cto = cm2.shr(6).and(63.int64)
                          val cidx = (cpc * 64.int64 + cto) * 6.int64 + cap-type(cx, cm2)
                          ca-set64(capthist, cidx, hist-upd(ca-get64(capthist, cidx), 0.int64 - bonus))
                        xk2 := xk2 + 1.int64
                      if !quiet && flag.and(4.int64) != 0.int64 then
                        val midx = (ca-get64(board, m.and(63.int64)) * 64.int64 + m.shr(6).and(63.int64)) * 6.int64 + cap-type(cx, m)
                        ca-set64(capthist, midx, hist-upd(ca-get64(capthist, midx), bonus))
                    if quiet then
                      if ca-get64(killers, ply * 2.int64) != m then
                        ca-set64(killers, ply * 2.int64 + 1.int64, ca-get64(killers, ply * 2.int64))
                        ca-set64(killers, ply * 2.int64, m)
                      if prev != 0.int64 then ca-set64(counter, ca-get64(board, prev-to) * 64.int64 + prev-to, m)
                      xk3 := 0.int64
                      while{ xk3 < nquiets }
                        val qm = ca-get64(scr, fr + 512.int64 + xk3)
                        val pc2 = ca-get64(board, qm.and(63.int64))
                        val to2 = qm.shr(6).and(63.int64)
                        val hidx = pc2 * 64.int64 + to2
                        if qm == m then
                          ca-set64(history, hidx, hist-upd(ca-get64(history, hidx), bonus))
                          if flag-at(scx, 13.int64) then cont-update(scx, ply, pc2, to2, bonus)
                        if qm != m then
                          ca-set64(history, hidx, hist-upd(ca-get64(history, hidx), 0.int64 - bonus))
                          if flag-at(scx, 13.int64) then cont-update(scx, ply, pc2, to2, 0.int64 - bonus)
                        xk3 := xk3 + 1.int64
                    done := True
    i := i + 1.int64
  if rexit then return sret(ca-get64(scx, 18.int64), fr0, rval)
  if legal == 0.int64 then
    if excl != 0.int64 then return sret(ca-get64(scx, 18.int64), fr0, alpha)
    if chk then return sret(ca-get64(scx, 18.int64), fr0, 0.int64 - 31000.int64 + ply)
    return sret(ca-get64(scx, 18.int64), fr0, 0.int64)
  if excl != 0.int64 then return sret(ca-get64(scx, 18.int64), fr0, best)
  bound := 3.int64
  if best >= beta then bound := 2.int64
  if best < beta && best > alpha_in then bound := 1.int64
  tt-store(scx, key, bestmove, score-to-tt(best, ply), depth, bound)
  if flag-at(scx, 14.int64) && !chk && best < 30872.int64 && best > (0.int64 - 30872.int64) then
    val bflag = bestmove.shr(12).and(15.int64)
    if bestmove == 0.int64 || (bflag.and(4.int64) == 0.int64 && bflag < 8.int64) then
      val bad-lower = (bound == 2.int64) && (best <= seval)
      val bad-upper = (bound == 3.int64) && (best >= seval)
      if !bad-lower && !bad-upper then
        val ci2 = ca-get64(meta, 7.int64).and(16383.int64)
        val err = (best - seval) * 256.int64
        hw := depth + 1.int64
        if hw > 16.int64 then hw := 16.int64
        val cidx2 = ca-get64(meta, 0.int64) * 16384.int64 + ci2
        hnv := tdiv(ca-get64(corrA, cidx2) * (256.int64 - hw) + err * hw, 256.int64)
        if hnv < (0.int64 - 128.int64 * 256.int64) then hnv := 0.int64 - 128.int64 * 256.int64
        if hnv > (128.int64 * 256.int64) then hnv := 128.int64 * 256.int64
        ca-set64(corrA, cidx2, hnv)
  sret(ca-get64(scx, 18.int64), fr0, best)

// ---- approfondissement iteratif (fidele a main_search de search.pmr) -----

pub noinline fun pv-string(scx : int64) : div string
  val pvtab = ca-get64(scx, 5.int64)
  val pvlen = ca-get64(scx, 6.int64)
  var acc := ""
  var k := 0.int64
  val lim = ca-get64(pvlen, 0.int64)
  while{ k < lim }
    acc := acc ++ (if k > 0.int64 then " " else "") ++ move-str(ca-get64(pvtab, k))
    k := k + 1.int64
  acc

pub fun score-str(score : int64) : string
  if score >= 30872.int64 then "mate " ++ ((31000.int64 - score + 1.int64) / 2.int64).show
  elif score <= (0.int64 - 30872.int64) then "mate " ++ (0.int64 - (31000.int64 + score) / 2.int64).show
  else "cp " ++ score.show

pub noinline fun prepare-root(cx : int64, scx : int64) : <exn,div> (int64, int64)
  val sg = ca-get64(scx, 18.int64)
  val killers = ca-get64(scx, 2.int64)
  val history = ca-get64(scx, 3.int64)
  ca-set64(sg, 0.int64, 0.int64)
  ca-set64(sg, 2.int64, 0.int64)
  ca-set64(sg, 3.int64, 0.int64)
  ca-set64(sg, 1.int64, 0.int64)
  var i := 0.int64
  while{ i < 256.int64 }
    ca-set64(killers, i, 0.int64)
    i := i + 1.int64
  i := 0.int64
  while{ i < 768.int64 }
    ca-set64(history, i, tdiv(ca-get64(history, i), 2.int64))
    i := i + 1.int64
  val n = gen-moves(cx, 0.int64)
  val mstack = ca-get64(cx, 24.int64)
  var legal := 0.int64
  var first := 0.int64
  i := 0.int64
  while{ i < n }
    val m = ca-get64(mstack, i)
    val ok = do-move(cx, m)
    if ok then
      unmake-move(cx)
      legal := legal + 1.int64
      if first == 0.int64 then first := m
    i := i + 1.int64
  (first, legal)

pub noinline fun main-search(cx : int64, scx : int64, depth-lim : int64, first-legal : int64, legal : int64) : <console,exn,div> int64
  val sg = ca-get64(scx, 18.int64)
  val pvtab = ca-get64(scx, 5.int64)
  var best-move := 0.int64
  var prev-score := 0.int64
  var prev-best := 0.int64
  var stable := 0.int64
  if legal == 0.int64 then return 0.int64
  var d := 1.int64
  var done := False
  var delta := 32000.int64
  var alpha := 0.int64 - 32000.int64
  var beta := 32000.int64
  var score := 0.int64
  var asp-done := False
  var usoft := 0.int64
  while{ d <= depth-lim && !done }
    ca-set64(sg, 1.int64, 0.int64)
    delta := 32000.int64
    alpha := 0.int64 - 32000.int64
    beta := 32000.int64
    if flag-at(scx, 0.int64) && d >= 5.int64 then
      delta := sp-at(scx, 13.int64)
      alpha := prev-score - delta
      if alpha < (0.int64 - 32000.int64) then alpha := 0.int64 - 32000.int64
      beta := prev-score + delta
      if beta > 32000.int64 then beta := 32000.int64
    score := 0.int64
    asp-done := False
    while{ !asp-done }
      score := negamax(cx, scx, alpha, beta, d, 0.int64, True)
      if ca-get64(sg, 2.int64) != 0.int64 then asp-done := True
      if ca-get64(sg, 2.int64) == 0.int64 then
        if score <= alpha then
          beta := tdiv(alpha + beta, 2.int64)
          alpha := score - delta
          if alpha < (0.int64 - 32000.int64) then alpha := 0.int64 - 32000.int64
          delta := delta + delta / 2.int64
        elif score >= beta then
          beta := score + delta
          if beta > 32000.int64 then beta := 32000.int64
          delta := delta + delta / 2.int64
        else asp-done := True
    if ca-get64(sg, 2.int64) != 0.int64 then
      if ca-get64(sg, 3.int64) != 0.int64 then best-move := ca-get64(sg, 3.int64)
      done := True
    if !done then
      best-move := ca-get64(pvtab, 0.int64)
      val ucxm = ca-get64(scx, 22.int64)
      if ucxm == 0.int64 then
        println("info depth " ++ d.show ++ " seldepth " ++ ca-get64(sg, 1.int64).show ++ " score " ++ score-str(score) ++ " nodes " ++ ca-get64(sg, 0.int64).show ++ " pv " ++ pv-string(scx))
      if ucxm != 0.int64 then
        out-line(uci-info-line(cx, scx, ucxm, d, score))
      ca-set64(sg, 8.int64, score)
      if ca-get64(sg, 6.int64) > 0.int64 && ca-get64(sg, 0.int64) >= ca-get64(sg, 6.int64) then done := True
      if !done then
        if best-move == prev-best then
          stable := stable + 1.int64
          if stable > 6.int64 then stable := 6.int64
        if best-move != prev-best then stable := 0.int64
        prev-best := best-move
        if ucxm != 0.int64 && ca-get64(ucxm, 4.int64) != 0.int64 && ca-get64(ucxm, 3.int64) == 0.int64 then
          if legal == 1.int64 then done := True
          if !done then
            usoft := ca-get64(ucxm, 6.int64)
            if flag-at(scx, 11.int64) then
              usoft := usoft * (130.int64 - 12.int64 * stable) / 100.int64
              if score - prev-score > 40.int64 || prev-score - score > 40.int64 then usoft := usoft * 13.int64 / 10.int64
            val tlim = if usoft < ca-get64(ucxm, 5.int64) then usoft else ca-get64(ucxm, 5.int64)
            val ems = now-ms-c() - ca-get64(ucxm, 7.int64)
            if ems >= tlim * 55.int64 / 100.int64 then done := True
        prev-score := score
        if score >= 30872.int64 || score <= (0.int64 - 30872.int64) then
          val dist = 31000.int64 - absi64(score)
          if d >= 2.int64 * dist + 2.int64 then done := True
        d := d + 1.int64
  if best-move == 0.int64 then best-move := first-legal
  ca-set64(sg, 10.int64, best-move)
  best-move

// ---- modes banc de recherche ----------------------------------------------

pub fun count-list(args : list<string>) : int
  match args
    Nil -> 0
    Cons(_, rest) -> 1 + count-list(rest)

pub fun join-range(args : list<string>, i : int, upto : int, acc : string) : string
  match args
    Nil -> acc
    Cons(x, rest) ->
      if i > 0 then join-range(rest, i - 1, upto, acc)
      elif upto > 0 then join-range(rest, 0, upto - 1, if acc == "" then x else acc ++ " " ++ x)
      else acc


pub fun has-eq(a : string) : <exn,div> bool
  val av = a.vector
  var i := 0
  var f := False
  while{ i < a.count }
    if av[i] == '=' then f := True
    i := i + 1
  f

pub fun apply-setting(scx : int64, a : string) : <exn,div> ()
  val av = a.vector
  val kind = av[0]
  var i := 1
  var idx := 0
  while{ i < a.count && av[i] != '=' }
    idx := idx * 10 + (av[i].int - '0'.int)
    i := i + 1
  i := i + 1
  var neg := False
  if i < a.count && av[i] == '-' then
    neg := True
    i := i + 1
  var v := 0
  while{ i < a.count }
    v := v * 10 + (av[i].int - '0'.int)
    i := i + 1
  if neg then v := 0 - v
  if kind == 'f' then ca-set64(ca-get64(scx, 17.int64), int64(idx), int64(v))
  if kind == 'p' then ca-set64(ca-get64(scx, 15.int64), int64(idx), int64(v))

pub noinline fun apply-move(cx : int64, s : string) : <exn,div> bool
  val n = gen-moves(cx, 0.int64)
  val mstack = ca-get64(cx, 24.int64)
  var i := 0.int64
  var found := False
  while{ i < n && !found }
    val m = ca-get64(mstack, i)
    if move-str(m) == s then found := do-move(cx, m)
    i := i + 1.int64
  found



// ---- chargement du .snn (phase 3) ---------------------------------------
// Lecture binaire octet par octet via stdio C (le std/os/file de Koka ne
// lit que du texte). Validation et remplissage fideles a nnue_load de
// Pomar v3 : en-tete SNN3, version 3 ou 4, hidden 128, qa 255 ; OUT_B en
// i32 si v4, i16 si v3 ; table de politique si le fichier est assez long.

pub extern f-open( path : string ) : int64
  c inline "((int64_t)(uintptr_t)fopen(kk_string_cbuf_borrow(#1, NULL, kk_get_context()), \"rb\"))"

pub extern f-getc( f : int64 ) : int64
  c inline "((int64_t)fgetc((FILE*)(uintptr_t)(#1)))"

pub extern f-close( f : int64 ) : ()
  c inline "(fclose((FILE*)(uintptr_t)(#1)), kk_Unit)"

fun le-u32-at(buf : int64, k : int64) : int64
  ca-get64(buf, k) + ca-get64(buf, k + 1.int64) * 256.int64 + ca-get64(buf, k + 2.int64) * 65536.int64 + ca-get64(buf, k + 3.int64) * 16777216.int64

fun le-i16-at(buf : int64, k : int64) : int64
  val u = ca-get64(buf, k) + ca-get64(buf, k + 1.int64) * 256.int64
  if u >= 32768.int64 then u - 65536.int64 else u

fun le-i32-at(buf : int64, k : int64) : int64
  val u = le-u32-at(buf, k)
  if u >= 2147483648.int64 then u - 4294967296.int64 else u

pub noinline fun nn-load-file(nn : int64, path : string) : <console,exn,div> bool
  val f = f-open(path)
  if f == 0.int64 then
    println("info string echec chargement SNN3 : " ++ path ++ " (repli HCE v2)")
    return False
  val cap = 400000.int64
  val buf = ca-alloc64(cap)
  var n := 0.int64
  var go := True
  while{ go }
    val b = f-getc(f)
    if b < 0.int64 then go := False
    if b >= 0.int64 then
      if n < cap then ca-set64(buf, n, b)
      n := n + 1.int64
  f-close(f)
  val minb = 20.int64 + (768.int64 * 128.int64 + 128.int64 + 256.int64) * 2.int64 + 2.int64
  var ok := n >= minb && n <= cap
  if ok && !(ca-get64(buf, 0.int64) == 83.int64 && ca-get64(buf, 1.int64) == 78.int64 && ca-get64(buf, 2.int64) == 78.int64 && ca-get64(buf, 3.int64) == 51.int64) then ok := False
  val ver = if n >= 20.int64 then le-u32-at(buf, 4.int64) else 0.int64
  val hid = if n >= 20.int64 then le-u32-at(buf, 8.int64) else 0.int64
  val qa = if n >= 20.int64 then le-u32-at(buf, 12.int64) else 0.int64
  val kind = if n >= 20.int64 then le-u32-at(buf, 16.int64) else 0.int64
  if ok && !((ver == 3.int64 || ver == 4.int64) && hid == 128.int64 && qa == 255.int64) then ok := False
  if !ok then
    println("info string echec chargement SNN3 : " ++ path ++ " (repli HCE v2)")
    return False
  val ftw = ca-get64(nn, 7.int64)
  val ftb = ca-get64(nn, 8.int64)
  val outw = ca-get64(nn, 9.int64)
  val pol = ca-get64(nn, 12.int64)
  var off := 20.int64
  var i := 0.int64
  while{ i < 98304.int64 }
    ca-set64(ftw, i, le-i16-at(buf, off))
    off := off + 2.int64
    i := i + 1.int64
  i := 0.int64
  while{ i < 128.int64 }
    ca-set64(ftb, i, le-i16-at(buf, off))
    off := off + 2.int64
    i := i + 1.int64
  i := 0.int64
  while{ i < 256.int64 }
    ca-set64(outw, i, le-i16-at(buf, off))
    off := off + 2.int64
    i := i + 1.int64
  if ver == 4.int64 then
    ca-set64(nn, 4.int64, le-i32-at(buf, off))
    off := off + 4.int64
  if ver == 3.int64 then
    ca-set64(nn, 4.int64, le-i16-at(buf, off))
    off := off + 2.int64
  var haspol := False
  if n >= off + 98304.int64 then
    i := 0.int64
    while{ i < 49152.int64 }
      ca-set64(pol, i, le-i16-at(buf, off))
      off := off + 2.int64
      i := i + 1.int64
    ca-set64(nn, 5.int64, 1.int64)
    haspol := True
  ca-set64(nn, 2.int64, kind)
  ca-set64(nn, 3.int64, ver)
  ca-set64(nn, 0.int64, 1.int64)
  println("info string LeelaNets SNN3 charge : " ++ path ++ " (format v" ++ ver.show ++ ", kind=" ++ kind.show ++ ", blend=" ++ ca-get64(nn, 1.int64).show ++ "%, policy=" ++ (if haspol then "true" else "false") ++ ")")
  True

// Attache un contexte NN au cx, charge le .snn si path != "" / "none",
// applique blend si >= 0, puis recalcule l'accumulateur sur la position.
pub noinline fun setup-nn(cx : int64, path : string, blend : int64) : <console,exn,div> bool
  val nn = make-nn()
  ca-set64(cx, 45.int64, nn)
  if blend >= 0.int64 then ca-set64(nn, 1.int64, blend)
  val ok = if path == "" || path == "none" then False else nn-load-file(nn, path)
  nn-refresh(cx)
  ok

// ---- preuve de l'incremental ----------------------------------------------
// Parcourt l'arbre des coups (jouer/annuler) et compare, a chaque noeud
// visite et apres chaque annulation, l'accumulateur entretenu a un
// recalcul complet. acc : 0 controles, 1 ecarts elementaires, 2 coups joues.

noinline fun proof-walk(cx : int64, depth : int64, ply : int64, acc : int64) : div ()
  ca-set64(acc, 0.int64, ca-get64(acc, 0.int64) + 1.int64)
  ca-set64(acc, 1.int64, ca-get64(acc, 1.int64) + nn-check(cx))
  if depth > 0.int64 then
    val n = gen-moves(cx, ply)
    val mstack = ca-get64(cx, 24.int64)
    var i := 0.int64
    while{ i < n }
      val m = ca-get64(mstack, ply * 256.int64 + i)
      val okm = do-move(cx, m)
      if okm then
        ca-set64(acc, 2.int64, ca-get64(acc, 2.int64) + 1.int64)
        proof-walk(cx, depth - 1.int64, ply + 1.int64, acc)
        unmake-move(cx)
        ca-set64(acc, 0.int64, ca-get64(acc, 0.int64) + 1.int64)
        ca-set64(acc, 1.int64, ca-get64(acc, 1.int64) + nn-check(cx))
      if !okm then
        ca-set64(acc, 0.int64, ca-get64(acc, 0.int64) + 1.int64)
        ca-set64(acc, 1.int64, ca-get64(acc, 1.int64) + nn-check(cx))
      i := i + 1.int64

pub noinline fun proof-one(t : tables, nnpath : string, name : string, fen : string, depth : int64, acc : int64) : <console,exn,div> ()
  val s = make-state(t)
  if parse-fen(t, s, fen) then
    val cx = make-cx(t, s)
    val nn = make-nn()
    ca-set64(cx, 45.int64, nn)
    val ok = nn-load-file(nn, nnpath)
    if ok then
      nn-refresh(cx)
      val c0 = ca-get64(acc, 0.int64)
      val b0 = ca-get64(acc, 1.int64)
      val m0 = ca-get64(acc, 2.int64)
      proof-walk(cx, depth, 0.int64, acc)
      println("proof " ++ name ++ " depth " ++ depth.show ++ " : controles=" ++ (ca-get64(acc, 0.int64) - c0).show ++ " ecarts=" ++ (ca-get64(acc, 1.int64) - b0).show ++ " coups=" ++ (ca-get64(acc, 2.int64) - m0).show)

// ---- banc d'evaluation hybride ---------------------------------------------

pub noinline fun evalsuite3-run(t : tables, nn : int64, xs : list<(string, int64)>) : <console,exn,div> ()
  match xs
    Nil -> ()
    Cons(x, rest) ->
      val s = make-state(t)
      if parse-fen(t, s, x.fst) then
        val cx = make-cx(t, s)
        ca-set64(cx, 45.int64, nn)
        nn-refresh(cx)
        println("EVAL3 hce=" ++ evaluate(cx).show ++ " nn=" ++ nn-eval-acc(cx).show ++ " v3=" ++ evaluate-v3(cx).show ++ " phase=" ++ pos-phase(cx).show ++ " fen=" ++ x.fst)
      evalsuite3-run(t, nn, rest)

fun build-cxs(t : tables, nn : int64, xs : list<(string, int64)>, acc : list<int64>) : <exn,div> list<int64>
  match xs
    Nil -> acc
    Cons(x, rest) ->
      val s = make-state(t)
      if parse-fen(t, s, x.fst) then
        val cx = make-cx(t, s)
        ca-set64(cx, 45.int64, nn)
        nn-refresh(cx)
        build-cxs(t, nn, rest, Cons(cx, acc))
      else build-cxs(t, nn, rest, acc)

// Comme build-cxs mais un contexte NN propre a chaque position :
// l'accumulateur vit dans le contexte NN, le partager entre positions
// le rendrait faux pour toutes sauf la derniere rafraichie.
pub noinline fun build-cxs3(t : tables, nnpath : string, xs : list<(string, int64)>, acc : list<int64>) : <console,exn,div> list<int64>
  match xs
    Nil -> acc
    Cons(x, rest) ->
      val s = make-state(t)
      if parse-fen(t, s, x.fst) then
        val cx = make-cx(t, s)
        val nn = make-nn()
        ca-set64(cx, 45.int64, nn)
        val ok = nn-load-file(nn, nnpath)
        nn-refresh(cx)
        build-cxs3(t, nnpath, rest, Cons(cx, acc))
      else build-cxs3(t, nnpath, rest, acc)

pub noinline fun bench3-loop(cxs : list<int64>, reps : int64, sum : int64, cnt : int64) : div (int64, int64)
  if reps <= 0.int64 then (sum, cnt)
  else
    match cxs
      Nil -> (sum, cnt)
      Cons(cx, rest) ->
        val r = bench3-loop(rest, reps, sum, cnt)
        bench3-loop-one(cx, reps, r.fst, r.snd)

fun bench3-loop-one(cx : int64, reps : int64, sum : int64, cnt : int64) : div (int64, int64)
  var s := sum
  var c := cnt
  var i := 0.int64
  while{ i < reps }
    s := s + evaluate-v3(cx)
    c := c + 1.int64
    i := i + 1.int64
  (s, c)


pub extern now-ms-c() : int64
  c inline "({ struct timespec { long tv_sec; long tv_nsec; }; extern int clock_gettime(int, struct timespec*); struct timespec ts; clock_gettime(0, &ts); (int64_t)(ts.tv_sec*1000 + ts.tv_nsec/1000000); })"

pub extern stdin-poll() : int64
  c inline "({ struct pollfd { int fd; short events; short revents; }; extern int poll(struct pollfd*, unsigned long, int); struct pollfd p; p.fd=0; p.events=1; p.revents=0; int r=poll(&p,1,0); (int64_t)(r>0 && (p.revents&1) ? 1 : 0); })"

pub extern stdin-readbyte() : int64
  c inline "({ extern long read(int, void*, unsigned long); unsigned char b; long n=read(0,&b,1); (int64_t)(n==1 ? (long)b : -1); })"

pub extern out-flush() : ()
  c inline "(fflush(stdout), kk_Unit)"

pub extern sleep-us( us : int64 ) : ()
  c inline "({ extern int usleep(unsigned int); usleep((unsigned int)(#1)); kk_Unit; })"

pub extern diag-write( s : string ) : ()
  c inline "(fprintf(stderr, \"%s\\n\", kk_string_cbuf_borrow(#1, NULL, kk_get_context())), fflush(stderr), kk_Unit)"

pub noinline fun out-line(s : string) : <console> ()
  println(s)
  out-flush()

pub noinline fun diag-line(s : string) : ()
  diag-write(s)

noinline fun is-ws-b(b : int64) : bool
  b == 32.int64 || b == 9.int64 || b == 13.int64

noinline fun qeq(ucx : int64, a : int64, len : int64, w : string) : <exn,div> bool
  val qb = ca-get64(ucx, 19.int64)
  val wv = w.vector
  if len != int64(w.count) then return False
  var i := 0.int64
  var ok := True
  while{ i < len && ok }
    if ca-get64(qb, a + i) != int64(wv[int(i)].int) then ok := False
    i := i + 1.int64
  ok

noinline fun line-flags(ucx : int64, a : int64, b0 : int64) : <exn,div> ()
  var b := b0
  val qb = ca-get64(ucx, 19.int64)
  while{ b > a && is-ws-b(ca-get64(qb, b - 1.int64)) }
    b := b - 1.int64
  val len = b - a
  if qeq(ucx, a, len, "stop") || qeq(ucx, a, len, "quit") then ca-set64(ucx, 0.int64, 1.int64)
  if qeq(ucx, a, len, "ponderhit") then ca-set64(ucx, 2.int64, 0.int64)

pub noinline fun drain-stdin(ucx : int64) : <exn,div> ()
  val qb = ca-get64(ucx, 19.int64)
  var guard := 0
  var go := True
  var ck := 0.int64
  var cw := 0.int64
  var tail := 0.int64
  while{ go && guard < 100000 }
    if stdin-poll() == 0.int64 then go := False
    if go then
      val b = stdin-readbyte()
      if b < 0.int64 then
        ca-set64(ucx, 1.int64, 1.int64)
        go := False
      if b >= 0.int64 then
        tail := ca-get64(ucx, 21.int64)
        if tail >= 1048576.int64 then
          val hd = ca-get64(ucx, 20.int64)
          if hd > 0.int64 then
            ck := hd
            cw := 0.int64
            while{ ck < tail }
              ca-set64(qb, cw, ca-get64(qb, ck))
              ck := ck + 1.int64
              cw := cw + 1.int64
            ca-set64(ucx, 20.int64, 0.int64)
            ca-set64(ucx, 21.int64, cw)
            ca-set64(ucx, 22.int64, ca-get64(ucx, 22.int64) - hd)
            tail := cw
          if tail >= 1048576.int64 then tail := 1048575.int64
        ca-set64(qb, tail, b)
        tail := tail + 1.int64
        ca-set64(ucx, 21.int64, tail)
        if b == 10.int64 then
          line-flags(ucx, ca-get64(ucx, 22.int64), tail - 1.int64)
          ca-set64(ucx, 22.int64, tail)
      guard := guard + 1

pub noinline fun queue-find-nl(ucx : int64) : <exn,div> int64
  val qb = ca-get64(ucx, 19.int64)
  var i := ca-get64(ucx, 20.int64)
  val qt = ca-get64(ucx, 21.int64)
  var found := 0.int64 - 1.int64
  while{ i < qt && found < 0.int64 }
    if ca-get64(qb, i) == 10.int64 then found := i
    i := i + 1.int64
  found

pub noinline fun queue-extract(ucx : int64, nl : int64) : <exn,div> string
  val qb = ca-get64(ucx, 19.int64)
  val qh = ca-get64(ucx, 20.int64)
  var end := nl
  while{ end > qh && is-ws-b(ca-get64(qb, end - 1.int64)) }
    end := end - 1.int64
  var len := end - qh
  if len > 8192.int64 then len := 8192.int64
  var s := ""
  var k := 0.int64
  while{ k < len }
    s := s ++ (int(ca-get64(qb, qh + k))).char.string
    k := k + 1.int64
  val nq = nl + 1.int64
  if nq >= ca-get64(ucx, 21.int64) then
    ca-set64(ucx, 20.int64, 0.int64)
    ca-set64(ucx, 21.int64, 0.int64)
    ca-set64(ucx, 22.int64, 0.int64)
  if nq < ca-get64(ucx, 21.int64) then ca-set64(ucx, 20.int64, nq)
  s

// (1, ligne) ou (0, "") si EOF sans ligne complete.
noinline fun cp-to-wdl(cp : int64, phase : int64) : (int64, int64, int64)
  var x := cp
  if x > 2000.int64 then x := 2000.int64
  if x < (0.int64 - 2000.int64) then x := 0.int64 - 2000.int64
  val spread = 165.int64 - (if phase < 24.int64 then phase else 24.int64)
  val num-w = x - spread
  val num-l = (0.int64 - x) - spread
  var w := 500.int64 + tdiv(num-w * 500.int64, 260.int64 + absi64(num-w))
  var l := 500.int64 + tdiv(num-l * 500.int64, 260.int64 + absi64(num-l))
  if w < 0.int64 then w := 0.int64
  if w > 1000.int64 then w := 1000.int64
  if l < 0.int64 then l := 0.int64
  if l > 1000.int64 then l := 1000.int64
  if w + l > 1000.int64 then
    val excess = (w + l) - 1000.int64
    w := w - tdiv(excess, 2.int64)
    l := l - (excess - tdiv(excess, 2.int64))
  (w, 1000.int64 - w - l, l)

noinline fun uci-info-line(cx : int64, scx : int64, ucx : int64, d : int64, score : int64) : <exn,div> string
  val sg = ca-get64(scx, 18.int64)
  val nodes = ca-get64(sg, 0.int64)
  val ms = now-ms-c() - ca-get64(ucx, 7.int64)
  val nps = nodes * 1000.int64 / (if ms > 1.int64 then ms else 1.int64)
  var line := "info depth " ++ d.show ++ " seldepth " ++ ca-get64(sg, 1.int64).show ++ " score " ++ score-str(score)
  if ca-get64(ucx, 10.int64) != 0.int64 && score < 30872.int64 && score > (0.int64 - 30872.int64) then
    val wd = cp-to-wdl(score, pos-phase(cx))
    line := line ++ " wdl " ++ wd.fst.show ++ " " ++ wd.snd.show ++ " " ++ wd.thd.show
  line := line ++ " nodes " ++ nodes.show ++ " nps " ++ nps.show ++ " hashfull " ++ tt-hashfull(scx).show ++ " time " ++ ms.show
  val pv = pv-string(scx)
  line ++ " pv" ++ (if pv == "" then "" else " " ++ pv)

// ---- table de transposition : redimensionnement et effacement ----------
