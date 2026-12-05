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
  @connection.Connection::to_hub("\{origin}/hub", key, () => {
    @connection.check_session("\{origin}/session", key)
  })
}

///|
fn main {
  let key = @browser.stored_text("mission-control-view-key")
  let origin = @browser.page_origin()
  let connection = page_connection(origin, key)
  let surface = surface_of_mark(@browser.surface_mark())
  let instance = instance_of_mark(@browser.instance_mark())
  let default_icon_url = @browser.read_page_icon_href()
  let primary_sidebar = @state.PrimarySidebar::of_stored(
    @browser.stored_text(@state.primary_sidebar_key),
  )
  let sidebar_width = @state.SidebarWidth::of_stored(
    @browser.stored_text(@state.sidebar_width_key),
  )
  let secondary_sidebar = @state.SecondarySidebar::of_stored(
    @browser.stored_text(@state.secondary_sidebar_key),
  )
  let secondary_sidebar_width = @state.SecondarySidebarWidth::of_stored(
    @browser.stored_text(@state.secondary_sidebar_width_key),
  )
  let companion_panel = @state.CompanionPanel::of_stored(
    @browser.stored_text(@state.companion_panel_key),
  )
  let color_scheme = @theme.ColorScheme::of_stored(
    @browser.stored_text(@theme.color_scheme_key),
  )
  let appearance = @theme.Appearance::of_stored(
    @browser.stored_text(@theme.appearance_key),
  )
  let word_wrap = @ui.WordWrap::of_stored(
    @browser.stored_text(@ui.word_wrap_key),
  )
  let brand = @state.BrandConfig::of_stored(
    @browser.stored_text(@state.brand_key),
  )
  @rabbita.new(() => {
    app(
      connection,
      surface~,
      instance~,
      origin~,
      default_icon_url~,
      primary_sidebar~,
      sidebar_width~,
      secondary_sidebar~,
      secondary_sidebar_width~,
      companion_panel~,
      mac=@browser.is_mac(),
      color_scheme~,
      appearance~,
      word_wrap~,
      brand~,
    )
  }).mount("app")
}
