// Invitations and new Accounts in the private setup file (design JOIN-1). The
// package `accounts` owns the rules. This file adds the private value of an
// invitation, the directory record that it offers and the profile of the new
// Account.
//
// Each function gives the whole next state or refuses, so the caller saves the
// Account, its method, the spent invitation and the history in one replacement
// of the file. No client can call these operations yet. The server opens no
// shared instance before the verified launch of task 2.1.

///|
/// The one text for each invitation that a person cannot use. It does not say
/// which fact was wrong.
const INVITATION_REFUSED : String = "This invitation is not valid. Ask for a new one."

///|
const REGISTRATION_REFUSED : String = "You cannot create an Account here. Ask for an invitation."

///|
/// An invitation closes after 24 hours.
const INVITATION_LIFETIME : Int64 = 86_400_000L

///|
/// The digest of a value that a person typed, or `None` for a text that no
/// invitation has. The digest includes the instance, so the value of an
/// invitation to another instance is an unknown value here.
fn invitation_digest(
  instance : @accounts.InstanceId,
  typed : String,
) -> @accounts.InvitationDigest? {
  // A copied value often has a space or a line end.
  let value = typed.trim().to_owned()
  // 32 bytes in base64url without padding.
  guard value.length() == 43 else { return None }
  let text = "invitation/" + instance.to_string() + "/" + value
  Some(@accounts.InvitationDigest(@runs.sha256_hex(@utf8.encode(text)))) catch {
    _ => None
  }
}

///|
/// What the administrator looked at before the issue.
priv struct InvitationReview {
  issuer : @app.AccountId
  key : @accounts.MethodKey
  /// The offered Individual with its relationships.
  person : (@app.Party, ReadOnlyArray[@app.PartyLink])?
}

///|
/// A new invitation. Only this value holds the private text. It has no text
/// form and no JSON form. Show the private text one time and do not keep it.
#warnings("-unused_field")
priv struct IssuedInvitation {
  id : @accounts.InvitationId
  value : @core.Secret
  expires : @app.UnixMillis
}

///|
/// Prepare an invitation for one login or GitHub user and, if necessary, for
/// the directory record of the person.
#warnings("-unused_value")
fn StoredSetup::review_invitation(
  self : StoredSetup,
  issuer : @app.AccountId,
  key : @accounts.MethodKey,
  person? : @app.Party,
) -> InvitationReview raise Refusal {
  let person = match person {
    None => None
    Some(party) => {
      guard party.kind is Individual && self.data.has_party(party) else {
        raise Refusal("Choose an Individual of the directory.")
      }
      Some((party, self.data.records.filter(r => r.touches(party))))
    }
  }
  { issuer, key, person, }
}

///|
/// Issue a reviewed invitation from the latest setup. `caller` is the Account
/// of the request now.
#warnings("-unused_value")
fn App::invite(
  self : App,
  stored : StoredSetup,
  review : InvitationReview,
  caller~ : @app.AccountId,
) -> (StoredSetup, IssuedInvitation) raise Refusal {
  guard stored.owner is Recorded(state) else {
    raise Refusal("Missing Account ID.")
  }
  guard review.issuer == caller else {
    raise Refusal("Review the invitation again.")
  }
  let (state, individual) = match review.person {
    None => (state, None)
    Some((party, records)) => {
      let before = { ..@app.SetupData::empty(), records, }
      guard stored.data.has_party(party) &&
        @core.same_party_links(before, stored.data, party) else {
        raise Refusal("The Individual changed. Review the invitation again.")
      }
      let (record, individuals) = self.individual_of(state, party)
      ({ ..state, individuals, }, Some(record.version))
    }
  }
  let value = new_secret() catch {
    _ => raise Refusal("Cannot make an invitation. No changes were saved.")
  }
  guard invitation_digest(state.instance.id(), value.to_text()) is Some(digest) else {
    raise Refusal("Cannot make an invitation. No changes were saved.")
  }
  let id = @accounts.InvitationId(self.new_private_id()) catch {
    Refusal(_) as err => raise err
    _ => raise Refusal("Cannot make an invitation. No changes were saved.")
  }
  let now = (self.now)()
  let expires = @app.UnixMillis(now.to_int64() + INVITATION_LIFETIME) catch {
    _ => raise Refusal("The clock of this computer is wrong.")
  }
  let instance = state.instance.issue_invitation(
    caller,
    id,
    { digest, key: review.key, individual, expires, },
    now~,
  ) catch {
    RightMissing => raise Refusal("Your Account cannot manage invitations.")
    MethodNotPermitted =>
      raise Refusal("This instance does not permit this way to sign in.")
    MethodTaken =>
      raise Refusal(
        "A user or a different invitation has this login or GitHub user.",
      )
    OfferNotPermitted =>
      raise Refusal("A user or a different invitation has this Individual.")
    _ => raise Refusal("The instance changed. Review the invitation again.")
  }
  (
    { ..stored, owner: Recorded({ ..state, instance, }), },
    { id, value, expires, },
  )
}

