// The private setup file, version 4. It separates three kinds of facts: the
// account records of the instance, the directory that all users share, and the
// choices, links and credentials of each Account. The public setup contract
// does not depend on this format.
//
// The server writes version 4 at the first saved change, never at a read. An
// older server refuses version 4 and does not change the file.
//
// A new field needs a new version. This reader refuses a field that it does not
// know, because the next save would lose it.

///|
#derive(ToJson, FromJson)
priv struct SetupEnvelope {
  version : Int32
  instance : InstanceFile
  directory : DirectoryFile
  profiles : Array[ProfileFile]
}

///|
/// Read the file as it is, or refuse it.
fn SetupEnvelope::read(json : Json) -> SetupEnvelope raise {
  let file : SetupEnvelope = @json.from_json(json)
  guard is_kept(json, ToJson::to_json(file)) else {
    raise Refusal(
      "setup.json has settings that this version of Mission Control does not know. Update Mission Control.",
    )
  }
  file
}

///|
/// True when `saved` has each value of `read`. `saved` can have more keys, so a
/// later reader can still open this file.
fn is_kept(read : Json, saved : Json) -> Bool {
  match (read, saved) {
    (Object(read), Object(saved)) =>
      read
      .iter()
      .all(field => {
        match saved.get(field.0) {
          Some(value) => is_kept(field.1, value)
          None => field.1 is Null
        }
      })
    (Array(read), Array(saved)) =>
      read.length() == saved.length() &&
      read.iter().zip(saved.iter()).all(pair => is_kept(pair.0, pair.1))
    _ => read == saved
  }
}

///|
#derive(ToJson, FromJson)
priv struct InstanceFile {
  id : String
  owner : String
  access : AccessFile
  policy : UInt64
  accounts : Array[AccountFile]
  methods : Array[MethodFile]
  invitations : Array[InvitationFile]
  grants : Array[GrantFile]
  registration : RegistrationFile
  history : Array[EventFile]
}

///|
/// A case without a value is its name. A case with a value is an object with
/// the name as its one key.
fn case_json(name : String, value : Json) -> Json {
  Json::object(Map([(name, value)]))
}

///|
fn read_case(json : Json) -> (String, Json?)? {
  match json {
    String(name) => Some((name, None))
    Object(fields) if fields.length() == 1 =>
      fields.iter().head().map(e => (e.0, Some(e.1)))
    _ => None
  }
}

///|
fn[T] unknown_case(path : @json.JsonPath) -> T raise @json.JsonDecodeError {
  raise JsonDecodeError((path, "unknown case"))
}

///|
priv enum AccessFile {
  PersonalLaunch
  PersonalSignIn(PermittedFile)
  Shared(PermittedFile)
}

///|
impl ToJson for AccessFile with fn to_json(self) {
  match self {
    PersonalLaunch => Json::string("PersonalLaunch")
    PersonalSignIn(value) => case_json("PersonalSignIn", ToJson::to_json(value))
    Shared(value) => case_json("Shared", ToJson::to_json(value))
  }
}

///|
impl @json.FromJson for AccessFile with fn from_json(json, path) {
  match read_case(json) {
    Some(("PersonalLaunch", None)) => PersonalLaunch
    Some(("PersonalSignIn", Some(value))) =>
      PersonalSignIn(
        @json.FromJson::from_json(value, path.add_key("PersonalSignIn")),
      )
    Some(("Shared", Some(value))) =>
      Shared(@json.FromJson::from_json(value, path.add_key("Shared")))
    _ => unknown_case(path)
  }
}

///|
#derive(ToJson, FromJson)
priv enum PermittedFile {
  PasswordOnly
  GitHubOnly
  PasswordOrGitHub
}

///|
#derive(ToJson, FromJson)
priv struct VersionFile {
  id : String
  revision : UInt64
}

///|
#derive(ToJson, FromJson)
priv struct AccountFile {
  id : String
  individual : VersionFile?
}

///|
priv enum KeyFile {
  Password(String)
  GitHub(String)
}

///|
impl ToJson for KeyFile with fn to_json(self) {
  match self {
    Password(value) => case_json("Password", ToJson::to_json(value))
    GitHub(value) => case_json("GitHub", ToJson::to_json(value))
  }
}

