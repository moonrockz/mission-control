///|
/// The built-in Knowledge article, also available before opening a project.
pub let perspective_guide : String = "A perspective is a part of Mission Control that groups the information and actions needed for a particular kind of work. Home helps you choose what to do next. People shows who belongs to a team and who owns a product. An organizational role records a position in a group. A workflow role describes participation in a stage or step. A RACI assignment states a responsibility for a decision. Knowledge helps you find and understand project documents. A persona is the role whose priorities order information and suggest actions within a perspective. An Engineer and a Product owner can use the same Home perspective and see different priorities. A persona grants no permissions."

///|
/// Account and directory vocabulary for the built-in Knowledge article.
pub let account_guide : String = "An Account records your access to one instance. An Individual is a person in Config DB. Adding a colleague creates only that directory record. A verified external identity records the provider and the stable user ID verified at link time. Both are optional, and you confirm your own Individual separately. A Principal is the actor whose permissions the system evaluates. Your default persona orders Today. Display profiles, membership and ownership grant no permissions."

///|
/// An instance record kind. A group can exist without a parent.
#derive(Eq, Debug, Hash)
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
#derive(Eq, Debug, ToJson, FromJson, Hash)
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
fn SetupProduct::masked_token(self : SetupProduct) -> String? {
  if self.source is Some({ bundle: "", document, .. }) &&
    document.length() == 64 {
    Some(document)
  } else {
    None
  }
}

///|
/// Distinguish equal titles and document names across checkouts.
pub fn SetupProduct::label(self : SetupProduct) -> String {
  if self.masked_token() is Some(document) {
    return "Unavailable source · " + document[:8].to_owned()
  }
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
#derive(Eq, Debug, ToJson, FromJson, Hash)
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
/// Leadership positions that can be recorded independently of a persona.
#derive(Eq, Debug)
pub(all) enum LeadershipRole {
  DirectorOfEngineering
  DirectorOfProduct
  TeamLead
  EngineeringLead
}

///|
/// The four positions available for each group.
pub fn LeadershipRole::all() -> ReadOnlyArray[LeadershipRole] {
  [DirectorOfEngineering, DirectorOfProduct, TeamLead, EngineeringLead]
}

///|
/// The title shown in the directory and in setup.
pub fn LeadershipRole::label(self : LeadershipRole) -> String {
  match self {
    DirectorOfEngineering => "Director of Engineering"
    DirectorOfProduct => "Director of Product"
    TeamLead => "Team Lead"
    EngineeringLead => "Engineering Lead"
  }
}

///|
fn LeadershipRole::key(self : LeadershipRole) -> String {
  match self {
    DirectorOfEngineering => "DirectorOfEngineering"
    DirectorOfProduct => "DirectorOfProduct"
    TeamLead => "TeamLead"
    EngineeringLead => "EngineeringLead"
  }
}

///|
pub impl ToJson for LeadershipRole with fn to_json(self) {
  Json::string(self.key())
}

///|
pub impl @json.FromJson for LeadershipRole with fn from_json(json, path) {
  case_of_name(json, path, LeadershipRole::all()[:], LeadershipRole::key)
}

///|
/// The scope is a full directory reference, including its optional identifier.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Leadership {
  role : LeadershipRole
  group : Party
}

///|
/// An explicit relationship. Ownership is always opt-in.
#derive(Eq, Debug)
pub(all) enum PartyRelation {
  Owns(SetupProduct)
  MemberOf(Party)
  PartOf(Party)
  Holds(Leadership)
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
/// A public GitHub subject. The server obtains this from the authenticated user endpoint.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct GitHubIdentity {
  id : String
  login : String
}

///|
/// A reviewed association. An input identity is only an expectation.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct IdentityLink {
  person : Party
  identity : GitHubIdentity
}

///|
/// The directory entry and the links of one Account. The entry survives the
/// removal of the last link. An Account without a directory entry has no
/// `person`.
#derive(Eq, Debug, ToJson)
pub(all) struct PersonalAccount {
  person : Party?
  identities : ReadOnlyArray[GitHubIdentity]
}

///|
pub impl @json.FromJson for PersonalAccount with fn from_json(json, path) {
  {
    person: optional_field(json, path, "person"),
    identities: ReadOnlyArray::from_array(
      required_field(json, path, "identities"),
    ),
  }
}

