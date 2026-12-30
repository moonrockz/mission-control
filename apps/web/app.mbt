// Thin executable wiring shell: translates declarative `@state.Effect` values
// into `@connection` and `@browser` commands, subscribes to host events, and
// composes the pure perspective and chrome views.

///|
/// rui shows the sheet and restores trigger focus after rendering. Queue the
/// requested destination after that transition, including keyboard navigation.
fn focus_after_sidebar(id : String) -> @cmd.Cmd {
  @cmd.custom_cmd(kind=@cmd.after_render, scheduler => {
    scheduler.add(@cmd.delay(@browser.focus_element_cmd(id), 0))
  })
}

///|
/// Translates one declarative `@state.Effect` into a Rabbita command.
fn effect_command(
  effect : @state.Effect,
  model : @state.Model,
  open_sheet : @cmd.Cmd,
  emit : @cmd.Emit[@state.Msg],
  connection : @connection.Connection,
) -> @cmd.Cmd {
  let read_epoch = model.read_epoch
  let run_epoch = model.run_epoch
  match effect {
    ScheduleProcessRefresh(epoch) =>
      @cmd.delay(emit(ProcessRefresh(epoch)), 2500)
    Call(call) =>
      @cmd.custom_cmd(scheduler => {
        @connection.start_server_call(call, connection, msg => {
          let reply = match call {
            ReadDocumentText(_)
            | ReadResourceView(_)
            | ReadScorecard(_)
            | ReadWorkspaceSources(_)
            | ReadWorkspaceIntent(_)
            | ReadWorkspaceDictionary(_)
            | ReadWorkspaceKnowledge(_)
            | ReadWorkspaceProducts(_)
            | ReadPlanning(_, _)
            | ReadWorkspaceComments(_)
            | EvaluateWorkspaceSdlc(_)
            | ReadUiConfig(_) => @state.Msg::ScopedReply(read_epoch, msg)
            ReadRuns(_) | ReadRepositoryRuns(_) => ActivityReply(run_epoch, msg)
            _ => msg
          }
          scheduler.add(emit(reply))
        })
      })
    CampaignsCall(req) =>
      @cmd.custom_cmd(scheduler => {
        @connection.start_campaigns_request(req, connection, msg => {
          scheduler.add(emit(msg))
        })
      })
    ChooseFolder =>
      @cmd.custom_cmd(scheduler => {
        @connection.ask_desktop_folder(msg => scheduler.add(emit(msg)))
      })
    ShowDialog(element) => @browser.show_dialog_cmd(element.id())
    HideDialog(element) => @browser.hide_dialog_cmd(element.id())
    ShowEntry(id) => @browser.show_element_cmd(id.element())
    // Process shares the project URL. Pushing it from Today must not
    // synthesize a second navigation into the project's perspective.
    PushHash(route) =>
      @browser.push_hash_cmd(route.to_hash(), notify=model.strip != Process)
    ReplaceHash(route) => @browser.replace_hash_cmd(route.to_hash())
    FocusPath => @browser.focus_element_cmd(@state.add_path_id)
    FocusSettingsBack => @browser.focus_element_cmd(@state.settings_back_id)
    FocusElementId("agent-conversation") =>
      focus_after_sidebar("agent-conversation")
    FocusElementId(id) => @browser.focus_element_cmd(id)
    RedeemReconnect(RedeemOnOrigin(token)) =>
      @cmd.custom_cmd(scheduler => {
        @browser.redeem_token_js(token, connection.dispose, err => {
          scheduler.add(emit(@state.ReconnectFailed(err)))
        })
      })
    RedeemReconnect(NavigateToLocalUrl(url)) =>
      @browser.navigate_to_local_url_cmd(
        url,
        on_before_navigate=connection.dispose,
      )
    OpenLocalTab(instance, url) =>
      @browser.open_local_tab_cmd(instance, url, emit)
    Focus(SettingsTestVoiceButton) =>
      @browser.focus_element_or_fallback_cmd(
        @ui.settings_test_voice_button_id, @state.settings_back_id,
      )
    Focus(target) =>
      @browser.focus_element_or_fallback_cmd(target.id(), @state.main_title_id)
    KeepFocus => @browser.keep_focus_cmd(@state.main_title_id)
    KeepFocusOn(SettingsTestVoiceButton) =>
      @browser.keep_focus_or_fallback_cmd(
        @ui.settings_test_voice_button_id, @state.settings_back_id,
      )
    KeepFocusOn(target) =>
      @browser.keep_focus_or_fallback_cmd(
        target.id(),
        @state.main_title_id,
        reveal=target is HomeSubTab(_),
      )
    FocusPrimarySidebarControl(state) =>
      @browser.keep_focus_cmd(state.control_id())
    FocusProjectHeaderControl =>
      @browser.keep_focus_cmd(@state.project_header_control_id)
    StorePrimarySidebar(state) =>
      @cmd.custom_cmd(_ => {
        @browser.store_text(@state.primary_sidebar_key, state.stored())
      })
    StoreProfile(id) =>
      @cmd.custom_cmd(_ => {
        @browser.store_text(@state.profile_key, id.to_string())
      })
    StoreParkedFolder(state) =>
      @cmd.custom_cmd(_ => {
        @browser.store_text(@state.parked_folder_key, state.stored())
      })
    StoreSidebarPresentation(choice) =>
      @cmd.custom_cmd(_ => {
        @browser.store_text(@state.sidebar_presentation_key, choice.stored())
      })
    StoreSidebarWidth(width) =>
      @cmd.custom_cmd(_ => {
        @browser.store_text(@state.sidebar_width_key, width.stored())
      })
    FocusNavigationPaneControl =>
      @browser.keep_focus_cmd(@state.navigation_pane_control_id)
    FocusInspectorPaneControl =>
      @browser.keep_focus_cmd(@state.inspector_pane_control_id)
    StoreNavigationPane(state) =>
      @cmd.custom_cmd(_ => {
        @browser.store_text(@state.navigation_pane_key, state.stored())
      })
    StoreNavigationPaneWidth(width) =>
      @cmd.custom_cmd(_ => {
        @browser.store_text(@state.navigation_pane_width_key, width.stored())
      })
    StoreInspectorWidth(width) =>
      @cmd.custom_cmd(_ => {
        @browser.store_text(@state.inspector_width_key, width.stored())
      })
    FocusSecondarySidebarControl =>
      @browser.keep_focus_cmd(@state.secondary_sidebar_control_id)
    FocusSecondaryPanelControl(panel) =>
      @browser.keep_focus_cmd(panel.control_id())
    StoreSecondarySidebar(state) =>
      @cmd.custom_cmd(_ => {
        @browser.store_text(@state.secondary_sidebar_key, state.stored())
      })
    StoreSecondaryPanel(panel) =>
      @cmd.custom_cmd(_ => {
        @browser.store_text(@state.secondary_panel_key, panel.stored())
      })
    StoreSecondarySidebarWidth(width) =>
      @cmd.custom_cmd(_ => {
        @browser.store_text(@state.secondary_sidebar_width_key, width.stored())
      })
    StoreCompanionPanel(state) =>
      @cmd.custom_cmd(_ => {
        @browser.store_text(@state.companion_panel_key, state.stored())
      })
    StoreProjectHeader(state) =>
      @cmd.custom_cmd(_ => {
        @browser.store_text(@state.project_header_key, state.stored())
      })
    LoadAgentArchive(ws, gen) =>
      @cmd.custom_cmd(scheduler => {
        let value = @browser.stored_text("mc-agent-archive/" + ws)
        let ids = value
          .split("\n")
          .filter(id => !id.is_empty())
          .map(id => id.to_owned())
          .collect()
        scheduler.add(
          emit(
            @state.AgentArchiveLoaded(ws, gen, ReadOnlyArray::from_array(ids)),
          ),
        )
      })
    StoreAgentArchive(ws, ids) =>
      @cmd.custom_cmd(_ => {
        @browser.store_text("mc-agent-archive/" + ws, ids.iter().join("\n"))
      })
    FocusSessions =>
      @cmd.batch([open_sheet, focus_after_sidebar("agent-session-search")])
    StoreBottomPanel(prefs) =>
      @cmd.custom_cmd(_ => {
        @browser.store_text(@state.bottom_panel_key, prefs.stored())
      })
    StoreColorScheme(scheme) =>
      @cmd.custom_cmd(_ => {
        @browser.store_text(@theme.color_scheme_key, scheme.stored())
      })
    StoreContrast(contrast) =>
      @cmd.custom_cmd(_ => {
        @browser.store_text(@theme.contrast_key, contrast.stored())
      })
    StoreAppearance(appearance) =>
      @cmd.custom_cmd(_ => {
        @browser.store_text(@theme.appearance_key, appearance.stored())
      })
    StoreWordWrap(word_wrap) =>
      @cmd.custom_cmd(_ => {
        @browser.store_text(@ui.word_wrap_key, word_wrap.stored())
      })
    StoreSectionReadingTime(section_reading_time) =>
      @cmd.custom_cmd(_ => {
        @browser.store_text(
          @ui.section_reading_time_key,
          section_reading_time.stored(),
        )
      })
    StoreVoiceNarration(voice_narration) =>
      @cmd.custom_cmd(_ => {
        @browser.store_text(@ui.voice_narration_key, voice_narration.stored())
      })
    StoreSpeechRate(speech_rate) =>
      @cmd.custom_cmd(_ => {
        @browser.store_text(@ui.speech_rate_key, speech_rate.stored())
      })
    StoreVoiceChoice(voice_choice) =>
      @cmd.custom_cmd(_ => {
        @browser.store_text(@ui.voice_choice_key, voice_choice.stored())
        @browser.sync_saved_voice(voice_choice)
      })
    SpeakChunk(session_id~, chunk_index~, chunk~, rate~, voice~) =>
      @browser.speak_chunk_cmd(
        session_id~,
        chunk_index~,
        chunk~,
        rate~,
        voice~,
        emit,
      )
    StopSpeech => @browser.stop_speech_cmd()
    ScrollToSpeechSection(section_index) =>
      @browser.scroll_to_speech_section_cmd(section_index)
    ScrollToSourceLine(line_index) =>
      @browser.scroll_to_source_line_cmd(
        line_index,
        root_id=@state.source_view_root_id,
      )
    StoreBrand(brand) =>
      @cmd.custom_cmd(_ => @browser.store_text(@state.brand_key, brand.stored()))
    PickBrandImage =>
      @cmd.custom_cmd(scheduler => {
        @browser.pick_brand_image_file(url => {
          scheduler.add(emit(@state.BrandImageSelected(url)))
        })
      })
    CopyText(text, btn_id) =>
      @cmd.custom_cmd(_ => @browser.copy_code_text(text, btn_id))
    CopyGitHubCode(choice) =>
      @cmd.custom_cmd(_ => @browser.copy_github_code(choice))
    EndConnection => @connection.end_connection_cmd(connection)
    EndSession =>
      @cmd.custom_cmd(scheduler => {
        @browser.end_session_js(
          surface_mark(model.surface),
          connection.dispose,
          text => scheduler.add(emit(@state.SignOutFailed(text))),
        )
      })
    ReadSourceSelection(root_id) =>
      @browser.read_source_selection_cmd(root_id, points => {
        emit(@state.SourceSelectionRead(points))
      })
    ShowSourceMark(root_id, mark_id) =>
      @browser.show_source_mark_cmd(root_id, mark_id)
    ShowElement(id) => @browser.show_element_cmd(id)
  }
}