///|
impl @json.FromJson for KeyFile with fn from_json(json, path) {
  match read_case(json) {
    Some(("Password", Some(value))) =>
      Password(@json.FromJson::from_json(value, path.add_key("Password")))
    Some(("GitHub", Some(value))) =>
      GitHub(@json.FromJson::from_json(value, path.add_key("GitHub")))
    _ => unknown_case(path)
  }
}

///|
priv enum BindingFile {
  Removed
  LinkOnly(String)
  SignIn(String)
}

///|
impl ToJson for BindingFile with fn to_json(self) {
  match self {
    Removed => Json::string("Removed")
    LinkOnly(value) => case_json("LinkOnly", ToJson::to_json(value))
    SignIn(value) => case_json("SignIn", ToJson::to_json(value))
  }
}

///|
impl @json.FromJson for BindingFile with fn from_json(json, path) {
  match read_case(json) {
    Some(("Removed", None)) => Removed
    Some(("LinkOnly", Some(value))) =>
      LinkOnly(@json.FromJson::from_json(value, path.add_key("LinkOnly")))
    Some(("SignIn", Some(value))) =>
      SignIn(@json.FromJson::from_json(value, path.add_key("SignIn")))
    _ => unknown_case(path)
  }
}

///|
#derive(ToJson, FromJson)
priv struct MethodFile {
  key : KeyFile
  generation : UInt64
  binding : BindingFile
}

///|
priv enum OfferFile {
  Offered
  Withdrawn
  Expired
  Accepted(String)
}

///|
impl ToJson for OfferFile with fn to_json(self) {
  match self {
    Offered => Json::string("Offered")
    Withdrawn => Json::string("Withdrawn")
    Expired => Json::string("Expired")
    Accepted(value) => case_json("Accepted", ToJson::to_json(value))
  }
}

///|
impl @json.FromJson for OfferFile with fn from_json(json, path) {
  match read_case(json) {
    Some(("Offered", None)) => Offered
    Some(("Withdrawn", None)) => Withdrawn
    Some(("Expired", None)) => Expired
    Some(("Accepted", Some(value))) =>
      Accepted(@json.FromJson::from_json(value, path.add_key("Accepted")))
    _ => unknown_case(path)
  }
}

///|
/// `digest` is the digest of the private value. The value itself is never here.
#derive(ToJson, FromJson)
priv struct InvitationFile {
  id : String
  issuer : String
  digest : String
  key : KeyFile
  individual : VersionFile?
  expires : @app.UnixMillis
  generation : UInt64
  state : OfferFile
}

///|
#derive(ToJson, FromJson)
priv enum RightFile {
  ManageInvitations
  ManageRegistration
}

///|
/// A right of an administrator of a shared instance.
#derive(ToJson, FromJson)
priv struct GrantFile {
  account : String
  right : RightFile
}

///|
/// Who can create an Account without an invitation. `github` has stable IDs.
#derive(ToJson, FromJson)
priv struct RegistrationFile {
  revision : UInt64
  password : Bool
  github : Array[String]
}

///|
#derive(ToJson, FromJson)
priv enum ChangeFile {
  Link
  EnableSignIn
  DisableSignIn
  Replace
  Remove
}

///|
priv enum ActionFile {
  Registered
  InvitationIssued(String)
  InvitationWithdrawn(String)
  InvitationAccepted(String)
  RegistrationChanged
  AccessChanged
  MethodChanged(ChangeFile)
}

///|
impl ToJson for ActionFile with fn to_json(self) {
  match self {
    Registered => Json::string("Registered")
    InvitationIssued(id) => case_json("InvitationIssued", Json::string(id))
    InvitationWithdrawn(id) =>
      case_json("InvitationWithdrawn", Json::string(id))
    InvitationAccepted(id) => case_json("InvitationAccepted", Json::string(id))
    RegistrationChanged => Json::string("RegistrationChanged")
    AccessChanged => Json::string("AccessChanged")
    MethodChanged(change) => case_json("MethodChanged", ToJson::to_json(change))
  }
}