///|
/// The changes reviewed against the original directory snapshot.
#derive(Eq, Debug, ToJson)
pub(all) struct DirectoryEdit {
  before : ReadOnlyArray[PartyLink]
  party : Party
  add : ReadOnlyArray[PartyLink]
  remove : ReadOnlyArray[PartyLink]
}

///|
pub impl @json.FromJson for DirectoryEdit with fn from_json(json, path) {
  {
    party: required_field(json, path, "party"),
    before: ReadOnlyArray::from_array(required_field(json, path, "before")),
    add: ReadOnlyArray::from_array(required_field(json, path, "add")),
    remove: ReadOnlyArray::from_array(required_field(json, path, "remove")),
  }
}

///|
/// A Studio product with an optional first component for this checkout.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct SetupCreation {
  draft : CreateProductDraft
  component : String?
}

///|
/// A second Studio document, relative to the reviewed bundle.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ComponentDocument {
  path : String
  markdown : String
}

///|
/// The files returned by Studio and the link to review before creation.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ReviewedCreation {
  catalog : AssociationCatalog
  target : WorkspaceRef
  draft : CreateProductDraft
  preview : ProductDraftPreview
  index_text : String?
  component : String?
  document : ComponentDocument?
}

///|
/// The directory record that the user confirmed as their own. `before` is the
/// Individual of the Account that the review showed.
#derive(Eq, Debug, ToJson)
pub(all) struct IndividualChoice {
  person : Party
  before : Party?
}

///|
pub impl @json.FromJson for IndividualChoice with fn from_json(json, path) {
  {
    person: required_field(json, path, "person"),
    before: optional_field(json, path, "before"),
  }
}

///|
/// One explicit update or a read of the latest state.
#derive(Eq, Debug)
pub(all) enum SetupAction {
  Status
  VerifyGitHub
  LinkNew(IdentityLink)
  ConfirmExisting(IdentityLink)
  /// A link of an Account that has no Individual.
  LinkAccount(GitHubIdentity)
  Unlink(GitHubIdentity)
  /// Select or change the Individual of the Account. The links stay.
  ChooseIndividual(IndividualChoice)
  Directory(DirectoryEdit)
  PreviewCreation(SetupCreation)
  CreateReviewed(ReviewedCreation)
  CreateFiles(ReviewedCreation)
  ConfirmLinks(AssociationReview)
  PreviewFactorySetup(RepoFactorySelection)
  ApplyFactorySetup(RepoFactoryApply)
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
  account : PersonalAccount?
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
    version: 2,
    account: None,
    persona: None,
    current: None,
    skipped: [],
    products: [],
    records: [],
  }
}

///|
/// The own Individual of the Account, if it has one.
pub fn SetupData::person(self : SetupData) -> Party? {
  self.account.bind(a => a.person)
}

///|
/// Details from a workspace document for inspection only.
#derive(Eq, Debug, ToJson)
pub(all) struct ProductOverview {
  source : CatalogSource
  description : String
  owner : String?
  components : ReadOnlyArray[String]
  github_repositories : ReadOnlyArray[WireRepositorySlug]
}

///|
pub impl @json.FromJson for ProductOverview with fn from_json(json, path) {
  {
    source: required_field(json, path, "source"),
    description: required_field(json, path, "description"),
    owner: optional_field(json, path, "owner"),
    github_repositories: ReadOnlyArray::from_array(
      optional_field(json, path, "github_repositories").unwrap_or([]),
    ),
    components: ReadOnlyArray::from_array(
      required_field(json, path, "components"),
    ),
  }
}

///|
/// Look up the live Studio details without duplicating them in instance data.
pub fn SetupReport::overview(
  self : SetupReport,
  product : SetupProduct,
) -> ProductOverview? {
  self.overviews.iter().find_first(o => Some(o.source) == product.source)
}

///|
/// The current repository and its catalog are read from the server.
#derive(Eq, Debug, ToJson)
pub(all) struct SetupReport {
  associations : AssociationCatalog
  first_use : Bool
  verified : GitHubIdentity?
  creation : ReviewedCreation?
  discovery : String
  workspace : Workspace?
  data : SetupData
  project : Project?
  overviews : ReadOnlyArray[ProductOverview]
  catalog : ReadOnlyArray[SetupProduct]
  repo_setup : RepoFactoryStatus?
  factory_preview : RepoFactoryPreview?
  notice : String?
}

