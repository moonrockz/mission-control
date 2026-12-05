// Pure Rabbita dialog view for the floating Reconnect dialog.

///|
fn enabled_attrs(enabled : Bool) -> @html.Attrs {
  let attrs = @html.Attrs::build()
  if enabled {
    attrs
  } else {
    attrs.aria_disabled("true")
  }
}

///|
fn reconnect_digit_box(
  index : Int32,
  value : String,
  busy : Bool,
  invalid : Bool,
  on_digit_typed : (Int32, String) -> @cmd.Cmd,
  on_digit_backspace : (Int32) -> @cmd.Cmd,
  on_digit_focused : (Int32) -> @cmd.Cmd,
) -> @html.Html {
  let attrs = @html.Attrs::build()
    .aria_label("Access code digit \{index + 1} of 8")
    .attribute("inputmode", "numeric")
    .attribute("autocomplete", if index == 0 { "one-time-code" } else { "off" })
    .data_set("filled", (!value.is_empty()).to_string())
    .aria_invalid(invalid.to_string())
    .spellcheck(false)
    .on_keydown(event => {
      let key = event.key()
      if key == "Backspace" {
        event.prevent_default()
        on_digit_backspace(index)
      } else if key == "ArrowLeft" && index > 0 {
        event.prevent_default()
        on_digit_focused(index - 1)
      } else if key == "ArrowRight" && index < 7 {
        event.prevent_default()
        on_digit_focused(index + 1)
      } else {
        @cmd.none
      }
    })
  @html.input(
    id=reconnect_digit_id(index),
    class="mc-otp-box",
    value~,
    read_only=busy,
    autofocus=index == 0,
    attrs~,
    on_input=@cmd.Emit(text => on_digit_typed(index, text)),
  )
}

