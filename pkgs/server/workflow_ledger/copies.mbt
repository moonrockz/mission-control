// The names of the copies that the ledger keeps before it removes a part of a
// file (`repair-ledger-records` KEEP-1).

///|
/// The start of the name of each copy of an unfinished write.
let unfinished_copy_prefix : String = "unfinished-"

///|
/// The name of the copy of an unfinished write in the ledger file `file`.
/// `number` makes the name unique when two copies have the same time.
pub fn unfinished_copy_name(
  file : String,
  saved_at~ : @app.UnixMillis,
  number~ : Int32,
) -> String {
  "\{unfinished_copy_prefix}\{saved_at.to_int64()}-\{number}-\{file}"
}

///|
/// What a file in the folder of the copies is. `None` for a name that this
/// version did not give.
pub fn read_copy_name(name : String) -> @app.WireLedgerCopy? {
  guard name.strip_prefix(unfinished_copy_prefix) is Some(rest) else {
    return None
  }
  guard rest.split("-").map(StringView::to_owned).collect()
    is [time, number, .. file] &&
    !file.is_empty() else {
    return None
  }
  let saved_at = @app.UnixMillis(@string.parse_int64(time)) catch {
    _ => return None
  }
  ignore(@string.parse_int(number)) catch {
    _ => return None
  }
  Some(UnfinishedWrite(copy=name, file=file.to_owned().join("-"), saved_at~))
}
