import sybilbase
import sybilengine
import std/num/int64

pub extern ca-free( p : int64 ) : ()
  c inline "(free((void*)(uintptr_t)(#1)), kk_Unit)"

noinline fun read-line-uci(ucx : int64) : <console,exn,div> (int64, string)
  var got := 0.int64
  var res := ""
  var dead := False
  while{ got == 0.int64 && !dead }
    val nl = queue-find-nl(ucx)
    if nl >= 0.int64 then
      res := queue-extract(ucx, nl)
      got := 1.int64
    if nl < 0.int64 then
      if ca-get64(ucx, 1.int64) != 0.int64 then dead := True
      if ca-get64(ucx, 1.int64) == 0.int64 then
        drain-stdin(ucx)
        if queue-find-nl(ucx) < 0.int64 && ca-get64(ucx, 1.int64) == 0.int64 then sleep-us(1000.int64)
  (got, res)

noinline fun split-ws-go(v : vector<char>, n : int, i : int, cur : string, acc : list<string>) : <exn,div> list<string>
  if i >= n then
    if cur == "" then acc else acc ++ [cur]
  elif v[i] == ' ' || v[i] == '\t' then
    if cur == "" then split-ws-go(v, n, i + 1, "", acc)
    else split-ws-go(v, n, i + 1, "", acc ++ [cur])
  else split-ws-go(v, n, i + 1, cur ++ v[i].string, acc)

noinline fun split-ws(s : string) : <exn,div> list<string>
  split-ws-go(s.vector, s.count, 0, "", Nil)

noinline fun lower-str(s : string) : <exn,div> string
  val v = s.vector
  var acc := ""
  var i := 0
  while{ i < s.count }
    val c = v[i]
    if c >= 'A' && c <= 'Z' then acc := acc ++ (c.int + 32).char.string
    if c < 'A' || c > 'Z' then acc := acc ++ c.string
    i := i + 1
  acc

noinline fun drop-str(s : string, n : int) : <exn,div> string
  val v = s.vector
  var acc := ""
  var i := n
  while{ i < s.count }
    acc := acc ++ v[i].string
    i := i + 1
  acc

noinline fun starts-with(s : string, p : string) : <exn,div> bool
  if s.count < p.count then return False
  val sv = s.vector
  val pv = p.vector
  var i := 0
  var ok := True
  while{ i < p.count && ok }
    if sv[i] != pv[i] then ok := False
    i := i + 1
  ok

noinline fun parse-int-opt(s : string) : <exn,div> (bool, int64)
  val v = s.vector
  var i := 0
  var neg := False
  if i < s.count && v[i] == '-' then
    neg := True
    i := i + 1
  if i >= s.count then return (False, 0.int64)
  var val64 := 0.int64
  var ok := True
  while{ i < s.count && ok }
    val c = v[i]
    if c >= '0' && c <= '9' then val64 := val64 * 10.int64 + int64(c.int - '0'.int)
    if c < '0' || c > '9' then ok := False
    i := i + 1
  if !ok then return (False, 0.int64)
  (True, if neg then 0.int64 - val64 else val64)

noinline fun parse-int-def(s : string, def : int64) : <exn,div> int64
  val r = parse-int-opt(s)
  if r.fst then r.snd else def

noinline fun join-toks(toks : list<string>, i : int, stop-at-moves : bool, acc : string) : <exn,div> string
  match toks
    Nil -> acc
    Cons(x, rest) ->
      if i > 0 then join-toks(rest, i - 1, stop-at-moves, acc)
      elif stop-at-moves && x == "moves" then acc
      else join-toks(rest, 0, stop-at-moves, if acc == "" then x else acc ++ " " ++ x)

noinline fun index-of-moves(toks : list<string>, i : int) : <exn,div> int
  match toks
    Nil -> i
    Cons(x, rest) -> if x == "moves" then i else index-of-moves(rest, i + 1)

// ---- position / plateau ------------------------------------------------

noinline fun reset-state(s : state) : <exn,div> ()
  var i := 0
  while{ i < 15 }
    si(s.pieces, i, 0)
    i := i + 1
  i := 0
  while{ i < 64 }
    si(s.board, i, 12)
    i := i + 1
  i := 0
  while{ i < 8 }
    si(s.meta, i, 0)
    i := i + 1
  si(s.meta, 2, -1)
  si(s.meta, 4, 1)
  i := 0
  while{ i < 4096 }
    si(s.umove, i, 0)
    si(s.ucap, i, 12)
    si(s.ucastle, i, 0)
    si(s.uep, i, -1)
    si(s.uhalf, i, 0)
    si(s.ukey, i, 0)
    i := i + 1

noinline fun pc-char(pc : int64) : string
  if pc == 0.int64 then "P"
  elif pc == 1.int64 then "N"
  elif pc == 2.int64 then "B"
  elif pc == 3.int64 then "R"
  elif pc == 4.int64 then "Q"
  elif pc == 5.int64 then "K"
  elif pc == 6.int64 then "p"
  elif pc == 7.int64 then "n"
  elif pc == 8.int64 then "b"
  elif pc == 9.int64 then "r"
  elif pc == 10.int64 then "q"
  else "k"

noinline fun get-fen(cx : int64) : <exn,div> string
  val board = ca-get64(cx, 17.int64)
  val meta = ca-get64(cx, 18.int64)
  var s := ""
  var r := 7.int64
  var e := 0.int64
  var f := 0.int64
  while{ r >= 0.int64 }
    e := 0.int64
    f := 0.int64
    while{ f < 8.int64 }
      val pc = ca-get64(board, r * 8.int64 + f)
      if pc == 12.int64 then e := e + 1.int64
      if pc != 12.int64 then
        if e > 0.int64 then
          s := s ++ e.show
          e := 0.int64
        s := s ++ pc-char(pc)
      f := f + 1.int64
    if e > 0.int64 then s := s ++ e.show
    if r > 0.int64 then s := s ++ "/"
    r := r - 1.int64
  s := s ++ (if ca-get64(meta, 0.int64) == 0.int64 then " w " else " b ")
  val cst = ca-get64(meta, 1.int64)
  if cst == 0.int64 then s := s ++ "-"
  if cst != 0.int64 then
    if cst.and(1.int64) != 0.int64 then s := s ++ "K"
    if cst.and(2.int64) != 0.int64 then s := s ++ "Q"
    if cst.and(4.int64) != 0.int64 then s := s ++ "k"
    if cst.and(8.int64) != 0.int64 then s := s ++ "q"
  val ep = ca-get64(meta, 2.int64)
  s := s ++ " " ++ (if ep < 0.int64 then "-" else sq-name(int(ep)))
  s := s ++ " " ++ ca-get64(meta, 3.int64).show ++ " " ++ ca-get64(meta, 4.int64).show
  s

noinline fun hex8(v : int64) : <exn,div> string
  var s := ""
  var p := 268435456.int64
  var k := 0.int64
  while{ k < 8.int64 }
    val d = (v / p) % 16.int64
    s := s ++ (if d < 10.int64 then (48.int64 + d) else (87.int64 + d)).int.char.string
    p := p / 16.int64
    k := k + 1.int64
  s

noinline fun hex16(x : int64) : <exn,div> string
  "0x" ++ hex8(x.shr(32).and(4294967295.int64)) ++ hex8(x.and(4294967295.int64))

// Format de Hex.from de Pomar : zeros de tete supprimes (au moins un
// chiffre conserve). C'est le format de la commande polykey chez la
// reference (la commande `d`, elle, utilise le format padde de hex16).
noinline fun hex-trim(x : int64) : <exn,div> string
  val s = hex16(x)
  var i := 2
  while{ i < s.count - 1 && s.vector[i] == '0' }
    i := i + 1
  var r := "0x"
  while{ i < s.count }
    r := r ++ s.vector[i].string
    i := i + 1
  r

