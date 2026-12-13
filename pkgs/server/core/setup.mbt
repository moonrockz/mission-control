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
    catalog.iter().find_first(c => c.same_product(p)).unwrap_or(p)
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
/// Apply one operation to the latest state. The caller checks repository identity.
pub fn apply_setup(
  data : @app.SetupData,
  action : @app.SetupAction,
) -> @app.SetupData raise SetupError {
  match action {
    Status | Register(_) => data
    Persona(key) => {
      guard key
        is ("engineer"
        | "engineering-lead"
        | "architect"
        | "product-owner"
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
        is ("persona" | "repository" | "product" | "people" | "later") else {
        raise InvalidSetup("Choose a setup step.")
      }
      { ..data, skipped: add_once(data.skipped, skip), }
    }
    Product(link) => {
      let name = setup_name(link.product.name)
      let product = data.products
        .iter()
        .find_first(l => l.product.same_product(link.product))
        .map(l => l.product)
        .unwrap_or({ ..link.product, name, })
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
