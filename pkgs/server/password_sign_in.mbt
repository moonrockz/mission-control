// The passwords of local logins at the boundary of the server (design AUTH-1).
// The package `passwords` owns the rules. This file adds the clock, the random
// bytes and the private setup file.
//
// The hash function runs without a pause on the one thread of the server. Two
// checks therefore never run together, and one check needs 19 MiB. The limit of
// the instance, 60 attempts in a minute, also limits the total time.
//
// No client can call these operations yet. Task 3.1 gives a session to the
// client, and the commands and the pages of group 5 use them.

///|
/// The one text for each wrong login, wrong password and disabled method.
const SIGN_IN_REFUSED : String = "The login or the password is not correct."

///|
const NO_PASSWORDS : String = "Password sign-in is not available in this build. Use a different method."

///|
/// The hash function and the attempts of this run of the server.
priv struct PasswordGate {
  /// A test replaces it before the first use. It is not a parameter of `App`,
  /// because the compiler cannot link a longer `App::App` for native.
  mut hasher : &@passwords.PasswordHasher
  /// The result of the probe. The first use of a password makes it, so a start
  /// without passwords does not pay for it.
  mut probe : Result[@passwords.ReadyHasher, @passwords.HasherError]?
  mut limits : @passwords.AttemptLimits
}

///|
fn PasswordGate::PasswordGate() -> PasswordGate {
  {
    hasher: @passwords.Argon2id::{ },
    probe: None,
    limits: @passwords.AttemptLimits(),
  }
}

///|
/// The hasher, after it gave the published result one time.
fn PasswordGate::ready(
  self : PasswordGate,
) -> @passwords.ReadyHasher raise Refusal {
  if self.probe is None {
    self.probe = Some(
      Ok(@passwords.ReadyHasher::probe(self.hasher)) catch {
        err => Err(err)
      },
    )
  }
  guard self.probe is Some(Ok(hasher)) else { raise Refusal(NO_PASSWORDS) }
  hasher
}

///|
/// Count one attempt before its work starts.
fn PasswordGate::begin(
  self : PasswordGate,
  login : @accounts.LocalLogin,
  client : @accounts.ClientId,
  now : @app.UnixMillis,
) -> Unit raise Refusal {
  self.limits = self.limits.begin(login, client, now~) catch {
    RetryAfter(wait) =>
      raise Refusal(
        "Too many attempts. Seconds to wait: \{(wait + 999L) / 1000L}.",
      )
  }
}

///|
/// What a person must change in a login.
fn login_help(rule : @accounts.LocalLoginRule) -> String {
  match rule {
    Length => "Use a login of 1 to 64 characters."
    Start => "Start the login with a letter or a digit."
    Character =>
      "Use only the letters a to z, digits, periods, underscores and hyphens in the login."
  }
}

///|
/// What a person must change in a new password.
fn password_help(rule : @passwords.PasswordRule) -> String {
  match rule {
    TooShort =>
      "Use at least \{@passwords.min_characters} characters. A few words are easy to remember."
    TooLong => "Use a shorter password."
    Character =>
      "Remove the control characters, such as tabs, from the password."
    Common =>
      "Many people use this password or pattern. Choose a different one."
    Login => "Do not use your login as the password."
  }
}

///|
/// Set the password of a login of the owner and permit sign-in with it. The
/// trusted local launch identifies the owner. A new password ends each pending
/// sign-in and each session of the earlier one, because its method changes.
#warnings("-unused_value")
async fn App::set_password(
  self : App,
  client : @accounts.ClientId,
  login : String,
  password : String,
) -> Unit raise Refusal {
  let hasher = self.passwords.ready()
  let login = @accounts.LocalLogin(login) catch {
    InvalidLocalLogin(rule) => raise Refusal(login_help(rule))
  }
  let password = @passwords.NewPassword(password, login~) catch {
    InvalidPassword(rule) => raise Refusal(password_help(rule))
  }
  self.passwords.begin(login, client, (self.now)())
  guard (self.random)(16) is Some(salt) else {
    raise Refusal("Cannot protect the password. No setup changes were saved.")
  }
  let verifier = hasher.enroll(password, salt) catch {
    HasherUnavailable => raise Refusal(NO_PASSWORDS)
  }
  self.change_password(login, Some(verifier))
  self.passwords.limits = self.passwords.limits.succeed(login, client)
}