noinline fun print-board-uci(cx : int64) : <console,exn,div> ()
  val board = ca-get64(cx, 17.int64)
  println(" +---+---+---+---+---+---+---+---+")
  var r := 7.int64
  var line := ""
  var f := 0.int64
  while{ r >= 0.int64 }
    line := " |"
    f := 0.int64
    while{ f < 8.int64 }
      val pc = ca-get64(board, r * 8.int64 + f)
      line := line ++ (if pc == 12.int64 then "   |" else " " ++ pc-char(pc) ++ " |")
      f := f + 1.int64
    println(line ++ " " ++ (r + 1.int64).show)
    r := r - 1.int64
  println(" +---+---+---+---+---+---+---+---+")
  println("   a   b   c   d   e   f   g   h")
  println("Fen: " ++ get-fen(cx))
  println("Key: " ++ hex16(ca-get64(ca-get64(cx, 18.int64), 6.int64)))

noinline fun perft-divide-uci(cx : int64, depth : int64) : <console,exn,div> ()
  val t0 = now-ms-c()
  val n = gen-moves(cx, 0.int64)
  val mstack = ca-get64(cx, 24.int64)
  var total := 0.int64
  var i := 0.int64
  while{ i < n }
    val m = ca-get64(mstack, i)
    if do-move(cx, m) then
      val cnt = perft(cx, depth - 1.int64, 1.int64)
      unmake-move(cx)
      println(move-str(m) ++ ": " ++ cnt.show)
      total := total + cnt
    i := i + 1.int64
  println("")
  val ms = now-ms-c() - t0
  println("Nodes searched: " ++ total.show)
  val frac = ms % 1000.int64
  val f3 = (if frac < 10.int64 then "00" else if frac < 100.int64 then "0" else "") ++ frac.show
  val nps = if ms > 0.int64 then total * 1000.int64 / ms else total * 1000000.int64
  println("Time: " ++ (ms / 1000.int64).show ++ "." ++ f3 ++ " s   NPS: " ++ nps.show)
  out-flush()

// cp -> WDL pour-mille (portage de cp_to_wdl de nnue.pmr, divisions tdiv)
noinline fun tt-resize(scx : int64, mb : int64) : <exn,div> ()
  var want := (if mb > 1.int64 then mb else 1.int64) * 65536.int64
  var n := 1.int64
  while{ n * 2.int64 <= want }
    n := n * 2.int64
  val nk = ca-alloc64(n)
  val nd = ca-alloc64(n)
  if nk != 0.int64 && nd != 0.int64 then
    ca-free(ca-get64(scx, 0.int64))
    ca-free(ca-get64(scx, 1.int64))
    ca-set64(scx, 0.int64, nk)
    ca-set64(scx, 1.int64, nd)
    ca-set64(scx, 21.int64, n)
    ca-set64(ca-get64(scx, 18.int64), 9.int64, n - 1.int64)
    // les tableaux calloc sont deja a zero (= etat apres tt-clear) : on ne
    // re-ecrit pas les zeros, ce qui evite de rendre resident un Hash de
    // 8192 Mo sur une machine a 8 Go (Pomar, qui re-zero, y est tue par
    // l'OOM killer — verifie le 25 dec.). Seul l'age est remis a zero,
    // comme dans tt-clear.
    ca-set64(ca-get64(scx, 18.int64), 4.int64, 0.int64)

noinline fun zero-arr(a : int64, n : int64) : <exn,div> ()
  var i := 0.int64
  while{ i < n }
    ca-set64(a, i, 0.int64)
    i := i + 1.int64

noinline fun search-clear-uci(scx : int64) : <exn,div> ()
  zero-arr(ca-get64(scx, 2.int64), 256.int64)
  zero-arr(ca-get64(scx, 3.int64), 768.int64)
  zero-arr(ca-get64(scx, 4.int64), 768.int64)
  zero-arr(ca-get64(scx, 12.int64), 4608.int64)
  zero-arr(ca-get64(scx, 13.int64), 589824.int64)
  zero-arr(ca-get64(scx, 14.int64), 32768.int64)
  tt-clear(scx)

// ---- cle Polyglot (phase 5, portage de pgkey.pmr de Pomar) -------------
// Les 781 constantes (norme publique) sont embarquees en une seule chaine
// hexadecimale analysee au demarrage de la boucle UCI, et la table vit
// dans le contexte ocx (slot 9) : sybilbase reste a l'identique de la v7
// (toute tentative d'ajout dans sybilbase faisait exploser la memoire du
// specialiseur Koka pendant son check, processus tue a ~5,5 Go).
// kind = 2*(pc%6) + (pc<6 ? 1 : 0) ; roques 768..771 ; ep 772 + colonne
// (seulement si meta ep >= 0, c'est-a-dire capturable, comme chez Pomar) ;
// trait blanc 780.

