///|
fn pick(seed : UInt32, count : Int32) -> Int32 {
  (seed % count.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn repeat(text : String, count : Int32) -> String {
  let buffer = StringBuilder()
  for _ in 0..<count {
    buffer.write_string(text)
  }
  buffer.to_string()
}

///|
/// A deterministic permutation with one choice per position.
fn[T] permute(items : ArrayView[T], seed : UInt32) -> Array[T] {
  let result = items.to_owned()
  for i in 0..<result.length() {
    let j = i + pick(seed >> (i % 24), result.length() - i)
    let item = result[i]
    result[i] = result[j]
    result[j] = item
  }
  result
}

///|
fn range(start : Int32, end : Int32) -> @text.TextRange {
  @text.TextRange(start~, end~) catch {
    _ => abort("a valid test range")
  }
}

///|
fn random(byte : Byte) -> @resource.RandomBits {
  @resource.RandomBits::of_bytes(Bytes::make(10, byte))
}

///|
fn generated_ulid(
  time : Int64,
  random : @resource.RandomBits,
) -> @resource.Ulid {
  @resource.next_ulid(last=None, now=time, random~) catch {
    _ => abort("a valid test clock")
  }
}

///|
fn fixture_ulid(seed : UInt32, index : Int32) -> @resource.Ulid {
  let time = seed.to_int64() * 100L + index.to_int64()
  generated_ulid(time, random(b'R'))
}

///|
fn comment_id(seed : UInt32, index : Int32) -> @resource.CommentId {
  @resource.CommentId::of_ulid(fixture_ulid(seed, index))
}

///|
fn event_id(seed : UInt32, index : Int32) -> @resource.EventId {
  @resource.EventId::of_ulid(fixture_ulid(seed, index))
}

///|
fn resource_id(seed : UInt32, index : Int32) -> @resource.ResourceId {
  @resource.ResourceId::of_ulid(fixture_ulid(seed, index))
}

///|
fn envelope(seed : UInt32, index : Int32) -> @resource.Envelope {
  let by = @resource.Actor("human:reviewer-\{seed}@example.org") catch {
    _ => abort("a valid test actor")
  }
  let at = @resource.Timestamp("2026-12-06T14:03:11.250Z") catch {
    _ => abort("a valid test time")
  }
  @resource.Envelope(event=event_id(seed, index), by~, at~)
}

///|
fn comment_event(
  seed : UInt32,
  index : Int32,
  target : @resource.CommentTarget,
  comment~ : @resource.CommentId = comment_id(seed, index),
  body~ : String = "Review **\{seed}** 🚀\nLine \{index} with \"quotes\".",
) -> @resource.CommentEvent {
  let body = @resource.CommentBody(body) catch {
    _ => abort("a valid test body")
  }
  CommentAdded(
    envelope(seed, index),
    @resource.Comment(id=comment, target~, body~),
  )
}

///|
fn workspace_path(path : String) -> @resource.WorkspacePath {
  @resource.WorkspacePath(path) catch {
    _ => abort("a valid test path")
  }
}

///|
fn store_id(id : String) -> @resource.StoreId {
  @resource.StoreId(id) catch {
    _ => abort("a valid test store identifier")
  }
}

///|
fn binding(
  seed : UInt32,
  index : Int32,
  resource : @resource.ResourceId,
  path : @resource.WorkspacePath,
  fingerprint : @text.Fingerprint,
  excluded~ : ArrayView[@resource.WorkspacePath] = [],
) -> @resource.ResourceBound {
  @resource.ResourceBound(
    envelope=envelope(seed, index),
    resource~,
    location=InWorkspace(path),
    fingerprint~,
    excluded~,
  )
}
