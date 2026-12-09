///|
fn launch() -> Unit = "env" "launch"

///|
/// Calls a function of the machine, and then gives an outline without parts.
#export_name("outline_v1")
pub fn outline_v1() -> Int32 {
  launch()
  @guest.reply_text("{\"parts\":[]}")
  0
}