pub fun pg-hex() : string
  "9D39247E33776D41 2AF7398005AAA5C7 44DB015024623547 9C15F73E62A76AE2 75834465489C0C89 3290AC3A203001BF 0FBBAD1F61042279 E83A908FF2FB60CA 0D7E765D58755C10 1A083822CEAFE02D 9605D5F0E25EC3B0 D021FF5CD13A2ED5 40BDF15D4A672E32 011355146FD56395 5DB4832046F3D9E5 239F8B2D7FF719CC 05D1A1AE85B49AA1 679F848F6E8FC971 7449BBFF801FED0B 7D11CDB1C3B7ADF0 82C7709E781EB7CC F3218F1C9510786C 331478F3AF51BBE6 4BB38DE5E7219443 AA649C6EBCFD50FC 8DBD98A352AFD40B 87D2074B81D79217 19F3C751D3E92AE1 B4AB30F062B19ABF 7B0500AC42047AC4 C9452CA81A09D85D 24AA6C514DA27500 4C9F34427501B447 14A68FD73C910841 A71B9B83461CBD93 03488B95B0F1850F 637B2B34FF93C040 09D1BC9A3DD90A94 3575668334A1DD3B 735E2B97A4C45A23 18727070F1BD400B 1FCBACD259BF02E7 D310A7C2CE9B6555 BF983FE0FE5D8244 9F74D14F7454A824 51EBDC4AB9BA3035 5C82C505DB9AB0FA FCF7FE8A3430B241 3253A729B9BA3DDE 8C74C368081B3075 B9BC6C87167C33E7 7EF48F2B83024E20 11D505D4C351BD7F 6568FCA92C76A243 4DE0B0F40F32A7B8 96D693460CC37E5D 42E240CB63689F2F 6D2BDCDAE2919661 42880B0236E4D951 5F0F4A5898171BB6 39F890F579F92F88 93C5B5F47356388B 63DC359D8D231B78 EC16CA8AEA98AD76 5355F900C2A82DC7 07FB9F855A997142 5093417AA8A7ED5E 7BCBC38DA25A7F3C 19FC8A768CF4B6D4 637A7780DECFC0D9 8249A47AEE0E41F7 79AD695501E7D1E8 14ACBAF4777D5776 F145B6BECCDEA195 DABF2AC8201752FC 24C3C94DF9C8D3F6 BB6E2924F03912EA 0CE26C0B95C980D9 A49CD132BFBF7CC4 E99D662AF4243939 27E6AD7891165C3F 8535F040B9744FF1 54B3F4FA5F40D873 72B12C32127FED2B EE954D3C7B411F47 9A85AC909A24EAA1 70AC4CD9F04F21F5 F9B89D3E99A075C2 87B3E2B2B5C907B1 A366E5B8C54F48B8 AE4A9346CC3F7CF2 1920C04D47267BBD 87BF02C6B49E2AE9 092237AC237F3859 FF07F64EF8ED14D0 8DE8DCA9F03CC54E 9C1633264DB49C89 B3F22C3D0B0B38ED 390E5FB44D01144B 5BFEA5B4712768E9 1E1032911FA78984 9A74ACB964E78CB3 4F80F7A035DAFB04 6304D09A0B3738C4 2171E64683023A08 5B9B63EB9CEFF80C 506AACF489889342 1881AFC9A3A701D6 6503080440750644 DFD395339CDBF4A7 EF927DBCF00C20F2 7B32F7D1E03680EC B9FD7620E7316243 05A7E8A57DB91B77 B5889C6E15630A75 4A750A09CE9573F7 CF464CEC899A2F8A F538639CE705B824 3C79A0FF5580EF7F EDE6C87F8477609D 799E81F05BC93F31 86536B8CF3428A8C 97D7374C60087B73 A246637CFF328532 043FCAE60CC0EBA0 920E449535DD359E 70EB093B15B290CC 73A1921916591CBD 56436C9FE1A1AA8D EFAC4B70633B8F81 BB215798D45DF7AF 45F20042F24F1768 930F80F4E8EB7462 FF6712FFCFD75EA1 AE623FD67468AA70 DD2C5BC84BC8D8FC 7EED120D54CF2DD9 22FE545401165F1C C91800E98FB99929 808BD68E6AC10365 DEC468145B7605F6 1BEDE3A3AEF53302 43539603D6C55602 AA969B5C691CCB7A A87832D392EFEE56 65942C7B3C7E11AE DED2D633CAD004F6 21F08570F420E565 B415938D7DA94E3C 91B859E59ECB6350 10CFF333E0ED804A 28AED140BE0BB7DD C5CC1D89724FA456 5648F680F11A2741 2D255069F0B7DAB3 9BC5A38EF729ABD4 EF2F054308F6A2BC AF2042F5CC5C2858 480412BAB7F5BE2A AEF3AF4A563DFE43 19AFE59AE451497F 52593803DFF1E840 F4F076E65F2CE6F0 11379625747D5AF3 BCE5D2248682C115 9DA4243DE836994F 066F70B33FE09017 4DC4DE189B671A1C 51039AB7712457C3 C07A3F80C31FB4B4 B46EE9C5E64A6E7C B3819A42ABE61C87 21A007933A522A20 2DF16F761598AA4F 763C4A1371B368FD F793C46702E086A0 D7288E012AEB8D31 DE336A2A4BC1C44B 0BF692B38D079F23 2C604A7A177326B3 4850E73E03EB6064 CFC447F1E53C8E1B B05CA3F564268D99 9AE182C8BC9474E8 A4FC4BD4FC5558CA E755178D58FC4E76 69B97DB1A4C03DFE F9B5B7C4ACC67C96 FC6A82D64B8655FB 9C684CB6C4D24417 8EC97D2917456ED0 6703DF9D2924E97E C547F57E42A7444E 78E37644E7CAD29E FE9A44E9362F05FA 08BD35CC38336615 9315E5EB3A129ACE 94061B871E04DF75 DF1D9F9D784BA010 3BBA57B68871B59D D2B7ADEEDED1F73F F7A255D83BC373F8 D7F4F2448C0CEB81 D95BE88CD210FFA7 336F52F8FF4728E7 A74049DAC312AC71 A2F61BB6E437FDB5 4F2A5CB07F6A35B3 87D380BDA5BF7859 16B9F7E06C453A21 7BA2484C8A0FD54E F3A678CAD9A2E38C 39B0BF7DDE437BA2 FCAF55C1BF8A4424 18FCF680573FA594 4C0563B89F495AC3 40E087931A00930D 8CFFA9412EB642C1 68CA39053261169F 7A1EE967D27579E2 9D1D60E5076F5B6F 3810E399B6F65BA2 32095B6D4AB5F9B1 35CAB62109DD038A A90B24499FCFAFB1 77A225A07CC2C6BD 513E5E634C70E331 4361C0CA3F692F12 D941ACA44B20A45B 528F7C8602C5807B 52AB92BEB9613989 9D1DFA2EFC557F73 722FF175F572C348 1D1260A51107FE97 7A249A57EC0C9BA2 04208FE9E8F7F2D6 5A110C6058B920A0 0CD9A497658A5698 56FD23C8F9715A4C 284C847B9D887AAE 04FEABFBBDB619CB 742E1E651C60BA83 9A9632E65904AD3C 881B82A13B51B9E2 506E6744CD974924 B0183DB56FFC6A79 0ED9B915C66ED37E 5E11E86D5873D484 F678647E3519AC6E 1B85D488D0F20CC5 DAB9FE6525D89021 0D151D86ADB73615 A865A54EDCC0F019 93C42566AEF98FFB 99E7AFEABE000731 48CBFF086DDF285A 7F9B6AF1EBF78BAF 58627E1A149BBA21 2CD16E2ABD791E33 D363EFF5F0977996 0CE2A38C344A6EED 1A804AADB9CFA741 907F30421D78C5DE 501F65EDB3034D07 37624AE5A48FA6E9 957BAF61700CFF4E 3A6C27934E31188A D49503536ABCA345 088E049589C432E0 F943AEE7FEBF21B8 6C3B8E3E336139D3 364F6FFA464EE52E D60F6DCEDC314222 56963B0DCA418FC0 16F50EDF91E513AF EF1955914B609F93 565601C0364E3228 ECB53939887E8175 BAC7A9A18531294B B344C470397BBA52 65D34954DAF3CEBD B4B81B3FA97511E2 B422061193D6F6A7 071582401C38434D 7A13F18BBEDC4FF5 BC4097B116C524D2 59B97885E2F2EA28 99170A5DC3115544 6F423357E7C6A9F9 325928EE6E6F8794 D0E4366228B03343 565C31F7DE89EA27 30F5611484119414 D873DB391292ED4F 7BD94E1D8E17DEBC C7D9F16864A76E94 947AE053EE56E63C C8C93882F9475F5F 3A9BF55BA91F81CA D9A11FBB3D9808E4 0FD22063EDC29FCA B3F256D8ACA0B0B9 B03031A8B4516E84 35DD37D5871448AF E9F6082B05542E4E EBFAFA33D7254B59 9255ABB50D532280 B9AB4CE57F2D34F3 693501D628297551 C62C58F97DD949BF CD454F8F19C5126A BBE83F4ECC2BDECB DC842B7E2819E230 BA89142E007503B8 A3BC941D0A5061CB E9F6760E32CD8021 09C7E552BC76492F 852F54934DA55CC9 8107FCCF064FCF56 098954D51FFF6580 23B70EDB1955C4BF C330DE426430F69D 4715ED43E8A45C0A A8D7E4DAB780A08D 0572B974F03CE0BB B57D2E985E1419C7 E8D9ECBE2CF3D73F 2FE4B17170E59750 11317BA87905E790 7FBF21EC8A1F45EC 1725CABFCB045B00 964E915CD5E2B207 3E2B8BCBF016D66D BE7444E39328A0AC F85B2B4FBCDE44B7 49353FEA39BA63B1 1DD01AAFCD53486A 1FCA8A92FD719F85 FC7C95D827357AFA 18A6A990C8B35EBD CCCB7005C6B9C28D 3BDBB92C43B17F26 AA70B5B4F89695A2 E94C39A54A98307F B7A0B174CFF6F36E D4DBA84729AF48AD 2E18BC1AD9704A68 2DE0966DAF2F8B1C B9C11D5B1E43A07E 64972D68DEE33360 94628D38D0C20584 DBC0D2B6AB90A559 D2733C4335C6A72F 7E75D99D94A70F4D 6CED1983376FA72B 97FCAACBF030BC24 7B77497B32503B12 8547EDDFB81CCB94 79999CDFF70902CB CFFE1939438E9B24 829626E3892D95D7 92FAE24291F2B3F1 63E22C147B9C3403 C678B6D860284A1C 5873888850659AE7 0981DCD296A8736D 9F65789A6509A440 9FF38FED72E9052F E479EE5B9930578C E7F28ECD2D49EECD 56C074A581EA17FE 5544F7D774B14AEF 7B3F0195FC6F290F 12153635B2C0CF57 7F5126DBBA5E0CA7 7A76956C3EAFB413 3D5774A11D31AB39 8A1B083821F40CB4 7B4A38E32537DF62 950113646D1D6E03 4DA8979A0041E8A9 3BC36E078F7515D7 5D0A12F27AD310D1 7F9D1A2E1EBE1327 DA3A361B1C5157B1 DCDD7D20903D0C25 36833336D068F707 CE68341F79893389 AB9090168DD05F34 43954B3252DC25E5 B438C2B67F98E5E9 10DCD78E3851A492 DBC27AB5447822BF 9B3CDB65F82CA382 B67B7896167B4C84 BFCED1B0048EAC50 A9119B60369FFEBD 1FFF7AC80904BF45 AC12FB171817EEE7 AF08DA9177DDA93D 1B0CAB936E65C744 B559EB1D04E5E932 C37B45B3F8D6F2BA C3A9DC228CAAC9E9 F3B8B6675A6507FF 9FC477DE4ED681DA 67378D8ECCEF96CB 6DD856D94D259236 A319CE15B0B4DB31 073973751F12DD5E 8A8E849EB32781A5 E1925C71285279F5 74C04BF1790C0EFE 4DDA48153C94938A 9D266D6A1CC0542C 7440FB816508C4FE 13328503DF48229F D6BF7BAEE43CAC40 4838D65F6EF6748F 1E152328F3318DEA 8F8419A348F296BF 72C8834A5957B511 D7A023A73260B45C 94EBC8ABCFB56DAE 9FC10D0F989993E0 DE68A2355B93CAE6 A44CFE79AE538BBE 9D1D84FCCE371425 51D2B1AB2DDFB636 2FD7E4B9E72CD38C 65CA5B96B7552210 DD69A0D8AB3B546D 604D51B25FBF70E2 73AA8A564FB7AC9E 1A8C1E992B941148 AAC40A2703D9BEA0 764DBEAE7FA4F3A6 1E99B96E70A9BE8B 2C5E9DEB57EF4743 3A938FEE32D29981 26E6DB8FFDF5ADFE 469356C504EC9F9D C8763C5B08D1908C 3F6C6AF859D80055 7F7CC39420A3A545 9BFB227EBDF4C5CE 89039D79D6FC5C5C 8FE88B57305E2AB6 A09E8C8C35AB96DE FA7E393983325753 D6B6D0ECC617C699 DFEA21EA9E7557E3 B67C1FA481680AF8 CA1E3785A9E724E5 1CFC8BED0D681639 D18D8549D140CAEA 4ED0FE7E9DC91335 E4DBF0634473F5D2 1761F93A44D5AEFE 53898E4C3910DA55 734DE8181F6EC39A 2680B122BAA28D97 298AF231C85BAFAB 7983EED3740847D5 66C1A2A1A60CD889 9E17E49642A3E4C1 EDB454E7BADC0805 50B704CAB602C329 4CC317FB9CDDD023 66B4835D9EAFEA22 219B97E26FFC81BD 261E4E4C0A333A9D 1FE2CCA76517DB90 D7504DFA8816EDBB B9571FA04DC089C8 1DDC0325259B27DE CF3F4688801EB9AA F4F5D05C10CAB243 38B6525C21A42B0E 36F60E2BA4FA6800 EB3593803173E0CE 9C4CD6257C5A3603 AF0C317D32ADAA8A 258E5A80C7204C4B 8B889D624D44885D F4D14597E660F855 D4347F66EC8941C3 E699ED85B0DFB40D 2472F6207C2D0484 C2A1E7B5B459AEB5 AB4F6451CC1D45EC 63767572AE3D6174 A59E0BD101731A28 116D0016CB948F09 2CF9C8CA052F6E9F 0B090A7560A968E3 ABEEDDB2DDE06FF1 58EFC10B06A2068D C6E57A78FBD986E0 2EAB8CA63CE802D7 14A195640116F336 7C0828DD624EC390 D74BBE77E6116AC7 804456AF10F5FB53 EBE9EA2ADF4321C7 03219A39EE587A30 49787FEF17AF9924 A1E9300CD8520548 5B45E522E4B1B4EF B49C3B3995091A36 D4490AD526F14431 12A8F216AF9418C2 001F837CC7350524 1877B51E57A764D5 A2853B80F17F58EE 993E1DE72D36D310 B3598080CE64A656 252F59CF0D9F04BB D23C8E176D113600 1BDA0492E7E4586E 21E0BD5026C619BF 3B097ADAF088F94E 8D14DEDB30BE846E F95CFFA23AF5F6F4 3871700761B3F743 CA672B91E9E4FA16 64C8E531BFF53B55 241260ED4AD1E87D 106C09B972D2E822 7FBA195410E5CA30 7884D9BC6CB569D8 0647DFEDCD894A29 63573FF03E224774 4FC8E9560F91B123 1DB956E450275779 B8D91274B9E9D4FB A2EBEE47E2FBFCE1 D9F1F30CCD97FB09 EFED53D75FD64E6B 2E6D02C36017F67F A9AA4D20DB084E9B B64BE8D8B25396C1 70CB6AF7C2D5BCF0 98F076A4F7A2322E BF84470805E69B5F 94C3251F06F90CF3 3E003E616A6591E9 B925A6CD0421AFF3 61BDD1307C66E300 BF8D5108E27E0D48 240AB57A8B888B20 FC87614BAF287E07 EF02CDD06FFDB432 A1082C0466DF6C0A 8215E577001332C8 D39BB9C3A48DB6CF 2738259634305C14 61CF4F94C97DF93D 1B6BACA2AE4E125B 758F450C88572E0B 959F587D507A8359 B063E962E045F54D 60E8ED72C0DFF5D1 7B64978555326F9F FD080D236DA814BA 8C90FD9B083F4558 106F72FE81E2C590 7976033A39F7D952 A4EC0132764CA04B 733EA705FAE4FA77 B4D8F77BC3E56167 9E21F4F903B33FD9 9D765E419FB69F6D D30C088BA61EA5EF 5D94337FBFAF7F5B 1A4E4822EB4D7A59 6FFE73E81B637FB3 DDF957BC36D8B9CA 64D0E29EEA8838B3 08DD9BDFD96B9F63 087E79E5A57D1D13 E328E230E3E2B3FB 1C2559E30F0946BE 720BF5F26F4D2EAA B0774D261CC609DB 443F64EC5A371195 4112CF68649A260E D813F2FAB7F5C5CA 660D3257380841EE 59AC2C7873F910A3 E846963877671A17 93B633ABFA3469F8 C0C0F5A60EF4CDCF CAF21ECD4377B28C 57277707199B8175 506C11B9D90E8B1D D83CC2687A19255F 4A29C6465A314CD1 ED2DF21216235097 B5635C95FF7296E2 22AF003AB672E811 52E762596BF68235 9AEBA33AC6ECC6B0 944F6DE09134DFB6 6C47BEC883A7DE39 6AD047C430A12104 A5B1CFDBA0AB4067 7C45D833AFF07862 5092EF950A16DA0B 9338E69C052B8E7B 455A4B4CFE30E3F5 6B02E63195AD0CF8 6B17B224BAD6BF27 D1E0CCD25BB9C169 DE0C89A556B9AE70 50065E535A213CF6 9C1169FA2777B874 78EDEFD694AF1EED 6DC93D9526A50E68 EE97F453F06791ED 32AB0EDB696703D3 3A6853C7E70757A7 31865CED6120F37D 67FEF95D92607890 1F2B1D1F15F6DC9C B69E38A8965C6B65 AA9119FF184CCCF4 F43C732873F24C13 FB4A3D794A9A80D2 3550C2321FD6109C 371F77E76BB8417E 6BFA9AAE5EC05779 CD04F3FF001A4778 E3273522064480CA 9F91508BFFCFC14A 049A7F41061A9E60 FCB6BE43A9F2FE9B 08DE8A1C7797DA9B 8F9887E6078735A1 B5B4071DBFC73A66 230E343DFBA08D33 43ED7F5A0FAE657D 3A88A0FBBCB05C63 21874B8B4D2DBC4F 1BDEA12E35F6A8C9 53C065C6C8E63528 E34A1D250E7A8D6B D6B04D3B7651DD7E 5E90277E7CB39E2D 2C046F22062DC67D B10BB459132D0A26 3FA9DDFB67E2F199 0E09B88E1914F7AF 10E8B35AF3EEAB37 9EEDECA8E272B933 D4C718BC4AE8AE5F 81536D601170FC20 91B534F885818A06 EC8177F83F900978 190E714FADA5156E B592BF39B0364963 89C350C893AE7DC1 AC042E70F8B383F2 B49B52E587A1EE60 FB152FE3FF26DA89 3E666E6F69AE2C15 3B544EBE544C19F9 E805A1E290CF2456 24B33C9D7ED25117 E74733427B72F0C1 0A804D18B7097475 57E3306D881EDB4F 4AE7D6A36EB5DBCB 2D8D5432157064C8 D1E649DE1E7F268B 8A328A1CEDFE552C 07A3AEC79624C7DA 84547DDC3E203C94 990A98FD5071D263 1A4FF12616EEFC89 F6F7FD1431714200 30C05B1BA332F41C 8D2636B81555A786 46C9FEB55D120902 CCEC0A73B49C9921 4E9D2827355FC492 19EBB029435DCB0F 4659D2B743848A2C 963EF2C96B33BE31 74F85198B05A2E7D 5A0F544DD2B1FB18 03727073C2E134B1 C7F6AA2DE59AEA61 352787BAA0D7C22F 9853EAB63B5E0B35 ABBDCDD7ED5C0860 CF05DAF5AC8D77B0 49CAD48CEBF4A71E 7A4C10EC2158C4A6 D9E92AA246BF719E 13AE978D09FE5557 730499AF921549FF 4E4B705B92903BA4 FF577222C14F0A3A 55B6344CF97AAFAE B862225B055B6960 CAC09AFBDDD2CDB4 DAF8E9829FE96B5F B5FDFC5D3132C498 310CB380DB6F7503 E87FBB46217A360E 2102AE466EBB1148 F8549E1A3AA5E00D 07A69AFDCC42261A C4C118BFE78FEAAE F9F4892ED96BD438 1AF3DBE25D8F45DA F5B4B0B0D2DEEEB4 962ACEEFA82E1C84 046E3ECAAF453CE9 F05D129681949A4C 964781CE734B3C84 9C2ED44081CE5FBD 522E23F3925E319E 177E00F9FC32F791 2BC60A63A6F3B3F2 222BBFAE61725606 486289DDCC3D6780 7DC7785B8EFDFC80 8AF38731C02BA980 1FAB64EA29A2DDF7 E4D9429322CD065A 9DA058C67844F20C 24C0E332B70019B0 233003B5A6CFE6AD D586BD01C5C217F6 5E5637885F29BC2B 7EBA726D8C94094B 0A56A5F0BFE39272 D79476A84EE20D06 9E4C1269BAA4BF37 17EFEE45B0DEE640 1D95B0A5FCF90BC6 93CBE0B699C2585D 65FA4F227A2B6D79 D5F9E858292504D5 C2B5A03F71471A6F 59300222B4561E00 CE2F8642CA0712DC 7CA9723FBB2E8988 2785338347F2BA08 C61BB3A141E50E8C 150F361DAB9DEC26 9F6A419D382595F4 64A53DC924FE7AC9 142DE49FFF7A7C3D 0C335248857FA9E7 0A9C32D5EAE45305 E6C42178C4BBB92E 71F1CE2490D20B07 F1BCC3D275AFE51A E728E8C83C334074 96FBF83A12884624 81A1549FD6573DA5 5FA7867CAF35E149 56986E2EF3ED091B 917F1DD5F8886C61 D20D8C88C8FFE65F 31D71DCE64B2C310 F165B587DF898190 A57E6339DD2CF3A0 1EF6E6DBB1961EC9 70CC73D90BC26E24 E21A6B35DF0C3AD7 003A93D8B2806962 1C99DED33CB890A1 CF3145DE0ADD4289 D0E4427A5514FB72 77C621CC9FB3A483 67A34DAC4356550B F8D626AAAF278509"

