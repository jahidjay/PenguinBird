@abstract class_name MatchSpec extends RefCounted
## Support file for Phase 4 (prepared before recording).
## Frame layout for the live match. encode / decode are written live in match_codec.gd.
##   byte 0      MAGIC
##   bytes 1-2   seq, uint16 little-endian (wraps 65535 -> 0)
##   byte 3      value count
##   bytes 4+    one zigzag varint per value

const MAGIC := 0x50 ## 'P'. Cheaply rejects stray traffic on the port (old builds, scans).
const HEADER := 4 ## magic 1 + seq 2 + count 1.
const MAX_VALUES := 32 ## Biggest real frame is a snapshot: 9 header + 8 state = 17 values.
