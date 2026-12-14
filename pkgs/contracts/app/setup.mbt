///|
/// The built-in Knowledge article, also available before opening a project.
pub let perspective_guide : String = "A perspective is a part of Mission Control that groups the information and actions needed for a particular kind of work. Home helps you choose what to do next. Knowledge helps you find and understand project documents. A persona is the role whose priorities order information and suggest actions within a perspective. An Engineer and a Product owner can use the same Home perspective and see different priorities. A persona grants no permissions."

///|
/// An instance record kind. A group can exist without a parent.
#derive(Eq, Debug)
pub(all) enum PartyKind {
  Team
  Individual
  Department
  LineOfBusiness
  Organization
  Company
  Foundation
}

///|
/// The record types in setup order.
pub fn PartyKind::all() -> ReadOnlyArray[PartyKind] {
  [
    Team,
    Individual,
    Department,
    LineOfBusiness,
    Organization,
    Company,
    Foundation,
  ]
}

///|
/// The label shown in both clients.
pub fn PartyKind::label(self : PartyKind) -> String {
  if self is LineOfBusiness {
    "Line of Business (LOB)"
  } else {
    self.key()
  }
}

///|
fn PartyKind::key(self : PartyKind) -> String {
  match self {
    Team => "Team"
    Individual => "Individual"
    Department => "Department"
    LineOfBusiness => "LineOfBusiness"
    Organization => "Organization"
    Company => "Company"
    Foundation => "Foundation"
  }
}

///|
pub impl ToJson for PartyKind with fn to_json(self) {
  Json::string(self.key())
}

///|
pub impl @json.FromJson for PartyKind with fn from_json(json, path) {
  case_of_name(json, path, PartyKind::all()[:], PartyKind::key)
}

///|
/// A reference to an existing OKF document, independent of display title.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct CatalogSource {
  target : WorkspaceRef
  bundle : String
  document : String
}

///|
/// An instance product or a reference to a workspace product.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct SetupProduct {
  name : String
  source : CatalogSource?
}

///|
/// The title of an OKF product can change without moving its document.
pub fn SetupProduct::same_product(
  self : SetupProduct,
  other : SetupProduct,
) -> Bool {
  match (self.source, other.source) {
    (Some(a), Some(b)) => a == b
    (None, None) => self.name == other.name
    _ => false
  }
}

///|
/// Distinguish equal titles and document names across checkouts.
pub fn SetupProduct::label(self : SetupProduct) -> String {
  self.name +
  self.source
  .map(s => {
    " · " +
    s.target.project.short_id() +
    "/" +
    s.target.workspace.short_id() +
    " · " +
    s.bundle +
    s.document
  })
  .unwrap_or("")
}

///|
/// One ownership choice for each product, even across multiple components.
pub fn SetupData::linked_products(self : SetupData) -> Array[SetupProduct] {
  let products : Array[SetupProduct] = []
  for link in self.products {
    if !products.iter().any(p => p.same_product(link.product)) {
      products.push(link.product)
    }
  }
  products
}

///|
/// An optional component and repository for a product.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ProductLink {
  product : SetupProduct
  component : String?
  project : ProjectId?
}

///|
/// A reusable party. The identifier distinguishes people with the same name.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Party {
  kind : PartyKind
  name : String
  identifier : String?
}

///|
/// A label that identifies the selected record.
pub fn Party::label(self : Party) -> String {
  self.name + self.identifier.map(id => " (" + id + ")").unwrap_or("")
}

///|
/// An explicit relationship. Ownership is always opt-in.
#derive(Eq, Debug)
pub(all) enum PartyRelation {
  Owns(SetupProduct)
  MemberOf(Party)
  PartOf(Party)
}

///|
/// A record can be saved on its own.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct PartyLink {
  party : Party
  relation : PartyRelation?
}

///|
/// A step deferred for a specific project, or for personal setup.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct SetupSkip {
  project : ProjectId?
  step : String
}

///|
/// One explicit update or a read of the latest state.
#derive(Eq, Debug)
pub(all) enum SetupAction {
  Status
  Persona(String)
  Register(String)
  Skip(SetupSkip)
  Product(ProductLink)
  Record(PartyLink)
}

///|
/// The project context belongs to the request, independent of the last save.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct SetupRequest {
  workspace : WorkspaceId?
  project : ProjectId?
  action : SetupAction
}

