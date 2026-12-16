// First-class reusable SVG icon catalog with explicit accessibility semantics
// and theme-inheriting stroke styling (`stroke="currentColor"`, `24x24` viewBox).

///|
/// Maximum character length for a standalone icon accessible label.
let accessible_label_max : Int32 = 120

///|
/// Raised when a standalone icon accessible label breaks its domain rules.
#derive(Eq, Debug)
pub suberror AssetLabelError {
  Empty
  TooLong(Int32)
  ContainsControlChar(String)
}

///|
pub extend AssetLabelError with Eq::{equal, not_equal}

///|
pub extend AssetLabelError with @debug.Debug::{to_repr}

///|
/// A validated non-empty printable accessible label (`1..=120` chars) for a
/// standalone meaningful SVG asset.
#derive(Eq, Debug)
pub struct AccessibleLabel {
  priv text : String
}

///|
pub extend AccessibleLabel with Eq::{equal, not_equal}

///|
pub extend AccessibleLabel with @debug.Debug::{to_repr}

///|
fn has_control_char(text : String) -> Bool {
  text.iter().any(c => c < ' ' || c == '\u{7f}')
}

///|
/// Parses a trimmed accessible label, rejecting empty, oversized, or
/// control-character text.
pub fn AccessibleLabel::AccessibleLabel(
  text : String,
) -> AccessibleLabel raise AssetLabelError {
  let trimmed = text.trim().to_owned()
  guard !trimmed.is_empty() else { raise Empty }
  let len = trimmed.iter().count()
  guard len <= accessible_label_max else { raise TooLong(len) }
  guard !has_control_char(trimmed) else { raise ContainsControlChar(trimmed) }
  { text: trimmed, }
}

///|
/// Returns the validated accessible label string.
pub fn AccessibleLabel::as_str(self : AccessibleLabel) -> String {
  self.text
}

///|
/// Closed catalog of reusable 24x24 stroke icons for the Mission Control web UI.
#derive(Eq, Debug)
pub(all) enum Icon {
  Search
  Close
  Plus
  Power
  Menu
  SidebarToggle
  PanelLeftClose
  PanelLeftOpen
  PanelRightClose
  PanelRightOpen
  Settings
  ChevronLeft
  ChevronRight
  ChevronDown
  ChevronUp
  Folder
  Repo
  Branch
  Commit
  Layers
  Link
  Sun
  Moon
  Monitor
  Warning
  WrapText
  Copy
  Check
  Maximize
  Minimize
  ExternalLink
  Activity
  Pause
  Play
  Refresh
  Trash
  Pencil
  RotateCcw
  Pin
  Terminal
  Shield
  BookOpen
  Database
  FileText
  Wrench
  LayoutGrid
  List
  Columns
  /// A speech bubble, for the comments of a document.
  MessageSquare
  /// A clock face, for estimated reading time.
  Clock
  /// A speaker with sound waves, for voice narration.
  Volume2
  /// A muted speaker, for disabled or unavailable voice narration.
  VolumeX
  /// A square stop mark, for stopping playback.
  Square
  /// A gauge dial, for the scoring inspector tab.
  Gauge
  /// A house, for the strip item `Home`.
  House
  /// A box, for the strip item `Products`.
  Package
  /// Rings around a point, for the strip item `Intent`.
  Target
  /// A robot head, for the strip item `Agents`.
  Bot
  /// Provider marks from https://lobehub.com/icons/claudecode and https://lobehub.com/icons/openai.
  ClaudeCode
  OpenAI
  ArrowUp
  /// Two steps joined by a line, for the strip item `Process`.
  Workflow
  /// Two people for the shared directory.
  Users
  /// An octagon with a cross, for a problem of the severity `Error`.
  OctagonX
  /// A circle with the letter i, for a problem of the severity `Info`.
  Info
  /// An archive box, for archived products and lifecycle actions.
  Archive
  /// Angle brackets, for toggling OKF Markdown source preview.
  Code
  /// An empty circle, for a milestone that is open.
  Circle
  /// A circle with a question mark, for a result that is unknown.
  CircleHelp
}

///|
pub extend Icon with Eq::{equal, not_equal}

///|
pub extend Icon with @debug.Debug::{to_repr}

