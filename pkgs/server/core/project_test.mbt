///|
fn project_time(value : Int64) -> @app.UnixMillis {
  @app.UnixMillis::UnixMillis(value) catch {
    _ => abort("bad test time")
  }
}

///|
fn project_id(value : Int32) -> @app.ProjectId {
  @app.ProjectId::ProjectId("urn:mc:proj:item-\{value}") catch {
    _ => abort("bad test project ID")
  }
}

///|
fn project_folder(text : String, platform : @core.Platform) -> @core.FolderPath {
  @core.FolderPath::FolderPath(text, platform) catch {
    _ => abort("bad test folder")
  }
}

///|
test "adding, deduplicating, opening and removing plain-folder projects" {
  let empty = @core.ProjectList::empty()
  let docs = project_folder("/code/docs", Linux)
  let notes = project_folder("/code/notes", Linux)
  let (one, first, first_add) = empty.add(docs, project_time(1764720000000L))
  assert_eq(first_add, New)
  assert_true(first.id.to_string().has_prefix("urn:mc:proj:docs-"))
  assert_eq(first.title.to_string(), "docs")
  assert_eq(first.caption, None)
  assert_eq(first.opened, None)
  // Adding the same folder with another spelling returns Existing.
  let (same, again, dup) = one.add(
    project_folder("/code/x/../docs/", Linux),
    project_time(1764720001000L),
  )
  assert_eq(dup, AlreadyListed)
  assert_eq(same, one)
  assert_eq(again, first)
  let (two, second, _) = one.add(notes, project_time(1764720002000L))
  assert_eq(two.entries().length(), 2)
  assert_true(first.id != second.id)
  let (opened, opened_entry) = two.open(first.id, project_time(1764723600000L))
  assert_eq(opened_entry.opened, Some(project_time(1764723600000L)))
  let (rest, removed) = opened.remove(first.id)
  assert_eq(removed.id, first.id)
  assert_eq(rest.entries().length(), 1)
  // Removing and re-adding the same anchor produces the exact same URN.
  let (_, readded, _) = rest.add(docs, project_time(1764724000000L))
  assert_eq(readded.id, first.id)
}

///|
test "admit handles Git checkouts, sibling worktrees, bare repos, and custom metadata" {
  let store = project_folder("/code/payments/.git", Linux)
  let main_root = project_folder("/code/payments", Linux)
  let billing_root = project_folder("/worktrees/payments-billing", Linux)
  let bare_store = project_folder("/code/archive.git", Linux)
  let title = @app.ProjectTitle::ProjectTitle("Payments Platform")
  let caption = Some(@app.ProjectCaption::ProjectCaption("acme/payments"))
  let (list1, adm1, events1) = @core.ProjectList::empty().admit(
    Checkout(backend=@app.BackendId::git(), store~, root=main_root),
    title~,
    caption~,
    project_time(1764720000000L),
  )
  guard adm1 is Added(entry1, WorkspaceRoot(main_ws_id)) else {
    fail("expected Added with WorkspaceRoot")
  }
  assert_eq(events1, [ProjectAdmitted(entry1.id, WorkspaceRoot(main_ws_id))])
  assert_eq(entry1.title, title)
  assert_eq(entry1.caption, caption)
  assert_eq(entry1.backend(), @app.BackendId::git())
  assert_true(entry1.id.to_string().has_prefix("urn:mc:proj:payments-"))
  // Adding a linked worktree shares the same Git store -> Existing, remembers billing_root.
  let (list2, adm2, _) = list1.admit(
    Checkout(backend=@app.BackendId::git(), store~, root=billing_root),
    title=@app.ProjectTitle::ProjectTitle("payments-billing"),
    caption=None,
    project_time(1764720005000L),
  )
  guard adm2 is Existing(entry2, WorkspaceRoot(billing_ws_id)) else {
    fail("expected Existing with billing WorkspaceRoot")
  }
  assert_eq(entry2.id, entry1.id)
  assert_true(billing_ws_id != main_ws_id)
  assert_eq(list2.entries().length(), 1)
  // Bare repo admits with RepositoryOnly and strips .git from slug & default title.
  let bare_loc = @core.Located::BareStore(
    backend=@app.BackendId::git(),
    store=bare_store,
  )
  let (list3, adm3, _) = list2.admit(
    bare_loc,
    title=@core.default_project_title(bare_loc.to_anchor()),
    caption=None,
    project_time(1764720009000L),
  )
  guard adm3 is Added(bare_entry, RepositoryOnly) else {
    fail("expected bare Added with RepositoryOnly")
  }
  assert_eq(bare_entry.title.to_string(), "archive")
  assert_true(bare_entry.id.to_string().has_prefix("urn:mc:proj:archive-"))
  assert_eq(list3.entries().length(), 2)
}

