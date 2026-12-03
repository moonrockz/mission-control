// The command palette: one list of the actions, which a user searches and runs from the
// keyboard. The component is `command_dialog` of `rui` (design UI-2).

///|
/// The key press opens the palette: Ctrl+K or Ctrl+Shift+P, and on macOS Cmd+K or
/// Cmd+Shift+P. `composing` is true for a key of an input method. `alt` is necessary
/// because AltGr is Ctrl+Alt on Windows, and AltGr+K types a character on some
/// keyboards.
pub fn opens_palette(
  key~ : String,
  ctrl~ : Bool,
  alt~ : Bool,
  meta~ : Bool,
  shift~ : Bool,
  composing~ : Bool,
  mac~ : Bool,
) -> Bool {
  let (command, other) = if mac { (meta, ctrl) } else { (ctrl, meta) }
  guard command && !other && !alt && !composing else { false }
  // Caps Lock and Shift give an upper case letter.
  match key {
    "k" | "K" => !shift
    "p" | "P" => shift
    _ => false
  }
}

///|
/// The first shortcut of the palette, for the user.
fn shortcut_text(mac~ : Bool) -> String {
  if mac {
    "⌘K"
  } else {
    "Ctrl+K"
  }
}

///|
/// The shortcuts of the palette, in the form of the attribute `aria-keyshortcuts`.
fn aria_shortcuts(mac~ : Bool) -> String {
  if mac {
    "Meta+K Meta+Shift+P"
  } else {
    "Control+K Control+Shift+P"
  }
}

///|
priv suberror PaletteKeys {
  PaletteKeys(() -> @cmd.Cmd)
}

///|
/// Sends the command when the user presses a shortcut of the palette, also when a text
/// field has the focus or no element has it. The browser then does not use the shortcut
/// for itself. `@sub.on_key_down` cannot do this, because it does not give the event.
fn on_palette_keys(command : () -> @cmd.Cmd, mac~ : Bool) -> @sub.Sub {
  @sub.custom_sub(
    "palette-keys",
    Local,
    PaletteKeys(command),
    SubLoader((payload, scheduler) => {
      guard payload is PaletteKeys(command) else { None }
      let current = Ref(command)
      let target = @dom.document().as_event_target()
      let listener : @dom.Listener = event => {
        if event.to_keyboard_event() is Some(event) &&
          opens_palette(
            key=event.key(),
            ctrl=event.ctrl_key(),
            alt=event.alt_key(),
            meta=event.meta_key(),
            shift=event.shift_key(),
            composing=event.is_composing(),
            mac~,
          ) {
          event.prevent_default()
          scheduler.add((current.val)())
        }
      }
      target.add_event_listener("keydown", listener)
      let stop_keys = delay_palette_keys(PaletteElement.id())
      let stop_pointer = ignore_resting_pointer(PaletteElement.id())
      Some({
        unload: _ => {
          target.remove_event_listener("keydown", listener)
          stop_keys()
          stop_pointer()
        },
        update_tagger: payload => {
          if payload is PaletteKeys(command) {
            current.val = command
          }
        },
      })
    }),
  )
}

///|
/// Gives the keys of the list to the palette with this ID after the next change of the
/// page, one key for each change. The function that it returns ends this.
///
/// The component of `rui` uses the state of the last change. A user can type a word and
/// press Enter before the page changes, and Enter then runs an action that does not have
/// the word.
extern "js" fn delay_palette_keys(id : String) -> () -> Unit =
  #| (id) => {
  #|   const keys = ["Enter", "ArrowDown", "ArrowUp", "Home", "End"];
  #|   const delayed = new WeakSet();
  #|   let turn = Promise.resolve();
  #|   const listener = (event) => {
  #|     const { target } = event;
  #|     if (delayed.has(event) || event.isComposing || !keys.includes(event.key)) return;
  #|     if (!(target instanceof Element) || !target.closest(`#${id}`)) return;
  #|     event.preventDefault();
  #|     event.stopPropagation();
  #|     turn = turn.then(() => new Promise(requestAnimationFrame)).then(() => {
  #|       if (!target.isConnected) return;
  #|       const again = new KeyboardEvent(event.type, event);
  #|       delayed.add(again);
  #|       target.dispatchEvent(again);
  #|     });
  #|   };
  #|   document.addEventListener("keydown", listener, true);
  #|   return () => document.removeEventListener("keydown", listener, true);
  #| }

