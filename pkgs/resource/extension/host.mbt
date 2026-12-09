// The contract of an extension host: the limits of a call, the digest of a
// module and the load of a module. Pure, zero-I/O, four-target. The host
// itself is in a different module, because it has the code of an engine.

///|
/// The memory of a guest for a declaration that gives no limit, in mebibytes.
pub const DEFAULT_MEMORY_MIB : Int32 = 64

///|
/// The instructions of one call for a declaration that gives no limit.
pub const DEFAULT_INSTRUCTIONS : Int64 = 4000000000L

///|
/// The time of one call for a declaration that gives no limit, in
/// milliseconds.
pub const DEFAULT_DEADLINE_MS : Int32 = 60000

///|
/// The total time of the calls of one call port for a declaration that gives
/// no limit, in milliseconds.
pub const DEFAULT_TOTAL_MS : Int32 = 120000

///|
/// The most bytes that the module of an extension can have.
pub const MAX_MODULE_BYTES : Int32 = 67108864

///|
/// The limit of a host that a number is not.
#derive(Eq, Debug)
pub(all) enum HostLimitKind {
  /// The memory of the guest, in mebibytes.
  Memory
  /// The instructions of one call.
  Instructions
  /// The time of one call, in milliseconds.
  Deadline
  /// The total time of the calls of one call port, in milliseconds.
  TotalTime
}

///|
pub extend HostLimitKind with Eq::{equal, not_equal}

///|
pub extend HostLimitKind with @debug.Debug::{to_repr}

///|
/// Raised when a number is outside the range of a limit. It names the limit,
/// the number and the range.
#derive(Eq, Debug)
pub(all) suberror HostLimitError {
  InvalidHostLimit(
    limit~ : HostLimitKind,
    value~ : Int64,
    least~ : Int64,
    most~ : Int64,
  )
}

///|
pub extend HostLimitError with Eq::{equal, not_equal}

///|
pub extend HostLimitError with @debug.Debug::{to_repr}

///|
fn check_host_limit(
  limit : HostLimitKind,
  value : Int64,
  least : Int64,
  most : Int64,
) -> Unit raise HostLimitError {
  if value < least || value > most {
    raise InvalidHostLimit(limit~, value~, least~, most~)
  }
}

///|
/// The most memory that a guest can have, from 1 to 1024 mebibytes.
#derive(Eq, Compare, Debug)
pub struct MemoryCeiling {
  priv mebibytes : Int32
}

///|
pub extend MemoryCeiling with Eq::{equal, not_equal}

///|
pub extend MemoryCeiling with Compare::{compare}

///|
pub extend MemoryCeiling with @debug.Debug::{to_repr}

///|
/// Makes a memory limit, or raises when `mebibytes` is not from 1 to 1024.
pub fn MemoryCeiling::MemoryCeiling(
  mebibytes : Int32,
) -> MemoryCeiling raise HostLimitError {
  check_host_limit(Memory, mebibytes.to_int64(), 1L, 1024L)
  { mebibytes, }
}

///|
/// The default memory limit: 64 mebibytes.
pub fn MemoryCeiling::default() -> MemoryCeiling {
  { mebibytes: DEFAULT_MEMORY_MIB, }
}

///|
/// The limit in mebibytes.
pub fn MemoryCeiling::mebibytes(self : MemoryCeiling) -> Int32 {
  self.mebibytes
}

///|
/// The limit in pages of WebAssembly memory. A page has 65536 bytes, so a
/// mebibyte has 16 pages.
pub fn MemoryCeiling::pages(self : MemoryCeiling) -> Int32 {
  self.mebibytes * 16
}

///|
/// The most instructions that one call can run, from 1000000 to 20000000000.
#derive(Eq, Compare, Debug)
pub struct InstructionBudget {
  priv instructions : Int64
}

///|
pub extend InstructionBudget with Eq::{equal, not_equal}

///|
pub extend InstructionBudget with Compare::{compare}

///|
pub extend InstructionBudget with @debug.Debug::{to_repr}

///|
/// Makes an instruction limit, or raises when `instructions` is not from
/// 1000000 to 20000000000.
pub fn InstructionBudget::InstructionBudget(
  instructions : Int64,
) -> InstructionBudget raise HostLimitError {
  check_host_limit(Instructions, instructions, 1000000L, 20000000000L)
  { instructions, }
}

