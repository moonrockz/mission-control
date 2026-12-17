///|
/// Invalid input cannot replace a previously saved setup.
pub suberror SetupError {
  InvalidSetup(String)
}

///|
/// Return the recovery text for a rejected change.
pub fn SetupError::message(self : SetupError) -> String {
  let InvalidSetup(text) = self
  text
}

///|
fn setup_name(raw : String) -> String raise SetupError {
  let name = raw.trim().to_owned()
  guard name.length() <= 80 &&
    !name.is_empty() &&
    !name.iter().any(c => c < ' ' || c == '\u007f') else {
    raise InvalidSetup(
      "Enter a name of 1 to 80 characters on one line or skip this step.",
    )
  }
  name
}

///|
// Only names entered in setup have the 80-character limit. Keep the full
// title of a linked document, including when reading a saved link.
fn setup_product(
  product : @app.SetupProduct,
) -> @app.SetupProduct raise SetupError {
  if product.source is None {
    return { ..product, name: setup_name(product.name), }
  }
  guard !product.name.trim().is_empty() &&
    !product.name.iter().any(c => c < ' ' || c == '\u007f') else {
    raise InvalidSetup("Choose a catalog product with a title on one line.")
  }
  product
}

///|
fn party_of(raw : @app.Party) -> @app.Party raise SetupError {
  let identifier = match raw.identifier {
    Some(text) => Some(setup_name(text))
    None => None
  }
  { ..raw, name: setup_name(raw.name), identifier, }
}

///|
fn[T : Eq] add_once(items : ReadOnlyArray[T], value : T) -> ReadOnlyArray[T] {
  if items.contains(value) {
    items
  } else {
    ReadOnlyArray::from_array([..items, value])
  }
}

///|
/// Resolve the current title of each linked document without modifying its source.
pub fn refresh_catalog(
  data : @app.SetupData,
  catalog : ArrayView[@app.SetupProduct],
) -> @app.SetupData {
  fn latest(p : @app.SetupProduct) -> @app.SetupProduct {
    guard catalog.iter().find_first(c => c.same_product(p)) is Some(found) else {
      return p
    }
    // Keep the last readable title if an edit makes the new one unusable.
    setup_product(found) catch {
      InvalidSetup(_) => p
    }
  }
  {
    ..data,
    products: data.products.map(l => { ..l, product: latest(l.product), }),
    records: data.records.map(l => {
      match l.relation {
        Some(Owns(p)) => { ..l, relation: Some(Owns(latest(p))), }
        _ => l
      }
    }),
  }
}

///|
/// Reuse command parsing at the storage boundary. A damaged file must not
/// become the starting point for a write, even if it is syntactically valid.
pub fn parse_setup(data : @app.SetupData) -> @app.SetupData raise SetupError {
  let empty = @app.SetupData::empty()
  if data.account is Some(account) {
    guard data.version == 2 &&
      (match account.person {
        Some(person) =>
          person.kind is Individual &&
          data.records.iter().any(r => r.party == person)
        None => !account.identities.is_empty()
      }) else {
      raise InvalidSetup("Invalid personal entry.")
    }
    let ids : Set[@app.GitHubUserId] = Set([])
    for identity in account.identities {
      let subject = GitHubSubject(identity)
      guard !ids.contains(subject.id) else {
        raise InvalidSetup("Duplicate GitHub identity.")
      }
      ids.insert(subject.id)
    }
  }
  if data.persona is Some(key) {
    ignore(apply_setup(empty, Persona(key)))
  }
  for skip in data.skipped {
    ignore(apply_setup(empty, Skip(skip)))
  }
  for link in data.products {
    guard apply_setup(empty, Product(link)).products[0] == link else {
      raise InvalidSetup("Invalid stored product.")
    }
  }
  for link in data.records {
    if link.relation is Some(Holds(position)) {
      check_leadership(data, link.party, position)
      continue
    }
    let base = { ..empty, products: data.products, }
    let parsed = apply_setup(base, Record(link))
    guard parsed.records.contains(link) &&
      parsed.records
      .iter()
      .all(r => data.records.iter().any(saved => saved.party == r.party)) else {
      raise InvalidSetup("Invalid stored relationship.")
    }
  }
  data
}

