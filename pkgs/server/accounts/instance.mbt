// The private records of one instance: its Accounts, their sign-in methods and
// its invitations (design ACC-1, JOIN-1 and AUTH-1).
//
// One map gives each method key its one current binding. A login or a GitHub
// subject therefore cannot belong to two Accounts. Each change of a key
// advances its generation, and the record stays after the key is removed. An
// older review, approval or session then never agrees with a later state, even
// when the visible facts are the same again.
//
// Each transition returns a new value. The caller holds the setup writer lock
// from the read of the latest records through their replacement.

///|
/// The key of a sign-in method. The provider and its exact subject identify a
/// person. A display login, a name or an email address never does.
#derive(Eq, Hash, Debug)
pub(all) enum MethodKey {
  /// A login of this instance with a password.
  Password(LocalLogin)
  /// The numeric github.com subject.
  GitHub(@app.GitHubUserId)
}

///|
/// The methods that an instance permits for explicit sign-in. At least one is
/// always permitted.
#derive(Eq, Debug)
pub(all) enum PermittedMethods {
  PasswordOnly
  GitHubOnly
  PasswordOrGitHub
}

///|
fn PermittedMethods::permits(self : PermittedMethods, key : MethodKey) -> Bool {
  match (self, key) {
    (PasswordOrGitHub, _)
    | (PasswordOnly, Password(_))
    | (GitHubOnly, GitHub(_)) => true
    _ => false
  }
}

///|
/// Who can use an instance and what they must prove.
#derive(Eq, Debug)
pub(all) enum InstanceAccess {
  /// One owner. A trusted launch on the computer of the owner is sufficient.
  PersonalLaunch
  /// One owner, who must sign in.
  PersonalSignIn(PermittedMethods)
  /// Several users. Each user must sign in.
  Shared(PermittedMethods)
}

///|
fn InstanceAccess::permits(self : InstanceAccess, key : MethodKey) -> Bool {
  match self {
    PersonalLaunch => true
    PersonalSignIn(methods) | Shared(methods) => methods.permits(key)
  }
}

///|
/// The position of one method key in its changes. It only increases.
#derive(Eq, Debug)
struct MethodGeneration {
  value : UInt64
}

///|
/// Wrap the position that a store kept.
pub fn MethodGeneration::MethodGeneration(value : UInt64) -> MethodGeneration {
  { value, }
}

///|
/// The position for a store.
pub fn MethodGeneration::to_uint64(self : MethodGeneration) -> UInt64 {
  self.value
}

///|
/// The position of the instance in its access policy changes.
#derive(Eq, Debug)
struct PolicyRevision {
  value : UInt64
}

///|
/// Wrap the position that a store kept.
pub fn PolicyRevision::PolicyRevision(value : UInt64) -> PolicyRevision {
  { value, }
}

///|
/// The position for a store.
pub fn PolicyRevision::to_uint64(self : PolicyRevision) -> UInt64 {
  self.value
}

///|
/// The position of a directory record in its changes. The directory gives it.
#derive(Eq, Debug)
struct IndividualRevision {
  value : UInt64
}

///|
/// Wrap the position that the directory recorded.
pub fn IndividualRevision::IndividualRevision(
  value : UInt64,
) -> IndividualRevision {
  { value, }
}

///|
/// The position for a store.
pub fn IndividualRevision::to_uint64(self : IndividualRevision) -> UInt64 {
  self.value
}

///|
/// An exact version of a directory record.
#derive(Eq, Debug)
pub(all) struct IndividualVersion {
  id : IndividualId
  revision : IndividualRevision
}

///|
/// `Removed` keeps the generation of a key that no Account has now.
#derive(Eq, Debug)
pub(all) enum MethodBinding {
  Removed
  LinkOnly(@app.AccountId)
  SignIn(@app.AccountId)
}

///|
#derive(Eq, Debug)
priv struct MethodRecord {
  generation : MethodGeneration
  binding : MethodBinding
}

///|
/// One method of an Account, as its user sees it.
#derive(Eq, Debug)
pub struct AccountMethod {
  key : MethodKey
  /// False for a link that the user did not confirm for sign-in.
  sign_in : Bool
  generation : MethodGeneration
}

