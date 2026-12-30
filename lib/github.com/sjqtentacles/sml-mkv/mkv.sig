signature MKV =
sig
  (* The 4-byte EBML header element id that begins every Matroska/WebM file. *)
  val ebmlMagic : int list

  (* An EBML element: its id (with the length-descriptor marker bit kept, as is
     conventional for ids) and the decoded size of its data payload. *)
  datatype element = Element of { id : int, size : int }

  (* `vintLength b` is the total byte length (1-8) of a VINT whose first byte is
     `b`, determined by the position of the most-significant set bit. Raises
     `Vint` if `b = 0` (no marker bit in the first byte). *)
  exception Vint of string
  val vintLength : int -> int

  (* `readId bytes` decodes a leading element id (the marker bit is retained in
     the returned integer) and returns it with the remaining bytes. NONE if the
     input is empty or truncated, if the id is longer than 4 bytes (the EBML
     default limit), or if a byte of it is outside 0..255. *)
  val readId : int list -> (int * int list) option

  (* `readSize bytes` decodes a leading data-size VINT (the marker bit is
     stripped, so the value is the actual length) and returns it with the
     remaining bytes. NONE if empty or truncated, if a byte of it is outside
     0..255, if it is the "unknown size" VINT, or if the size does not fit `int`
     (2^31 or more under MLton); `readDataSize` tells the last two apart. *)
  val readSize : int list -> (int * int list) option

  (* `readDataSize` is `readSize` for every data size: `Known n` for any length,
     and `Unknown` for the VINT with all its data bits set (0xFF, 0x7F 0xFF,
     ...), which EBML reserves for "unknown size". NONE if empty or truncated,
     or if a byte of it is outside 0..255. *)
  datatype size = Known of LargeInt.int | Unknown
  val readDataSize : int list -> (size * int list) option

  (* `scan bytes` walks the top-level element list, reading each element's id and
     size and skipping over its `size` data bytes. Stops at the end of input or
     the first truncated/invalid element. An element of unknown size extends to
     the end of the input: it is the last one, and its `size` is the number of
     bytes left after its header. *)
  val scan : int list -> element list

  (* A parsed EBML header: the leading element id (should equal the EBML magic
     interpreted as a vint id) and its declared body size. *)
  type header = { id : int, size : int }

  (* `parseHeader bytes` succeeds when `bytes` begins with the EBML magic; it
     returns the header id/size read as VINTs, with size 0 where `readSize`
     gives NONE. NONE otherwise. *)
  val parseHeader : int list -> header option
end
