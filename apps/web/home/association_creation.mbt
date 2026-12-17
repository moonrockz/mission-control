///|
fn association_form(
  s : @state.Setup,
  r : @app.SetupReport,
  send : (@state.SetupEvent) -> @cmd.Cmd,
) -> @html.Html {
  let d = s.draft
  let a = d.association
  let fields = [
    setup_field(a.kind.label() + " name", d.product, v => send(Edit(Product(v)))),
  ]
  let available : Array[@app.ProductRef] = []
  let choices : Array[@app.ProductRef?] = [None]
  let names = ["Choose a Product or Product Suite"]
  if a.kind is Suite {
    fields.push(@html.h2("Member Products"))
  }
  for n in r.associations.nodes {
    guard n.item.source is Some(source) &&
      Some(source.target.workspace) == r.workspace.map(w => w.id) &&
      Some(source.target.project) == r.project.map(p => p.id) &&
      !(n.kind is Component) else {
      continue
    }
    let reference : @app.ProductRef = {
      title: n.item.name,
      bundle_label: source.bundle,
      document_path: source.document,
    }
    let label = n.kind.label() +
      " · " +
      n.item.name +
      " · " +
      source.bundle +
      source.document
    if a.kind is Suite && n.kind is Product {
      available.push(reference)
      fields.push(
        @html.label(class="mc-read-choice", [
          @html.input(
            input_type=Checkbox,
            checked=a.members.contains(reference),
            on_change=_ => send(Association(Member(reference))),
          ),
          @html.text(label),
        ]),
      )
    }
    if a.kind is Component {
      choices.push(Some(reference))
      names.push(label)
    }
  }
  // A refreshed catalog may no longer offer one of the reviewed documents.
  // Preserve the remaining inputs and let the user remove the old reference.
  let missing = a.members.filter(choice => !available.contains(choice))
  if a.kind is Suite {
    for choice in missing {
      fields.push(
        @html.div(class="mc-assoc-warning", [
          @html.p("Member changed or unavailable · " + choice.title),
          setup_button(
            "Remove " +
            choice.title +
            " · " +
            choice.bundle_label +
            choice.document_path,
            send(Association(Member(choice))),
          ),
        ]),
      )
    }
  }
  let missing_owner = a.kind is Component && !choices.contains(a.parent)
  if missing_owner {
    fields.push(
      @html.p(
        class="mc-assoc-warning",
        "The owner changed or is unavailable. Choose an owner again.",
      ),
    )
  }
  if a.kind is Component {
    fields.push(
      setup_choice(
        "Product or Product Suite",
        choices,
        if missing_owner {
          None
        } else {
          a.parent
        },
        value => {
          for i, candidate in choices {
            if candidate == value {
              return names[i]
            }
          }
          ""
        },
        v => send(Association(Parent(v))),
      ),
    )
  }
  let needs_selection = (a.kind is Suite && a.members.is_empty()) ||
    (a.kind is Component && a.parent is None)
  if needs_selection {
    fields.push(
      @html.p(
        if a.kind is Suite {
          "Select at least one member Product in this workspace. Create a Product first if needed."
        } else {
          "Select an owner in this workspace. Create a Product or Product Suite first if needed."
        },
      ),
    )
  }
  fields.push(
    setup_field(
      "Description (optional)",
      d.description,
      v => send(Edit(Description(v))),
      optional=true,
    ),
  )
  fields.push(
    setup_field(
      "Version (optional)",
      d.version,
      v => send(Edit(Version(v))),
      optional=true,
    ),
  )
  fields.push(
    @html.details([
      @html.summary("Studio placement · " + d.bundle + d.document_path()),
      setup_field(
        "Bundle directory",
        d.bundle,
        v => send(Edit(Bundle(v))),
        path=true,
      ),
      setup_field(
        "Document path",
        d.document,
        v => send(Edit(Document(v))),
        optional=true,
        path=true,
      ),
      @html.p("Leave the path empty to use " + d.document_path() + "."),
    ]),
  )
  fields.push(
    @html.div(class="mc-assoc-footer", [
      setup_button("Cancel", send(Association(EditLinks))),
      @rui.button(
        type_="submit",
        class="primary",
        disabled=s.pending ||
          needs_selection ||
          missing_owner ||
          (a.kind is Suite && !missing.is_empty()) ||
          !r.associations.writable,
        "Preview files",
      ),
    ]),
  )
  @html.form(class="section", on_submit=send(Association(Preview)), fields)
}

///|
fn association_preview(
  s : @state.Setup,
  review : @app.ReviewedCreation,
  send : (@state.SetupEvent) -> @cmd.Cmd,
) -> @html.Html {
  let fields = [
    @html.p(
      "Creating files changes this checkout. You’ll review the Project links separately.",
    ),
  ]
  match review.preview {
    Unavailable(reason) =>
      fields.push(@html.p(class="mc-assoc-warning", reason))
    Available(
      markdown~,
      target_bundle~,
      target_path~,
      additional_files~,
      findings~,
    ) => {
      if review.index_text is Some(index) &&
        additional_files.get(0) is Some(file) {
        fields.push(
          @html.details(open=true, [@html.summary(file), @html.pre(index)]),
        )
      }
      fields.push(
        @html.details(open=true, [
          @html.summary(target_bundle + target_path),
          @html.pre(markdown),
        ]),
      )
      for finding in findings {
        fields.push(@html.p(finding.message))
      }
    }
  }
  fields.push(
    @html.div(class="mc-assoc-footer", [
      setup_button("Edit", send(Association(Revise))),
      @rui.button(
        type_="button",
        class="primary",
        disabled=s.pending ||
          s.problem is Some(_) ||
          review.preview is Unavailable(_),
        on_click=send(Association(WriteFiles)),
        "Create files",
      ),
    ]),
  )
  @html.div(class="section", fields)
}