///|
/// One Account with its own methods. It gives no facts of another Account.
#derive(Eq, Debug)
pub struct Account {
  id : @app.AccountId
  /// The directory record and the version that the user confirmed.
  individual : IndividualVersion?
  methods : ReadOnlyArray[AccountMethod]
}

///|
/// The life of an invitation. Only `Offered` can change.
#derive(Eq, Debug)
pub(all) enum InvitationState {
  Offered
  Withdrawn
  Expired
  Accepted(@app.AccountId)
}

///|
/// The terms of an offer to join this instance.
#derive(Eq, Debug)
pub(all) struct InvitationOffer {
  /// The digest of the private value that the recipient presents.
  digest : InvitationDigest
  /// The only method that can accept the offer.
  key : MethodKey
  /// The directory record that the recipient claims, if any.
  individual : IndividualVersion?
  /// The first moment at which the offer is closed.
  expires : @app.UnixMillis
}

///|
/// An offer that this instance issued.
#derive(Eq, Debug)
pub(all) struct Invitation {
  id : InvitationId
  issuer : @app.AccountId
  offer : InvitationOffer
  /// The generation of the offered method at the issue.
  generation : MethodGeneration
  state : InvitationState
}

///|
/// What an administrator of a shared instance can manage. Each right is
/// separate, and no right includes the Account of another user.
#derive(Eq, Debug)
pub(all) enum AdminRight {
  ManageInvitations
  ManageRegistration
}

///|
/// A right that one Account has.
#derive(Eq, Debug)
pub(all) struct AdminGrant {
  account : @app.AccountId
  right : AdminRight
}

///|
/// The account records of one instance. It always has an owner, and each
/// Account always has a permitted way in. The method and the Individual of an
/// `Offered` invitation belong to no Account and to no other such invitation.
#derive(Eq, Debug)
struct Instance {
  id : InstanceId
  owner : @app.AccountId
  access : InstanceAccess
  policy : PolicyRevision
  accounts : Map[@app.AccountId, IndividualVersion?]
  methods : Map[MethodKey, MethodRecord]
  invitations : Map[InvitationId, Invitation]
  /// Empty on a personal instance, where the owner needs no grant.
  grants : ReadOnlyArray[AdminGrant]
  registration : Registration
  registration_revision : RegistrationRevision
  history : ReadOnlyArray[InstanceEvent]
}

///|
/// Why a change was refused. The text of a client never includes the facts of
/// another Account.
#derive(Eq, Debug)
pub(all) suberror ChangeError {
  /// The records changed after the review. Review the current facts again.
  StaleReview
  /// The instance does not have this Account.
  UnknownAccount
  /// The method belongs to an Account or is held for an invited user.
  MethodTaken
  /// This Account does not have the method in the state that the change needs.
  MethodMissing
  /// The access policy does not permit the method for sign-in.
  MethodNotPermitted
  /// The change leaves an Account with no permitted way in.
  LastMethod
  /// A personal instance stays personal, and a shared instance stays shared.
  ModeFixed
  /// The instance cannot issue this offer.
  OfferNotPermitted
  /// The Account does not have the right for this change.
  RightMissing
  /// The person cannot create an Account without an invitation.
  RegistrationClosed
  /// The invitation is spent, withdrawn, expired or unknown.
  InvitationClosed
  /// The owner confirmed a different Individual before, or the instance is
  /// shared. A shared instance binds an Individual only with an invitation.
  IndividualFixed
}

///|
/// A personal instance with its one owner. It needs no provider, password,
/// network or directory record.
pub fn Instance::personal(
  id : InstanceId,
  owner : @app.AccountId,
  individual? : IndividualVersion,
) -> Instance {
  {
    id,
    owner,
    access: PersonalLaunch,
    policy: { value: 1UL, },
    accounts: Map([(owner, individual)]),
    methods: Map([]),
    invitations: Map([]),
    grants: [],
    registration: Registration::closed(),
    registration_revision: { value: 1UL, },
    history: [],
  }
}