///|
impl @json.FromJson for ActionFile with fn from_json(json, path) {
  match read_case(json) {
    Some(("Registered", None)) => Registered
    Some(("InvitationIssued", Some(String(id)))) => InvitationIssued(id)
    Some(("InvitationWithdrawn", Some(String(id)))) => InvitationWithdrawn(id)
    Some(("InvitationAccepted", Some(String(id)))) => InvitationAccepted(id)
    Some(("RegistrationChanged", None)) => RegistrationChanged
    Some(("AccessChanged", None)) => AccessChanged
    Some(("MethodChanged", Some(value))) =>
      MethodChanged(
        @json.FromJson::from_json(value, path.add_key("MethodChanged")),
      )
    _ => unknown_case(path)
  }
}

///|
#derive(ToJson, FromJson)
priv enum ResultFile {
  Saved
  Refused
}

///|
/// One action on the instance. It has no private value.
#derive(ToJson, FromJson)
priv struct EventFile {
  at : @app.UnixMillis
  actor : String
  action : ActionFile
  result : ResultFile
}

///|
fn EventFile::of(event : @accounts.InstanceEvent) -> EventFile {
  {
    at: event.at,
    actor: event.actor.to_string(),
    action: match event.action {
      Registered => Registered
      InvitationIssued(id) => InvitationIssued(id.to_string())
      InvitationWithdrawn(id) => InvitationWithdrawn(id.to_string())
      InvitationAccepted(id) => InvitationAccepted(id.to_string())
      RegistrationChanged => RegistrationChanged
      AccessChanged => AccessChanged
      MethodChanged(change) =>
        MethodChanged(
          match change {
            Link => Link
            EnableSignIn => EnableSignIn
            DisableSignIn => DisableSignIn
            Replace => Replace
            Remove => Remove
          },
        )
    },
    result: match event.result {
      Saved => Saved
      Refused => Refused
    },
  }
}

///|
fn EventFile::parse(self : EventFile) -> @accounts.InstanceEvent raise {
  {
    at: self.at,
    actor: @app.AccountId(self.actor),
    action: match self.action {
      Registered => Registered
      InvitationIssued(id) => InvitationIssued(@accounts.InvitationId(id))
      InvitationWithdrawn(id) => InvitationWithdrawn(@accounts.InvitationId(id))
      InvitationAccepted(id) => InvitationAccepted(@accounts.InvitationId(id))
      RegistrationChanged => RegistrationChanged
      AccessChanged => AccessChanged
      MethodChanged(change) =>
        MethodChanged(
          match change {
            Link => Link
            EnableSignIn => EnableSignIn
            DisableSignIn => DisableSignIn
            Replace => Replace
            Remove => Remove
          },
        )
    },
    result: match self.result {
      Saved => Saved
      Refused => Refused
    },
  }
}

///|
/// The records that all users of the instance share.
#derive(ToJson, FromJson)
priv struct DirectoryFile {
  products : Array[@app.ProductLink]
  records : Array[@app.PartyLink]
  individuals : Array[IndividualFile]
}

///|
/// The permanent reference of an Individual that an Account or an invitation
/// names. The party is the visible key in the directory.
#derive(ToJson, FromJson)
priv struct IndividualFile {
  id : String
  revision : UInt64
  party : @app.Party
}

///|
/// What the server keeps in the place of a password. A login is also a method
/// of the Account, and neither of them is there without the other.
#derive(ToJson, FromJson)
priv struct PasswordFile {
  login : String
  verifier : String
}

///|
/// The facts of one Account that no other Account can read.
#derive(ToJson, FromJson)
priv struct ProfileFile {
  account : String
  passwords : Array[PasswordFile]
  identities : Array[@app.GitHubIdentity]
  persona : String?
  current : @app.ProjectId?
  skipped : Array[@app.SetupSkip]
  github_history : Array[GitHubLinkEvent]
  github_store : Array[GitHubStoreFile]
}

///|
fn VersionFile::of(version : @accounts.IndividualVersion) -> VersionFile {
  { id: version.id.to_string(), revision: version.revision.to_uint64(), }
}

///|
fn VersionFile::parse(self : VersionFile) -> @accounts.IndividualVersion raise {
  {
    id: @accounts.IndividualId(self.id),
    revision: @accounts.IndividualRevision(self.revision),
  }
}

///|
fn PermittedFile::of(methods : @accounts.PermittedMethods) -> PermittedFile {
  match methods {
    PasswordOnly => PasswordOnly
    GitHubOnly => GitHubOnly
    PasswordOrGitHub => PasswordOrGitHub
  }
}

