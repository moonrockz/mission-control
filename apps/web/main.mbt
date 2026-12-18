// The entry of the page: it reads what the server and the browser know about
// the view at startup, builds the connection, and mounts the UI.

///|
/// The kind of the view from the attribute `data-surface` of the page. The
/// server sets it to `desktop` in a window of the desktop app, and to nothing
/// in a browser.
fn surface_of_mark(mark : String) -> @app.Surface {
  match mark {
    "desktop" => Desktop
    _ => Browser
  }
}

///|
/// The kind of the view in the address of the page after a sign-out. The server
/// reads it in `Entry::of_request`.
fn surface_mark(surface : @app.Surface) -> String {
  match surface {
    Browser => "browser"
    Desktop => "desktop"
  }
}

///|
/// The instance from the attribute `data-instance` of the page. The server
/// always sets it.
fn instance_of_mark(mark : String) -> @app.InstanceName {
  @app.InstanceName(mark) catch {
    _ => @app.InstanceName::of_channel(Stable)
  }
}

///|
/// The connection of the page. `origin` is the origin of the server, for
/// example `http://127.0.0.1:3090`. A text that is not a view key is treated as
/// no key: only a new page from the server or token redemption helps.
fn page_connection(origin : String, key : String) -> @connection.Connection {
  let key = @connection.ViewKey(key) catch {
    _ => return @connection.Connection::without_key()
  }
  @connection.Connection::to_origin(
    origin,
    key,
    take_token=@browser.take_github_token,
  )
}

///|
fn main {
  let key = @browser.stored_text("mission-control-view-key")
  let origin = @browser.page_origin()
  let connection = page_connection(origin, key)
  @browser.on_page_discard(connection.dispose)
  @browser.reveal_strip_focus()
  let surface = surface_of_mark(@browser.surface_mark())
  @browser.leave_after_sign_out(surface_mark(surface), connection.dispose)
  let instance = instance_of_mark(@browser.instance_mark())
  let build = @contracts.BuildIdentity::parse(@browser.build_mark()) catch {
    _ => @contracts.BuildIdentity::current()
  }
  let default_icon_url = @browser.read_page_icon_href()
  let primary_sidebar = @state.PrimarySidebar::of_stored(
    @browser.stored_text(@state.primary_sidebar_key),
  )
  let sidebar_presentation = @state.SidebarPresentation::of_stored(
    @browser.stored_text(@state.sidebar_presentation_key),
  )
  let sidebar_width = @state.SidebarWidth::of_stored(
    @browser.stored_text(@state.sidebar_width_key),
  )
  let navigation_pane = @state.NavigationPane::of_stored(
    @browser.stored_text(@state.navigation_pane_key),
  )
  let navigation_pane_width = @state.NavigationPaneWidth::of_stored(
    @browser.stored_text(@state.navigation_pane_width_key),
  )
  let secondary_sidebar = @state.SecondarySidebar::of_stored(
    @browser.stored_text(@state.secondary_sidebar_key),
  )
  let secondary_panel = @state.SecondaryPanel::of_stored(
    @browser.stored_text(@state.secondary_panel_key),
  )
  let secondary_sidebar_width = @state.SecondarySidebarWidth::of_stored(
    @browser.stored_text(@state.secondary_sidebar_width_key),
  )
  let companion_panel = @state.CompanionPanel::of_stored(
    @browser.stored_text(@state.companion_panel_key),
  )
  let inspector_width = @state.InspectorWidth::of_stored(
    @browser.stored_text(@state.inspector_width_key),
  )
  let project_header = @state.ProjectHeader::of_stored(
    @browser.stored_text(@state.project_header_key),
  )
  let saved_scheme = @browser.stored_text(@theme.color_scheme_key)
  let color_scheme = @theme.ColorScheme::of_stored(saved_scheme)
  if saved_scheme == "warm-editorial" {
    @browser.store_text(@theme.color_scheme_key, color_scheme.stored())
  }
  let contrast = @theme.Contrast::of_stored(
    @browser.stored_text(@theme.contrast_key),
  )
  let appearance = @theme.Appearance::of_stored(
    @browser.stored_text(@theme.appearance_key),
  )
  let word_wrap = @ui.WordWrap::of_stored(
    @browser.stored_text(@ui.word_wrap_key),
  )
  let section_reading_time = @ui.SectionReadingTime::of_stored(
    @browser.stored_text(@ui.section_reading_time_key),
  )
  let voice_narration = @ui.VoiceNarration::of_stored(
    @browser.stored_text(@ui.voice_narration_key),
  )
  let speech_rate = @ui.SpeechRate::of_stored(
    @browser.stored_text(@ui.speech_rate_key),
  )
  let voice_choice = @ui.VoiceChoice::of_stored(
    @browser.stored_text(@ui.voice_choice_key),
  )
  let brand = @state.BrandConfig::of_stored(
    @browser.stored_text(@state.brand_key),
  )
  let chosen_profile = @state.profile_of_stored(
    @browser.stored_text(@state.profile_key),
  )
  let parked_folder = @state.ParkedFolder::of_stored(
    @browser.stored_text(@state.parked_folder_key),
  )
  let bottom_panel = @state.BottomPanelPrefs::of_stored(
    @browser.stored_text(@state.bottom_panel_key),
  )
  @rabbita.new(() => {
    app(
      connection,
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
      mac=@browser.is_mac(),
      color_scheme~,
      contrast~,
      appearance~,
      word_wrap~,
      section_reading_time~,
      voice_narration~,
      speech_rate~,
      voice_choice~,
      browser_lang=@browser.browser_language(),
      brand~,
      chosen_profile~,
      utc_offset=@browser.utc_offset(),
      parked_folder~,
      bottom_panel~,
    )
  }).mount("app")
}
