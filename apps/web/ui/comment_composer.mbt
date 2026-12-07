// The inline composer of a new comment (UI-3 of the change
// `rename-notes-to-comments`): below the last selected line of the Source view
// for a comment on a range, and at the end of a card of a Structured view for a
// comment on the whole document.

///|
/// The DOM id of the text field of the open inline composer. Only one composer
/// is open.
pub let composer_input_id : String = "mc-comment-composer-input"

///|
/// What an inline composer shows.
#derive(Eq, Debug)
pub(all) struct ComposerView {
  /// The selected text, for a comment on a range. `None` for a comment on the
  /// whole document.
  quote : String?
  text : String
  /// The refusal of the server, as text for people.
  error : String?
  /// A comments command that writes waits for the server.
  writing : Bool
}

///|
pub extend ComposerView with Eq::{equal, not_equal}

///|
pub extend ComposerView with @debug.Debug::{to_repr}

///|
/// The inline composer: the quote of a range, the text field, the refusal of
/// the server, `Cancel` and `Add comment`.
pub fn inline_composer(
  view : ComposerView,
  on : (CommentAction) -> @cmd.Cmd,
) -> @html.Html {
  let on_range = view.quote is Some(_)
  let can_send = !view.writing && !view.text.trim().is_empty()
  let submit = if on_range {
    RangeCommentSubmitted
  } else {
    NewCommentSubmitted
  }
  @html.form(
    class="mc-inline-composer",
    attrs=@html.Attrs::build().aria_label(
      if on_range {
        "New comment on the selected text"
      } else {
        "New comment on this document"
      },
    ),
    on_submit=if can_send { on(submit) } else { @cmd.none },
    [
      match view.quote {
        Some(quote) => @html.blockquote(class="mc-comment-quote", quote)
        None => @html.nothing
      },
      @rui.textarea(
        id=composer_input_id,
        class="mc-comment-input",
        rows=2,
        value=view.text,
        placeholder=if on_range {
          "Write a comment on the selected text"
        } else {
          "Write a comment on this document"
        },
        attrs=@html.Attrs::build().aria_label("Text of the new comment"),
        on_input=@cmd.Emit(text => {
          on(
            if on_range {
              RangeCommentTyped(text)
            } else {
              NewCommentTyped(text)
            },
          )
        }),
      ),
      match view.error {
        Some(message) =>
          @html.p(
            class="mc-comment-error",
            attrs=@html.Attrs::build().role("alert"),
            message,
          )
        None => @html.nothing
      },
      @html.div(class="mc-inline-composer-row", [
        @rui.button(
          variant=Ghost,
          size=Sm,
          type_="button",
          on_click=on(ComposerCancelled),
          "Cancel",
        ),
        @rui.button(
          size=Sm,
          type_="submit",
          attrs=enabled_attrs(can_send),
          if view.writing {
            "Saving…"
          } else {
            "Add comment"
          },
        ),
      ]),
    ],
  )
}

///|
/// The add-comment controls of the cards of a Structured view: a comment on a
/// card is a comment on the whole document, because the text of a rendered card
/// has no source offsets.
pub(all) struct CardComments {
  /// The id of the card with the open composer, and the form of the composer.
  composer : (String, @html.Html)?
  /// Opens the composer of the card with this id.
  on_open : (String) -> @cmd.Cmd
}

///|
/// The add-comment control in the header of the card `card` with the title
/// `title`.
pub fn card_comment_button(
  comments : CardComments,
  card : String,
  title : String,
) -> @html.Html {
  let open = comments.composer is Some((at, _)) && at == card
  @html.button(
    class="mc-card-comment-btn",
    type_="button",
    attrs=@html.Attrs::build()
      .aria_label("Add a comment on the document from \{title}")
      .aria_expanded(open.to_string()),
    on_click=(comments.on_open)(card),
    [@assets.decorative_icon(MessageSquare, size=Xs), @html.span("Comment")],
  )
}

///|
/// The composer at the end of the card `card` when it is open there, or else
/// nothing.
pub fn card_composer(comments : CardComments, card : String) -> @html.Html {
  match comments.composer {
    Some((at, form)) if at == card =>
      @html.div(class="mc-card-composer", [form])
    _ => @html.nothing
  }
}

///|
/// The add-comment controls of the cards of a document, or `None` when the
/// document cannot have comments. `composer` is the card with the open composer
/// and what the composer shows.
pub fn card_comments(
  composer : (String, ComposerView)?,
  enabled~ : Bool,
  on : (CommentAction) -> @cmd.Cmd,
) -> CardComments? {
  guard enabled else { return None }
  Some({
    composer: composer.map(pair => (pair.0, inline_composer(pair.1, on))),
    on_open: card => on(CardComposerOpened(card)),
  })
}