///|
fn PermittedFile::parse(self : PermittedFile) -> @accounts.PermittedMethods {
  match self {
    PasswordOnly => PasswordOnly
    GitHubOnly => GitHubOnly
    PasswordOrGitHub => PasswordOrGitHub
  }
}

///|
fn KeyFile::of(key : @accounts.MethodKey) -> KeyFile {
  match key {
    Password(login) => Password(login.to_string())
    GitHub(subject) => GitHub(subject.to_string())
  }
}

///|
fn KeyFile::parse(self : KeyFile) -> @accounts.MethodKey raise {
  match self {
    Password(text) => {
      let login = @accounts.LocalLogin(text)
      // The file holds the canonical form only.
      guard login.to_string() == text else {
        raise Refusal("Invalid sign-in method in setup.json.")
      }
      Password(login)
    }
    GitHub(text) => GitHub(@app.GitHubUserId(text))
  }
}

///|
fn InstanceFile::of(instance : @accounts.Instance) -> InstanceFile {
  let records = instance.records()
  {
    id: records.id.to_string(),
    owner: records.owner.to_string(),
    access: match records.access {
      PersonalLaunch => PersonalLaunch
      PersonalSignIn(methods) => PersonalSignIn(PermittedFile::of(methods))
      Shared(methods) => Shared(PermittedFile::of(methods))
    },
    policy: records.policy.to_uint64(),
    accounts: [
      for a in records.accounts => {
        { id: a.id.to_string(), individual: a.individual.map(VersionFile::of), }
      }
    ],
    methods: [
      for m in records.methods => {
        {
          key: KeyFile::of(m.key),
          generation: m.generation.to_uint64(),
          binding: match m.binding {
            Removed => Removed
            LinkOnly(id) => LinkOnly(id.to_string())
            SignIn(id) => SignIn(id.to_string())
          },
        }
      }
    ],
    invitations: [
      for i in records.invitations => {
        {
          id: i.id.to_string(),
          issuer: i.issuer.to_string(),
          digest: i.offer.digest.to_string(),
          key: KeyFile::of(i.offer.key),
          individual: i.offer.individual.map(VersionFile::of),
          expires: i.offer.expires,
          generation: i.generation.to_uint64(),
          state: match i.state {
            Offered => Offered
            Withdrawn => Withdrawn
            Expired => Expired
            Accepted(id) => Accepted(id.to_string())
          },
        }
      }
    ],
    registration: {
      revision: records.registration_revision.to_uint64(),
      password: records.registration.password,
      github: [
        for subject in records.registration.github => subject.to_string()
      ],
    },
    history: [
      for event in records.history => EventFile::of(event)
    ],
    grants: [
      for g in records.grants => {
        {
          account: g.account.to_string(),
          right: match g.right {
            ManageInvitations => ManageInvitations
            ManageRegistration => ManageRegistration
          },
        }
      }
    ],
  }
}

///|
fn InstanceFile::parse(self : InstanceFile) -> @accounts.Instance raise {
  let accounts : Array[@accounts.AccountRecord] = []
  for a in self.accounts {
    accounts.push({
      id: @app.AccountId(a.id),
      individual: match a.individual {
        Some(v) => Some(v.parse())
        None => None
      },
    })
  }
  let methods : Array[@accounts.KeyRecord] = []
  for m in self.methods {
    methods.push({
      key: m.key.parse(),
      generation: @accounts.MethodGeneration(m.generation),
      binding: match m.binding {
        Removed => Removed
        LinkOnly(id) => LinkOnly(@app.AccountId(id))
        SignIn(id) => SignIn(@app.AccountId(id))
      },
    })
  }
  let invitations : Array[@accounts.Invitation] = []
  for i in self.invitations {
    invitations.push({
      id: @accounts.InvitationId(i.id),
      issuer: @app.AccountId(i.issuer),
      offer: {
        digest: @accounts.InvitationDigest(i.digest),
        key: i.key.parse(),
        individual: match i.individual {
          Some(v) => Some(v.parse())
          None => None
        },
        expires: i.expires,
      },
      generation: @accounts.MethodGeneration(i.generation),
      state: match i.state {
        Offered => Offered
        Withdrawn => Withdrawn
        Expired => Expired
        Accepted(id) => Accepted(@app.AccountId(id))
      },
    })
  }
  let grants : Array[@accounts.AdminGrant] = []
  for g in self.grants {
    grants.push({
      account: @app.AccountId(g.account),
      right: match g.right {
        ManageInvitations => ManageInvitations
        ManageRegistration => ManageRegistration
      },
    })
  }
  let github : Array[@app.GitHubUserId] = []
  for subject in self.registration.github {
    github.push(@app.GitHubUserId(subject))
  }
  let history : Array[@accounts.InstanceEvent] = []
  for event in self.history {
    history.push(event.parse())
  }
  @accounts.Instance::restore({
    id: @accounts.InstanceId(self.id),
    owner: @app.AccountId(self.owner),
    access: match self.access {
      PersonalLaunch => PersonalLaunch
      PersonalSignIn(methods) => PersonalSignIn(methods.parse())
      Shared(methods) => Shared(methods.parse())
    },
    policy: @accounts.PolicyRevision(self.policy),
    accounts: ReadOnlyArray::from_array(accounts),
    methods: ReadOnlyArray::from_array(methods),
    grants: ReadOnlyArray::from_array(grants),
    history: ReadOnlyArray::from_array(history),
    registration: {
      password: self.registration.password,
      github: ReadOnlyArray::from_array(github),
    },
    registration_revision: @accounts.RegistrationRevision(
      self.registration.revision,
    ),
    invitations: ReadOnlyArray::from_array(invitations),
  })
}