///|
test "reconcile and atomic open_workspace derive default and preserve timestamps" {
  let store = project_folder("/code/payments/.git", Linux)
  let main_root = project_folder("/code/payments", Linux)
  let billing_root = project_folder("/worktrees/payments-billing", Linux)
  let rev = @app.RevisionId::RevisionId(
    "1111111111111111111111111111111111111111",
  )
  let (list, adm, _) = @core.ProjectList::empty().admit(
    Checkout(backend=@app.BackendId::git(), store~, root=main_root),
    title=@app.ProjectTitle::ProjectTitle("payments"),
    caption=None,
    project_time(1000L),
  )
  guard adm is Added(entry, _) else { fail("expected Added") }
  let obs : @core.Observation = Checkouts([
    {
      root: main_root,
      folder: Present,
      position: OnLine(line=@app.LineName::LineName("main"), revision=rev),
    },
    { root: billing_root, folder: Present, position: Detached(revision=rev), },
  ])
  let (rec1, ws1, _) = entry.reconcile(obs)
  guard ws1 is Populated(set1) else { fail("expected Populated") }
  assert_eq(set1.default_id(), @core.workspace_id_of(main_root))
  // Reconcile is idempotent.
  let (rec2, ws2, _) = rec1.reconcile(obs)
  assert_eq(rec2, rec1)
  assert_eq(ws2, ws1)
  // Atomic open_workspace updates both workspace and project opened timestamps.
  let billing_id = @core.workspace_id_of(billing_root)
  assert_eq(set1.get(billing_id), None)
  let (list, _, _) = list.admit(
    Checkout(backend=@app.BackendId::git(), store~, root=billing_root),
    title=entry.title,
    caption=None,
    project_time(2000L),
  )
  let (list_opened, entry_opened, ws_opened, events) = list.open_workspace(
    entry.id,
    billing_id,
    obs,
    project_time(5000L),
  )
  assert_eq(entry_opened.opened, Some(project_time(5000L)))
  assert_eq(ws_opened.opened, Some(project_time(5000L)))
  assert_eq(events, [WorkspaceOpened(entry.id, billing_id, project_time(5000L))])
  // Next reconcile picks billing as default because it was most recently opened.
  let (_, ws3, _) = list_opened.entry(entry.id).reconcile(obs)
  guard ws3 is Populated(set3) else { fail("expected Populated") }
  assert_eq(set3.default_id(), billing_id)
  // Missing roots retain their registrations.
  let (_, ws_empty, _) = entry_opened.reconcile(Checkouts([]))
  guard ws_empty is Populated(missing) else { fail("lost registrations") }
  assert_eq(missing.workspaces().length(), 2)
  assert_true(missing.workspaces().iter().all(ws => ws.folder == Missing))
  // Unavailable observation preserves remembered workspaces.
  let (_, ws_unavail, _) = entry_opened.reconcile(NoAnswer(StoreMissing))
  guard ws_unavail is Unavailable(reason=StoreMissing, remembered~) else {
    fail("expected Unavailable")
  }
  assert_eq(remembered.length(), 2)
}