noinline fun pg-fill-uci(ocx : int64) : <exn,div> ()
  val pg = ca-alloc64(781.int64)
  ca-set64(ocx, 9.int64, pg)
  val hv = pg-hex().vector
  val n = pg-hex().count
  var idx := 0.int64
  var val64 := 0.int64
  var i := 0
  while{ i < n }
    val c = hv[i]
    if c == ' ' then
      ca-set64(pg, idx, val64)
      idx := idx + 1.int64
      val64 := 0.int64
    if c != ' ' then
      val d = if c >= '0' && c <= '9' then c.int - '0'.int elif c >= 'A' && c <= 'F' then c.int - 'A'.int + 10 else 0
      val64 := val64 * 16.int64 + int64(d)
    i := i + 1
  if idx < 781.int64 then ca-set64(pg, idx, val64)

noinline fun polyglot-key(ocx : int64, cx : int64) : <exn,div> int64
  val board = ca-get64(cx, 17.int64)
  val meta = ca-get64(cx, 18.int64)
  val pg = ca-get64(ocx, 9.int64)
  var key := 0.int64
  var sq := 0.int64
  while{ sq < 64.int64 }
    val pc = ca-get64(board, sq)
    if pc != 12.int64 then
      val kind = 2.int64 * (pc % 6.int64) + (if pc < 6.int64 then 1.int64 else 0.int64)
      key := key.xor(ca-get64(pg, 64.int64 * kind + sq))
    sq := sq + 1.int64
  val cst = ca-get64(meta, 1.int64)
  if cst.and(1.int64) != 0.int64 then key := key.xor(ca-get64(pg, 768.int64))
  if cst.and(2.int64) != 0.int64 then key := key.xor(ca-get64(pg, 769.int64))
  if cst.and(4.int64) != 0.int64 then key := key.xor(ca-get64(pg, 770.int64))
  if cst.and(8.int64) != 0.int64 then key := key.xor(ca-get64(pg, 771.int64))
  val ep = ca-get64(meta, 2.int64)
  if ep >= 0.int64 then key := key.xor(ca-get64(pg, 772.int64 + ep % 8.int64))
  if ca-get64(meta, 0.int64) == 0.int64 then key := key.xor(ca-get64(pg, 780.int64))
  key