///|
/// An open invitation with the method that can accept it. Keep the method of a
/// GitHub invitation from the person until GitHub proved who they are. A local
/// invitation has no other proof than its value, so its login can be shown.
#warnings("-unused_value")
fn StoredSetup::invitation(
  self : StoredSetup,
  typed : String,
  now~ : @app.UnixMillis,
) -> (@accounts.InvitationDigest, @accounts.MethodKey) raise Refusal {
  guard self.owner is Recorded({ instance, .. }) &&
    invitation_digest(instance.id(), typed) is Some(digest) &&
    instance.offer(digest, now~) is Some(offer) else {
    raise Refusal(INVITATION_REFUSED)
  }
  (digest, offer.key)
}

///|
/// The Individual that an invitation offers to the person who proved `proven`.
/// The person looks at it and confirms.
#warnings("-unused_value")
fn StoredSetup::invited_person(
  self : StoredSetup,
  digest : @accounts.InvitationDigest,
  proven : @accounts.MethodKey,
  now~ : @app.UnixMillis,
) -> @app.Party? raise Refusal {
  guard self.owner is Recorded(state) &&
    state.instance.offer(digest, now~) is Some(offer) &&
    offer.key == proven else {
    raise Refusal(INVITATION_REFUSED)
  }
  guard offer.individual is Some(offered) else { return None }
  guard state.individuals.iter().find_first(i => i.version == offered)
    is Some(record) else {
    raise Refusal(INVITATION_REFUSED)
  }
  Some(record.party)
}

///|
/// What permits a person to create an Account.
#warnings("-unused_constructor")
priv enum JoinBasis {
  Invited(@accounts.InvitationDigest)
  /// The sign-in that gave the proof.
  OpenRegistration(@accounts.SignInAttempt)
}

///|
/// The method that the server verified just now, with what the profile keeps.
#warnings("-unused_constructor")
priv enum JoinProof {
  Password(@accounts.LocalLogin, @passwords.PasswordVerifier)
  GitHub(@app.GitHubIdentity)
}

///|
/// Create the Account that the person confirmed. It has one method, its own
/// empty profile and no right.
#warnings("-unused_value")
fn App::join(
  self : App,
  stored : StoredSetup,
  basis : JoinBasis,
  proof : JoinProof,
) -> (StoredSetup, @app.AccountId) raise Refusal {
  guard stored.owner is Recorded(state) else {
    raise Refusal("Missing Account ID.")
  }
  let account = self.new_account_id()
  let empty : ProfileFile = {
    account: account.to_string(),
    passwords: [],
    identities: [],
    persona: None,
    current: None,
    skipped: [],
    github_history: [],
    github_store: [],
  }
  let (key, profile) : (@accounts.MethodKey, ProfileFile) = match proof {
    Password(login, verifier) => {
      let kept = { login: login.to_string(), verifier: verifier.to_stored(), }
      (Password(login), { ..empty, passwords: [kept], })
    }
    GitHub(identity) => {
      let subject = @app.GitHubUserId(identity.id) catch {
        _ => raise Refusal("Invalid GitHub user ID.")
      }
      (GitHub(subject), { ..empty, identities: [identity], })
    }
  }
  let now = (self.now)()
  let instance = match basis {
    Invited(digest) => {
      // The current version of the record. A change since the issue closes the
      // way in, because the administrator offered the earlier version.
      let individual = state.instance
        .offer(digest, now~)
        .bind(o => o.individual)
        .bind(offered => {
          state.individuals.iter().find_first(i => i.version.id == offered.id)
        })
        .map(i => i.version)
      state.instance.accept_invitation(digest, key, account, individual, now~) catch {
        _ => raise Refusal(INVITATION_REFUSED)
      }
    }
    OpenRegistration(attempt) =>
      state.instance.register(attempt, key, account, now~) catch {
        _ => raise Refusal(REGISTRATION_REFUSED)
      }
  }
  let others = ReadOnlyArray::from_array([..state.others, profile])
  ({ ..stored, owner: Recorded({ ..state, instance, others, }), }, account)
}