///|
/// A new shared instance with its first administrator, who proved `key`.
pub fn Instance::shared(
  id : InstanceId,
  owner : @app.AccountId,
  key : MethodKey,
  methods : PermittedMethods,
) -> Instance raise ChangeError {
  guard methods.permits(key) else { raise MethodNotPermitted }
  {
    id,
    owner,
    access: Shared(methods),
    policy: { value: 1UL, },
    accounts: Map([(owner, None)]),
    methods: Map([
      (key, { generation: { value: 1UL, }, binding: SignIn(owner), }),
    ]),
    invitations: Map([]),
    grants: [
      { account: owner, right: ManageInvitations, },
      { account: owner, right: ManageRegistration, },
    ],
    registration: Registration::closed(),
    registration_revision: { value: 1UL, },
    history: [],
  }
}

///|
/// Bind the owner of a personal instance to their own directory record, or
/// keep a newer version of the same record after another confirmation.
pub fn Instance::confirm_individual(
  self : Instance,
  individual : IndividualVersion,
) -> Instance raise ChangeError {
  guard !(self.access is Shared(_)) &&
    self.accounts.get(self.owner) is Some(held) &&
    held.map(v => v.id == individual.id).unwrap_or(true) else {
    raise IndividualFixed
  }
  let accounts = self.accounts.copy()
  accounts[self.owner] = Some(individual)
  { ..self, accounts, }
}

///|
/// The permanent identity of the instance.
pub fn Instance::id(self : Instance) -> InstanceId {
  self.id
}

///|
/// The Account of the owner.
pub fn Instance::owner(self : Instance) -> @app.AccountId {
  self.owner
}

///|
/// The rights of the administrators.
pub fn Instance::grants(self : Instance) -> ReadOnlyArray[AdminGrant] {
  self.grants
}

///|
/// The position of the access policy.
pub fn Instance::policy(self : Instance) -> PolicyRevision {
  self.policy
}

///|
/// The current access policy.
pub fn Instance::access(self : Instance) -> InstanceAccess {
  self.access
}

///|
/// Read one Account with only its own methods.
pub fn Instance::account(self : Instance, id : @app.AccountId) -> Account? {
  guard self.accounts.get(id) is Some(individual) else { return None }
  let methods : Array[AccountMethod] = []
  for key, record in self.methods {
    match record.binding {
      LinkOnly(a) if a == id =>
        methods.push({ key, sign_in: false, generation: record.generation, })
      SignIn(a) if a == id =>
        methods.push({ key, sign_in: true, generation: record.generation, })
      _ => ()
    }
  }
  Some({ id, individual, methods: ReadOnlyArray::from_array(methods), })
}

///|
/// Each Account in the order of its creation.
pub fn Instance::accounts(self : Instance) -> ReadOnlyArray[Account] {
  ReadOnlyArray::from_iter(
    self.accounts.keys().filter_map(id => self.account(id)),
  )
}

///|
/// Each invitation in the order of its issue.
pub fn Instance::invitations(self : Instance) -> ReadOnlyArray[Invitation] {
  ReadOnlyArray::from_iter(self.invitations.values())
}

///|
/// A key without a record is at generation zero.
fn Instance::method_record(self : Instance, key : MethodKey) -> MethodRecord {
  self.methods
  .get(key)
  .unwrap_or({ generation: { value: 0UL, }, binding: Removed, })
}

///|
/// Close each offer that reached its deadline. Each transition starts here and
/// saves the result, so an offer does not open again when the clock moves back.
/// A clock that was wrong for a moment closes offers, and nothing else.
fn Instance::expire(self : Instance, now : @app.UnixMillis) -> Instance {
  let invitations = self.invitations.copy()
  for id, i in self.invitations {
    if i.state is Offered && now >= i.offer.expires {
      invitations[id] = { ..i, state: Expired, }
    }
  }
  { ..self, invitations, }
}

///|
fn Instance::offers(self : Instance) -> Iter[Invitation] {
  self.invitations.values().filter(i => i.state is Offered)
}

///|
/// The only writer of a binding. It always advances the generation.
fn Instance::bind(
  self : Instance,
  key : MethodKey,
  binding : MethodBinding,
) -> Instance {
  let value = self.method_record(key).generation.value + 1UL
  let methods = self.methods.copy()
  methods[key] = { generation: { value, }, binding, }
  { ..self, methods, }
}

///|
fn Instance::has_way_in(self : Instance, account : @app.AccountId) -> Bool {
  self.access is PersonalLaunch ||
  self.methods
  .iter()
  .any(entry => {
    entry.1.binding is SignIn(a) && a == account && self.access.permits(entry.0)
  })
}