///|
/// Advances the pure `@state.Model` and schedules the resulting effect commands
/// plus post-render DOM synchronization adapters.
pub fn update(
  model : @state.Model,
  msg : @state.Msg,
  emit : @cmd.Emit[@state.Msg],
  connection : @connection.Connection,
) -> (@state.Model, @cmd.Cmd) {
  update_with_sheet(model, msg, emit, connection, @cmd.none)
}

///|
fn update_with_sheet(
  model : @state.Model,
  msg : @state.Msg,
  emit : @cmd.Emit[@state.Msg],
  connection : @connection.Connection,
  open_sheet : @cmd.Cmd,
) -> (@state.Model, @cmd.Cmd) {
  let msg = match msg {
    NarrationStartRequested(script, FromDocument) if model.focus_mode
      is Reading(_) =>
      @state.NarrationStartRequested(
        script,
        FromPassage(@browser.visible_passage()),
      )
    _ => msg
  }
  let (next, effects) = @state.step(model, msg, now=Some(@browser.now_millis()))
  let cmds = effects
    .iter()
    .map(effect => effect_command(effect, next, open_sheet, emit, connection))
    .to_array()
  // Retire pending clipboard work in this update, before the DOM repaints.
  if model.setup.draft.github is Approval(code, _) &&
    !(next.setup.draft.github is Approval(current, _) && current == code) {
    cmds.push(@cmd.custom_cmd(_ => @browser.retire_github_copy()))
  }
  cmds.push(@browser.sync_studio_editor_cmd(next, emit))
  cmds.push(@browser.sync_config_editor_cmd(next, emit))
  cmds.push(@browser.sync_sidebar_splitter_cmd(emit))
  cmds.push(@browser.sync_diagnostics_splitter_cmd(emit))
  cmds.push(
    @browser.sync_sidebar_hover_cmd(
      emit,
      hover_active=next.sidebar_hover is Some(_),
    ),
  )
  cmds.push(@browser.sync_diagram_pan_cmd())
  cmds.push(@browser.sync_review_files_cmd(next, emit))
  cmds.push(account_menu_sync(emit))
  if model.focus_mode != next.focus_mode || next.focus_mode is Reading(_) {
    cmds.push(@browser.focus_layout_cmd(model.focus_mode, next.focus_mode))
  }
  (next, @cmd.batch(cmds))
}

