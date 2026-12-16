///|
/// Only a user gesture on the exact device page may leave the desktop app.
/// Return the fixed destination so the launcher never receives renderer input.
pub fn github_device_page(url : String, user_gesture~ : Bool) -> String? {
  let page = "https://github.com/login/device"
  if user_gesture && url == page {
    Some(page)
  } else {
    None
  }
}
