# docgen does not expand an alias that calls a type function, such as
# `pub const Decoder = DecoderFor(&implemented);`. The type function carries the
# members; these aliases carry none. Copy the members under each alias and
# check that every required symbol survives.

def copy_children($doc; $old; $new; $delta):
  $doc.symbols
  | map(select(.fqn | startswith($old + ".")))
  | map(
      .fqn = ($new + (.fqn | ltrimstr($old)))
      | .parent = (
          if .parent == $old then $new else $new + (.parent | ltrimstr($old)) end
        )
      | .depth += $delta
    );

. as $doc
| ([
    $doc.symbols[]
    | . as $symbol
    | (
        if .fqn == "Decoder" or .fqn == "Encoder" or .fqn == "Detector"
          or .fqn == "detect.Detector"
        then .kind = "struct"
        else .
        end
      ),
      (
        if $symbol.fqn == "Decoder" then
          copy_children($doc; "DecoderFor"; "Decoder"; 0)[]
        elif $symbol.fqn == "Encoder" then
          copy_children($doc; "EncoderFor"; "Encoder"; 0)[]
        elif $symbol.fqn == "Detector" then
          copy_children($doc; "detect.DetectorWith"; "Detector"; -1)[]
        elif $symbol.fqn == "detect.Detector" then
          copy_children($doc; "detect.DetectorWith"; "detect.Detector"; 0)[]
        else
          empty
        end
      )
  ]) as $symbols
| ($symbols | map(.fqn) | unique | length) as $fqn_count
| if $fqn_count != ($symbols | length) then
    error("duplicate API symbol path")
  else .
  end
| ($symbols | map(($doc.package.name + "." + .fqn)) | unique | length) as $anchor_count
| if $anchor_count != ($symbols | length) then
    error("duplicate API anchor")
  else .
  end
| ([
    "Encoding", "Encoding.forLabel", "Encoding.name", "Encoding.outputEncoding",
    "Encoding.forBom", "Decoder", "Decoder.init", "Decoder.decodeToUtf8",
    "Decoder.decodeToUtf16", "Decoder.maxUtf8Len", "Decoder.maxUtf16Len",
    "Encoder", "Encoder.init", "Encoder.encodeFromUtf8", "Encoder.encodeFromUtf16",
    "Encoder.maxLenFromUtf8", "Encoder.maxLenFromUtf16", "Detector",
    "Detector.init", "Detector.feed", "Detector.guess", "Detector.guesses",
    "Decoded", "Decoded.text", "Decoded.encoding", "Decoded.malformed",
    "Encoded", "Encoded.bytes", "Encoded.unmappable",
    "DecodingReader", "DecodingReader.init", "EncodingWriter", "EncodingWriter.init",
    "EncodingWriter.end", "decodeToUtf8", "decodeToUtf16", "encodeFromUtf8",
    "encodeFromUtf16", "detect", "detect.Detector", "detect.Detector.init",
    "detect.Detector.feed", "detect.Detector.guess", "detect.Detector.guesses",
    "detect.Hints", "detect.Guess", "detect.DetectorWith"
  ] | unique) as $required
| ([$required[] | select(. as $name | [$symbols[].fqn] | index($name) == null)]) as $missing
| if ($missing | length) > 0 then
    error("missing API symbols: " + ($missing | join(", ")))
  else .
  end
| ($symbols | map({key: .fqn, value: .depth}) | from_entries) as $depths
| ([
    $symbols[]
    | select(.depth > 0)
    | select(.parent == null or ($depths[.parent] == null) or (.depth != ($depths[.parent] + 1)))
  ]) as $bad_parents
| if ($bad_parents | length) > 0 then error("invalid API parent chain") else . end
| $doc
| .symbols = $symbols
