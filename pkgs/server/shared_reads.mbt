///|
/// A table belongs to a single instance, executor and operation. A key is
/// admitted only after reading the inputs for that operation. A later caller
/// always verifies its own snapshot, including mounts, before joining.
#derive(Eq, Hash)
priv struct VerifiedRead {
  workspace : @core.WorkspaceCacheKey
  generation : Int64
  digest : String
}

///|
priv struct SharedReads[T] {
  pending : Map[VerifiedRead, PendingRead[T]]
}

///|
priv struct PendingRead[T] {
  gate : @async.Mutex
  mut result : T?
}

///|
fn[T] SharedReads::new() -> SharedReads[T] {
  { pending: Map([]), }
}

///|
/// Finish an admitted projection for its other readers even if the first
/// caller leaves. Only the owner removes the entry. Failures are retryable.
async fn[T] SharedReads::read(
  self : SharedReads[T],
  key : VerifiedRead?,
  compute : async () -> T raise Refusal,
) -> T raise Refusal {
  guard key is Some(key) else { return compute() }
  while self.pending.get(key) is Some(active) {
    active.gate.acquire()
    active.gate.release()
    if active.result is Some(result) {
      return result
    }
  }
  let entry : PendingRead[T] = { gate: @async.Mutex(), result: None, }
  entry.gate.acquire()
  defer entry.gate.release()
  self.pending[key] = entry
  defer self.pending.remove(key)
  let outcome = @async.protect_from_cancel(async fn() -> Result[T, Refusal] noraise {
    let value = compute() catch { err => return Err(err) }
    entry.result = Some(value)
    Ok(value)
  }) catch {
    err => raise Refusal(reason_of(err))
  }
  match outcome {
    Ok(value) => value
    Err(err) => raise err
  }
}

///|
fn verified_read(ws : CachedWorkspaceState, digest : String) -> VerifiedRead {
  { workspace: ws.key, generation: ws.last_generation.to_int64(), digest, }
}