///|
/// Personal choices and instance records. No derived workspace data is stored.
#derive(Eq, Debug, ToJson)
pub(all) struct SetupData {
  version : Int32
  persona : String?
  current : ProjectId?
  skipped : ReadOnlyArray[SetupSkip]
  products : ReadOnlyArray[ProductLink]
  records : ReadOnlyArray[PartyLink]
}

///|
/// An instance with no personal preferences or records.
pub fn SetupData::empty() -> SetupData {
  {
    version: 1,
    persona: None,
    current: None,
    skipped: [],
    products: [],
    records: [],
  }
}

///|
/// The current repository and its catalog are read from the server.
#derive(Eq, Debug, ToJson)
pub(all) struct SetupReport {
  discovery : String
  workspace : Workspace?
  data : SetupData
  project : Project?
  catalog : ReadOnlyArray[SetupProduct]
  notice : String?
}

///|
pub impl @json.FromJson for SetupData with fn from_json(json, path) {
  {
    version: required_field(json, path, "version"),
    persona: optional_field(json, path, "persona"),
    current: optional_field(json, path, "current"),
    skipped: ReadOnlyArray::from_array(required_field(json, path, "skipped")),
    products: ReadOnlyArray::from_array(required_field(json, path, "products")),
    records: ReadOnlyArray::from_array(required_field(json, path, "records")),
  }
}

///|
pub impl @json.FromJson for SetupReport with fn from_json(json, path) {
  {
    discovery: required_field(json, path, "discovery"),
    workspace: optional_field(json, path, "workspace"),
    data: required_field(json, path, "data"),
    project: optional_field(json, path, "project"),
    catalog: ReadOnlyArray::from_array(required_field(json, path, "catalog")),
    notice: optional_field(json, path, "notice"),
  }
}

///|
/// The saved product links in the selected repository.
pub fn SetupReport::links(self : SetupReport) -> ReadOnlyArray[ProductLink] {
  self.data.products.filter(link => link.project == self.project.map(p => p.id))
}

///|
/// Products available for an explicit link, including unlinked instance products.
pub fn SetupReport::choices(self : SetupReport) -> Array[SetupProduct] {
  let result = self.catalog.iter().to_array()
  for link in self.data.products {
    if !result.iter().any(p => p.same_product(link.product)) {
      result.push(link.product)
    }
  }
  result
}

///|
/// A human-readable relationship for the review and status views.
pub fn PartyLink::summary(self : PartyLink) -> String {
  self.party.label() +
  (match self.relation {
    None => " · " + self.party.kind.label()
    Some(Owns(product)) => " owns " + product.label()
    Some(MemberOf(team)) => " belongs to " + team.label()
    Some(PartOf(group)) => " is part of " + group.label()
  })
}

///|
/// The shared instance setup command.
pub let guided_setup : @proton_contract.Command[SetupRequest, SetupReport] = @proton_contract.command(
  "guided_setup",
)

///|
pub impl ToJson for PartyRelation with fn to_json(self) {
  match self {
    Owns(value) => union_variant("Owns", ToJson::to_json(value))
    MemberOf(value) => union_variant("MemberOf", ToJson::to_json(value))
    PartOf(value) => union_variant("PartOf", ToJson::to_json(value))
  }
}

///|
pub impl @json.FromJson for PartyRelation with fn from_json(json, path) {
  let (key, value) = expect_union_object(json, path)
  match key {
    "Owns" => Owns(@json.from_json(value, path~))
    "MemberOf" => MemberOf(@json.from_json(value, path~))
    "PartOf" => PartOf(@json.from_json(value, path~))
    _ => raise path.error("Unknown PartyRelation")
  }
}

///|
pub impl ToJson for SetupAction with fn to_json(self) {
  match self {
    Status => Json::string("Status")
    Persona(value) => union_variant("Persona", ToJson::to_json(value))
    Register(value) => union_variant("Register", ToJson::to_json(value))
    Skip(value) => union_variant("Skip", ToJson::to_json(value))
    Product(value) => union_variant("Product", ToJson::to_json(value))
    Record(value) => union_variant("Record", ToJson::to_json(value))
  }
}

///|
pub impl @json.FromJson for SetupAction with fn from_json(json, path) {
  if json is String("Status") {
    return Status
  }
  let (key, value) = expect_union_object(json, path)
  match key {
    "Persona" => Persona(@json.from_json(value, path~))
    "Register" => Register(@json.from_json(value, path~))
    "Skip" => Skip(@json.from_json(value, path~))
    "Product" => Product(@json.from_json(value, path~))
    "Record" => Record(@json.from_json(value, path~))
    _ => raise path.error("Unknown SetupAction")
  }
}
