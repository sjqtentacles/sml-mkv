structure Tests = struct open Harness structure M = Mkv

fun idOf (M.Element e) = #id e
fun szOf (M.Element e) = #size e

fun run () = let
  val () = section "EBML magic recognition"
  val () = checkInt "magic is 4 bytes" (4, List.length M.ebmlMagic)
  val () = check "accepts valid EBML magic" (Option.isSome (M.parseHeader M.ebmlMagic))
  val () = check "accepts magic with trailing bytes"
             (Option.isSome (M.parseHeader (M.ebmlMagic @ [0x01, 0x02, 0x03])))

  val () = section "rejects non-EBML input"
  val () = check "wrong first byte -> NONE"
             (not (Option.isSome (M.parseHeader [0x00, 0x45, 0xDF, 0xA3])))
  val () = check "wrong last byte -> NONE"
             (not (Option.isSome (M.parseHeader [0x1A, 0x45, 0xDF, 0x00])))
  val () = check "too short -> NONE"
             (not (Option.isSome (M.parseHeader [0x1A, 0x45])))
  val () = check "empty -> NONE"
             (not (Option.isSome (M.parseHeader [])))

  val () = section "vintLength"
  val () = checkInt "0x82 -> 1" (1, M.vintLength 0x82)
  val () = checkInt "0xFF -> 1" (1, M.vintLength 0xFF)
  val () = checkInt "0x42 -> 2" (2, M.vintLength 0x42)
  val () = checkInt "0x20 -> 3" (3, M.vintLength 0x20)
  val () = checkInt "0x1A -> 4" (4, M.vintLength 0x1A)
  val () = checkInt "0x10 -> 4" (4, M.vintLength 0x10)
  val () = checkInt "0x01 -> 8" (8, M.vintLength 0x01)
  val () = checkRaises "0x00 raises Vint" (fn () => M.vintLength 0x00)

  val () = section "readSize (marker stripped)"
  val () = checkInt "[0x82] -> 2" (2, #1 (Option.valOf (M.readSize [0x82])))
  val () = checkInt "[0x81] -> 1" (1, #1 (Option.valOf (M.readSize [0x81])))
  val () = checkInt "[0x40,0x02] -> 2" (2, #1 (Option.valOf (M.readSize [0x40, 0x02])))
  val () = checkInt "[0x41,0x00] -> 256" (256, #1 (Option.valOf (M.readSize [0x41, 0x00])))
  val () = check "readSize [] -> NONE" (not (Option.isSome (M.readSize [])))
  val () = check "readSize truncated -> NONE" (not (Option.isSome (M.readSize [0x40])))
  val () = checkIntList "readSize returns remainder"
             ([0xAA, 0xBB], #2 (Option.valOf (M.readSize [0x82, 0xAA, 0xBB])))

  val () = section "readId (marker kept)"
  val () = checkInt "[0x82] id -> 0x82" (0x82, #1 (Option.valOf (M.readId [0x82])))
  val () = checkInt "EBML magic id -> 0x1A45DFA3"
             (0x1A45DFA3, #1 (Option.valOf (M.readId M.ebmlMagic)))
  val () = check "readId [] -> NONE" (not (Option.isSome (M.readId [])))

  val () = section "scan top-level elements"
  (* el1: id 0x82, size 0x82 (=2), data AA BB; el2: id 0x83, size 0x81 (=1), data CC *)
  val stream = [0x82, 0x82, 0xAA, 0xBB, 0x83, 0x81, 0xCC]
  val els = M.scan stream
  val () = checkInt "two elements" (2, List.length els)
  val () = checkInt "el1 id" (0x82, idOf (List.nth (els, 0)))
  val () = checkInt "el1 size" (2, szOf (List.nth (els, 0)))
  val () = checkInt "el2 id" (0x83, idOf (List.nth (els, 1)))
  val () = checkInt "el2 size" (1, szOf (List.nth (els, 1)))
  val () = checkInt "scan [] -> 0 elements" (0, List.length (M.scan []))
  val () = checkInt "scan stops on truncated data"
             (0, List.length (M.scan [0x82, 0x82, 0xAA]))  (* el1 wants 2 data bytes, only 1 *)

  val () = section "sizes and ids of 2^31 or more"
  fun known (SOME (M.Known v, rest)) =
        LargeInt.toString v ^ " +" ^ Int.toString (List.length rest)
    | known (SOME (M.Unknown, rest)) = "unknown +" ^ Int.toString (List.length rest)
    | known NONE = "none"
  fun shown bs = known (M.readDataSize bs)
  fun total f = (f (); true) handle _ => false
  val () = checkString "readDataSize 2^31 - 1" ("2147483647 +0", shown [0x08,0x7F,0xFF,0xFF,0xFF])
  val () = checkString "readDataSize 2^31" ("2147483648 +1", shown [0x08,0x80,0,0,0,9])
  val () = checkString "readDataSize 2^56 - 2, the largest"
             ("72057594037927934 +0", shown [0x01,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFE])
  val () = check "readSize 2^31 - 1" (M.readSize [0x08,0x7F,0xFF,0xFF,0xFF] = SOME (2147483647, []))
  val () = check "readSize 2^31 does not raise"
             (total (fn () => M.readSize [0x08,0x80,0,0,0]))
  val () = check "readId keeps a 4-byte id" (M.readId [0x1F,0xFF,0xFF,0xFF] = SOME (0x1FFFFFFF, []))
  val () = check "5-byte id -> NONE" ((M.readId [0x08,0,0,0,0] = NONE) handle _ => false)
  val () = check "scan stops at a 5-byte id" ((M.scan [0x08,0,0,0,0,0x80] = []) handle _ => false)
  val () = check "scan stops at a size of 2^31"
             ((M.scan [0x82,0x81,0, 0x83,0x08,0x80,0,0,0,1,2] = [M.Element {id = 0x82, size = 1}])
              handle _ => false)
  val () = check "parseHeader with a size of 2^31 does not raise"
             (total (fn () => M.parseHeader (M.ebmlMagic @ [0x08,0x80,0,0,0])))

  val () = section "unknown size"
  fun ones 1 = [0xFF] | ones 2 = [0x7F,0xFF] | ones 3 = [0x3F,0xFF,0xFF]
    | ones 4 = [0x1F,0xFF,0xFF,0xFF] | ones 5 = [0x0F,0xFF,0xFF,0xFF,0xFF]
    | ones 6 = [0x07,0xFF,0xFF,0xFF,0xFF,0xFF] | ones 7 = [0x03,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF]
    | ones _ = [0x01,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF]
  val widths = [1,2,3,4,5,6,7,8]
  val () = check "all-ones is Unknown at every width"
             (List.all (fn w => shown (ones w) = "unknown +0") widths)
  val () = check "readSize of it is NONE"
             ((List.all (fn w => M.readSize (ones w) = NONE) widths) handle _ => false)
  val () = checkString "one below it is a size" ("126 +0", shown [0xFE])
  val () = checkString "127 in two bytes is a size" ("127 +0", shown [0x40,0x7F])
  val segment = [0x18,0x53,0x80,0x67]
  val body = [0xEC,0x80] @ List.tabulate (125, fn _ => 0) @ [0x82,0x80]
  val () = check "scan: an unknown-size element is the last one"
             (M.scan (segment @ [0xFF] @ body) = [M.Element {id = 0x18538067, size = 129}])
  val () = check "scan: 8-byte unknown size after another element"
             ((M.scan (M.ebmlMagic @ [0x80] @ segment @ ones 8 @ body)
                = [M.Element {id = 0x1A45DFA3, size = 0}, M.Element {id = 0x18538067, size = 129}])
              handle _ => false)
  val () = check "scan: unknown size with nothing after it"
             (M.scan (segment @ [0xFF]) = [M.Element {id = 0x18538067, size = 0}])

  val () = section "values that are not bytes"
  val () = check "readSize, 0x102 inside" (M.readSize [0x40, 0x102] = NONE)
  val () = check "readSize, ~1 inside" (M.readSize [0x40, ~1] = NONE)
  val () = check "readSize, 0x102 first" (M.readSize [0x102] = NONE)
  val () = check "readId, 0x100 inside" (M.readId [0x40, 0x100] = NONE)
  val () = check "bytes after the VINT are not looked at"
             (M.readSize [0x40, 0x02, 0x102] = SOME (2, [0x102]))

  val () = section "parseHeader returns id/size"
  val hdr = Option.valOf (M.parseHeader (M.ebmlMagic @ [0x83, 0x01, 0x02, 0x03]))
  val () = checkInt "header id" (0x1A45DFA3, #id hdr)
  val () = checkInt "header size = 3" (3, #size hdr)
in Harness.run () end end