///|
/// The whole instance as one file: the facts that the setup shows and the facts
/// of the other Accounts, which do not change.
fn SetupEnvelope::of(
  state : InstanceState,
  stored : StoredSetup,
) -> SetupEnvelope {
  let data = stored.data
  {
    version: 4,
    instance: InstanceFile::of(state.instance),
    directory: {
      products: data.products.iter().to_array(),
      records: data.records.iter().to_array(),
      individuals: [
        for i in state.individuals => {
          {
            id: i.version.id.to_string(),
            revision: i.version.revision.to_uint64(),
            party: i.party,
          }
        }
      ],
    },
    profiles: [
      {
        account: state.account.to_string(),
        passwords: [
          for login, verifier in stored.passwords => {
            { login: login.to_string(), verifier: verifier.to_stored(), }
          }
        ],
        identities: data.account
        .map(a => a.identities.iter().to_array())
        .unwrap_or([]),
        persona: data.persona,
        current: data.current,
        skipped: data.skipped.iter().to_array(),
        github_history: stored.history.iter().to_array(),
        github_store: stored.entries.iter().map(e => e.file()).to_array(),
      },
      ..state.others,
    ],
  }
}

///|
/// Parse a file that this server can use.
fn SetupEnvelope::open(self : SetupEnvelope) -> StoredSetup raise {
  let stored = self.parse()
  // This server has no sign-in yet, so it must not open what needs one.
  guard stored.owner is Recorded({ instance, .. }) &&
    instance.access() is PersonalLaunch else {
    raise Refusal(
      "This instance requires sign-in. This version of Mission Control cannot open it.",
    )
  }
  stored
}

///|
/// Parse the whole file or refuse it, and show it as one Account sees it, by
/// default the owner. Each Account has exactly one profile.
fn SetupEnvelope::parse(
  self : SetupEnvelope,
  viewer? : @app.AccountId,
) -> StoredSetup raise {
  let instance = self.instance.parse()
  let viewer = viewer.unwrap_or(instance.owner())
  let individuals = self.directory.parse()
  for i in instance.invitations() {
    guard i.offer.individual is Some(offered) else { continue }
    guard individuals.iter().find_first(r => r.version.id == offered.id)
      is Some(record) &&
      offered.revision.to_uint64() > 0UL &&
      offered.revision.to_uint64() <= record.version.revision.to_uint64() else {
      raise Refusal("Invalid Individual reference in setup.json.")
    }
  }
  guard self.profiles.length() == instance.accounts().length() else {
    raise Refusal("The Accounts in setup.json disagree.")
  }
  let mut shown = None
  for profile in self.profiles {
    let account = @app.AccountId(profile.account)
    let others = self.profiles.filter(p => p.account != profile.account)
    guard others.length() == self.profiles.length() - 1 else {
      raise Refusal("The Accounts in setup.json disagree.")
    }
    // Each profile is checked, also when nobody looks at it now.
    let stored = profile.parse(self.directory, {
      instance,
      individuals,
      account,
      others: ReadOnlyArray::from_array(others),
    })
    if account == viewer {
      shown = Some(stored)
    }
  }
  guard shown is Some(stored) else {
    raise Refusal("The Accounts in setup.json disagree.")
  }
  stored
}

