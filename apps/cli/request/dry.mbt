///|
/// The operator grants access to one input for one installed provider.
#derive(Eq, Debug)
pub(all) enum ProviderPermit {
  Native(
    path~ : String,
    digest~ : @extension.Sha256Digest,
    input~ : @extension.Sha256Digest,
  )
  Wasm(
    path~ : String,
    digest~ : @extension.Sha256Digest,
    input~ : @extension.Sha256Digest,
  )
}

///|
fn parse_dry(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut format = Text
  let mut permit = None
  while r.next() is Some((arg, inline)) {
    match arg {
      "--format" => format = parse_format(r.value(arg, inline))
      "--permit-native" | "--permit-wasm" => {
        guard permit is None else {
          raise Conflict("--permit-native", "--permit-wasm")
        }
        let path = r.value(arg, inline)
        let digest = provider_pin(arg, r.value(arg, None))
        let input = provider_pin(arg, r.value(arg, None))
        permit = Some(
          if arg == "--permit-native" {
            ProviderPermit::Native(path~, digest~, input~)
          } else {
            ProviderPermit::Wasm(path~, digest~, input~)
          },
        )
      }
      _ => raise UnexpectedArgument(arg)
    }
  }
  Dry(permit, format)
}

///|
fn provider_pin(
  arg : String,
  text : String,
) -> @extension.Sha256Digest raise UsageError {
  @extension.Sha256Digest(text) catch {
    _ => raise InvalidValue(arg, text, "expected 64 lower-case SHA-256 digits")
  }
}
