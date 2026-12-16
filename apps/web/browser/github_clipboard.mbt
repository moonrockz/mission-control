///|
/// Keep the short code in the initiating view. A poll can refresh the timer
/// while a write is pending. Only the latest click on this prompt can finish.
pub fn copy_github_code(choice : @state.GitHubCopy) -> Unit {
  write_github_code(choice is CopyAndOpen)
}

///|
/// The prompt can stay mounted until the next animation frame after Cancel.
pub extern "js" fn retire_github_copy() -> Unit =
  #| () => {
  #|   const status = document.getElementById("mc-github-copy-status");
  #|   if (status) delete status._mcWrite;
  #| }

///|
extern "js" fn write_github_code(visit : Bool) -> Unit =
  #| visit => {
  #|   const panel = document.querySelector(".mc-setup #mc-github-approval");
  #|   const code = panel?.querySelector("#mc-github-code");
  #|   const status = panel?.querySelector("#mc-github-copy-status");
  #|   if (!code || !status || !code.textContent) return;
  #|   const value = code.textContent;
  #|   const click = status._mcWrite = {};
  #|   const current = () => status.isConnected && status._mcWrite === click &&
  #|     code.isConnected && code.textContent === value;
  #|   const failed = () => {
  #|     if (current()) status.textContent = "Could not copy. Enter the code manually on GitHub.";
  #|   };
  #|   status.textContent = "Copying…";
  #|   try {
  #|     navigator.clipboard.writeText(value).then(() => {
  #|       if (!current()) return;
  #|       status.textContent = visit
  #|         ? "Copied. If GitHub did not open, use the address above."
  #|         : "Copied.";
  #|       if (visit) {
  #|         try { window.open("https://github.com/login/device", "_blank", "noopener,noreferrer"); }
  #|         catch { status.textContent = "Copied. Open the address above in your browser."; }
  #|       }
  #|     }, failed);
  #|   } catch { failed(); }
  #| }