///|
test "describe disambiguates shared titles with parent and keeps custom titles distinct" {
  let work_docs = project_folder("/work/docs", Linux)
  let home_docs = project_folder("/home/docs", Linux)
  let (l1, _, _) = @core.ProjectList::empty().add(work_docs, project_time(1L))
  let (l2, _, _) = l1.add(home_docs, project_time(2L))
  let described = l2.describe(_ => Present)
  assert_eq(described[0].parent, Some("work"))
  assert_eq(described[1].parent, Some("home"))
  assert_true(described[0].id != described[1].id)
}

///|
test "project_of_folder prefers deepest checkout root including listed submodules" {
  let super_store = project_folder("/code/payments/.git", Linux)
  let super_root = project_folder("/code/payments", Linux)
  let sub_store = project_folder(
    "/code/payments/.git/modules/vendor/shared-lib",
    Linux,
  )
  let sub_root = project_folder("/code/payments/vendor/shared-lib", Linux)
  let (l1, adm1, _) = @core.ProjectList::empty().admit(
    Checkout(backend=@app.BackendId::git(), store=super_store, root=super_root),
    title=@app.ProjectTitle::ProjectTitle("payments"),
    caption=None,
    project_time(1L),
  )
  let (l2, adm2, _) = l1.admit(
    Checkout(backend=@app.BackendId::git(), store=sub_store, root=sub_root),
    title=@app.ProjectTitle::ProjectTitle("shared-lib"),
    caption=None,
    project_time(2L),
  )
  guard (adm1, adm2) is (Added(super_e, _), Added(sub_e, _)) else {
    fail("expected Added")
  }
  assert_eq(
    l2.project_of_folder(project_folder("/code/payments/services/api", Linux)),
    Some((super_e, Some(@core.workspace_id_of(super_root)))),
  )
  assert_eq(
    l2.project_of_folder(
      project_folder("/code/payments/vendor/shared-lib/src", Linux),
    ),
    Some((sub_e, Some(@core.workspace_id_of(sub_root)))),
  )
}

///|
test "ProjectRef parses URNs, paths, short IDs, titles and folder names" {
  let current = project_folder("/work", Linux)
  let (l1, adm1, _) = @core.ProjectList::empty().admit(
    PlainFolder(
      @core.ValidatedFolder::of_path(project_folder("/code/docs", Linux)),
    ),
    title=@app.ProjectTitle::ProjectTitle("Engineering Docs"),
    caption=None,
    project_time(1L),
  )
  guard adm1 is Added(entry, _) else { fail("expected Added") }
  let projects = l1.describe(_ => Present)
  assert_eq(
    @core.ProjectRef::ProjectRef(entry.id.to_string(), current).find(projects).id,
    entry.id,
  )
  assert_eq(
    @core.ProjectRef::ProjectRef(entry.id.short_id(), current).find(projects).id,
    entry.id,
  )
  assert_eq(
    @core.ProjectRef::ProjectRef("Engineering Docs", current).find(projects).id,
    entry.id,
  )
  assert_eq(
    @core.ProjectRef::ProjectRef("docs", current).find(projects).id,
    entry.id,
  )
  assert_eq(
    @core.ProjectRef::ProjectRef("/code/docs", current).find(projects).id,
    entry.id,
  )
}

