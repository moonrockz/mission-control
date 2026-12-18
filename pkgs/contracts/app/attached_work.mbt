///|
/// Last known state of one contribution. An unobserved item has no assumed state.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum AttachedStatus {
  Unknown
  Open
  Closed
  Merged
}

///|
/// A distinct contribution to a milestone. The reference is for display only.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct AttachedWork {
  title : String
  reference : String
  source : String
  url : String?
  status : AttachedStatus
  pull_request : Bool
}
