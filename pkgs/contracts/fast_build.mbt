///|
/// A release channel that ships fast-track builds outside `release.yml`.
#derive(Eq, Hash, Debug)
pub(all) enum FastTrackChannel {
  Dev
  Insiders
}

///|
/// The lowercase name of a fast-track channel.
pub fn FastTrackChannel::name(self : FastTrackChannel) -> String {
  match self {
    Dev => "dev"
    Insiders => "insiders"
  }
}

///|
/// Converts a fast-track channel to the general runtime `Channel`.
pub fn FastTrackChannel::to_channel(self : FastTrackChannel) -> Channel {
  match self {
    Dev => Dev
    Insiders => Insiders
  }
}

///|
/// Parses a lowercase fast-track channel name (`dev` or `insiders`).
pub fn FastTrackChannel::FastTrackChannel(
  text : String,
) -> FastTrackChannel raise FastBuildError {
  match text {
    "dev" => Dev
    "insiders" => Insiders
    _ => raise InvalidChannel(text)
  }
}

///|
/// Parses a lowercase fast-track channel name (`dev` or `insiders`).
pub fn FastTrackChannel::parse(text : String) -> FastTrackChannel? {
  Some(FastTrackChannel::FastTrackChannel(text)) catch {
    _ => None
  }
}

///|
/// Raised when raw build metadata does not form a valid fast-track build identity.
#derive(Eq, Debug)
pub(all) suberror FastBuildError {
  InvalidChannel(String)
  InvalidNumber(Int64)
  InvalidCommit(String)
  InvalidFormat(String)
}

///|
/// The channel, positive sequence number, and full Git commit of a fast-track build.
#derive(Eq, Hash, Debug)
pub struct FastBuildIdentity {
  priv channel : FastTrackChannel
  priv number : Int64
  priv commit : String
}

///|
/// Constructs a validated fast-track build identity.
pub fn FastBuildIdentity::FastBuildIdentity(
  channel : FastTrackChannel,
  number : Int64,
  commit : String,
) -> FastBuildIdentity raise FastBuildError {
  guard number > 0L else { raise InvalidNumber(number) }
  guard commit.length() == 40 &&
    commit.iter().all(c => c is ('0'..<='9' | 'a'..<='f')) else {
    raise InvalidCommit(commit)
  }
  { channel, number, commit, }
}

///|
/// The fast-track channel of this build.
pub fn FastBuildIdentity::channel(self : FastBuildIdentity) -> FastTrackChannel {
  self.channel
}

///|
/// The monotonic positive build number within the channel.
pub fn FastBuildIdentity::number(self : FastBuildIdentity) -> Int64 {
  self.number
}

///|
/// The 40-character lowercase Git commit SHA of this build.
pub fn FastBuildIdentity::commit(self : FastBuildIdentity) -> String {
  self.commit
}

///|
/// The GitHub release tag of this build, such as `insiders-42`.
pub fn FastBuildIdentity::tag(self : FastBuildIdentity) -> String {
  "\{self.channel.name()}-\{self.number}"
}

///|
/// Complete build identity of a Mission Control binary or server.
#derive(Eq, Debug)
pub struct BuildIdentity {
  priv version : Version
  priv fast : FastBuildIdentity?
}

///|
/// Identity of a stable or unstamped source build.
pub fn BuildIdentity::stable(version : Version) -> BuildIdentity {
  { version, fast: None, }
}

///|
/// Identity of a stamped fast-track build.
pub fn BuildIdentity::fast_track(
  version : Version,
  fast : FastBuildIdentity,
) -> BuildIdentity {
  { version, fast: Some(fast), }
}

///|
/// The source version of the build.
pub fn BuildIdentity::version(self : BuildIdentity) -> Version {
  self.version
}

///|
/// The embedded fast-track identity, if any.
pub fn BuildIdentity::fast(self : BuildIdentity) -> FastBuildIdentity? {
  self.fast
}