// ---- livre Polyglot (phase 5, portage de book.pmr de Pomar) ------------
// Contexte ocx : 0 OwnBook, 1 charge, 2 nombre d'entrees, 3 cles,
// 4 coups (format Polyglot), 5 poids, 6 etat du RNG (xorshift64, graine
// initiale 2463534242 comme chez Pomar, avance une fois par sonde
// fructueuse), 7/8 tampons candidats/poids (64).
// Entrees de 16 octets gros-boutistes : cle (8), coup (2), poids (2),
// apprentissage (4, ignore). Fichier trie par cle en non signe.

noinline fun load-book-msg(ocx : int64, bookfile : string) : <console,exn,div> ()
  var n := 0.int64
  var go := True
  var nent := 0.int64
  var keys := 0.int64
  var moves := 0.int64
  var weights := 0.int64
  var f2 := 0.int64
  var idx := 0.int64
  var kk := 0.int64
  var mv := 0.int64
  var wt := 0.int64
  var go2 := True
  var b := 0.int64
  var pos := 0.int64
  ca-set64(ocx, 1.int64, 0.int64)
  ca-set64(ocx, 2.int64, 0.int64)
  val f = f-open(bookfile)
  if f == 0.int64 then
    out-line("info string livre introuvable ou invalide : " ++ bookfile)
  if f != 0.int64 then
    n := 0.int64
    go := True
    while{ go }
      b := f-getc(f)
      if b < 0.int64 then go := False
      if b >= 0.int64 then n := n + 1.int64
    f-close(f)
    if n < 16.int64 || n % 16.int64 != 0.int64 then
      out-line("info string livre introuvable ou invalide : " ++ bookfile)
    if n >= 16.int64 && n % 16.int64 == 0.int64 then
      nent := n / 16.int64
      keys := ca-alloc64(nent)
      moves := ca-alloc64(nent)
      weights := ca-alloc64(nent)
      // anciens tableaux non liberes, comme l'arene de Pomar (qui ne
      // libere pas non plus au rechargement) : fuite bornee a la taille
      // du livre, seulement en cas de rechargement explicite.
      f2 := f-open(bookfile)
      idx := 0.int64
      kk := 0.int64
      mv := 0.int64
      wt := 0.int64
      go2 := True
      while{ go2 }
        b := f-getc(f2)
        if b < 0.int64 then go2 := False
        if b >= 0.int64 then
          pos := idx % 16.int64
          if pos < 8.int64 then kk := kk * 256.int64 + b
          if pos >= 8.int64 && pos < 10.int64 then mv := mv * 256.int64 + b
          if pos >= 10.int64 && pos < 12.int64 then wt := wt * 256.int64 + b
          if pos == 15.int64 then
            ca-set64(keys, idx / 16.int64, kk)
            ca-set64(moves, idx / 16.int64, mv)
            ca-set64(weights, idx / 16.int64, wt)
            kk := 0.int64
            mv := 0.int64
            wt := 0.int64
          idx := idx + 1.int64
      f-close(f2)
      ca-set64(ocx, 3.int64, keys)
      ca-set64(ocx, 4.int64, moves)
      ca-set64(ocx, 5.int64, weights)
      ca-set64(ocx, 1.int64, 1.int64)
      ca-set64(ocx, 2.int64, nent)
      out-line("info string livre charge : " ++ bookfile ++ " (" ++ nent.show ++ " entrees)")

