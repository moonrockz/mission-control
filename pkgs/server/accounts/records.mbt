// The facts of an instance as plain values, for the store of the server. The
// store owns the file format. This file owns the rules that a stored instance
// must satisfy, because a damaged file must not become a valid instance.

///|
/// One Account without its methods.
#derive(Eq, Debug)
pub(all) struct AccountRecord {
  id : @app.AccountId
  individual : IndividualVersion?
}

///|
/// One method key with its last change, also when no Account has it now.
#derive(Eq, Debug)
pub(all) struct KeyRecord {
  key : MethodKey
  generation : MethodGeneration
  binding : MethodBinding
}

///|
/// Every fact of one instance. A value of this type can be inconsistent.
/// `Instance::restore` is the only way back to an instance.
#derive(Eq, Debug)
pub(all) struct InstanceRecords {
  id : InstanceId
  owner : @app.AccountId
  access : InstanceAccess
  policy : PolicyRevision
  accounts : ReadOnlyArray[AccountRecord]
  methods : ReadOnlyArray[KeyRecord]
  invitations : ReadOnlyArray[Invitation]
  grants : ReadOnlyArray[AdminGrant]
  registration : Registration
  registration_revision : RegistrationRevision
  history : ReadOnlyArray[InstanceEvent]
}

///|
/// The first rule that the records break. It names no Account or person.
#derive(Eq, Debug)
pub(all) enum RecordsRule {
  /// An Account, a method, a grant, an invitation or its value is there twice.
  RepeatedRecord
  /// The Account of an owner, an issuer, a user, a method or a grant is missing.
  MissingAccount
  /// A position is zero, or an offer has an old position of its method.
  WrongPosition
  /// Two Accounts or offers claim one method or one Individual.
  ClaimedTwice
  /// A personal instance has a second Account, an invitation, a grant or an
  /// open registration.
  NotPersonal
  /// An Account has no permitted way in.
  NoWayIn
  /// The events do not agree with an Account or an invitation.
  WrongHistory
}

///|
/// Raised for records that no sequence of changes can give.
#derive(Eq, Debug)
pub(all) suberror RecordsError {
  InconsistentRecords(RecordsRule)
}

///|
/// All facts for the store.
pub fn Instance::records(self : Instance) -> InstanceRecords {
  {
    id: self.id,
    owner: self.owner,
    access: self.access,
    policy: self.policy,
    accounts: [
      for id, individual in self.accounts => { id, individual, }
    ],
    methods: [
      for key, m in self.methods => {
        { key, generation: m.generation, binding: m.binding, }
      }
    ],
    invitations: [
      for i in self.invitations.values() => i
    ],
    grants: self.grants,
    registration: self.registration,
    registration_revision: self.registration_revision,
    history: self.history,
  }
}

///|
/// Parse stored facts. An instance from this function obeys each rule that the
/// transitions keep.
pub fn Instance::restore(
  records : InstanceRecords,
) -> Instance raise RecordsError {
  fn broken(rule : RecordsRule) -> RecordsError {
    InconsistentRecords(rule)
  }

  let accounts : Map[@app.AccountId, IndividualVersion?] = Map([])
  let people : Array[IndividualId] = []
  for a in records.accounts {
    guard !accounts.contains(a.id) else { raise broken(RepeatedRecord) }
    if a.individual is Some(person) {
      guard !people.contains(person.id) else { raise broken(ClaimedTwice) }
      people.push(person.id)
    }
    accounts[a.id] = a.individual
  }
  guard accounts.contains(records.owner) else { raise broken(MissingAccount) }
  guard records.policy.value > 0UL && records.registration_revision.value > 0UL else {
    raise broken(WrongPosition)
  }
  let methods : Map[MethodKey, MethodRecord] = Map([])
  for m in records.methods {
    guard !methods.contains(m.key) else { raise broken(RepeatedRecord) }
    guard m.generation.value > 0UL else { raise broken(WrongPosition) }
    if m.binding is (LinkOnly(a) | SignIn(a)) {
      guard accounts.contains(a) else { raise broken(MissingAccount) }
    }
    methods[m.key] = { generation: m.generation, binding: m.binding, }
  }
  let invitations : Map[InvitationId, Invitation] = Map([])
  let joined : Array[@app.AccountId] = [records.owner]
  let held : Array[MethodKey] = []
  for i in records.invitations {
    guard !invitations.contains(i.id) &&
      !invitations.values().any(o => o.offer.digest == i.offer.digest) else {
      raise broken(RepeatedRecord)
    }
    guard accounts.contains(i.issuer) else { raise broken(MissingAccount) }
    match i.state {
      Accepted(a) => {
        guard accounts.contains(a) else { raise broken(MissingAccount) }
        guard !joined.contains(a) else { raise broken(RepeatedRecord) }
        joined.push(a)
        // The acceptance gave the method its next position.
        guard methods.get(i.offer.key) is Some(used) &&
          used.generation.value > i.generation.value else {
          raise broken(WrongPosition)
        }
      }
      Offered => {
        let current = methods
          .get(i.offer.key)
          .unwrap_or({ generation: { value: 0UL, }, binding: Removed, })
        guard current.binding is Removed && !held.contains(i.offer.key) else {
          raise broken(ClaimedTwice)
        }
        guard current.generation == i.generation else {
          raise broken(WrongPosition)
        }
        held.push(i.offer.key)
        if i.offer.individual is Some(person) {
          guard !people.contains(person.id) else { raise broken(ClaimedTwice) }
          people.push(person.id)
        }
      }
      Withdrawn | Expired => ()
    }
    invitations[i.id] = i
  }
  for i, g in records.grants {
    guard accounts.contains(g.account) else { raise broken(MissingAccount) }
    guard !records.grants.iter().take(i).any(other => other == g) else {
      raise broken(RepeatedRecord)
    }
  }
  for i, subject in records.registration.github {
    guard !records.registration.github.iter().take(i).any(o => o == subject) else {
      raise broken(RepeatedRecord)
    }
  }
  guard records.access is Shared(_) ||
    (
      accounts.length() == 1 &&
      invitations.is_empty() &&
      records.grants.is_empty() &&
      records.registration == Registration::closed()
    ) else {
    raise broken(NotPersonal)
  }
  guard history_agrees(records.owner, accounts, invitations, records.history) else {
    raise broken(WrongHistory)
  }
  let instance : Instance = {
    id: records.id,
    owner: records.owner,
    access: records.access,
    policy: records.policy,
    accounts,
    methods,
    invitations,
    grants: records.grants,
    registration: records.registration,
    registration_revision: records.registration_revision,
    history: records.history,
  }
  guard accounts.keys().all(id => instance.has_way_in(id)) else {
    raise broken(NoWayIn)
  }
  instance
}
