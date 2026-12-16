// New Accounts without an invitation (design JOIN-1). An administrator can
// permit local registration and first sign-ins with GitHub, each on its own.
// Both start closed.

///|
/// Who can create an Account without an invitation.
#derive(Eq, Debug)
pub(all) struct Registration {
  /// A person can choose a free login and a password.
  password : Bool
  /// The GitHub users who can create an Account at their first sign-in. A
  /// login can change its user, so this list has the stable IDs only.
  github : ReadOnlyArray[@app.GitHubUserId]
}

///|
/// Only an invitation gives an Account.
pub fn Registration::closed() -> Registration {
  { password: false, github: [], }
}

///|
fn Registration::permits(self : Registration, key : MethodKey) -> Bool {
  match key {
    Password(_) => self.password
    GitHub(subject) => self.github.contains(subject)
  }
}

///|
/// The position of the registration in its changes. It is not the policy
/// revision, because a change of the registration must not end a session.
#derive(Eq, Debug)
struct RegistrationRevision {
  value : UInt64
}

///|
/// Wrap the position that a store kept.
pub fn RegistrationRevision::RegistrationRevision(
  value : UInt64,
) -> RegistrationRevision {
  { value, }
}

///|
/// The position for a store.
pub fn RegistrationRevision::to_uint64(self : RegistrationRevision) -> UInt64 {
  self.value
}

///|
/// Who can create an Account now.
pub fn Instance::registration(self : Instance) -> Registration {
  self.registration
}

///|
/// The exact change that an administrator reviewed.
#derive(Eq, Debug)
struct RegistrationReview {
  instance : InstanceId
  revision : RegistrationRevision
  administrator : @app.AccountId
  next : Registration
}

///|
/// Prepare a change. Refuse a change that cannot succeed now.
pub fn Instance::review_registration(
  self : Instance,
  administrator : @app.AccountId,
  next : Registration,
  now~ : @app.UnixMillis,
) -> RegistrationReview raise ChangeError {
  let review = {
    instance: self.id,
    revision: self.registration_revision,
    administrator,
    next,
  }
  ignore(self.commit_registration(review, caller=administrator, now~))
  review
}

///|
/// Commit a reviewed change to the latest records. A person who registers at
/// this moment must start again.
pub fn Instance::commit_registration(
  self : Instance,
  review : RegistrationReview,
  caller~ : @app.AccountId,
  now~ : @app.UnixMillis,
) -> Instance raise ChangeError {
  let self = self.expire(now)
  guard review.instance == self.id &&
    review.administrator == caller &&
    review.revision == self.registration_revision else {
    raise StaleReview
  }
  guard self.grants.contains({ account: caller, right: ManageRegistration, }) else {
    raise RightMissing
  }
  let github : Array[@app.GitHubUserId] = []
  for subject in review.next.github {
    if !github.contains(subject) {
      github.push(subject)
    }
  }
  {
    ..self,
    registration: { ..review.next, github: ReadOnlyArray::from_array(github), },
    registration_revision: { value: self.registration_revision.value + 1UL, },
  }.record(caller, RegistrationChanged, now)
}

///|
/// True when the owner of a method that the server just verified can create an
/// Account with it. A method that an Account has, also only as a link, and a
/// method that an invitation holds never can.
///
/// `attempt` is the sign-in that gave the proof. A change of the method, the
/// registration or the access policy since its start needs a new attempt.
pub fn Instance::can_register(
  self : Instance,
  attempt : SignInAttempt,
  proven : MethodKey,
  now~ : @app.UnixMillis,
) -> Bool {
  let self = self.expire(now)
  let record = self.method_record(proven)
  self.access is Shared(_) &&
  self.access.permits(proven) &&
  self.registration.permits(proven) &&
  record.binding is Removed &&
  !self.offers().any(i => i.offer.key == proven) &&
  attempt.started.id == self.id &&
  attempt.started.policy == self.policy &&
  attempt.started.registration_revision == self.registration_revision &&
  attempt.started.method_record(proven).generation == record.generation
}

///|
/// Create an Account that the person confirmed. It has this one method, no
/// Individual and no grant. Each refusal is the same, so that a person cannot
/// learn who has an Account.
pub fn Instance::register(
  self : Instance,
  attempt : SignInAttempt,
  proven : MethodKey,
  account : @app.AccountId,
  now~ : @app.UnixMillis,
) -> Instance raise ChangeError {
  guard self.can_register(attempt, proven, now~) &&
    !self.accounts.contains(account) else {
    raise RegistrationClosed
  }
  let accounts = self.accounts.copy()
  accounts[account] = None
  { ..self.expire(now), accounts, }
  .bind(proven, SignIn(account))
  .record(account, Registered, now)
}