///|
/// Remove a login of the owner with its password.
#warnings("-unused_value")
async fn App::remove_password(
  self : App,
  login : @accounts.LocalLogin,
) -> Unit raise Refusal {
  self.change_password(login, None)
}

///|
/// Save a verifier and the change of its method in one replacement.
async fn App::change_password(
  self : App,
  login : @accounts.LocalLogin,
  verifier : @passwords.PasswordVerifier?,
) -> Unit raise Refusal {
  self.config_write_lock.acquire()
  defer self.config_write_lock.release()
  let stored = self.upgrade_setup(
    read_stored_setup(self.folder.file("setup.json")),
  )
  guard stored.owner is Recorded(state) else {
    raise Refusal("Missing Account ID.")
  }
  let passwords = stored.passwords.copy()
  match verifier {
    Some(verifier) => passwords[login] = verifier
    None => passwords.remove(login)
  }
  let now = (self.now)()
  let instance = change_login(
    state.instance,
    state.account,
    login,
    keep=verifier is Some(_),
    now,
  ) catch {
    MethodTaken => raise Refusal("Choose a different login.")
    MethodMissing => raise Refusal("Your Account does not have this login.")
    LastMethod =>
      raise Refusal(
        "Add a different way to sign in before you remove this one.",
      )
    _ => raise Refusal("Your sign-in methods changed. Review them again.")
  }
  self.write_stored_setup({
    ..stored,
    owner: Recorded({ ..state, instance, }),
    passwords,
  })
}

///|
/// Remove a login of an Account, or add it or replace its proof and permit
/// sign-in with it.
fn change_login(
  instance : @accounts.Instance,
  account : @app.AccountId,
  login : @accounts.LocalLogin,
  keep~ : Bool,
  now : @app.UnixMillis,
) -> @accounts.Instance raise @accounts.ChangeError {
  let key : @accounts.MethodKey = Password(login)
  guard keep else { return change_method(instance, key, Remove, now, account~) }
  let held = match instance.account(account) {
    Some(a) => a.methods.iter().find_first(m => m.key == key)
    None => None
  }
  let change : @accounts.MethodChange = if held is None {
    Link
  } else {
    Replace
  }
  let instance = change_method(instance, key, change, now, account~)
  if held is Some({ sign_in: true, .. }) {
    instance
  } else {
    change_method(instance, key, EnableSignIn, now, account~)
  }
}

///|
/// Check a login and its password, and give a session to its Account. Each
/// refusal of the two has the same text and comes after the same work.
#warnings("-unused_value")
async fn App::sign_in_with_password(
  self : App,
  client : @accounts.ClientId,
  login : String,
  password : String,
  server~ : @accounts.ServerRunId,
) -> @accounts.UserSession raise Refusal {
  let hasher = self.passwords.ready()
  // No Account can have a login or a password of this form.
  let login = @accounts.LocalLogin(login) catch {
    _ => raise Refusal(SIGN_IN_REFUSED)
  }
  guard @passwords.TypedPassword::read(password) is Some(password) else {
    raise Refusal(SIGN_IN_REFUSED)
  }
  self.passwords.begin(login, client, (self.now)())
  let stored = read_stored_setup(self.folder.file("setup.json"))
  // There is no pause from here to the result, so the records stay current.
  let verifier = stored.verifier(login) catch {
    _ => raise Refusal(SIGN_IN_REFUSED)
  }
  let agrees = hasher.agrees(verifier, password) catch {
    HasherUnavailable => raise Refusal(NO_PASSWORDS)
  }
  guard agrees && stored.owner is Recorded({ instance, .. }) else {
    raise Refusal(SIGN_IN_REFUSED)
  }
  let id = self.new_private_id()
  let id = @accounts.UserSessionId(id) catch {
    InvalidIdentifier(_) => raise Refusal("Cannot start a session.")
  }
  let session = instance.sign_in(
    instance.begin_sign_in(client),
    Password(login),
    id,
    server~,
  ) catch {
    SignInRefused => raise Refusal(SIGN_IN_REFUSED)
  }
  self.passwords.limits = self.passwords.limits.succeed(login, client)
  session
}