///|
/// The command that tells the step each change of the account menu.
fn account_menu_sync(emit : @cmd.Emit[@state.Msg]) -> @cmd.Cmd {
  @browser.sync_popover_cmd(@state.account_menu_id, emit, open => {
    @state.AccountMenuChanged(open)
  })
}

///|
/// Renders the perspective-specific control strip shown in the project header.
fn perspective_toggle(
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  match model.perspective {
    Plan =>
      @html.fragment([
        @plan.view_switch(model.plan_view, emit),
        if model.issues.plan is None {
          @home.track_issue(model, emit)
        } else {
          @html.nothing
        },
      ])
    Build =>
      @html.span(
        style=["font-size:0.75rem;color:var(--rui-muted-foreground)"],
        "Click any row to inspect gates",
      )
    // A reading mode needs a document.
    Review =>
      if model.review_surface is ReviewReader {
        @review.read_mode_switch(model.read_mode, emit)
      } else {
        @html.nothing
      }
    Knowledge => @knowledge.view_switch(model.knowledge_view, emit)
  }
}

///|
/// Renders the active perspective for an open project: its canvas, and its panel for
/// the secondary sidebar of the shell when it has one.
fn perspective_view(
  project : @app.Project,
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
  diagram_host : @diagrams.DiagramHost,
) -> @ui.PerspectiveView {
  let ws = model.active_mockup()
  let active_ws = model.active_workspace_value()
  let canvas_only = @ui.PerspectiveView::of_canvas
  if model.issues.plan is Some(plan) {
    return canvas_only(@home.issue_view(model, plan, emit))
  }
  if model.strip is Process {
    return canvas_only(
      if model.process_view is Workflow {
        @plan.workflow_view(model, emit)
      } else {
        @html.nothing
      },
    )
  }
  // The `Comments` and `Delivery checks` surfaces of Review need no OpenSpec packet.
  if model.perspective is Review &&
    model.review_surface is ReviewComments &&
    active_ws is Some(_) {
    return @review.live_comments_surface(model, emit)
  }
  if model.perspective is Review &&
    model.review_surface is ReviewDecision &&
    active_ws is Some(_) {
    return @review.live_decision_surface(model, emit)
  }
  match model.perspective {
    Knowledge => @knowledge.view(model, ws, emit, diagram_host~)
    Plan | Build | Review =>
      match (active_ws, model.active_intent_load()) {
        (_, Ready(intent)) =>
          match model.perspective {
            Plan =>
              canvas_only(
                @plan.live_view(
                  project,
                  ws,
                  intent,
                  model,
                  model.plan_view,
                  emit,
                ),
              )
            Build => canvas_only(@build.live_view(ws, intent, model, emit))
            Review =>
              @review.live_view(
                model,
                intent,
                model.read_mode,
                emit,
                diagram_host~,
              )
            Knowledge => canvas_only(@html.nothing)
          }
        (Some(live), Loading | Idle) => {
          let stages = model.workspace_loading_stages(live.id)
          canvas_only(
            match model.connection {
              Connected =>
                @ui.loading_progress_card(
                  "Loading workspace OpenSpec intent…",
                  "Inspecting \{live.path} for active changes and specifications.",
                  stages~,
                )
              Connecting | Reconnecting =>
                @ui.loading_progress_card(
                  "Reconnecting to Mission Control…",
                  "Connection was interrupted while loading \{live.path}. Loading will resume automatically once reconnected.",
                  stages~,
                  interrupted=true,
                )
              Restarted | Stopped =>
                @ui.loading_progress_card(
                  "Server disconnected",
                  "Mission Control is no longer connected, so \{live.path} could not finish loading. Reconnect from the status bar to continue.",
                  stages~,
                  interrupted=true,
                )
            },
          )
        }
        (Some(_), Failed(err)) =>
          if model.perspective is Review {
            @review.intent_failed_view(model, err, emit)
          } else {
            canvas_only(
              @ui.status_notice_card("Could not load workspace intent", err),
            )
          }
        (None, _) =>
          match model.perspective {
            Plan =>
              canvas_only(@plan.mockup_view(project, ws, model.plan_view, emit))
            Build => canvas_only(@build.mockup_view(ws, emit))
            Review =>
              @review.mockup_view(
                model,
                ws,
                model.review_doc,
                model.read_mode,
                emit,
              )
            Knowledge => canvas_only(@html.nothing)
          }
      }
  }
}