///|
/// The default instruction limit: 4000000000 instructions.
pub fn InstructionBudget::default() -> InstructionBudget {
  { instructions: DEFAULT_INSTRUCTIONS, }
}

///|
/// The number of instructions.
pub fn InstructionBudget::instructions(self : InstructionBudget) -> Int64 {
  self.instructions
}

///|
/// The most time that one call can take, from 100 to 300000 milliseconds.
#derive(Eq, Compare, Debug)
pub struct CallDeadline {
  priv milliseconds : Int32
}

///|
pub extend CallDeadline with Eq::{equal, not_equal}

///|
pub extend CallDeadline with Compare::{compare}

///|
pub extend CallDeadline with @debug.Debug::{to_repr}

///|
/// Makes a time limit for one call, or raises when `milliseconds` is not from
/// 100 to 300000.
pub fn CallDeadline::CallDeadline(
  milliseconds : Int32,
) -> CallDeadline raise HostLimitError {
  check_host_limit(Deadline, milliseconds.to_int64(), 100L, 300000L)
  { milliseconds, }
}

///|
/// The default time limit of one call: 60000 milliseconds.
pub fn CallDeadline::default() -> CallDeadline {
  { milliseconds: DEFAULT_DEADLINE_MS, }
}

///|
/// The limit in milliseconds.
pub fn CallDeadline::milliseconds(self : CallDeadline) -> Int32 {
  self.milliseconds
}

///|
/// The most time that the calls of one call port can take together, from
/// 1000 to 3600000 milliseconds.
#derive(Eq, Compare, Debug)
pub struct TotalCallTime {
  priv milliseconds : Int32
}

///|
pub extend TotalCallTime with Eq::{equal, not_equal}

///|
pub extend TotalCallTime with Compare::{compare}

///|
pub extend TotalCallTime with @debug.Debug::{to_repr}

///|
/// Makes a limit for the total time of a call port, or raises when
/// `milliseconds` is not from 1000 to 3600000.
pub fn TotalCallTime::TotalCallTime(
  milliseconds : Int32,
) -> TotalCallTime raise HostLimitError {
  check_host_limit(TotalTime, milliseconds.to_int64(), 1000L, 3600000L)
  { milliseconds, }
}

///|
/// The default total time of a call port: 120000 milliseconds.
pub fn TotalCallTime::default() -> TotalCallTime {
  { milliseconds: DEFAULT_TOTAL_MS, }
}

///|
/// The limit in milliseconds.
pub fn TotalCallTime::milliseconds(self : TotalCallTime) -> Int32 {
  self.milliseconds
}

///|
/// The limits that a host gives the calls of one extension: the memory of the
/// guest, the instructions and the time of one call, and the total time of
/// the calls of one call port.
#derive(Eq, Debug)
pub struct HostLimits {
  priv memory : MemoryCeiling
  priv instructions : InstructionBudget
  priv deadline : CallDeadline
  priv total : TotalCallTime
}

///|
pub extend HostLimits with Eq::{equal, not_equal}

///|
pub extend HostLimits with @debug.Debug::{to_repr}

///|
/// Makes the limits of a host. A limit that the caller does not give has its
/// default.
pub fn HostLimits::HostLimits(
  memory~ : MemoryCeiling = MemoryCeiling::default(),
  instructions~ : InstructionBudget = InstructionBudget::default(),
  deadline~ : CallDeadline = CallDeadline::default(),
  total~ : TotalCallTime = TotalCallTime::default(),
) -> HostLimits {
  { memory, instructions, deadline, total, }
}

///|
/// The default limits: 64 mebibytes, 4000000000 instructions, 60000
/// milliseconds for one call and 120000 milliseconds for a call port.
pub fn HostLimits::default() -> HostLimits {
  HostLimits()
}

///|
/// The limit for the memory of the guest.
pub fn HostLimits::memory(self : HostLimits) -> MemoryCeiling {
  self.memory
}

///|
/// The limit for the instructions of one call.
pub fn HostLimits::instructions(self : HostLimits) -> InstructionBudget {
  self.instructions
}

