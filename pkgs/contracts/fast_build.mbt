///|
priv enum FastChannel {
  Development
  Insider
}

///|
priv struct FastBuild {
  channel : FastChannel
  number : Int64
  commit : String
}

///|
fn parse_stamp(name : String, number : Int64, commit : String) -> FastBuild? {
  let channel = match name {
    "dev" => Development
    "insiders" => Insider
    _ => return None
  }
  guard number > 0L &&
    commit.length() == 40 &&
    commit.iter().all(c => c is ('0'..<='9' | 'a'..<='f')) else {
    return None
  }
  Some({ channel, number, commit, })
}

///|
fn FastBuild::runtime_channel(self : FastBuild) -> Channel {
  match self.channel {
    Development => Dev
    Insider => Insiders
  }
}

///|
fn describe_build(version : Version, stamp : FastBuild?) -> String {
  match stamp {
    None => version.to_string()
    Some(build) =>
      "\{version.to_string()} \{build.runtime_channel().name()}-\{build.number} \{build.commit}"
  }
}

///|
/// The version for display, including the identity of a fast-track build.
pub fn build_description() -> String {
  describe_build(version(), build_stamp)
}