///|
fn DirectoryFile::parse(
  self : DirectoryFile,
) -> ReadOnlyArray[IndividualRecord] raise {
  let individuals : Array[IndividualRecord] = []
  for i in self.individuals {
    let version = VersionFile::{ id: i.id, revision: i.revision, }.parse()
    guard i.revision > 0UL &&
      i.party.kind is Individual &&
      self.records.iter().any(r => r.party == i.party) &&
      !individuals
      .iter()
      .any(o => o.version.id == version.id || o.party == i.party) else {
      raise Refusal("Invalid Individual reference in setup.json.")
    }
    individuals.push({ version, party: i.party, })
  }
  ReadOnlyArray::from_array(individuals)
}

///|
/// Join the facts of one Account with the directory. Facts that the file states
/// twice, such as a link and its method, must agree.
fn ProfileFile::parse(
  self : ProfileFile,
  directory : DirectoryFile,
  state : InstanceState,
) -> StoredSetup raise {
  guard state.instance.account(state.account) is Some(account) else {
    raise Refusal("The Accounts in setup.json disagree.")
  }
  let person = match account.individual {
    None => None
    Some(confirmed) => {
      guard state.individuals
        .iter()
        .find_first(i => i.version.id == confirmed.id)
        is Some(found) &&
        confirmed.revision.to_uint64() > 0UL &&
        confirmed.revision.to_uint64() <= found.version.revision.to_uint64() else {
        raise Refusal("Invalid Individual reference in setup.json.")
      }
      Some(found.party)
    }
  }
  let identities = ReadOnlyArray::from_array(self.identities)
  let keys = account.methods.map(m => m.key)
  let passwords : Map[@accounts.LocalLogin, @passwords.PasswordVerifier] = Map([])
  for p in self.passwords {
    guard KeyFile::Password(p.login).parse() is Password(login) &&
      keys.contains(Password(login)) &&
      !passwords.contains(login) else {
      raise Refusal("Passwords and methods disagree in setup.json.")
    }
    passwords[login] = @passwords.PasswordVerifier::of_stored(p.verifier)
  }
  guard keys.iter().filter(k => k is Password(_)).count() == passwords.length() else {
    raise Refusal("Passwords and methods disagree in setup.json.")
  }
  guard (
      person is Some(_) ||
      identities.is_empty() ||
      state.instance.access() is Shared(_)
    ) &&
    keys.iter().filter(k => k is GitHub(_)).count() == identities.length() else {
    raise Refusal("GitHub links and methods disagree in setup.json.")
  }
  for identity in identities {
    guard keys.contains(GitHub(@app.GitHubUserId(identity.id))) else {
      raise Refusal("GitHub links and methods disagree in setup.json.")
    }
  }
  let data = @core.parse_setup({
    version: 2,
    account: if person is None && identities.is_empty() {
      None
    } else {
      Some({ person, identities, })
    },
    persona: self.persona,
    current: self.current,
    skipped: ReadOnlyArray::from_array(self.skipped),
    products: ReadOnlyArray::from_array(directory.products),
    records: ReadOnlyArray::from_array(directory.records),
  })
  check_github_history(state.account, data, self.github_history)
  {
    owner: Recorded(state),
    data,
    history: ReadOnlyArray::from_array(self.github_history),
    entries: parse_github_entries(self.github_store, self.github_history),
    passwords,
  }
}

///|
/// The verifier of a login of any Account. A sign-in starts before the server
/// knows the Account.
fn StoredSetup::verifier(
  self : StoredSetup,
  login : @accounts.LocalLogin,
) -> @passwords.PasswordVerifier? raise {
  if self.passwords.get(login) is Some(verifier) {
    return Some(verifier)
  }
  guard self.owner is Recorded({ others, .. }) else { return None }
  for profile in others {
    for p in profile.passwords {
      if p.login == login.to_string() {
        return Some(@passwords.PasswordVerifier::of_stored(p.verifier))
      }
    }
  }
  None
}