///|
/// The limit for the time of one call.
pub fn HostLimits::deadline(self : HostLimits) -> CallDeadline {
  self.deadline
}

///|
/// The limit for the total time of the calls of one call port.
pub fn HostLimits::total(self : HostLimits) -> TotalCallTime {
  self.total
}

///|
/// The rule that the text of a SHA-256 digest broke.
#derive(Eq, Debug)
pub(all) enum Sha256DigestRule {
  /// The text does not have 64 characters, or the hash does not have 32
  /// bytes.
  WrongLength
  /// A character is not a digit or a letter from `a` to `f`.
  InvalidCharacter
}

///|
pub extend Sha256DigestRule with Eq::{equal, not_equal}

///|
pub extend Sha256DigestRule with @debug.Debug::{to_repr}

///|
/// Raised when a text is not a SHA-256 digest. It names the text and the
/// rule.
#derive(Eq, Debug)
pub(all) suberror Sha256DigestError {
  InvalidSha256Digest(input~ : String, rule~ : Sha256DigestRule)
}

///|
pub extend Sha256DigestError with Eq::{equal, not_equal}

///|
pub extend Sha256DigestError with @debug.Debug::{to_repr}

///|
/// A SHA-256 digest: 64 hexadecimal digits with lower-case letters.
#derive(Eq, Compare, Hash, Debug)
pub struct Sha256Digest {
  priv text : String
}

///|
pub extend Sha256Digest with Eq::{equal, not_equal}

///|
pub extend Sha256Digest with Compare::{compare}

///|
pub extend Sha256Digest with Hash::{hash_combine}

///|
pub extend Sha256Digest with @debug.Debug::{to_repr}

///|
/// Parses a SHA-256 digest, or raises an error that names the text and the
/// first rule that it broke. An upper-case letter is not accepted, so one
/// digest has one text.
pub fn Sha256Digest::Sha256Digest(
  text : String,
) -> Sha256Digest raise Sha256DigestError {
  if text.length() != 64 {
    raise InvalidSha256Digest(input=text, rule=WrongLength)
  }
  for index in 0..<64 {
    let unit = text.code_unit_at(index).to_int()
    let hexadecimal = is_digit(unit) ||
      (unit >= 'a'.to_int() && unit <= 'f'.to_int())
    if !hexadecimal {
      raise InvalidSha256Digest(input=text, rule=InvalidCharacter)
    }
  }
  { text, }
}

///|
/// The digest of the 32 bytes of a SHA-256 hash, or an error when `hash` does
/// not have 32 bytes.
pub fn Sha256Digest::of_hash(
  hash : BytesView,
) -> Sha256Digest raise Sha256DigestError {
  let buf = StringBuilder()
  for index in 0..<hash.length() {
    let byte = hash[index].to_int()
    buf.write_char(hex_digit(byte >> 4))
    buf.write_char(hex_digit(byte & 0xF))
  }
  let text = buf.to_string()
  if hash.length() != 32 {
    raise InvalidSha256Digest(input=text, rule=WrongLength)
  }
  { text, }
}

///|
/// The text of the digest.
pub fn Sha256Digest::as_str(self : Sha256Digest) -> String {
  self.text
}

///|
pub impl Show for Sha256Digest with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// The module of an extension that a caller gives a host: the name of the
/// extension, the bytes of the WebAssembly module, the digest of the
/// declaration when it has one, and the limits.
pub struct ExtensionModule {
  name : ExtensionName
  bytes : Bytes
  digest : Sha256Digest?
  limits : HostLimits
}

///|
/// Makes the module of an extension. Without `digest` the host compares no
/// digest, and without `limits` the calls have the default limits.
pub fn ExtensionModule::ExtensionModule(
  name : ExtensionName,
  bytes : Bytes,
  digest? : Sha256Digest,
  limits~ : HostLimits = HostLimits::default(),
) -> ExtensionModule {
  { name, bytes, digest, limits, }
}

///|
/// A host of extensions: the code that loads the module of an extension and
/// gives its call port.
///
/// `load` raises no error. For a module that the host cannot load, the
/// answer is `Unavailable` with the reason. Each load makes a new instance
/// of the module, with a call port of its own.
pub(open) trait ExtensionHost {
  fn load(Self, ExtensionModule) -> ExtensionState
}