///|
/// The channel of this build (`Stable` when unstamped).
pub fn BuildIdentity::channel(self : BuildIdentity) -> Channel {
  match self.fast {
    None => Stable
    Some(fast) => fast.channel.to_channel()
  }
}

///|
/// Formats the build identity for CLI output and metadata transport.
pub fn BuildIdentity::to_string(self : BuildIdentity) -> String {
  match self.fast {
    None => self.version.to_string()
    Some(fast) => "\{self.version.to_string()} \{fast.tag()} \{fast.commit()}"
  }
}

///|
fn parse_positive_int64(text : String) -> Int64? {
  guard !text.is_empty() &&
    text.length() <= 18 &&
    !(text.length() > 1 && text.has_prefix("0")) &&
    text.iter().all(c => c is ('0'..<='9')) else {
    return None
  }
  let mut acc = 0L
  for c in text {
    acc = acc * 10L + (c.to_int() - '0'.to_int()).to_int64()
  }
  if acc > 0L {
    Some(acc)
  } else {
    None
  }
}

///|
/// Parses a formatted build identity such as `0.19.0` or
/// `0.19.0 insiders-42 <40-hex-sha>`.
pub fn BuildIdentity::parse(
  text : String,
) -> BuildIdentity raise FastBuildError {
  let parts = text.trim().split(" ").filter(s => !s.is_empty()).collect()
  match parts {
    [ver_text] =>
      BuildIdentity::stable(
        Version::Version(ver_text.to_owned()) catch {
          _ => raise InvalidFormat(text)
        },
      )
    [ver_text, tag_text, commit_text] => {
      let ver = Version::Version(ver_text.to_owned()) catch {
        _ => raise InvalidFormat(text)
      }
      guard tag_text.split_once("-") is Some((ch_text, num_text)) else {
        raise InvalidFormat(text)
      }
      let channel = FastTrackChannel::FastTrackChannel(ch_text.to_owned())
      guard parse_positive_int64(num_text.to_owned()) is Some(n) else {
        raise InvalidFormat(text)
      }
      let fast = FastBuildIdentity(channel, n, commit_text.to_owned())
      BuildIdentity::fast_track(ver, fast)
    }
    _ => raise InvalidFormat(text)
  }
}

///|
priv struct FastBuild {
  identity : FastBuildIdentity
}

///|
fn parse_stamp(name : String, number : Int64, commit : String) -> FastBuild? {
  guard FastTrackChannel::parse(name) is Some(channel) else { return None }
  let identity = FastBuildIdentity(channel, number, commit) catch {
    _ => return None
  }
  Some({ identity, })
}

///|
fn FastBuild::runtime_channel(self : FastBuild) -> Channel {
  self.identity.channel.to_channel()
}

///|
fn describe_build(version : Version, stamp : FastBuild?) -> String {
  match stamp {
    None => BuildIdentity::stable(version).to_string()
    Some(build) =>
      BuildIdentity::fast_track(version, build.identity).to_string()
  }
}

///|
/// The embedded build identity of this binary.
pub fn BuildIdentity::current() -> BuildIdentity {
  match build_stamp {
    None => BuildIdentity::stable(version())
    Some(build) => BuildIdentity::fast_track(version(), build.identity)
  }
}

///|
/// The version for display, including the identity of a fast-track build.
pub fn build_description() -> String {
  describe_build(version(), build_stamp)
}

///|
pub extend FastTrackChannel with Eq::{not_equal, equal}

///|
pub extend FastTrackChannel with Hash::{hash, hash_combine}

///|
pub extend FastTrackChannel with @debug.Debug::{to_repr}

///|
pub extend FastBuildError with Eq::{not_equal, equal}

///|
pub extend FastBuildError with @debug.Debug::{to_repr}

///|
pub extend FastBuildIdentity with Eq::{not_equal, equal}

///|
pub extend FastBuildIdentity with Hash::{hash, hash_combine}

///|
pub extend FastBuildIdentity with @debug.Debug::{to_repr}

///|
pub extend BuildIdentity with Eq::{not_equal, equal}

///|
pub extend BuildIdentity with @debug.Debug::{to_repr}
