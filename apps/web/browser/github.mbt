///|
/// No input event binds the password to a model or a history entry.
pub extern "js" fn take_github_token() -> String =
  #| () => {
  #|   const input = document.getElementById("mc-github-token");
  #|   if (!input || input.type !== "password") return "";
  #|   const value = input.value;
  #|   input.value = "";
  #|   return value;
  #| }
