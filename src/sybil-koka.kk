import sybilbase
import sybilengine
import sybiluci
import std/num/int64
import std/os/env

pub extern sys-exit( code : int64 ) : ()
  c inline "(exit((int)(#1)), kk_Unit)"

fun main()
  val t = make-tables()
  val args = get-args()
  if args.is-empty || nth-str(args, 0) == "uci" then
    uci-run(t)
    sys-exit(0.int64)
  if has-arg(args, "perft-suite") then
    val full = has-arg(args, "full")
    val limit = if full then 9223372036854775807.int64 else 6000000.int64
    val t0 = now-ms()
    val res = run-suite(t, suite-list(), limit, 0, 0.int64)
    val ms = now-ms() - t0
    val nps = if ms > 0 then (res.snd * 1000.int64) / int64(ms) else 0.int64
    println("")
    println("Total : " ++ res.snd.show ++ " noeuds en " ++ ms.show ++ " ms  (" ++ nps.show ++ " noeuds/s)")
    if res.fst == 0 then println("RESULTAT : TOUS LES TESTS REUSSIS")
    if res.fst != 0 then println("RESULTAT : " ++ res.fst.show ++ " ECHEC(S)")
  if has-arg(args, "bench") then
    val s = make-state(t)
    val t0 = now-ms()
    var nodes := 0.int64
    if parse-fen(t, s, "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1") then
      nodes := perft(make-cx(t, s), 6.int64, 0.int64)
    val s2 = make-state(t)
    if parse-fen(t, s2, "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1") then
      nodes := nodes + perft(make-cx(t, s2), 5.int64, 0.int64)
    val ms = now-ms() - t0
    val nps = if ms > 0 then (nodes * 1000.int64) / int64(ms) else 0.int64
    println("bench perft : " ++ nodes.show ++ " noeuds  " ++ ms.show ++ " ms  " ++ nps.show ++ " noeuds/s")
  if nth-str(args, 0) == "perft" then
    val depth = str-int(nth-str(args, 1))
    val fen = join-from(args, 2, "")
    val fen2 = if fen == "" then "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1" else fen
    val s = make-state(t)
    if !parse-fen(t, s, fen2) then println("FEN invalide")
    if parse-fen(t, s, fen2) then
      val cx = make-cx(t, s)
      val n = gen-moves(cx, 0.int64)
      var total := 0.int64
      var i := 0.int64
      val t0 = now-ms()
      while{ i < n }
        val m = ca-get64(ca-get64(cx, 24.int64), i)
        if do-move(cx, m) then
          val cnt = perft(cx, int64(depth - 1), 1.int64)
          unmake-move(cx)
          println(move-str(m) ++ ": " ++ cnt.show)
          total := total + cnt
        i := i + 1.int64
      val ms = now-ms() - t0
      println("")
      println("Nodes searched: " ++ total.show)
      println("Time: " ++ ms.show ++ " ms")
  if nth-str(args, 0) == "evalfen" then
    val fen = join-from(args, 1, "")
    val s = make-state(t)
    val okf = parse-fen(t, s, fen)
    if !okf then println("FEN invalide")
    if okf then println(evaluate(make-cx(t, s)).show)
  if has-arg(args, "evalsuite") then
    val fails = evalsuite-run(t, eval-list(), 0)
    println("")
    if fails == 0 then println("RESULTAT EVAL : 24/24 identiques a Pomar v2")
    if fails != 0 then println("RESULTAT EVAL : " ++ fails.show ++ " ECHEC(S)")
  if nth-str(args, 0) == "evalbench" then
    var reps := int64(str-int(nth-str(args, 1)))
    if reps <= 0.int64 then reps := 1000.int64
    val t0 = now-ms()
    val res = evalbench-run(t, eval-list(), reps, 0.int64, 0.int64)
    val ms = now-ms() - t0
    val eps = if ms > 0 then (res.snd * 1000.int64) / int64(ms) else 0.int64
    println("evalbench : " ++ res.snd.show ++ " evaluations en " ++ ms.show ++ " ms  " ++ eps.show ++ " eval/s  somme=" ++ res.fst.show)
  if nth-str(args, 0) == "search" then
    val depth = str-int(nth-str(args, 1))
    val fen = join-range(args, 2, 6, "")
    val s = make-state(t)
    val okf = parse-fen(t, s, fen)
    if !okf then println("FEN invalide")
    if okf then
      val cx = make-cx(t, s)
      val scx = make-search()
      ca-set64(cx, 44.int64, scx)
      var mi := 8
      var mok := True
      val nargs = count-list(args)
      while{ mi < nargs && mok }
        if has-eq(nth-str(args, mi)) then apply-setting(scx, nth-str(args, mi))
        elif !apply-move(cx, nth-str(args, mi)) then
          println("coup invalide : " ++ nth-str(args, mi))
          mok := False
        mi := mi + 1
      if mok then
        tt-clear(scx)
        tt-new-search(scx)
        val pr = prepare-root(cx, scx)
        val t0 = now-ms()
        val bm = main-search(cx, scx, int64(depth), pr.fst, pr.snd)
        val ms = now-ms() - t0
        val sg = ca-get64(scx, 18.int64)
        val nodes = ca-get64(sg, 0.int64)
        val nps = if ms > 0 then (nodes * 1000.int64) / int64(ms) else 0.int64
        println("RESULT depth " ++ depth.show ++ " score " ++ ca-get64(sg, 8.int64).show ++ " nodes " ++ nodes.show ++ " bestmove " ++ (if bm == 0.int64 then "0000" else move-str(bm)) ++ " time_ms " ++ ms.show ++ " nps " ++ nps.show)
  if nth-str(args, 0) == "nneval" then
    val nnpath = nth-str(args, 1)
    val blend = if nth-str(args, 2) == "d" then (0.int64 - 1.int64) else int64(str-int(nth-str(args, 2)))
    val fen = join-from(args, 3, "")
    val s = make-state(t)
    val okf = parse-fen(t, s, fen)
    if !okf then println("FEN invalide")
    if okf then
      val cx = make-cx(t, s)
      val loaded = setup-nn(cx, nnpath, blend)
      println("NNEVAL hce=" ++ evaluate(cx).show ++ " nn=" ++ (if loaded then nn-eval-acc(cx) else 0.int64).show ++ " v3=" ++ evaluate-v3(cx).show ++ " phase=" ++ pos-phase(cx).show ++ " loaded=" ++ (if loaded then "1" else "0"))
  if nth-str(args, 0) == "evalsuite3" then
    val nnpath = nth-str(args, 1)
    val blend = if nth-str(args, 2) == "d" then (0.int64 - 1.int64) else int64(str-int(nth-str(args, 2)))
    val nn = make-nn()
    if blend >= 0.int64 then ca-set64(nn, 1.int64, blend)
    val ok = nn-load-file(nn, nnpath)
    if ok then evalsuite3-run(t, nn, eval-list())
  if nth-str(args, 0) == "nnproof" then
    val nnpath = nth-str(args, 1)
    val acc = ca-alloc64(3.int64)
    proof-one(t, nnpath, "startpos-d4", "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", 4.int64, acc)
    proof-one(t, nnpath, "kiwipete-d3", "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", 3.int64, acc)
    proof-one(t, nnpath, "pos3-d3", "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1", 3.int64, acc)
    proof-one(t, nnpath, "pos4-d3", "r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1", 3.int64, acc)
    proof-one(t, nnpath, "pos5-d3", "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8", 3.int64, acc)
    proof-one(t, nnpath, "pos6-d3", "r4rk1/1pp1qppp/p1np1n2/2b1p1B1/2B1P3/P1NP1N2/1PP1QPPP/R4RK1 w - - 0 10", 3.int64, acc)
    println("PROOF TOTAL controles=" ++ ca-get64(acc, 0.int64).show ++ " ecarts=" ++ ca-get64(acc, 1.int64).show ++ " coups=" ++ ca-get64(acc, 2.int64).show)
  if nth-str(args, 0) == "evalbench3" then
    val nnpath = nth-str(args, 1)
    var reps := int64(str-int(nth-str(args, 2)))
    if reps <= 0.int64 then reps := 1000.int64
    val ok = True
    if ok then
      val cxs = build-cxs3(t, nnpath, eval-list(), Nil)
      val t0 = now-ms()
      val res = bench3-loop(cxs, reps, 0.int64, 0.int64)
      val ms = now-ms() - t0
      val eps = if ms > 0 then (res.snd * 1000.int64) / int64(ms) else 0.int64
      println("evalbench3 : " ++ res.snd.show ++ " evaluations hybrides en " ++ ms.show ++ " ms  " ++ eps.show ++ " eval/s  somme=" ++ res.fst.show)
  if nth-str(args, 0) == "search3" then
    val depth = str-int(nth-str(args, 1))
    val nnpath = nth-str(args, 2)
    val blend = if nth-str(args, 3) == "d" then (0.int64 - 1.int64) else int64(str-int(nth-str(args, 3)))
    val fen = join-range(args, 4, 6, "")
    val s = make-state(t)
    val okf = parse-fen(t, s, fen)
    if !okf then println("FEN invalide")
    if okf then
      val cx = make-cx(t, s)
      val loaded = setup-nn(cx, nnpath, blend)
      val scx = make-search()
      ca-set64(cx, 44.int64, scx)
      var mi := 10
      var mok := True
      val nargs = count-list(args)
      while{ mi < nargs && mok }
        if has-eq(nth-str(args, mi)) then apply-setting(scx, nth-str(args, mi))
        elif !apply-move(cx, nth-str(args, mi)) then
          println("coup invalide : " ++ nth-str(args, mi))
          mok := False
        mi := mi + 1
      if mok then
        tt-clear(scx)
        tt-new-search(scx)
        val pr = prepare-root(cx, scx)
        val t0 = now-ms()
        val bm = main-search(cx, scx, int64(depth), pr.fst, pr.snd)
        val ms = now-ms() - t0
        val sg = ca-get64(scx, 18.int64)
        val nodes = ca-get64(sg, 0.int64)
        val nps = if ms > 0 then (nodes * 1000.int64) / int64(ms) else 0.int64
        println("RESULT depth " ++ depth.show ++ " score " ++ ca-get64(sg, 8.int64).show ++ " nodes " ++ nodes.show ++ " bestmove " ++ (if bm == 0.int64 then "0000" else move-str(bm)) ++ " time_ms " ++ ms.show ++ " nps " ++ nps.show ++ " nn=" ++ (if loaded then "1" else "0"))
  if args.is-empty then
    println("Usage : sybil-koka-1.0 [perft-suite [full] | perft N [FEN] | bench | evalfen FEN | evalsuite | evalbench N | search D FEN [coups...] | nneval PATH BLEND FEN | evalsuite3 PATH BLEND | nnproof PATH | evalbench3 PATH N | search3 D PATH BLEND FEN [coups...]]")