///|
/// Returns every icon in the catalog for exhaustive testing and verification.
pub fn Icon::all() -> ReadOnlyArray[Icon] {
  [
    Search,
    Close,
    Plus,
    Power,
    Menu,
    SidebarToggle,
    PanelLeftClose,
    PanelLeftOpen,
    PanelRightClose,
    PanelRightOpen,
    Settings,
    ChevronLeft,
    ChevronRight,
    ChevronDown,
    ChevronUp,
    Folder,
    Repo,
    Branch,
    Commit,
    Layers,
    Link,
    Sun,
    Moon,
    Monitor,
    Warning,
    WrapText,
    Copy,
    Check,
    Maximize,
    Minimize,
    ExternalLink,
    Activity,
    Pause,
    Play,
    Refresh,
    Trash,
    Pencil,
    RotateCcw,
    Pin,
    Terminal,
    Shield,
    BookOpen,
    Database,
    FileText,
    Wrench,
    LayoutGrid,
    List,
    Columns,
    MessageSquare,
    Clock,
    Circle,
    CircleHelp,
    Volume2,
    VolumeX,
    Square,
    Gauge,
    House,
    Package,
    Target,
    Bot,
    ClaudeCode,
    OpenAI,
    ArrowUp,
    Workflow,
    Users,
    OctagonX,
    Info,
    Archive,
    Code,
  ]
}

///|
/// Returns the raw embedded 24x24 SVG document for this icon from
/// `apps/web/assets/svg/icons/*.svg`.
pub fn Icon::svg_source(self : Icon) -> String {
  match self {
    Search => svg.icons.search_svg
    Close => svg.icons.close_svg
    Plus => svg.icons.plus_svg
    Power => svg.icons.power_svg
    Menu => svg.icons.menu_svg
    SidebarToggle => svg.icons.sidebar_toggle_svg
    PanelLeftClose => svg.icons.panel_left_close_svg
    PanelLeftOpen => svg.icons.panel_left_open_svg
    PanelRightClose => svg.icons.panel_right_close_svg
    PanelRightOpen => svg.icons.panel_right_open_svg
    Settings => svg.icons.settings_svg
    ChevronLeft => svg.icons.chevron_left_svg
    ChevronRight => svg.icons.chevron_right_svg
    ChevronDown => svg.icons.chevron_down_svg
    ChevronUp => svg.icons.chevron_up_svg
    Folder => svg.icons.folder_svg
    Repo => svg.icons.repo_svg
    Branch => svg.icons.branch_svg
    Commit => svg.icons.commit_svg
    Layers => svg.icons.layers_svg
    Link => svg.icons.link_svg
    Sun => svg.icons.sun_svg
    Moon => svg.icons.moon_svg
    Monitor => svg.icons.monitor_svg
    Warning => svg.icons.warning_svg
    WrapText => svg.icons.wrap_text_svg
    Copy => svg.icons.copy_svg
    Check => svg.icons.check_svg
    Maximize => svg.icons.maximize_svg
    Minimize => svg.icons.minimize_svg
    ExternalLink => svg.icons.external_link_svg
    Activity => svg.icons.activity_svg
    Pause => svg.icons.pause_svg
    Play => svg.icons.play_svg
    Refresh => svg.icons.refresh_svg
    Trash => svg.icons.trash_svg
    Pencil => svg.icons.pencil_svg
    RotateCcw => svg.icons.rotate_ccw_svg
    Pin => svg.icons.pin_svg
    Terminal => svg.icons.terminal_svg
    Shield => svg.icons.shield_svg
    BookOpen => svg.icons.book_open_svg
    Database => svg.icons.database_svg
    FileText => svg.icons.file_text_svg
    Wrench => svg.icons.wrench_svg
    LayoutGrid => svg.icons.layout_grid_svg
    List => svg.icons.list_svg
    Columns => svg.icons.columns_svg
    MessageSquare => svg.icons.message_square_svg
    Clock => svg.icons.clock_svg
    Circle => svg.icons.circle_svg
    CircleHelp => svg.icons.circle_help_svg
    Volume2 => svg.icons.volume_2_svg
    VolumeX => svg.icons.volume_x_svg
    Square => svg.icons.square_svg
    Gauge => svg.icons.gauge_svg
    House => svg.icons.house_svg
    Package => svg.icons.package_svg
    Target => svg.icons.target_svg
    Bot => svg.icons.bot_svg
    ClaudeCode => svg.icons.claude_code_svg
    OpenAI => svg.icons.openai_svg
    ArrowUp => svg.icons.arrow_up_svg
    Workflow => svg.icons.workflow_svg
    Users => svg.icons.users_svg
    OctagonX => svg.icons.octagon_x_svg
    Info => svg.icons.info_svg
    Archive => svg.icons.archive_svg
    Code => svg.icons.code_svg
  }
}

///|
/// Returns the canonical 24x24 SVG path data extracted from this icon's
/// embedded `.svg` source file.
pub fn Icon::path_data(self : Icon) -> String {
  extract_svg_path_data(self.svg_source())
}

///|
/// Closed set of pixel sizes for vector icons in the Mission Control web UI.
#derive(Eq, Debug)
pub(all) enum IconSize {
  Xs
  Sm
  Md
  Lg
  Icon
  Xl
}

///|
pub extend IconSize with Eq::{equal, not_equal}

///|
pub extend IconSize with @debug.Debug::{to_repr}

