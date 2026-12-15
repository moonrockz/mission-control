// Global document keydown subscription for Mission Control keyboard shortcuts.

///|
extern "js" fn is_typing_target(event : @dom.KeyboardEvent) -> Bool =
  #| (event) => {
  #|   const el = event.target;
  #|   if (!el || typeof el.tagName !== "string") return false;
  #|   const tag = el.tagName.toUpperCase();
  #|   return tag === "INPUT" || tag === "TEXTAREA" || tag === "SELECT" || !!el.isContentEditable;
  #| }

///|
extern "js" fn handles_escape(event : @dom.KeyboardEvent) -> Bool =
  #| event => event.key === "Escape" && (event.defaultPrevented || !!document.querySelector(":popover-open,dialog[open]"))

///|
priv suberror ShortcutKeys {
  ShortcutKeys((@state.Shortcut) -> @cmd.Cmd?)
}

///|
/// Subscribes to global keyboard shortcuts on `document`, calling
/// `prevent_default()` only for handled modified shortcuts.
pub fn on_shortcuts(
  command : (@state.Shortcut) -> @cmd.Cmd?,
  mac~ : Bool,
) -> @sub.Sub {
  @sub.custom_sub(
    "shortcuts",
    Local,
    ShortcutKeys(command),
    SubLoader((payload, scheduler) => {
      guard payload is ShortcutKeys(command) else { None }
      let current = Ref(command)
      let target = @dom.document().as_event_target()
      let listener : @dom.Listener = event => {
        if event.to_keyboard_event() is Some(event) &&
          !handles_escape(event) &&
          @state.Shortcut::of_key(
            key=event.key(),
            code=event.code(),
            ctrl=event.ctrl_key(),
            alt=event.alt_key(),
            meta=event.meta_key(),
            shift=event.shift_key(),
            composing=event.is_composing(),
            mac~,
            typing=is_typing_target(event),
          )
          is Some(shortcut) &&
          (current.val)(shortcut) is Some(cmd) {
          if !(shortcut is (DismissOverlay | SelectStrip(_))) {
            event.prevent_default()
          }
          if !event.repeat() {
            scheduler.add(cmd)
          }
        }
      }
      target.add_event_listener("keydown", listener)
      Some({
        unload: _ => target.remove_event_listener("keydown", listener),
        update_tagger: payload => {
          if payload is ShortcutKeys(command) {
            current.val = command
          }
        },
      })
    }),
  )
}