///|
fn Instance::is_claimed(self : Instance, individual : IndividualId) -> Bool {
  self.accounts
  .values()
  .any(claimed => claimed is Some(v) && v.id == individual)
}

///|
/// One change of one method. The server verifies the proof that a change needs
/// before it commits the review.
#derive(Eq, Debug)
pub(all) enum MethodChange {
  /// Record a verified subject. It cannot sign in yet.
  Link
  /// Permit sign-in with a linked method.
  EnableSignIn
  /// Keep the link and refuse sign-in with it.
  DisableSignIn
  /// Replace the proof behind the method, such as a password.
  Replace
  /// Remove the method from the Account.
  Remove
}

///|
/// The exact facts that a user reviewed. It is private to the server.
#derive(Eq, Debug)
struct MethodReview {
  instance : InstanceId
  policy : PolicyRevision
  generation : MethodGeneration
  account : @app.AccountId
  key : MethodKey
  change : MethodChange
}

///|
/// Prepare a change for `account`, which the caller must already be. Refuse a
/// change that cannot succeed now.
pub fn Instance::review_method(
  self : Instance,
  account : @app.AccountId,
  key : MethodKey,
  change : MethodChange,
  now~ : @app.UnixMillis,
) -> MethodReview raise ChangeError {
  let review = {
    instance: self.id,
    policy: self.policy,
    generation: self.method_record(key).generation,
    account,
    key,
    change,
  }
  ignore(self.commit_method(review, caller=account, now~))
  review
}

///|
/// Commit a reviewed change to the latest records. `caller` is the Account of
/// the client now. A different user cannot finish the review.
pub fn Instance::commit_method(
  self : Instance,
  review : MethodReview,
  caller~ : @app.AccountId,
  now~ : @app.UnixMillis,
) -> Instance raise ChangeError {
  let self = self.expire(now)
  let { account, key, change, .. } = review
  let record = self.method_record(key)
  guard review.instance == self.id &&
    account == caller &&
    review.policy == self.policy &&
    review.generation == record.generation else {
    raise StaleReview
  }
  guard self.accounts.contains(account) else { raise UnknownAccount }
  let binding = match (change, record.binding) {
    (Link, Removed) => {
      guard !self.offers().any(i => i.offer.key == key) else {
        raise MethodTaken
      }
      LinkOnly(account)
    }
    (Link, _) => raise MethodTaken
    (EnableSignIn, LinkOnly(a)) if a == account => {
      guard self.access.permits(key) else { raise MethodNotPermitted }
      SignIn(account)
    }
    (DisableSignIn, SignIn(a)) if a == account => LinkOnly(account)
    (Replace, LinkOnly(a) | SignIn(a)) if a == account => record.binding
    (Remove, LinkOnly(a) | SignIn(a)) if a == account => Removed
    _ => raise MethodMissing
  }
  let next = self.bind(key, binding)
  guard next.has_way_in(account) else { raise LastMethod }
  next.record(account, MethodChanged(change), now)
}

///|
/// The exact access policy that an authorized user reviewed.
#derive(Eq, Debug)
struct AccessReview {
  instance : InstanceId
  policy : PolicyRevision
  administrator : @app.AccountId
  access : InstanceAccess
}

///|
/// Prepare a policy change. Refuse a change that cannot succeed now.
pub fn Instance::review_access(
  self : Instance,
  administrator : @app.AccountId,
  access : InstanceAccess,
  now~ : @app.UnixMillis,
) -> AccessReview raise ChangeError {
  let review = {
    instance: self.id,
    policy: self.policy,
    administrator,
    access,
  }
  ignore(self.commit_access(review, caller=administrator, now~))
  review
}

///|
/// Commit a reviewed policy to the latest records. Each earlier session,
/// approval and review then belongs to an older policy.
pub fn Instance::commit_access(
  self : Instance,
  review : AccessReview,
  caller~ : @app.AccountId,
  now~ : @app.UnixMillis,
) -> Instance raise ChangeError {
  let self = self.expire(now)
  guard review.instance == self.id &&
    review.administrator == caller &&
    review.policy == self.policy else {
    raise StaleReview
  }
  guard (if self.access is Shared(_) {
    self.grants.contains({ account: caller, right: ManageRegistration, })
  } else {
    caller == self.owner
  }) else {
    raise RightMissing
  }
  guard (self.access is Shared(_)) == (review.access is Shared(_)) else {
    raise ModeFixed
  }
  let next = {
    ..self,
    access: review.access,
    policy: { value: self.policy.value + 1UL, },
  }
  guard next.accounts.keys().all(id => next.has_way_in(id)) else {
    raise LastMethod
  }
  next.record(caller, AccessChanged, now)
}