///|
pub impl @json.FromJson for SetupData with fn from_json(json, path) {
  {
    version: required_field(json, path, "version"),
    account: optional_field(json, path, "account"),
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
    associations: optional_field(json, path, "associations").unwrap_or(
      AssociationCatalog::empty(),
    ),
    overviews: ReadOnlyArray::from_array(
      optional_field(json, path, "overviews").unwrap_or([]),
    ),
    first_use: optional_field(json, path, "first_use").unwrap_or(false),
    verified: optional_field(json, path, "verified"),
    creation: optional_field(json, path, "creation"),
    discovery: required_field(json, path, "discovery"),
    workspace: optional_field(json, path, "workspace"),
    data: required_field(json, path, "data"),
    project: optional_field(json, path, "project"),
    catalog: ReadOnlyArray::from_array(required_field(json, path, "catalog")),
    repo_setup: optional_field(json, path, "repo_setup"),
    factory_preview: optional_field(json, path, "factory_preview"),
    notice: optional_field(json, path, "notice"),
  }
}

///|
/// The saved product links in the selected repository.
pub fn SetupReport::links(self : SetupReport) -> ReadOnlyArray[ProductLink] {
  guard self.project is Some(project) else { return [] }
  self.data.products.filter(link => link.project == Some(project.id))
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
    Some(Holds(position)) =>
      " holds " +
      position.role.label() +
      " in " +
      position.group.label() +
      " (" +
      position.group.kind.label() +
      ")"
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
    Holds(value) => union_variant("Holds", ToJson::to_json(value))
    PartOf(value) => union_variant("PartOf", ToJson::to_json(value))
  }
}

///|
pub impl @json.FromJson for PartyRelation with fn from_json(json, path) {
  let (key, value) = expect_union_object(json, path)
  match key {
    "Owns" => Owns(@json.from_json(value, path~))
    "MemberOf" => MemberOf(@json.from_json(value, path~))
    "Holds" => Holds(@json.from_json(value, path~))
    "PartOf" => PartOf(@json.from_json(value, path~))
    _ => raise path.error("Unknown PartyRelation")
  }
}

///|
pub impl ToJson for SetupAction with fn to_json(self) {
  match self {
    Status => Json::string("Status")
    VerifyGitHub => Json::string("VerifyGitHub")
    LinkNew(value) => union_variant("LinkNew", ToJson::to_json(value))
    ConfirmExisting(value) =>
      union_variant("ConfirmExisting", ToJson::to_json(value))
    LinkAccount(value) => union_variant("LinkAccount", ToJson::to_json(value))
    Unlink(value) => union_variant("Unlink", ToJson::to_json(value))
    ChooseIndividual(value) =>
      union_variant("ChooseIndividual", ToJson::to_json(value))
    Directory(value) => union_variant("Directory", ToJson::to_json(value))
    PreviewCreation(value) =>
      union_variant("PreviewCreation", ToJson::to_json(value))
    CreateReviewed(value) =>
      union_variant("CreateReviewed", ToJson::to_json(value))
    CreateFiles(value) => union_variant("CreateFiles", ToJson::to_json(value))
    ConfirmLinks(value) => union_variant("ConfirmLinks", ToJson::to_json(value))
    PreviewFactorySetup(value) =>
      union_variant("PreviewFactorySetup", ToJson::to_json(value))
    ApplyFactorySetup(value) =>
      union_variant("ApplyFactorySetup", ToJson::to_json(value))
    Persona(value) => union_variant("Persona", ToJson::to_json(value))
    Register(value) => union_variant("Register", ToJson::to_json(value))
    Skip(value) => union_variant("Skip", ToJson::to_json(value))
    Product(value) => union_variant("Product", ToJson::to_json(value))
    Record(value) => union_variant("Record", ToJson::to_json(value))
  }
}