///|
/// Use the same parsed component name for the document and the link.
pub fn setup_component(raw : String) -> (String, String) raise SetupError {
  let title = setup_name(raw)
  (title, "/components/" + slug_of(title, "component") + ".md")
}

///|
/// Apply one operation to the latest state. The caller checks repository identity.
pub fn apply_setup(
  data : @app.SetupData,
  action : @app.SetupAction,
) -> @app.SetupData raise SetupError {
  match action {
    Status
    | Register(_)
    | VerifyGitHub
    | PreviewCreation(_)
    | PreviewFactorySetup(_) => data
    ApplyFactorySetup(apply) =>
      {
        ..data,
        skipped: data.skipped.filter(s => {
          !(s.step == "factory" && s.project == Some(apply.target.project))
        }),
      }
    LinkNew(_) | ConfirmExisting(_) | LinkAccount(_) | CreateReviewed(_) =>
      raise InvalidSetup("Review this operation first.")
    Unlink(identity) => {
      guard data.account is Some(account) &&
        account.identities.contains(identity) else {
        raise InvalidSetup("Refresh Account before removing this identity.")
      }
      let identities = account.identities.filter(i => i.id != identity.id)
      {
        ..data,
        account: if account.person is None && identities.is_empty() {
          None
        } else {
          Some({ ..account, identities, })
        },
      }
    }
    ChooseIndividual(choice) => choose_individual(data, choice)
    Directory(edit) => apply_directory(data, edit)
    Persona(key) => {
      guard key
        is ("engineer"
        | "engineering-lead"
        | "architect"
        | "product-owner"
        | "product-director"
        | "team-lead"
        | "engineering-director") else {
        raise InvalidSetup("Choose a listed persona.")
      }
      {
        ..data,
        persona: Some(key),
        skipped: data.skipped.filter(s => s.step != "persona"),
      }
    }
    Skip(skip) => {
      guard skip.step
        is ("profile"
        | "teams"
        | "persona"
        | "repository"
        | "factory"
        | "product"
        | "people"
        | "later"
        | "finished") else {
        raise InvalidSetup("Choose a setup step.")
      }
      { ..data, skipped: add_once(data.skipped, skip), }
    }
    Product(link) => {
      let selected = setup_product(link.product)
      let product = data.products
        .iter()
        .find_first(l => l.product.same_product(selected))
        .map(l => l.product)
        .unwrap_or(selected)
      let component = match link.component {
        None => None
        Some(text) => Some(setup_name(text))
      }
      {
        ..data,
        products: add_once(data.products, { ..link, product, component, }),
        skipped: data.skipped.filter(s => {
          !(s.step == "product" && s.project == link.project)
        }),
      }
    }
    Record(link) => {
      let party = party_of(link.party)
      let mut records = data.records
      let relation = match link.relation {
        None => None
        Some(Holds(_)) =>
          raise InvalidSetup("Review leadership changes in the directory.")
        Some(Owns(product)) => {
          guard data.products
            .iter()
            .find_first(p => p.product.same_product(product))
            is Some(known) else {
            raise InvalidSetup("Save or link the product first.")
          }
          Some(@app.PartyRelation::Owns(known.product))
        }
        Some(MemberOf(raw) | PartOf(raw)) => {
          let group = party_of(raw)
          guard group != party && !(group.kind is Individual) else {
            raise InvalidSetup("Select a different group.")
          }
          if !records.iter().any(r => r.party == group) {
            records = add_once(records, { party: group, relation: None, })
          }
          if link.relation is Some(MemberOf(_)) {
            guard group.kind is Team else {
              raise InvalidSetup("Choose a team for membership.")
            }
            Some(@app.PartyRelation::MemberOf(group))
          } else {
            Some(@app.PartyRelation::PartOf(group))
          }
        }
      }
      if relation is None && records.iter().any(r => r.party == party) {
        return data
      }
      let records = records.filter(r => {
        r.party != party || r.relation is Some(_)
      })
      {
        ..data,
        records: add_once(records, { party, relation, }),
        skipped: data.skipped.filter(s => s.step != "people"),
      }
    }
  }
}