///|
test "RFC 3339 offset datetime formatting and parsing round-trip" {
  let whole = project_time(1764720000000L)
  assert_eq(@core.format_utc_timestamp(whole), "2025-12-03T00:00:00Z")
  assert_eq(@core.parse_offset_datetime("2025-12-03T00:00:00Z"), whole)
  assert_eq(@core.parse_offset_datetime("2025-12-02T18:00:00-06:00"), whole)
  assert_eq(@core.parse_offset_datetime("2025-12-03T05:30:00+05:30"), whole)
  let subsec = project_time(1764720000250L)
  assert_eq(@core.format_utc_timestamp(subsec), "2025-12-03T00:00:00.250Z")
  assert_eq(@core.parse_offset_datetime("2025-12-03T00:00:00.25Z"), subsec)
  let epoch = project_time(0L)
  assert_eq(@core.format_utc_timestamp(epoch), "1970-01-01T00:00:00Z")
  assert_eq(@core.parse_offset_datetime("1970-01-01T00:00:00Z"), epoch)
  let leap = @core.parse_offset_datetime("2024-02-29T23:59:59.999Z")
  assert_eq(@core.format_utc_timestamp(leap), "2024-02-29T23:59:59.999Z")
  let bad_leap = try @core.parse_offset_datetime("2025-02-29T00:00:00Z") catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_true(bad_leap is Some(InvalidDate(_)))
  let before_epoch = try
    @core.parse_offset_datetime("1969-12-31T23:59:59Z")
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_true(before_epoch is Some(BeforeEpoch(_)))
}

///|
test "projects.toml encode and decode round-trip with RFC 3339 timestamps and validation" {
  let (l1, _, _) = @core.ProjectList::empty().add(
    project_folder("/code/notes", Linux),
    project_time(1764720000000L),
  )
  let store = project_folder("/code/payments/.git", Linux)
  let main_root = project_folder("/code/payments", Linux)
  let billing_root = project_folder("/worktrees/payments-billing", Linux)
  let (l2, adm, _) = l1.admit(
    Checkout(backend=@app.BackendId::git(), store~, root=main_root),
    title=@app.ProjectTitle::ProjectTitle("Payments Platform"),
    caption=Some(@app.ProjectCaption::ProjectCaption("Billing services")),
    project_time(1764720000000L),
  )
  let (l3, _, _) = l2.admit(
    Checkout(backend=@app.BackendId::git(), store~, root=billing_root),
    title=@app.ProjectTitle::ProjectTitle("payments-billing"),
    caption=None,
    project_time(1764720000000L),
  )
  guard adm is Added(entry, _) else { fail("expected Added") }
  let (l4, _) = l3.open(entry.id, project_time(1764723600000L))
  let toml = l4.to_file_text()
  assert_true(toml.contains("format = 2"))
  assert_true(toml.contains("added = 2025-12-03T00:00:00Z"))
  assert_true(toml.contains("opened = 2025-12-03T01:00:00Z"))
  assert_true(toml.contains("title = \"Payments Platform\""))
  assert_true(toml.contains("caption = \"Billing services\""))
  assert_false(toml.contains("next ="))
  assert_false(toml.contains("id ="))
  let decoded = @core.ProjectList::of_file_text(toml, Linux)
  assert_eq(decoded, l4)
  // Omitted title defaults from anchor.
  let bare_toml =
    #|format = 1
    #|
    #|[[projects]]
    #|added = 2025-12-03T00:00:00Z
    #|
    #|[projects.repository]
    #|backend = "git"
    #|store = "/code/payments.git"
  let bare_list = @core.ProjectList::of_file_text(bare_toml, Linux)
  assert_eq(bare_list.entries()[0].title.to_string(), "payments")
  // Newer format raises NewerFormat.
  let newer = try @core.ProjectList::of_file_text("format = 3\n", Linux) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(newer, Some(NewerFormat(3)))
  // Local datetime without timezone offset is rejected as Damaged.
  let local_dt =
    #|format = 1
    #|[[projects]]
    #|added = 2025-12-03T00:00:00
    #|folder = "/code/notes"
  let local_err = try @core.ProjectList::of_file_text(local_dt, Linux) catch {
    Damaged(msg) => Some(msg)
    NewerFormat(_) => None
  } noraise {
    _ => None
  }
  assert_true(local_err is Some(m) && m.contains("added"))
  // Setting both folder and repository is rejected as Damaged.
  let dual_anchor =
    #|format = 1
    #|[[projects]]
    #|added = 2025-12-03T00:00:00Z
    #|folder = "/code/notes"
    #|[projects.repository]
    #|backend = "git"
    #|store = "/code/notes/.git"
  let dual_err = try @core.ProjectList::of_file_text(dual_anchor, Linux) catch {
    Damaged(msg) => Some(msg)
    NewerFormat(_) => None
  } noraise {
    _ => None
  }
  assert_true(dual_err is Some(_))
}

