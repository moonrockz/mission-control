///|
/// A single printable answer. Keep command and terminal control characters
/// out of the text that a second client will display.
#derive(Eq, Debug)
pub struct TriggerAnswer {
  text : String
}

///|
#derive(Debug)
pub suberror TriggerAnswerError {
  InvalidAnswer
}

///|
pub fn TriggerAnswer::TriggerAnswer(
  text : String,
) -> TriggerAnswer raise TriggerAnswerError {
  guard !text.trim().is_empty() else { raise InvalidAnswer }
  for ch in text {
    if ch < ' ' || (ch >= '\u007f' && ch <= '\u009f') {
      raise InvalidAnswer
    }
  }
  { text, }
}

///|
pub impl ToJson for TriggerAnswer with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for TriggerAnswer with fn from_json(json, path) {
  let value : String = @json.from_json(json, path~)
  TriggerAnswer(value) catch {
    _ => raise path.error("expected a nonempty answer on one line")
  }
}