// Comparaison des cles telle que le binaire Pomar l'execute : key_lt de
// book.pmr bascule le bit de poids fort puis compare en NON signe, ce
// qui n'est pas l'ordre non signe des cles mais un ordre pivote (les
// cles >= 2^63 passent avant les autres). Defaut de la reference prouve
// par simulation sur 8 cas (voir RAPPORT-phase5) ; reproduit a
// l'identique, comme tdiv en phase 2 : sur les livres dont le chemin de
// recherche evite le piege (dont SYBIL_MASTER), la sonde trouve les
// memes coups que l'algorithme correct.
noinline fun pg-key-lt(a : int64, b : int64) : bool
  // bit de poids fort ecrit en decimal negatif : un litteral
  // hexadecimal >= 2^63 serait sature a int64-max par Koka (piege
  // verifie experimentalement, cf. splitmix de sybilbase).
  val ua = a.xor(-9223372036854775808.int64)
  val ub = b.xor(-9223372036854775808.int64)
  if ua < 0.int64 && ub >= 0.int64 then False
  elif ua >= 0.int64 && ub < 0.int64 then True
  else ua < ub

// Coup Polyglot -> coup interne legal (0 si illegal), comme pg_to_move +
// parse_move de Pomar : roque code « le roi prend sa tour », promotion
// 1..4 = nbrq, legalite tranchee par do/unmake sur le coup genere.
noinline fun pg-to-move(cx : int64, pm : int64) : <exn,div> int64
  val board = ca-get64(cx, 17.int64)
  val from = pm.shr(6).and(63.int64)
  var tto := pm.and(63.int64)
  val promo = pm.shr(12).and(7.int64)
  val pcfrom = ca-get64(board, from)
  if pcfrom == 5.int64 && from == 4.int64 then
    if tto == 7.int64 then tto := 6.int64
    if tto == 0.int64 then tto := 2.int64
  if pcfrom == 11.int64 && from == 60.int64 then
    if tto == 63.int64 then tto := 62.int64
    if tto == 56.int64 then tto := 58.int64
  var s := sq-name(int(from)) ++ sq-name(int(tto))
  if promo >= 1.int64 && promo <= 4.int64 then s := s ++ promo-char(int(promo - 1.int64))
  val n = gen-moves(cx, 0.int64)
  val mstack = ca-get64(cx, 24.int64)
  var i := 0.int64
  var res := 0.int64
  var stop := False
  while{ i < n && !stop }
    val m = ca-get64(mstack, i)
    if move-str(m) == s then
      stop := True
      if do-move(cx, m) then
        unmake-move(cx)
        res := m
    i := i + 1.int64
  res

// Sonde du livre : retourne (coup, nombre de candidats). Tirage pondere
// par les poids, RNG xorshift64 (13/7/17) identique a Pomar.
noinline fun book-probe(ocx : int64, cx : int64) : <exn,div> (int64, int64)
  if ca-get64(ocx, 1.int64) == 0.int64 then return (0.int64, 0.int64)
  val keys = ca-get64(ocx, 3.int64)
  val moves = ca-get64(ocx, 4.int64)
  val weights = ca-get64(ocx, 5.int64)
  val nent = ca-get64(ocx, 2.int64)
  val key = polyglot-key(ocx, cx)
  var lo := 0.int64
  var hi := nent
  while{ lo < hi }
    val mid = (lo + hi) / 2.int64
    if pg-key-lt(ca-get64(keys, mid), key) then lo := mid + 1.int64 else hi := mid
  val cand = ca-get64(ocx, 7.int64)
  val wts = ca-get64(ocx, 8.int64)
  var total := 0.int64
  var nch := 0.int64
  var i := lo
  while{ i < nent && ca-get64(keys, i) == key }
    val m = pg-to-move(cx, ca-get64(moves, i))
    val w = ca-get64(weights, i)
    if m != 0.int64 && w > 0.int64 && nch < 64.int64 then
      ca-set64(cand, nch, m)
      ca-set64(wts, nch, w)
      nch := nch + 1.int64
      total := total + w
    i := i + 1.int64
  if nch == 0.int64 then return (0.int64, 0.int64)
  var rng := ca-get64(ocx, 6.int64)
  rng := rng.xor(rng.shl(13))
  rng := rng.xor(rng.shr(7))
  rng := rng.xor(rng.shl(17))
  ca-set64(ocx, 6.int64, rng)
  val pick = ((rng.shr(1) % total) * 2.int64 + rng.and(1.int64)) % total
  var acc := 0.int64
  var j := 0.int64
  var res := ca-get64(cand, nch - 1.int64)
  var done := False
  while{ j < nch && !done }
    acc := acc + ca-get64(wts, j)
    if pick < acc then
      res := ca-get64(cand, j)
      done := True
    j := j + 1.int64
  (res, nch)

// ---- commandes -----------------------------------------------------------

noinline fun uci-set-position(t : tables, s : state, cx : int64, fen : string) : <console,exn,div> bool
  reset-state(s)
  val ok = parse-fen(t, s, fen)
  if ok then nn-refresh(cx)
  if !ok then
    reset-state(s)
    val ok2 = parse-fen(t, s, "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")
    if ok2 then nn-refresh(cx)
  ok

noinline fun cmd-position(t : tables, s : state, cx : int64, toks : list<string>) : <console,exn,div> ()
  val nt = count-list(toks)
  if nt < 2 then return ()
  var fen := "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
  var i := 0
  var mode := 0
  if nth-str(toks, 1) == "startpos" then
    mode := 1
    i := 2
  if nth-str(toks, 1) == "fen" then
    mode := 2
    fen := join-toks(toks, 2, True, "")
    i := index-of-moves(toks, 0)
    if i >= nt then i := nt
  if mode == 0 then return ()
  if !uci-set-position(t, s, cx, fen) then
    diag-line("info string FEN invalide, retour a la position initiale")
    return ()
  var k := i + 1
  var stop := False
  if i < nt && nth-str(toks, i) == "moves" then
    k := i + 1
    stop := False
    while{ k < nt && !stop }
      val meta = ca-get64(cx, 18.int64)
      if ca-get64(meta, 5.int64) >= 3584.int64 then
        val cur = get-fen(cx)
        reset-state(s)
        val ok3 = parse-fen(t, s, cur)
        if ok3 then nn-refresh(cx)
      if !apply-move(cx, nth-str(toks, k)) then
        diag-line("info string coup illegal ignore : " ++ nth-str(toks, k))
        stop := True
      k := k + 1

noinline fun set-eval-feature(t : tables, name : string, bval : bool) : bool
  val ef = t.eflags
  val v = if bval then 1 else 0
  if name == "dev_backward" then
    si(ef, 0, v)
    True
  elif name == "dev_rookpass" then
    si(ef, 1, v)
    True
  elif name == "dev_candidate" then
    si(ef, 2, v)
    True
  elif name == "dev_holes" then
    si(ef, 3, v)
    True
  elif name == "dev_drawish" then
    si(ef, 4, v)
    True
  elif name == "dev_kingact" then
    si(ef, 5, v)
    True
  elif name == "dev_kpk" then
    si(ef, 6, v)
    True
  else False