///|
fn reconnect_form(
  draft : ReconnectDraft,
  instance : @app.InstanceName,
  origin : String,
  on_digit_typed : (Int32, String) -> @cmd.Cmd,
  on_digit_backspace : (Int32) -> @cmd.Cmd,
  on_digit_focused : (Int32) -> @cmd.Cmd,
  on_raw_typed : (String) -> @cmd.Cmd,
  on_mode_chosen : (ReconnectMode) -> @cmd.Cmd,
  on_submit : @cmd.Cmd,
  on_cancel : @cmd.Cmd,
) -> @html.Html {
  let cmd = token_command(instance)
  let busy = draft.state() is Submitting
  let failed = draft.state() is Failed(_)
  let can_submit = !busy && draft.submission(origin) is Some(_)
  let note = match draft.state() {
    Failed(text) =>
      @rui.field_error(
        id="reconnect-error",
        style=["overflow-wrap:anywhere;text-align:center"],
        text,
      )
    Idle | Submitting =>
      @rui.field_description(
        id="reconnect-help",
        style=["text-align:center"],
        match draft.mode() {
          CodeBoxes =>
            "Tip: paste the 8-digit code from your clipboard directly into the first box."
          RawToken =>
            "Paste an access token or full http://127.0.0.1:…/?access_token=… link."
        },
      )
  }
  let input_area = match draft.mode() {
    CodeBoxes => {
      let digits = draft.digits()
      let first_group : Array[@html.Html] = []
      for i = 0; i < 4; i = i + 1 {
        first_group.push(
          reconnect_digit_box(
            i,
            digits[i],
            busy,
            failed,
            on_digit_typed,
            on_digit_backspace,
            on_digit_focused,
          ),
        )
      }
      let second_group : Array[@html.Html] = []
      for i = 4; i < 8; i = i + 1 {
        second_group.push(
          reconnect_digit_box(
            i,
            digits[i],
            busy,
            failed,
            on_digit_typed,
            on_digit_backspace,
            on_digit_focused,
          ),
        )
      }
      @html.div(
        class="mc-otp-row",
        attrs=@html.Attrs::build()
          .role("group")
          .aria_label("8-digit access code"),
        [
          @html.div(class="mc-otp-group", first_group),
          @html.span(
            class="mc-otp-dash",
            attrs=@html.Attrs::build().aria_hidden("true"),
            "—",
          ),
          @html.div(class="mc-otp-group", second_group),
        ],
      )
    }
    RawToken =>
      @rui.input(
        id=reconnect_raw_input_id,
        value=draft.raw_token(),
        placeholder="Access token or http://127.0.0.1:…/?access_token=…",
        read_only=busy,
        invalid=failed,
        autofocus=true,
        auto_complete="off",
        on_input=@cmd.Emit(on_raw_typed),
        attrs=@html.Attrs::build()
          .aria_label("Access token or launch link")
          .spellcheck(false)
          .autocapitalize("off"),
        style=["width:100%;font-family:var(--mc-mono);font-size:0.8125rem"],
      )
  }
  @html.form(on_submit~, [
    @rui.dialog_header([
      @rui.dialog_title(id="reconnect-title", "Reconnect to Mission Control"),
      @rui.dialog_description([
        @html.text("Run "),
        @html.code(
          style=[
            "padding:0.125rem 0.375rem;border-radius:0.25rem;background:var(--rui-muted);color:var(--rui-foreground);font-family:var(--mc-mono);font-size:0.75rem;white-space:nowrap",
          ],
          cmd,
        ),
        @html.text(" to generate and copy an 8-digit access code."),
      ]),
    ]),
    @html.div(
      style=[
        "display:flex;flex-direction:column;gap:0.75rem;padding-block:0.25rem",
      ],
      [
        @html.div(
          style=["display:flex;justify-content:center"],
          @html.div(
            class="mc-seg",
            attrs=@html.Attrs::build()
              .role("group")
              .aria_label("Reconnect input mode"),
            [
              @html.button(
                type_="button",
                class=if draft.mode() is CodeBoxes {
                  "mc-seg-btn active"
                } else {
                  "mc-seg-btn"
                },
                attrs=enabled_attrs(!busy).aria_pressed(
                  (draft.mode() is CodeBoxes).to_string(),
                ),
                on_click=on_mode_chosen(CodeBoxes),
                "Access code",
              ),
              @html.button(
                type_="button",
                class=if draft.mode() is RawToken {
                  "mc-seg-btn active"
                } else {
                  "mc-seg-btn"
                },
                attrs=enabled_attrs(!busy).aria_pressed(
                  (draft.mode() is RawToken).to_string(),
                ),
                on_click=on_mode_chosen(RawToken),
                "Token or link",
              ),
            ],
          ),
        ),
        input_area,
        note,
      ],
    ),
    @rui.dialog_footer([
      @rui.button(type_="button", variant=Outline, on_click=on_cancel, "Cancel"),
      @rui.button(
        type_="submit",
        attrs=enabled_attrs(can_submit),
        if busy {
          "Reconnecting…"
        } else {
          "Reconnect"
        },
      ),
    ]),
  ])
}

///|
/// Renders the floating Reconnect dialog using explicit callbacks and zero FFI.
pub fn reconnect_dialog_view(
  dialog_id~ : String,
  draft : ReconnectDraft?,
  instance~ : @app.InstanceName,
  origin~ : String,
  on_digit_typed~ : (Int32, String) -> @cmd.Cmd,
  on_digit_backspace~ : (Int32) -> @cmd.Cmd,
  on_digit_focused~ : (Int32) -> @cmd.Cmd,
  on_raw_typed~ : (String) -> @cmd.Cmd,
  on_mode_chosen~ : (ReconnectMode) -> @cmd.Cmd,
  on_submit~ : @cmd.Cmd,
  on_cancel~ : @cmd.Cmd,
  on_close~ : @cmd.Cmd,
) -> @html.Html {
  @rui.dialog(
    id=dialog_id,
    closedby="closerequest",
    on_close=@cmd.Emit(_ => on_close),
    attrs=@html.Attrs::build().aria_labelledby("reconnect-title"),
    style=["width:min(calc(100% - 2rem),31rem)"],
    match draft {
      Some(draft) =>
        reconnect_form(
          draft, instance, origin, on_digit_typed, on_digit_backspace, on_digit_focused,
          on_raw_typed, on_mode_chosen, on_submit, on_cancel,
        )
      None => @html.nothing
    },
  )
}