///|
/// The root Mission Control web UI component.
pub fn app(
  connection : @connection.Connection,
  surface~ : @app.Surface,
  instance~ : @app.InstanceName,
  build~ : @contracts.BuildIdentity = @contracts.BuildIdentity::current(),
  origin~ : String = "",
  default_icon_url~ : String? = None,
  primary_sidebar~ : @state.PrimarySidebar,
  sidebar_presentation~ : @state.SidebarPresentation = IconsAndNames,
  sidebar_width~ : @state.SidebarWidth = @state.SidebarWidth::default(),
  navigation_pane~ : @state.NavigationPane = NavigationShown,
  navigation_pane_width~ : @state.NavigationPaneWidth = @state.NavigationPaneWidth::default(),
  secondary_sidebar~ : @state.SecondarySidebar = SecondaryByPerspective,
  secondary_panel~ : @state.SecondaryPanel = PerspectivePanel,
  secondary_sidebar_width~ : @state.SecondarySidebarWidth = @state.SecondarySidebarWidth::default(),
  companion_panel~ : @state.CompanionPanel = CompanionShown,
  inspector_width~ : @state.InspectorWidth = @state.InspectorWidth::default(),
  project_header~ : @state.ProjectHeader = HeaderExpanded,
  mac~ : Bool,
  color_scheme~ : @theme.ColorScheme = Moonrockz,
  contrast~ : @theme.Contrast = System,
  appearance~ : @theme.Appearance = System,
  word_wrap~ : @ui.WordWrap = @ui.WordWrap::default(),
  section_reading_time~ : @ui.SectionReadingTime = @ui.SectionReadingTime::default(),
  voice_narration~ : @ui.VoiceNarration = @ui.VoiceNarration::default(),
  speech_rate~ : @ui.SpeechRate = @ui.SpeechRate::default(),
  voice_choice~ : @ui.VoiceChoice = @ui.VoiceChoice::default(),
  browser_lang~ : @ui.LanguageTag = @ui.LanguageTag::default(),
  brand~ : @state.BrandConfig = @state.BrandConfig::default(),
  chosen_profile~ : @app.ProfileId? = None,
  utc_offset~ : @state.UtcOffset = @state.UtcOffset::utc(),
  parked_folder~ : @state.ParkedFolder = FolderClosed,
  bottom_panel~ : @state.BottomPanelPrefs = @state.BottomPanelPrefs::default(),
) -> @rabbita.Val[@html.Html] {
  let host = @browser.diagram_host()
  // `rui` gives the command that closes the mobile sheet only to the sidebar view.
  let close_sheet = Ref(@cmd.none)
  let open_sheet = Ref(@cmd.none)
  let (model, emit) = @rabbita.create_state_with_init(
    init=emit => {
      (
        @state.Model(
          surface~,
          instance~,
          build~,
          origin~,
          default_icon_url~,
          primary_sidebar~,
          sidebar_presentation~,
          sidebar_width~,
          navigation_pane~,
          navigation_pane_width~,
          secondary_sidebar~,
          secondary_panel~,
          secondary_sidebar_width~,
          companion_panel~,
          inspector_width~,
          project_header~,
          window=@browser.window_size(),
          color_scheme~,
          contrast~,
          appearance~,
          word_wrap~,
          section_reading_time~,
          voice_narration~,
          speech_rate~,
          voice_choice~,
          browser_lang~,
          brand~,
          client_nonce=@browser.client_session_nonce(),
          chosen_profile~,
          utc_offset~,
          parked_folder~,
          bottom_panel~,
        ),
        @cmd.batch([
          @connection.run_connection_cmd(connection, emit),
          @browser.init_speech_cmd(saved_voice=voice_choice, emit),
          @browser.sync_sidebar_splitter_cmd(emit),
          @browser.sync_diagnostics_splitter_cmd(emit),
          @browser.sync_sidebar_hover_cmd(emit),
          @browser.sync_diagram_pan_cmd(),
          account_menu_sync(emit),
        ]),
      )
    },
    update=(model, msg, emit) => {
      update_with_sheet(
        model,
        msg,
        emit,
        connection,
        if model.window is Small {
          open_sheet.val
        } else {
          @cmd.none
        },
      )
    },
    subscriptions=(model, emit) => {
      @sub.batch([
        if model.is_over() {
          @sub.batch([])
        } else {
          @browser.on_shortcuts(
            shortcut => {
              match model.shortcut_msg(shortcut) {
                Some(msg) => Some(@cmd.batch([close_sheet.val, emit(msg)]))
                None => None
              }
            },
            mac~,
          )
        },
        @sub.on_resize(
          @cmd.Emit(_ => {
            let window = @browser.window_size()
            match window {
              Wide =>
                @cmd.batch([close_sheet.val, emit(@state.WindowResized(window))])
              Small => emit(@state.WindowResized(window))
            }
          }),
        ),
        @sub.on_url_changed(
          @cmd.Emit(url => {
            let hash = match url.fragment {
              Some(fragment) => "#\{fragment}"
              None => ""
            }
            emit(@state.HashChanged(@state.parse_route(hash)))
          }),
        ),
        @connection.server_subscriptions(connection, emit),
        @sub.on_visibility_change(
          @cmd.Emit(hidden => {
            emit(
              @state.PageVisibilityChanged(
                if hidden {
                  PageHidden
                } else {
                  PageVisible
                },
              ),
            )
          }),
        ),
        // The timer of Home exists only while Home is in view (design UI-4).
        if model.home_visible() {
          @sub.every(@state.home_refresh_millis, emit(@state.HomeRefreshDue))
        } else {
          @sub.none
        },
        // The timer of the problems exists only while the `Problems` tab is in
        // view, the page is visible and the UI is connected (design SRV-2 of
        // `add-problems-panel`).
        if model.problems_timer_on() {
          @sub.every(
            @state.problems_refresh_millis,
            emit(@state.ProblemsRefreshDue),
          )
        } else {
          @sub.none
        },
      ])
    },
  )
  @rui.sidebar_provider_with_input(
    input=model,
    style=["flex-direction:column;height:100%;min-height:0"],
    on_mobile_open_change=@cmd.Emit(open => {
      if open {
        @cmd.none
      } else {
        @cmd.custom_cmd(scheduler => {
          scheduler.add(@browser.keep_focus_cmd(@state.main_title_id))
        })
      }
    }),
    (scope, model) => {
      open_sheet.val = @rui.sidebar_open_mobile(scope)
      close_sheet.val = @rui.sidebar_close_mobile(scope)
      @chrome.screen(
        scope,
        model,
        emit,
        mac~,
        perspective_toggle=perspective_toggle(model, emit),
        perspective_view=project => perspective_view(project, model, emit, host),
        people_view=if model.strip is People {
          @home.people_view(model, emit)
        } else {
          @html.nothing
        },
        home_view=if model.strip is Home {
          @chrome.home_workbench(
            model,
            emit,
            @home.home_view(model, emit),
            activity=if @state.HomePanel::Activity.shown(model) {
              Some(@home.activity_panel(model, emit))
            } else {
              None
            },
            setup=if @state.HomePanel::YourSetup.shown(model) {
              Some(@home.setup_panel(model, emit))
            } else {
              None
            },
          )
        } else {
          @html.nothing
        },
        planning_view=if model.delivery_planning() {
          if model.delivery_tab() is CampaignsTab {
            @campaigns.view(model, emit)
          } else {
            @products.roadmap_view(model, emit)
          }
        } else {
          @html.nothing
        },
        products_view=if model.strip is Products {
          @html.div(class="mc-config-db", [
            @home.config_records(model, emit),
            if model.open_project() is Some(_) {
              @products.view(model, emit, host~)
            } else {
              @html.nothing
            },
          ])
        } else {
          @html.nothing
        },
        settings_view=tab => @settings.overlay(model, tab, emit),
        agents_view=if model.strip is Agents {
          @agents.workspace_view(model, emit, diagram_host=host)
        } else {
          @html.nothing
        },
        sessions=leave => @agents.session_list_view(model, emit, leave~),
        agents_drawer=@agents.drawer(model, emit, diagram_host=host),
        diagram_overlay=if model.is_over() {
          @html.nothing
        } else {
          @diagrams.diagram_overlay_view(
            model.diagram_overlay,
            appearance=model.appearance,
            on_zoom=z => emit(@state.DiagramOverlayZoomChanged(z)),
            on_close=emit(@state.DiagramOverlayClosed),
            host~,
          )
        },
      )
    },
  ).view(screen => {
    @rui.theme(class="mc-page", style=[@theme.theme_tokens], [
      @html.style_tag(@html.text(@theme.page_styles)),
      screen,
    ])
  })
}
