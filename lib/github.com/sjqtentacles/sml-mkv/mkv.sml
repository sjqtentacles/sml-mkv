structure Mkv :> MKV =
struct
  val ebmlMagic = [0x1A, 0x45, 0xDF, 0xA3]

  datatype element = Element of { id : int, size : int }

  exception Vint of string

  (* Number of leading zero bits before the first set bit determines the VINT
     length: 0x80 -> 1, 0x40 -> 2, ... 0x01 -> 8. A zero first byte is invalid. *)
  fun vintLength b =
    if b < 0 orelse b > 0xFF then raise Vint "byte out of range"
    else if b = 0 then raise Vint "no length marker in first byte"
    else
      let fun go (mask, len) =
            if Int.> (Word.toInt (Word.andb (Word.fromInt b, Word.fromInt mask)), 0)
            then len
            else go (Word.toInt (Word.>> (Word.fromInt mask, 0w1)), len + 1)
      in go (0x80, 1) end

  datatype size = Known of LargeInt.int | Unknown

  (* Split off the VINT at the front of `bytes`. NONE if it is empty, truncated,
     longer than `maxLen`, or has a value outside 0..255 in it. *)
  fun takeVint maxLen bytes =
    case bytes of
        [] => NONE
      | first :: _ =>
          let val len = vintLength first
          in if len > maxLen orelse List.length bytes < len then NONE
             else
               let val taken = List.take (bytes, len)
               in if List.all (fn b => b >= 0 andalso b <= 0xFF) taken
                  then SOME (len, taken, List.drop (bytes, len))
                  else NONE end
          end handle Vint _ => NONE

  fun bigEndian bytes =
    List.foldl (fn (b, acc) => acc * 256 + LargeInt.fromInt b)
               (0 : LargeInt.int) bytes

  (* An id has at most 4 bytes, so with its marker it is below 2^29. *)
  fun readId bytes =
    case takeVint 4 bytes of
        NONE => NONE
      | SOME (_, taken, rest) => SOME (LargeInt.toInt (bigEndian taken), rest)

  (* A size keeps the 7 * len bits after the marker; all of them set is the
     reserved "unknown size". *)
  fun readDataSize bytes =
    case takeVint 8 bytes of
        NONE => NONE
      | SOME (len, taken, rest) =>
          let val marker = IntInf.pow (2, 7 * len)
              val v = bigEndian taken - marker
          in SOME (if v = marker - 1 then Unknown else Known v, rest) end

  fun readSize bytes =
    case readDataSize bytes of
        SOME (Known v, rest) =>
          (SOME (LargeInt.toInt v, rest) handle Overflow => NONE)
      | _ => NONE

  fun scan bytes =
    let fun loop (bs, acc) =
          case readId bs of
              NONE => List.rev acc
            | SOME (id, afterId) =>
                case readDataSize afterId of
                    NONE => List.rev acc
                  | SOME (Unknown, afterSize) =>
                      List.rev (Element { id = id, size = List.length afterSize } :: acc)
                  | SOME (Known large, afterSize) =>
                      if LargeInt.fromInt (List.length afterSize) < large then List.rev acc
                      else
                        let val size = LargeInt.toInt large
                        in loop (List.drop (afterSize, size),
                                 Element { id = id, size = size } :: acc) end
    in loop (bytes, []) end

  type header = { id : int, size : int }

  fun startsWithMagic bytes =
    List.length bytes >= 4
    andalso List.all (fn (i,n) => List.nth (bytes,i) = n)
                     (List.tabulate (4, fn i => (i, List.nth (ebmlMagic, i))))

  fun parseHeader bytes =
    if not (startsWithMagic bytes) then NONE
    else
      case readId bytes of
          NONE => NONE
        | SOME (id, afterId) =>
            case readSize afterId of
                NONE => SOME { id = id, size = 0 }
              | SOME (size, _) => SOME { id = id, size = size }
end