///|
pub impl @json.FromJson for SetupAction with fn from_json(json, path) {
  if json is String("VerifyGitHub") {
    return VerifyGitHub
  }
  if json is String("Status") {
    return Status
  }
  let (key, value) = expect_union_object(json, path)
  match key {
    "LinkNew" => LinkNew(@json.from_json(value, path~))
    "ConfirmExisting" => ConfirmExisting(@json.from_json(value, path~))
    "LinkAccount" => LinkAccount(@json.from_json(value, path~))
    "Unlink" => Unlink(@json.from_json(value, path~))
    "ChooseIndividual" => ChooseIndividual(@json.from_json(value, path~))
    "Directory" => Directory(@json.from_json(value, path~))
    "PreviewCreation" => PreviewCreation(@json.from_json(value, path~))
    "CreateReviewed" => CreateReviewed(@json.from_json(value, path~))
    "CreateFiles" => CreateFiles(@json.from_json(value, path~))
    "ConfirmLinks" => ConfirmLinks(@json.from_json(value, path~))
    "PreviewFactorySetup" => PreviewFactorySetup(@json.from_json(value, path~))
    "ApplyFactorySetup" => ApplyFactorySetup(@json.from_json(value, path~))
    "Persona" => Persona(@json.from_json(value, path~))
    "Register" => Register(@json.from_json(value, path~))
    "Skip" => Skip(@json.from_json(value, path~))
    "Product" => Product(@json.from_json(value, path~))
    "Record" => Record(@json.from_json(value, path~))
    _ => raise path.error("Unknown SetupAction")
  }
}

///|
/// Parties have keys independent of their relationships.
pub fn SetupData::has_party(self : SetupData, party : Party) -> Bool {
  self.records.iter().any(r => r.party == party)
}

///|
/// Enumerate each directory entry once.
pub fn SetupData::parties(self : SetupData) -> Array[Party] {
  let result : Array[Party] = []
  for link in self.records {
    if !result.contains(link.party) {
      result.push(link.party)
    }
  }
  result
}

///|
/// Membership can be edited from either end.
pub fn PartyLink::touches(self : PartyLink, party : Party) -> Bool {
  self.party == party || self.relation == Some(MemberOf(party))
}

///|
/// A Studio draft shared by the two setup clients.
pub fn setup_product_draft(
  title : String,
  description : String?,
  bundle : String,
  document : String,
  version : String?,
) -> CreateProductDraft {
  {
    kind: Product,
    bundle_dir: bundle,
    document_path: document,
    bootstrap_bundle: true,
    title,
    description,
    version,
    component_kind: None,
    versioning_strategy: None,
    lifecycle: None,
    owner: None,
    suite: None,
    member_products: [],
    parent_product: None,
    repositories: [],
    tags: [],
    charter: None,
    requirements: [],
    connections: [],
    depends_on: [],
    attributes: [],
  }
}

///|
/// Selectable edges point from the member to the team, regardless of editor.
pub fn SetupData::relationships(
  self : SetupData,
  party : Party,
  memberships_only~ : Bool = false,
) -> Array[PartyLink] {
  let options : Array[PartyLink] = []
  let parties = self.parties()
  for other in parties {
    if other == party {
      continue
    }
    if party.kind is Individual && other.kind is Team {
      options.push({ party, relation: Some(MemberOf(other)), })
    } else if party.kind is Team && other.kind is Individual {
      options.push({ party: other, relation: Some(MemberOf(party)), })
    } else if !memberships_only && !(other.kind is Individual) {
      options.push({ party, relation: Some(PartOf(other)), })
    }
  }
  if !memberships_only {
    for product in self.linked_products() {
      options.push({ party, relation: Some(Owns(product)), })
    }
    // Append new choices to preserve existing menu numbers in the terminal.
    if party.kind is Individual {
      for group in parties {
        guard !(group.kind is Individual) else { continue }
        for role in LeadershipRole::all() {
          options.push({ party, relation: Some(Holds({ role, group, })), })
        }
      }
    }
  }
  options
}

///|
/// Compute the exact changes that both clients display before saving.
pub fn SetupData::review_directory(
  self : SetupData,
  party : Party,
  toggled : ReadOnlyArray[PartyLink],
) -> DirectoryEdit {
  {
    before: self.records,
    party,
    add: toggled.filter(l => !self.records.contains(l)),
    remove: toggled.filter(l => self.records.contains(l)),
  }
}