noinline fun set-search-feature(scx : int64, name : string, bval : bool) : <exn,div> bool
  val fl = ca-get64(scx, 17.int64)
  val names = ["dev_aspiration", "dev_nullmove", "dev_rfp", "dev_razoring", "dev_iir", "dev_futility", "dev_lmp", "dev_lmr", "dev_seeprune", "dev_qsee", "dev_singular", "dev_timestab", "dev_capthist", "dev_conthist", "dev_corrhist", "dev_lmr2", "dev_probcut", "dev_singular2", "dev_threadskip", "dev_histcopy", "dev_rep3"]
  var idx := 0
  var found := False
  var xs := names
  var go := True
  while{ go }
    match xs
      Nil -> go := False
      Cons(x, rest) ->
        if x == name then
          ca-set64(fl, int64(idx), if bval then 1.int64 else 0.int64)
          found := True
          go := False
        if x != name then
          idx := idx + 1
          xs := rest
  found

noinline fun set-search-param(scx : int64, name : string, pval : int64) : <exn,div> bool
  val sp = ca-get64(scx, 15.int64)
  val names = ["rfp_margin", "rfp_improving", "razor_base", "razor_depth", "nmp_base", "nmp_div", "nmp_evaldiv", "fut_base", "fut_depth", "lmp_base", "see_depth", "lmr_base", "lmr_div", "asp_delta", "qs_delta"]
  var idx := 0
  var found := False
  var xs := names
  var go := True
  while{ go }
    match xs
      Nil -> go := False
      Cons(x, rest) ->
        if x == name then
          ca-set64(sp, int64(idx), pval)
          if idx == 11 || idx == 12 then lmr-init(scx)
          found := True
          go := False
        if x != name then
          idx := idx + 1
          xs := rest
  found

// Retourne le BookFile (eventuellement modifie).
noinline fun cmd-setoption(t : tables, cx : int64, scx : int64, ucx : int64, nn : int64, ocx : int64, bookfile : string, toks : list<string>) : <console,exn,div> string
  val nt = count-list(toks)
  var i := 1
  if nt >= 2 && nth-str(toks, 1) == "name" then i := 2
  var value := ""
  var name := ""
  // nom = jetons [i, premier "value"), valeur = le reste joint
  var vpos := -1
  var kk := i
  while{ kk < nt }
    if nth-str(toks, kk) == "value" && vpos < 0 then vpos := kk
    kk := kk + 1
  var j := i
  if vpos >= 0 then
    name := ""
    j := i
    while{ j < vpos }
      name := (if name == "" then nth-str(toks, j) else name ++ " " ++ nth-str(toks, j))
      j := j + 1
    value := join-toks(toks, vpos + 1, False, "")
  if vpos < 0 then
    name := join-toks(toks, i, False, "")
  val lname = lower-str(name)
  val lvalue = lower-str(value)
  var newbook := bookfile
  var mb := 0.int64
  var bv := 0.int64
  var okf := False
  if lname == "hash" then
    mb := parse-int-def(lvalue, 0.int64)
    if mb != 0.int64 then
      if mb < 1.int64 then mb := 1.int64
      if mb > 8192.int64 then mb := 8192.int64
      tt-resize(scx, mb)
  elif lname == "ownbook" then
    ca-set64(ocx, 0.int64, if lvalue == "true" then 1.int64 else 0.int64)
    if lvalue == "true" && ca-get64(ocx, 1.int64) == 0.int64 then load-book-msg(ocx, newbook)
  elif lname == "syzygypath" then
    if value != "" && value != "<empty>" then
      out-line("info string aucune table Syzygy trouvee dans : " ++ value)
  elif lname == "bookfile" then
    newbook := value
    if ca-get64(ocx, 0.int64) != 0.int64 then load-book-msg(ocx, newbook)
  elif lname == "leelaweights" then
    if value != "" && value != "<empty>" then
      val ok = nn-load-file(nn, value)
      out-flush()
      if ok then nn-refresh(cx)
  elif lname == "leelablend" then
    bv := parse-int-def(lvalue, 65.int64)
    if bv < 0.int64 then bv := 0.int64
    if bv > 100.int64 then bv := 100.int64
    ca-set64(nn, 1.int64, bv)
  elif lname == "policyordering" then
    ca-set64(nn, 6.int64, if lvalue == "true" then 1.int64 else 0.int64)
  elif lname == "uci_showwdl" then
    ca-set64(ucx, 10.int64, if lvalue == "true" then 1.int64 else 0.int64)
  elif lname == "ponder" then
    ()
  elif lname == "clear hash" then
    search-clear-uci(scx)
  elif lname == "move overhead" then
    val v = parse-int-def(lvalue, -1.int64)
    if v >= 0.int64 then ca-set64(ucx, 11.int64, if v > 5000.int64 then 5000.int64 else v)
  elif lname == "threads" then
    val v = parse-int-def(lvalue, 0.int64)
    if v != 0.int64 then ca-set64(ucx, 15.int64, v)
  else
    okf := set-search-feature(scx, lname, lvalue == "true")
    if !okf then okf := set-eval-feature(t, lname, lvalue == "true")
    if !okf && starts-with(lname, "dev_p_") then
      val short = drop-str(lname, 6)
      val pr = parse-int-opt(lvalue)
      if pr.fst then okf := set-search-param(scx, short, pr.snd)
    if !okf && lname == "dev_noasm" then okf := True
    if !okf then diag-line("info string option inconnue : " ++ name)
  newbook

