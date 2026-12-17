///|
fn parse_improvement(args : ArrayView[String]) -> Request raise UsageError {
  let reader : Reader = { args, i: 0, }
  guard reader.next() is Some((name, None)) else {
    raise MissingArgument("OPERATION")
  }
  guard @app.improvement_verbs().iter().find_first(v => v.name() == name)
    is Some(verb) else {
    raise InvalidValue(
      "OPERATION",
      name,
      @app.improvement_verbs().iter().map(v => v.name()).collect().join(", "),
    )
  }
  let names = verb.fields()
  let seen = Set([])
  let fields = []
  let mut project = None
  let mut instance = None
  let mut request = None
  let mut format = Text
  while reader.next() is Some((flag, inline)) {
    if !flag.has_prefix("-") {
      guard project is None else { raise UnexpectedArgument(flag) }
      project = Some(flag)
      continue
    }
    guard !seen.contains(flag) else { raise Conflict(flag, flag) }
    seen.insert(flag)
    match flag {
      "--request" => request = Some(reader.value(flag, inline))
      "--instance" =>
        instance = Some(parse_instance(flag, reader.value(flag, inline)))
      "--format" => format = parse_format(reader.value(flag, inline))
      _ => {
        guard flag.has_prefix("--") else { raise UnknownOption(flag) }
        let key = flag[2:].to_owned()
        guard !key.has_suffix("?") &&
          (names.contains(key) || names.contains(key + "?")) else {
          raise UnknownOption(flag)
        }
        fields.push(@app.ImprovementField::{
          name: key,
          value: reader.value(flag, inline),
        })
      }
    }
  }
  for key in names {
    if !key.has_suffix("?") && !seen.contains("--" + key) {
      raise MissingValue("--" + key)
    }
  }
  if verb.writes() && request is None {
    raise MissingValue("--request")
  }
  Automation({
    project,
    instance: { instance, format, },
    operation: Improve(
      verb,
      request.unwrap_or("read"),
      ReadOnlyArray::from_array(fields),
    ),
  })
}
