///|
/// Validate `manifest.json` bytes via `@jsonl_core.decode_manifest`, requiring
/// `SingleLog` layout and `current_format_version` (HAR-5).
pub fn validate_manifest_bytes(raw : Bytes) -> Result[Unit, String] {
  let text = decode_utf8_lossless(raw[:]) catch {
    err => return Err("invalid UTF-8 in manifest.json: \{err}")
  }
  let manifest = @jsonl_core.decode_manifest(text) catch {
    err => return Err("invalid manifest.json: " + @debug.to_string(err))
  }
  if manifest.layout() != @jsonl.JsonlLayout::SingleLog {
    return Err(
      "incompatible manifest.json layout: expected SingleLog, found \{manifest.layout()}",
    )
  }
  if manifest.format_version() != @jsonl_core.current_format_version {
    return Err(
      "incompatible manifest.json format_version: expected \{@jsonl_core.current_format_version}, found \{manifest.format_version()}",
    )
  }
  Ok(())
}

///|
/// Strictly decode raw `events.jsonl` bytes for `expected_change_id` into
/// `IdentifiedEvent`s, verifying:
/// 1. `eventing-jsonl` framing & line/batch scan (`Complete`),
/// 2. Exact `stream_id == expected_change_id.to_stream_id()` on every record,
/// 3. Strictly contiguous `stream_version` starting at `1`,
/// 4. Strictly increasing `global_position`,
/// 5. Strict RFC 8259 raw JSON check (duplicate keys & exact integer tokens),
/// 6. Domain decoding via `factory_event_codec()`.
pub fn decode_jsonl_bytes_to_identified(
  expected_change_id : @factory.ChangeId,
  raw_bytes : Bytes,
) -> Result[ReadOnlyArray[@factory.IdentifiedEvent], String] {
  if raw_bytes.is_empty() {
    return Ok([])
  }
  let scan = @jsonl_core.scan_log_bytes(raw_bytes[:])
  let records = match scan {
    Complete(records~, ..) => records
    TornTail(reason~, ..) => return Err("torn tail in events.jsonl: \{reason}")
    MidFileCorruption(line_number~, reason~, ..) =>
      return Err("corrupt events.jsonl at line \{line_number}: \{reason}")
  }
  let expected_stream = expected_change_id.to_stream_id()
  let codec = @factory.factory_event_codec()
  let out : Array[@factory.IdentifiedEvent] = []
  let mut expected_version : Int64 = 1L
  let mut last_global_pos : Int64 = 0L
  for rec in records {
    let stored = rec.event()
    if stored.stream_id() != expected_stream {
      return Err(
        "stream identity mismatch in events.jsonl: expected '\{expected_stream}', found '\{stored.stream_id()}'",
      )
    }
    let ver = stored.stream_version().to_int64()
    if ver != expected_version {
      return Err(
        "noncontiguous stream_version in '\{expected_change_id}': expected \{expected_version}, found \{ver}",
      )
    }
    let gpos = stored.global_position().to_int64()
    if gpos <= last_global_pos {
      return Err(
        "non-monotonic global_position in '\{expected_change_id}': \{gpos} after \{last_global_pos}",
      )
    }
    expected_version += 1L
    last_global_pos = gpos

    let slice_start = rec.byte_offset().as_int64().to_int()
    let slice_len = rec.byte_length().as_int32()
    if slice_start >= 0 && slice_start + slice_len <= raw_bytes.length() {
      let line_str = decode_utf8_lossless(
        raw_bytes[slice_start:slice_start + slice_len],
      ) catch {
        err => return Err("invalid UTF-8 in events.jsonl: \{err}")
      }
      let line_json = @json.parse(
        line_str.trim(),
        reject_duplicate_keys=true,
        preserve_number_repr=true,
      ) catch {
        err => return Err("strict JSON check failed on events.jsonl: \{err}")
      }
      match line_json {
        Object(env_obj) =>
          match env_obj.get("payload") {
            Some(Object(union_obj)) =>
              match union_obj.get("json") {
                Some(payload_json) => {
                  let ev = codec.decode(
                    stored.event_type(),
                    @eventing.Payload::Json(payload_json),
                  ) catch {
                    err =>
                      return Err(
                        "event decode failed: " + @debug.to_string(err),
                      )
                  }
                  out.push(
                    @factory.IdentifiedEvent(
                      event_id=stored.event_id(),
                      event=ev,
                    ),
                  )
                  continue
                }
                _ => ()
              }
            _ => ()
          }
        _ => ()
      }
    }
    let decoded = codec.decode_stored(stored) catch {
      err => return Err("event decode failed: " + @debug.to_string(err))
    }
    out.push(
      @factory.IdentifiedEvent(event_id=stored.event_id(), event=decoded.data()),
    )
  }
  Ok(ReadOnlyArray::from_array(out))
}

///|
fn decode_utf8_lossless(bytes : BytesView) -> String raise {
  let buf = StringBuilder()
  let mut i = 0
  while i < bytes.length() {
    let b0 = bytes[i].to_int()
    if b0 < 0x80 {
      buf.write_char(b0.unsafe_to_char())
      i += 1
    } else if (b0 & 0xE0) == 0xC0 && i + 1 < bytes.length() {
      let b1 = bytes[i + 1].to_int()
      let cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F)
      buf.write_char(cp.unsafe_to_char())
      i += 2
    } else if (b0 & 0xF0) == 0xE0 && i + 2 < bytes.length() {
      let b1 = bytes[i + 1].to_int()
      let b2 = bytes[i + 2].to_int()
      let cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
      buf.write_char(cp.unsafe_to_char())
      i += 3
    } else if (b0 & 0xF8) == 0xF0 && i + 3 < bytes.length() {
      let b1 = bytes[i + 1].to_int()
      let b2 = bytes[i + 2].to_int()
      let b3 = bytes[i + 3].to_int()
      let cp = ((b0 & 0x07) << 18) |
        ((b1 & 0x3F) << 12) |
        ((b2 & 0x3F) << 6) |
        (b3 & 0x3F)
      buf.write_char(cp.unsafe_to_char())
      i += 4
    } else {
      fail("invalid UTF-8 byte sequence at offset \{i}")
    }
  }
  buf.to_string()
}
