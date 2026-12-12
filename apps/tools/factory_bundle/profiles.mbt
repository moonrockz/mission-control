///|
/// A language profile that the factory bundle can install, in its canonical order.
#derive(Eq, Debug)
pub(all) enum Profile {
  Moonbit
  Scala3SbtKyo
  Custom
}

///|
/// Each language profile, in canonical order.
pub fn Profile::all() -> Array[Profile] {
  [Moonbit, Scala3SbtKyo, Custom]
}

///|
/// The id of the language profile in `--profile` and in the lock.
pub fn Profile::id(self : Profile) -> String {
  match self {
    Moonbit => "moonbit"
    Scala3SbtKyo => "scala3-sbt-kyo"
    Custom => "custom"
  }
}

///|
/// The language profile with this id, or `None` for an unknown id.
pub fn Profile::parse(id : String) -> Profile? {
  Profile::all().iter().find_first(profile => profile.id() == id)
}

///|
/// The embedded source path of a built-in language profile, or `None` for `Custom`.
pub fn Profile::source_path(self : Profile) -> String? {
  match self {
    Moonbit => Some("profiles/moonbit.md")
    Scala3SbtKyo => Some("profiles/scala3-sbt-kyo.md")
    Custom => None
  }
}

///|
/// The managed repository-relative path of the installed language profile.
pub let profile_destination : String = ".agents/factory/profile.md"

///|
/// The embedded source path of the managed software factory skeleton template.
pub let template_source : String = "templates/SOFTWARE_FACTORY.template.md"

///|
/// The managed repository-relative path of the software factory skeleton template.
pub let template_destination : String = ".agents/factory/SOFTWARE_FACTORY.template.md"