///|
/// Record an offer and hold its method and its Individual until it closes.
pub fn Instance::issue_invitation(
  self : Instance,
  issuer : @app.AccountId,
  id : InvitationId,
  offer : InvitationOffer,
  now~ : @app.UnixMillis,
) -> Instance raise ChangeError {
  let self = self.expire(now)
  guard self.accounts.contains(issuer) else { raise UnknownAccount }
  guard self.grants.contains({ account: issuer, right: ManageInvitations, }) else {
    raise RightMissing
  }
  guard self.access is Shared(methods) &&
    now < offer.expires &&
    !self.invitations.contains(id) &&
    !self.invitations.values().any(i => i.offer.digest == offer.digest) else {
    raise OfferNotPermitted
  }
  guard methods.permits(offer.key) else { raise MethodNotPermitted }
  let held = self.method_record(offer.key)
  guard held.binding is Removed &&
    !self.offers().any(i => i.offer.key == offer.key) else {
    raise MethodTaken
  }
  if offer.individual is Some(person) {
    guard !self.is_claimed(person.id) &&
      !self
      .offers()
      .any(i => i.offer.individual is Some(v) && v.id == person.id) else {
      raise OfferNotPermitted
    }
  }
  let invitations = self.invitations.copy()
  invitations[id] = {
    id,
    issuer,
    offer,
    generation: held.generation,
    state: Offered,
  }
  { ..self, invitations, }.record(issuer, InvitationIssued(id), now)
}

///|
/// Close an unused invitation permanently, also after its deadline.
pub fn Instance::withdraw_invitation(
  self : Instance,
  administrator : @app.AccountId,
  id : InvitationId,
  now~ : @app.UnixMillis,
) -> Instance raise ChangeError {
  guard self.grants.contains({
    account: administrator,
    right: ManageInvitations,
  }) else {
    raise RightMissing
  }
  guard self.invitations.get(id) is Some(invitation) &&
    invitation.state is Offered else {
    raise InvitationClosed
  }
  let invitations = self.invitations.copy()
  invitations[id] = { ..invitation, state: Withdrawn, }
  { ..self, invitations, }
  .expire(now)
  .record(administrator, InvitationWithdrawn(id), now)
}

///|
/// The open offer of a value that a person presented.
pub fn Instance::offer(
  self : Instance,
  digest : InvitationDigest,
  now~ : @app.UnixMillis,
) -> InvitationOffer? {
  self
  .expire(now)
  .offers()
  .find_first(i => i.offer.digest == digest)
  .map(i => i.offer)
}

///|
/// Spend an invitation and create its one Account in the same value.
///
/// `proven` is the method that the recipient verified. `individual` is the
/// current version of the offered directory record, read under the same lock.
/// Each refusal is `InvitationClosed`, so that an unverified person cannot
/// learn which fact was wrong. The offer holds its method and its Individual
/// from the issue, so an equal generation means that the method is still free.
pub fn Instance::accept_invitation(
  self : Instance,
  digest : InvitationDigest,
  proven : MethodKey,
  account : @app.AccountId,
  individual : IndividualVersion?,
  now~ : @app.UnixMillis,
) -> Instance raise ChangeError {
  let self = self.expire(now)
  guard self.offers().find_first(i => i.offer.digest == digest)
    is Some(invitation) &&
    invitation.offer.key == proven &&
    invitation.offer.individual == individual &&
    self.access.permits(proven) &&
    self.method_record(proven).generation == invitation.generation &&
    !self.accounts.contains(account) else {
    raise InvitationClosed
  }
  let accounts = self.accounts.copy()
  accounts[account] = individual
  let invitations = self.invitations.copy()
  invitations[invitation.id] = { ..invitation, state: Accepted(account), }
  { ..self, accounts, invitations, }
  .bind(proven, SignIn(account))
  .record(account, InvitationAccepted(invitation.id), now)
}