///|
/// Returns the pixel width and height for this icon size.
pub fn IconSize::px(self : IconSize) -> Int32 {
  match self {
    Xs => 11
    Sm => 12
    Md => 13
    Lg => 14
    Icon => 16
    Xl => 20
  }
}

///|
/// Accessibility mode for a rendered vector icon.
#derive(Eq, Debug)
pub(all) enum IconSemantics {
  /// Paired with adjacent text or a button `aria-label`; hidden from assistive tech.
  Decorative
  /// Standalone icon conveying meaning; rendered with `role="img"` and `aria-label`.
  Labeled(AccessibleLabel)
}

///|
pub extend IconSemantics with Eq::{equal, not_equal}

///|
pub extend IconSemantics with @debug.Debug::{to_repr}

///|
/// Pure inspectable descriptor for a rendered vector icon.
#derive(Eq, Debug)
pub struct IconSpec {
  priv kind : Icon
  priv size : IconSize
  priv semantics : IconSemantics
}

///|
pub extend IconSpec with Eq::{equal, not_equal}

///|
pub extend IconSpec with @debug.Debug::{to_repr}

///|
/// Builds a decorative icon descriptor (`aria-hidden="true"`).
pub fn IconSpec::decorative(kind : Icon, size~ : IconSize = Icon) -> IconSpec {
  { kind, size, semantics: Decorative, }
}

///|
/// Builds a standalone labeled icon descriptor (`role="img"`, `aria-label`).
pub fn IconSpec::labeled(
  kind : Icon,
  label : AccessibleLabel,
  size~ : IconSize = Icon,
) -> IconSpec {
  { kind, size, semantics: Labeled(label), }
}

///|
/// Returns the SVG path data for this descriptor.
pub fn IconSpec::path_data(self : IconSpec) -> String {
  self.kind.path_data()
}

///|
/// Returns the pixel size for this descriptor.
pub fn IconSpec::px(self : IconSpec) -> Int32 {
  self.size.px()
}

///|
/// Returns the canonical SVG viewBox string from this icon's embedded `.svg` source.
pub fn IconSpec::view_box(self : IconSpec) -> String {
  parse_embedded_svg(self.kind.svg_source()).view_box
}

///|
/// Returns `"true"` when the icon is decorative, or `None` when labeled.
pub fn IconSpec::aria_hidden(self : IconSpec) -> String? {
  match self.semantics {
    Decorative => Some("true")
    Labeled(_) => None
  }
}

///|
/// Returns `Some("img")` when the icon is standalone and labeled.
pub fn IconSpec::role(self : IconSpec) -> String? {
  match self.semantics {
    Decorative => None
    Labeled(_) => Some("img")
  }
}

///|
/// Returns the accessible label text when the icon is standalone and labeled.
pub fn IconSpec::aria_label(self : IconSpec) -> String? {
  match self.semantics {
    Decorative => None
    Labeled(label) => Some(label.as_str())
  }
}

///|
/// Renders an `IconSpec` to an inline flex wrapper containing the embedded 24x24 SVG.
pub fn IconSpec::render(self : IconSpec) -> @html.Html {
  let wrapper_attrs = match self.semantics {
    Decorative => @html.Attrs::build().aria_hidden("true")
    Labeled(label) =>
      @html.Attrs::build().role("img").aria_label(label.as_str())
  }
  @html.span(
    style=[
      "display:inline-flex;align-items:center;justify-content:center;flex:none",
    ],
    attrs=wrapper_attrs,
    render_embedded_svg(self.kind.svg_source(), self.size),
  )
}

///|
/// Renders a decorative 24x24 icon hidden from assistive technologies.
pub fn decorative_icon(kind : Icon, size~ : IconSize = Icon) -> @html.Html {
  IconSpec::decorative(kind, size~).render()
}

///|
/// Renders a standalone meaningful 24x24 icon with `role="img"` and `aria-label`.
pub fn labeled_icon(
  kind : Icon,
  label : AccessibleLabel,
  size~ : IconSize = Icon,
) -> @html.Html {
  IconSpec::labeled(kind, label, size~).render()
}

///|
/// Returns the backend icon for a project card: a folder icon for plain folders
/// and a repository icon for VCS-backed projects.
pub fn project_backend_icon(
  backend : @app.BackendId,
  size~ : IconSize = Lg,
) -> @html.Html {
  if backend == @app.BackendId::folder() {
    decorative_icon(Folder, size~)
  } else {
    decorative_icon(Repo, size~)
  }
}

///|
/// Returns the position icon for a workspace card or pill: branch, detached
/// commit, or plain folder.
pub fn position_icon(
  position : @app.Position,
  size~ : IconSize = Md,
) -> @html.Html {
  match position {
    OnLine(..) | Unborn(..) => decorative_icon(Branch, size~)
    Detached(..) => decorative_icon(Commit, size~)
    Unversioned => decorative_icon(Folder, size~)
  }
}
