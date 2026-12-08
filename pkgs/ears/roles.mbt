// Role ranges for a parsed EARS requirement.

///|
/// The role of one range in a parsed EARS requirement.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum Role {
  Feature
  Precondition
  Trigger
  System
  Modal
  Response
}

///|
pub extend Role with Eq::{equal, not_equal}

///|
pub extend Role with Compare::{compare}

///|
pub extend Role with Hash::{hash_combine}

///|
pub extend Role with @debug.Debug::{to_repr}

///|
/// The canonical lower-case name of the role (`feature`, `precondition`,
/// `trigger`, `system`, `modal`, or `response`).
pub fn Role::as_str(self : Role) -> String {
  match self {
    Feature => "feature"
    Precondition => "precondition"
    Trigger => "trigger"
    System => "system"
    Modal => "modal"
    Response => "response"
  }
}

///|
pub impl Show for Role with fn output(self, logger) {
  logger.write_string(self.as_str())
}

///|
/// Raised when a role range has invalid UTF-16 offsets.
#derive(Eq, Debug)
pub(all) suberror RoleRangeError {
  NegativeOffset(start~ : Int32, end~ : Int32)
  EndBeforeStart(start~ : Int32, end~ : Int32)
}

///|
pub extend RoleRangeError with Eq::{equal, not_equal}

///|
pub extend RoleRangeError with @debug.Debug::{to_repr}

///|
/// A validated UTF-16 offset range `[start, end)` in the input text of a
/// requirement or requirement block.
#derive(Eq, Compare, Hash, Debug)
pub struct RoleRange {
  priv start : Int32
  priv end : Int32
}

///|
pub extend RoleRange with Eq::{equal, not_equal}

///|
pub extend RoleRange with Compare::{compare}

///|
pub extend RoleRange with Hash::{hash_combine}

///|
pub extend RoleRange with @debug.Debug::{to_repr}

///|
/// Constructs a validated `RoleRange` with `0 <= start <= end`.
pub fn RoleRange::RoleRange(
  start~ : Int32,
  end~ : Int32,
) -> RoleRange raise RoleRangeError {
  if start < 0 || end < 0 {
    raise NegativeOffset(start~, end~)
  }
  if end < start {
    raise EndBeforeStart(start~, end~)
  }
  { start, end, }
}

///|
fn role_range_unchecked(start : Int32, end : Int32) -> RoleRange {
  { start, end, }
}

///|
/// The inclusive UTF-16 start offset.
pub fn RoleRange::start(self : RoleRange) -> Int32 {
  self.start
}

///|
/// The exclusive UTF-16 end offset.
pub fn RoleRange::end(self : RoleRange) -> Int32 {
  self.end
}

///|
/// Returns a copy shifted by `delta` UTF-16 code units.
fn RoleRange::shift(self : RoleRange, delta : Int32) -> RoleRange {
  { start: self.start + delta, end: self.end + delta, }
}

///|
/// One role paired with its range in the input text.
#derive(Eq, Compare, Hash, Debug)
pub struct RoleSpan {
  priv role : Role
  priv range : RoleRange
}

///|
pub extend RoleSpan with Eq::{equal, not_equal}

///|
pub extend RoleSpan with Compare::{compare}

///|
pub extend RoleSpan with Hash::{hash_combine}

///|
pub extend RoleSpan with @debug.Debug::{to_repr}

///|
/// The role of this span.
pub fn RoleSpan::role(self : RoleSpan) -> Role {
  self.role
}

///|
/// The UTF-16 range of this span in the input text.
pub fn RoleSpan::range(self : RoleSpan) -> RoleRange {
  self.range
}

///|
/// The UTF-16 input ranges of every role in a parsed EARS requirement.
///
/// The range of a feature, precondition, or trigger starts at its clause
/// keyword (`WHERE`, `WHILE`, `WHEN`, `IF`). The range of a determined system
/// starts at its determiner; for a pronoun subject it covers the written
/// pronoun. The range of the modal covers the modal verb and any following
/// `not`. The range of the response includes its final period.
#derive(Eq, Debug)
pub struct RoleRanges {
  priv feature : RoleRange?
  priv preconditions : ReadOnlyArray[RoleRange]
  priv trigger : RoleRange?
  priv system : RoleRange
  priv modal : RoleRange
  priv response : RoleRange
}

///|
pub extend RoleRanges with Eq::{equal, not_equal}

///|
pub extend RoleRanges with @debug.Debug::{to_repr}

///|
/// The range of the optional `WHERE` feature clause, starting at `WHERE`.
pub fn RoleRanges::feature(self : RoleRanges) -> RoleRange? {
  self.feature
}

///|
/// The ranges of each `WHILE` precondition clause in order, each starting at `WHILE`.
pub fn RoleRanges::preconditions(self : RoleRanges) -> ReadOnlyArray[RoleRange] {
  self.preconditions
}

///|
/// The range of the optional `WHEN` or `IF` trigger clause, starting at its keyword.
pub fn RoleRanges::trigger(self : RoleRanges) -> RoleRange? {
  self.trigger
}

///|
/// The range of the system (including its determiner, or the written pronoun).
pub fn RoleRanges::system(self : RoleRanges) -> RoleRange {
  self.system
}

///|
/// The range of the modal verb (including `not` when negated).
pub fn RoleRanges::modal(self : RoleRanges) -> RoleRange {
  self.modal
}

///|
/// The range of the response, including its final punctuation.
pub fn RoleRanges::response(self : RoleRanges) -> RoleRange {
  self.response
}

///|
/// Every present role span in text order.
pub fn RoleRanges::spans(self : RoleRanges) -> ReadOnlyArray[RoleSpan] {
  let out : Array[RoleSpan] = []
  if self.feature is Some(range) {
    out.push({ role: Feature, range, })
  }
  for range in self.preconditions {
    out.push({ role: Precondition, range, })
  }
  if self.trigger is Some(range) {
    out.push({ role: Trigger, range, })
  }
  out.push({ role: System, range: self.system, })
  out.push({ role: Modal, range: self.modal, })
  out.push({ role: Response, range: self.response, })
  ReadOnlyArray::from_array(out[:])
}

///|
fn RoleRanges::shift(self : RoleRanges, delta : Int32) -> RoleRanges {
  if delta == 0 {
    return self
  }
  let preconditions : Array[RoleRange] = []
  for r in self.preconditions {
    preconditions.push(r.shift(delta))
  }
  {
    feature: self.feature.map(r => r.shift(delta)),
    preconditions: ReadOnlyArray::from_array(preconditions[:]),
    trigger: self.trigger.map(r => r.shift(delta)),
    system: self.system.shift(delta),
    modal: self.modal.shift(delta),
    response: self.response.shift(delta),
  }
}
