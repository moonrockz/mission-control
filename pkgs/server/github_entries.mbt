///|
/// Only this private DTO crosses the setup.json boundary. An arbitrary key
/// supplied in a file must never select an entry in another application.
#derive(ToJson, FromJson)
priv struct GitHubStoreFile {
  subject : String
  position : Int32
  nonce : String
  origin : String
  phase : String
}

///|
#derive(Eq)
priv enum GitHubStorePhase {
  Pending
  Active
  Retired
}

///|
#derive(Eq)
priv enum GitHubStoreMethod {
  Device
  Pat
}

///|
#derive(Eq)
priv struct GitHubEntry {
  subject : @app.GitHubUserId
  position : Int32
  nonce : String
  origin : GitHubStoreMethod
  phase : GitHubStorePhase
}

///|
fn GitHubEntry::file(self : GitHubEntry) -> GitHubStoreFile {
  {
    subject: self.subject.to_string(),
    position: self.position,
    nonce: self.nonce,
    origin: match self.origin {
      Device => "device"
      Pat => "pat"
    },
    phase: match self.phase {
      Pending => "pending"
      Active => "active"
      Retired => "retired"
    },
  }
}

///|
fn App::new_github_entry(
  self : App,
  subject : @app.GitHubUserId,
  position : Int32,
  origin : GitHubStoreMethod,
) -> GitHubEntry raise Refusal {
  guard (self.random)(32) is Some(bytes) && bytes.length() == 32 else {
    raise Refusal("Could not allocate a new credential generation.")
  }
  { subject, position, origin, nonce: @runs.sha256_hex(bytes), phase: Pending, }
}

///|
/// A link may have one current generation and several incomplete deletions.
/// The audit sequence also distinguishes equal subjects after a relink.
fn parse_github_entries(
  files : ArrayView[GitHubStoreFile],
  history : ArrayView[GitHubLinkEvent],
) -> ReadOnlyArray[GitHubEntry] raise {
  if files.is_empty() {
    return []
  }
  let latest : Map[String, Int32] = Map([])
  for i, event in history {
    latest[event.subject] = i + 1
  }
  let seen : Map[Int32, Bool] = Map([])
  let entries : Array[GitHubEntry] = []
  for file in files {
    let position = file.position
    guard position > 0 &&
      position <= history.length() &&
      !seen.contains(position) &&
      history[position - 1].subject == file.subject &&
      history[position - 1].action != "disconnect" &&
      file.nonce.length() == 64 &&
      file.nonce.iter().all(c => c is ('0'..<='9' | 'a'..<='f')) else {
      raise Refusal("Invalid GitHub credential generation in setup.json.")
    }
    seen[position] = true
    let origin : GitHubStoreMethod = match file.origin {
      "device" => Device
      "pat" => Pat
      _ => raise Refusal("Unknown GitHub verification method in setup.json.")
    }
    let phase : GitHubStorePhase = match file.phase {
      "pending" if latest[file.subject] == position => Pending
      "active" if latest[file.subject] == position => Active
      "retired" => Retired
      _ => raise Refusal("Inconsistent GitHub credential state in setup.json.")
    }
    entries.push({
      subject: @app.GitHubUserId(file.subject),
      position,
      nonce: file.nonce,
      origin,
      phase,
    })
  }
  ReadOnlyArray::from_array(entries)
}

///|
fn GitHubEntry::key(
  self : GitHubEntry,
  folder : @core.InstanceFolder,
  id : @app.AccountId,
) -> @device.StoreKey raise Refusal {
  let scope : Array[String] = [
    folder.canonical_key(),
    id.to_string(),
    "github.com",
    self.subject.to_string(),
    self.position.to_string(),
    self.nonce,
  ]
  @device.StoreKey::parse(
    application="mission-control",
    entry=@runs.sha256_hex(@utf8.encode(ToJson::to_json(scope).stringify())),
  ) catch {
    _ => raise Refusal("Cannot address the GitHub credential.")
  }
}