///|
test "MetadataDerivers composes explicit overrides, derivers, and total fallback" {
  let loc = @core.Located::PlainFolder(
    @core.ValidatedFolder::of_path(project_folder("/code/notes", Linux)),
  )
  let lambda_caption = @app.ProjectCaption::ProjectCaption("from lambda")
  let custom = @core.FnMetadataDeriver(_ => {
    Done({ title: None, caption: Some(lambda_caption), })
  })
  let derivers = @core.MetadataDerivers::MetadataDerivers([
    custom as &@core.MetadataDeriver,
    @core.FolderPathDeriver::{ } as &@core.MetadataDeriver,
  ])
  guard derivers.resolve(loc, explicit=@core.DerivedMetadata::empty())
    is Done((t1, c1)) else {
    fail("expected Done")
  }
  assert_eq(t1.to_string(), "notes")
  assert_eq(c1.map(c => c.to_string()), Some("from lambda"))
  let explicit_title = @app.ProjectTitle::ProjectTitle("My Notes")
  guard derivers.resolve(loc, explicit={
      title: Some(explicit_title),
      caption: None,
    })
    is Done((t2, c2)) else {
    fail("expected Done")
  }
  assert_eq(t2, explicit_title)
  assert_eq(c2.map(c => c.to_string()), Some("from lambda"))
}

///|
test "legacy roots are candidates until confirmed and dormant history survives a save" {
  let text =
    #|format = 1
    #|[[projects]]
    #|added = 2025-12-03T00:00:00Z
    #|[projects.repository]
    #|backend = "git"
    #|store = "/code/pay/.git"
    #|[[projects.repository.workspaces]]
    #|root = "/code/pay"
    #|opened = 2025-12-03T01:00:00Z
    #|[[projects.repository.workspaces]]
    #|root = "/wt/other"
  let list = @core.ProjectList::of_file_text(text, Linux)
  let entry = list.entries()[0]
  guard entry.anchor is Repository(seen~, ..) else {
    fail("expected repository")
  }
  assert_true(seen.pending())
  assert_true(entry.known_roots().is_empty())
  let main = project_folder("/code/pay", Linux)
  assert_eq(list.project_of_folder(main), None)
  let confirmed = seen.remember(main, origin=Confirmed).reviewed()
  assert_eq(confirmed.items()[0].opened, Some(project_time(1764723600000L)))
  assert_eq(confirmed.history().length(), 1)
  let next = list.replace_entry(entry.with_registrations(confirmed))
  assert_eq(@core.ProjectList::of_file_text(next.to_file_text(), Linux), next)
  assert_eq(next.project_of_folder(project_folder("/wt/other", Linux)), None)
  assert_false(confirmed.pending())
  let forgotten = confirmed.forget(@core.workspace_id_of(main))
  let saved = list.replace_entry(entry.with_registrations(forgotten))
  let restored = @core.ProjectList::of_file_text(saved.to_file_text(), Linux)
  guard restored.entries()[0].anchor is Repository(seen=history, ..) else {
    fail("expected repository")
  }
  let rebound = history.remember(main, origin=Confirmed)
  assert_eq(rebound.items(), confirmed.items())
  assert_true(
    entry.with_registrations(rebound).membership_revision() !=
    next.entries()[0].membership_revision(),
  )
}
