///|
/// Gives no fact for each request.
#export_name("classify_v1")
pub fn classify_v1() -> Int32 {
  @guest.reply_text("{\"facts\":[]}")
  0
}