///|
/// A positive canonical GitHub subject with a parsed public login.
priv struct GitHubSubject {
  id : @app.GitHubUserId
  login : GitHubLogin
}

///|
fn GitHubSubject::GitHubSubject(
  identity : @app.GitHubIdentity,
) -> GitHubSubject raise SetupError {
  let id = @app.GitHubUserId(identity.id) catch {
    _ => raise InvalidSetup("Invalid GitHub user ID.")
  }
  let login = GitHubLogin(identity.login) catch {
    _ => raise InvalidSetup("Invalid GitHub login.")
  }
  { id, login, }
}

///|
priv enum GitHubUserFormat {
  CliText
  RestInteger
}

///|
/// Decode only the two public fields. Never include a provider reply in an error.
fn parse_github_user(
  text : String,
  format : GitHubUserFormat,
) -> @app.GitHubIdentity raise SetupError {
  let json = @json.parse(
    text,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    _ => raise InvalidSetup("GitHub did not return a user.")
  }
  guard json is { "id": value, "login": String(login), .. } else {
    raise InvalidSetup("GitHub did not return a user.")
  }
  let id = match (format, value) {
    (CliText, String(id)) | (RestInteger, Number(_, repr=Some(id))) => id
    _ => raise InvalidSetup("Invalid GitHub user ID.")
  }
  let subject = GitHubSubject({ id, login, })
  { id: subject.id.to_string(), login: subject.login.to_string(), }
}

///|
/// The fixed GitHub CLI query returns the subject as a decimal string.
pub fn github_user(text : String) -> @app.GitHubIdentity raise SetupError {
  parse_github_user(text, CliText)
}

///|
/// Read the original REST integer token. The rounded Double can name another user.
pub fn github_rest_user(text : String) -> @app.GitHubIdentity raise SetupError {
  parse_github_user(text, RestInteger)
}

///|
/// The server supplies a fresh provider reply independently of the request.
pub fn link_personal_identity(
  data : @app.SetupData,
  action : @app.SetupAction,
  verified : @app.GitHubIdentity,
) -> @app.SetupData raise SetupError {
  let (expected, person) = match action {
    LinkNew(l) | ConfirmExisting(l) => (l.identity, Some(l.person))
    LinkAccount(identity) => (identity, None)
    _ => raise InvalidSetup("Choose a personal entry.")
  }
  guard GitHubSubject(verified).id == GitHubSubject(expected).id else {
    raise InvalidSetup("The active GitHub account changed. Verify again.")
  }
  let others = match data.account {
    Some(a) => a.identities.filter(i => i.id != verified.id)
    None => []
  }
  let identities = ReadOnlyArray::from_array([..others, verified])
  let skipped = data.skipped.filter(s => s.step != "profile")
  guard person is Some(person) else {
    guard data.person() is None else {
      raise InvalidSetup("Link only to your own Individual.")
    }
    return { ..data, account: Some({ person: None, identities, }), skipped, }
  }
  let person = party_of(person)
  guard person.kind is Individual else {
    raise InvalidSetup("Select your own Individual.")
  }
  let exists = data.records.iter().any(r => r.party == person)
  guard (action is ConfirmExisting(_)) == exists else {
    raise InvalidSetup(
      "The directory changed. Review the existing Individual or add a distinct identifier.",
    )
  }
  if data.account is Some(a) {
    guard a.person is None || a.person == Some(person) else {
      raise InvalidSetup("Link only to your own Individual.")
    }
  }
  let updated = apply_setup(data, Record({ party: person, relation: None, }))
  { ..updated, account: Some({ person: Some(person), identities, }), skipped, }
}