noinline fun cmd-go(cx : int64, scx : int64, ucx : int64, ocx : int64, toks : list<string>) : <console,exn,div> ()
  val nt = count-list(toks)
  if nt >= 3 && nth-str(toks, 1) == "perft" then
    val d = parse-int-def(nth-str(toks, 2), 0.int64)
    if d >= 1.int64 then perft-divide-uci(cx, d)
    return ()
  var depth := 0.int64
  var movetime := 0.int64
  var wtime := 0.int64
  var btime := 0.int64
  var winc := 0.int64
  var binc := 0.int64
  var mtg := 0.int64
  var nodes-lim := 0.int64
  var inf-flag := False
  var ponder-flag := False
  var i := 1
  while{ i < nt }
    val tk = nth-str(toks, i)
    if tk == "infinite" then inf-flag := True
    if tk == "ponder" then ponder-flag := True
    if (tk == "depth" || tk == "movetime" || tk == "wtime" || tk == "btime" || tk == "winc" || tk == "binc" || tk == "movestogo" || tk == "nodes" || tk == "mate") && i + 1 < nt then
      val v = parse-int-def(nth-str(toks, i + 1), 0.int64)
      if tk == "depth" then depth := v
      if tk == "movetime" then movetime := v
      if tk == "wtime" then wtime := v
      if tk == "btime" then btime := v
      if tk == "winc" then winc := v
      if tk == "binc" then binc := v
      if tk == "movestogo" then mtg := v
      if tk == "nodes" then nodes-lim := v
      if tk == "mate" then depth := 2.int64 * v
      i := i + 1
    i := i + 1
  if depth == 0.int64 && movetime == 0.int64 && wtime == 0.int64 && btime == 0.int64 && nodes-lim == 0.int64 then inf-flag := True
  // livre d'ouvertures : coup immediat si la position y figure (comme
  // Pomar : seulement si OwnBook, livre charge, ni infinite ni ponder).
  if ca-get64(ocx, 0.int64) != 0.int64 && ca-get64(ocx, 1.int64) != 0.int64 && !inf-flag && !ponder-flag then
    val pr = book-probe(ocx, cx)
    if pr.fst != 0.int64 then
      out-line("info string livre : " ++ pr.snd.show ++ " coup(s) connu(s)")
      out-line("bestmove " ++ move-str(pr.fst))
      return ()
  // Syzygy : jamais de table dans le portage de reference (tb_max = 0),
  // rien a sonder.
  // --- limites (portage de set_limits de search.pmr) ---
  val depth-lim = if depth > 0.int64 then (if depth < 127.int64 then depth else 127.int64) else 127.int64
  val sg = ca-get64(scx, 18.int64)
  ca-set64(sg, 6.int64, nodes-lim)
  ca-set64(ucx, 8.int64, if inf-flag then 1.int64 else 0.int64)
  ca-set64(ucx, 4.int64, 0.int64)
  ca-set64(ucx, 5.int64, 0.int64)
  ca-set64(ucx, 6.int64, 0.int64)
  val overhead = ca-get64(ucx, 11.int64)
  var hard := 0.int64
  var avail := 0.int64
  var moves := 30.int64
  if !inf-flag then
    if movetime > 0.int64 then
      ca-set64(ucx, 4.int64, 1.int64)
      hard := movetime - overhead
      if hard < 1.int64 then hard := 1.int64
      ca-set64(ucx, 5.int64, hard)
      ca-set64(ucx, 6.int64, hard)
    if movetime <= 0.int64 then
      val side = ca-get64(ca-get64(cx, 18.int64), 0.int64)
      val mytime = if side == 0.int64 then wtime else btime
      val myinc = if side == 0.int64 then winc else binc
      if mytime > 0.int64 then
        ca-set64(ucx, 4.int64, 1.int64)
        avail := mytime - overhead
        if avail < 1.int64 then avail := 1.int64
        moves := 30.int64
        if mtg > 0.int64 then
          moves := mtg
          if moves > 40.int64 then moves := 40.int64
        val alloc-t = avail / moves + myinc * 3.int64 / 4.int64
        hard := alloc-t * 3.int64
        val alt = avail / 3.int64 + myinc / 2.int64
        if alt < hard then hard := alt
        if avail < hard then hard := avail
        if hard < 1.int64 then hard := 1.int64
        ca-set64(ucx, 5.int64, hard)
        ca-set64(ucx, 6.int64, if alloc-t < hard then alloc-t else hard)
  ca-set64(ucx, 3.int64, if ponder-flag then 1.int64 else 0.int64)
  ca-set64(ucx, 2.int64, if ponder-flag then 1.int64 else 0.int64)
  ca-set64(ucx, 0.int64, 0.int64)
  ca-set64(ucx, 7.int64, now-ms-c())
  tt-new-search(scx)
  val pr = prepare-root(cx, scx)
  if pr.snd == 0.int64 then
    out-line("bestmove 0000")
    return ()
  val bm = main-search(cx, scx, depth-lim, pr.fst, pr.snd)
  var wait := True
  if inf-flag || ca-get64(ucx, 3.int64) != 0.int64 then
    wait := True
    while{ wait }
      drain-stdin(ucx)
      if ca-get64(ucx, 0.int64) != 0.int64 then wait := False
      if ca-get64(ucx, 1.int64) != 0.int64 then wait := False
      if wait && !inf-flag && ca-get64(ucx, 2.int64) == 0.int64 then wait := False
      if wait then sleep-us(1000.int64)
    ca-set64(ucx, 3.int64, 0.int64)
  if bm == 0.int64 then
    out-line("bestmove 0000")
  if bm != 0.int64 then
    val pvtab = ca-get64(scx, 5.int64)
    val pvlen = ca-get64(scx, 6.int64)
    if ca-get64(pvlen, 0.int64) >= 2.int64 && ca-get64(pvtab, 0.int64) == bm then
      out-line("bestmove " ++ move-str(bm) ++ " ponder " ++ move-str(ca-get64(pvtab, 1.int64)))
    if !(ca-get64(pvlen, 0.int64) >= 2.int64 && ca-get64(pvtab, 0.int64) == bm) then
      out-line("bestmove " ++ move-str(bm))

noinline fun uci-banner() : <console> ()
  out-line("id name SYBIL-Koka 1.0")
  out-line("id author SYBIL project")
  out-line("info string SYBIL-Koka 1.0 : hybride HCE 493p + NNUE/Policy distilles CallOn84/LeelaNets (repli v2 exact sans .snn)")
  out-line("option name Hash type spin default 64 min 1 max 8192")
  out-line("option name Clear Hash type button")
  out-line("option name Ponder type check default false")
  out-line("option name OwnBook type check default false")
  out-line("option name BookFile type string default book.bin")
  out-line("option name SyzygyPath type string default <empty>")
  out-line("option name LeelaWeights type string default <empty>")
  out-line("option name LeelaBlend type spin default 65 min 0 max 100")
  out-line("option name PolicyOrdering type check default true")
  out-line("option name UCI_ShowWDL type check default true")
  out-line("option name Threads type spin default 1 min 1 max 64")
  out-line("option name Move Overhead type spin default 30 min 0 max 5000")
  out-line("uciok")

noinline fun uci-run(t : tables) : <console,exn,div> ()
  val scx = make-search()
  val nn = make-nn()
  val ucx = ca-alloc64(32.int64)
  ca-set64(ucx, 19.int64, ca-alloc64(1048576.int64))
  ca-set64(ucx, 10.int64, 1.int64)
  ca-set64(ucx, 11.int64, 30.int64)
  ca-set64(ucx, 15.int64, 1.int64)
  val ocx = ca-alloc64(10.int64)
  ca-set64(ocx, 6.int64, 2463534242.int64)
  ca-set64(ocx, 7.int64, ca-alloc64(64.int64))
  ca-set64(ocx, 8.int64, ca-alloc64(64.int64))
  pg-fill-uci(ocx)
  val s = make-state(t)
  val cx = make-cx(t, s)
  ca-set64(cx, 44.int64, scx)
  ca-set64(cx, 45.int64, nn)
  ca-set64(scx, 22.int64, ucx)
  var bookfile := "book.bin"
  val ok0 = uci-set-position(t, s, cx, "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")
  var running := True
  while{ running }
    val lr = read-line-uci(ucx)
    if lr.fst == 0.int64 then
      ca-set64(ucx, 0.int64, 1.int64)
      running := False
    if lr.fst != 0.int64 && lr.snd != "" then
      val toks = split-ws(lr.snd)
      if count-list(toks) > 0 then
        val cmd = nth-str(toks, 0)
        if cmd == "uci" then uci-banner()
        if cmd == "isready" then out-line("readyok")
        if cmd == "ucinewgame" then
          search-clear-uci(scx)
          val ok1 = uci-set-position(t, s, cx, "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")
          ()
        if cmd == "position" then cmd-position(t, s, cx, toks)
        if cmd == "go" then cmd-go(cx, scx, ucx, ocx, toks)
        if cmd == "stop" then ca-set64(ucx, 0.int64, 1.int64)
        if cmd == "ponderhit" then ca-set64(ucx, 2.int64, 0.int64)
        if cmd == "setoption" then bookfile := cmd-setoption(t, cx, scx, ucx, nn, ocx, bookfile, toks)
        if cmd == "tbprobe" then out-line("TB wdl: -1")
        if cmd == "polykey" then out-line("Polyglot key: " ++ hex-trim(polyglot-key(ocx, cx)))
        if cmd == "d" then
          print-board-uci(cx)
          println("Eval: " ++ evaluate(cx).show ++ " cp (camp au trait)")
          println("Eval v3 (hybride): " ++ evaluate-v3(cx).show ++ " cp (snn charge: " ++ (if ca-get64(nn, 0.int64) != 0.int64 then "true" else "false") ++ ", blend: " ++ ca-get64(nn, 1.int64).show ++ " %)")
          out-flush()
        if cmd == "perft" then
          if count-list(toks) >= 2 then
            val d = parse-int-def(nth-str(toks, 1), 0.int64)
            if d >= 1.int64 then perft-divide-uci(cx, d)
        if cmd == "quit" then
          ca-set64(ucx, 0.int64, 1.int64)
          running := False
        if cmd != "uci" && cmd != "isready" && cmd != "ucinewgame" && cmd != "position" && cmd != "go" && cmd != "stop" && cmd != "ponderhit" && cmd != "setoption" && cmd != "tbprobe" && cmd != "polykey" && cmd != "d" && cmd != "perft" && cmd != "quit" && cmd != "debug" && cmd != "register" then
          diag-line("info string commande inconnue : " ++ cmd)