///|
/// Keeps the selection of the palette with this ID when the list moves below a pointer
/// that does not move. The browser also tells this as `mouseenter`, and Enter would then
/// run the action that is by accident below the pointer. The function that it returns
/// ends this.
extern "js" fn ignore_resting_pointer(id : String) -> () -> Unit =
  #| (id) => {
  #|   let x, y;
  #|   const moved = (event) => { x = event.clientX; y = event.clientY; };
  #|   const entered = (event) => {
  #|     // For a pointer that moves, this event comes before `mousemove`.
  #|     if (event.clientX !== x || event.clientY !== y) return;
  #|     if (event.target instanceof Element && event.target.closest(`#${id}`)) {
  #|       event.stopPropagation();
  #|     }
  #|   };
  #|   document.addEventListener("mousemove", moved, true);
  #|   document.addEventListener("mouseenter", entered, true);
  #|   return () => {
  #|     document.removeEventListener("mousemove", moved, true);
  #|     document.removeEventListener("mouseenter", entered, true);
  #|   };
  #| }

///|
/// A text that changes when the content of the palette changes, but not when the user
/// types. The content has a new component of `rui` for each text.
fn palette_key(model : Model) -> String {
  guard model.dialog is Palette(_) else { "" }
  let parts = [connection_text(model.connection)]
  for action in actions(model) {
    parts.push(action.title())
    if action is OpenProject(project) {
      parts.push(project.id.to_int().to_string())
      parts.push(project.path)
      parts.push(project.parent.unwrap_or(""))
      parts.push(if project.folder is Missing { folder_not_found } else { "" })
    }
  }
  // As JSON, so that two lists of parts never give the same text.
  ToJson::to_json(parts).stringify()
}

///|
/// The palette. Its element is always in the page, and it has content only while the
/// palette is open.
///
/// The component of `rui` keeps the text and the selection, and it cannot show a new
/// list of actions. So there is a new component for a new list, and it gets the text
/// that the user typed.
fn palette(
  model : @rabbita.Val[Model],
  emit : @cmd.Emit[Msg],
) -> @rabbita.Val[@html.Html] {
  model.switch_by(
    model => {
      let query = match model.dialog {
        Palette(query~) => Some(query)
        _ => None
      }
      @rui.command_dialog(
        id=PaletteElement.id(),
        default_query=query.unwrap_or(""),
        filter=finds,
        // `step` closes the palette before the action, and not for a disabled one.
        close_on_select=false,
        aria_label="Command palette",
        on_query_change=@cmd.Emit(query => emit(PaletteTyped(query))),
        on_close=@cmd.Emit(_ => emit(DialogClosed(PaletteElement))),
        style=[
          "width:min(calc(100% - 2rem),36rem);margin:min(12dvh,6rem) auto auto;max-height:calc(100dvh - 2 * min(12dvh,6rem))",
        ],
        scope => {
          if query is Some(_) {
            palette_content(scope, model, emit)
          } else {
            @html.nothing
          }
        },
      )
    },
    by=palette_key,
  )
}

///|
/// The ID of the text that says why some actions are disabled.
let palette_note_id : String = "palette-note"

///|
fn palette_content(
  scope : @rui.CommandScope,
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let actions = actions(model)
  let query = @rui.command_query(scope)
  let group = (group : ActionGroup, heading) => {
    let members = actions.filter(action => action.group() == group)
    let found = members.any(action => {
      finds(query, action.title(), action.search_words())
    })
    @rui.command_group(
      scope~,
      heading~,
      // `rui` must see each item, so a group with no result is there but not visible.
      style=[if found { "" } else { "display:none" }],
      members.map(action => palette_item(scope, action, model, emit)),
    )
  }
  let note = if actions.all(action => action.enabled(model)) {
    ""
  } else {
    "\{connection_text(model.connection)} The disabled commands need the server."
  }
  @html.fragment([
    @rui.command_input(
      scope~,
      placeholder="Find a project or a command",
      aria_label="Find a project or a command",
      attrs=@html.Attrs::build()
        .autofocus(true)
        .spellcheck(false)
        .autocapitalize("off")
        .aria_describedby(palette_note_id),
      style=["height:2.25rem;background:var(--rui-input-background)"],
    ),
    // The status bar is behind the palette, so a screen reader does not read it.
    @html.p(
      id=palette_note_id,
      style=[
        text_style,
        "font-size:0.8125rem",
        if note.is_empty() {
          ""
        } else {
          "padding:0.5rem 0.75rem 0.25rem"
        },
      ],
      attrs=@html.Attrs::build().role("status"),
      note,
    ),
    @rui.command_list(
      scope~,
      aria_label="Projects and commands",
      style=["max-height:min(24rem,55dvh)"],
      [group(Projects, "Projects"), group(Commands, "Commands")],
    ),
    @rui.command_empty(scope~, "No command found"),
  ])
}

///|
fn palette_item(
  scope : @rui.CommandScope,
  action : Action,
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  @rui.command_item(
    scope~,
    value=action.title(),
    keywords=action.search_words(),
    disabled=!action.enabled(model),
    on_click=emit(ActionChosen(action)),
    match action {
      OpenProject(project) => project_lines(project)
      AddProject | RemoveProject(_) | StopApp => @html.text(action.title())
    },
  )
}