///|
/// The user confirmed this record. No directory record and no link changes.
fn choose_individual(
  data : @app.SetupData,
  choice : @app.IndividualChoice,
) -> @app.SetupData raise SetupError {
  guard data.person() == choice.before else {
    raise InvalidSetup("Your Individual changed. Reopen Account and review it.")
  }
  guard choice.person.kind is Individual && data.has_party(choice.person) else {
    raise InvalidSetup("Choose an Individual from the directory.")
  }
  let identities = match data.account {
    Some(account) => account.identities
    None => []
  }
  {
    ..data,
    account: Some({ person: Some(choice.person), identities, }),
    skipped: data.skipped.filter(s => s.step != "profile"),
  }
}

///|
fn check_leadership(
  data : @app.SetupData,
  person : @app.Party,
  position : @app.Leadership,
) -> Unit raise SetupError {
  guard person.kind is Individual &&
    party_of(person) == person &&
    !(position.group.kind is Individual) &&
    data.has_party(position.group) else {
    raise InvalidSetup(
      "Choose an Individual and an existing group for the role.",
    )
  }
}

///|
/// A catalog refresh can change a title while the ownership link stays the same.
fn same_link(a : @app.PartyLink, b : @app.PartyLink) -> Bool {
  if a.party != b.party {
    return false
  }
  match (a.relation, b.relation) {
    (Some(Owns(x)), Some(Owns(y))) => x.same_product(y)
    _ => a.relation == b.relation
  }
}

///|
fn same_directory(
  a : ReadOnlyArray[@app.PartyLink],
  b : ReadOnlyArray[@app.PartyLink],
) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i, link in a {
    if !same_link(link, b[i]) {
      return false
    }
  }
  true
}

///|
/// Whether the relationships of a party are equal in two versions of the
/// directory. A new title of a linked document is not a change of the party.
pub fn same_party_links(
  a : @app.SetupData,
  b : @app.SetupData,
  party : @app.Party,
) -> Bool {
  same_directory(
    a.records.filter(r => r.touches(party)),
    b.records.filter(r => r.touches(party)),
  )
}

///|
fn apply_directory(
  data : @app.SetupData,
  edit : @app.DirectoryEdit,
) -> @app.SetupData raise SetupError {
  guard same_directory(data.records, edit.before) else {
    raise InvalidSetup(
      "The directory changed. Reopen it and review your changes.",
    )
  }
  let party = party_of(edit.party)
  let mut next = apply_setup(data, Record({ party, relation: None, }))
  for link in edit.remove {
    guard next.records.iter().any(r => same_link(r, link)) &&
      link.relation is Some(_) &&
      link.touches(party) else {
      raise InvalidSetup("Review the relationship to remove.")
    }
    next = { ..next, records: next.records.filter(r => !same_link(r, link)), }
    next = apply_setup(next, Record({ party: link.party, relation: None, }))
  }
  for link in edit.add {
    guard link.touches(party) && next.has_party(link.party) else {
      raise InvalidSetup("Select an existing record.")
    }
    match link.relation {
      Some(Holds(position)) => {
        check_leadership(next, link.party, position)
        let records = next.records.filter(r => {
          r.party != link.party || r.relation is Some(_)
        })
        next = { ..next, records: add_once(records, link), }
        continue
      }
      Some(MemberOf(team)) => {
        guard link.party.kind is Individual &&
          next.has_party(team) &&
          team.kind is Team else {
          raise InvalidSetup("Create the team before adding members.")
        }
        ()
      }
      Some(PartOf(group)) => {
        guard next.has_party(group) else {
          raise InvalidSetup("Create the group first.")
        }
        ()
      }
      Some(Owns(_)) => ()
      None => raise InvalidSetup("Choose a relationship.")
    }
    next = apply_setup(next, Record(link))
  }
  {
    ..next,
    skipped: next.skipped.filter(s => {
      !(s.step == "teams" && next.person() == Some(party))
    }),
  }
}
