// Pure diagram zoom bounds, lightbox overlay state, and keyboard spatial
// pan/zoom action mapping.

///|
const DiagramZoomMin : Int32 = 10

///|
const DiagramZoomMax : Int32 = 300

///|
const DiagramZoomStep : Int32 = 25

///|
const DiagramZoomSliderStep : Int32 = 5

///|
/// DOM ID of the diagram lightbox dialog panel.
pub const DiagramOverlayPanelId : String = "mc-diagram-overlay-panel"

///|
/// DOM ID of the diagram lightbox scroll canvas.
pub const DiagramOverlayCanvasId : String = "mc-diagram-overlay-canvas"

///|
/// DOM ID of the diagram lightbox image element.
pub const DiagramOverlayImgId : String = "mc-diagram-overlay-img"

///|
const DiagramPanStepPx : Int32 = 64

///|
const DiagramPanFastStepPx : Int32 = 192

///|
/// Smart-constructed diagram zoom percentage clamped to `[10, 300]`.
#derive(Eq, Debug)
pub struct ZoomPercent {
  priv value : Int32
}

///|
pub extend ZoomPercent with Eq::{equal, not_equal}

///|
pub extend ZoomPercent with @debug.Debug::{to_repr}

///|
/// Clamps a raw integer zoom percentage into the valid `[10, 300]` range.
pub fn ZoomPercent::clamped(raw : Int32) -> ZoomPercent {
  let value = if raw < DiagramZoomMin {
    DiagramZoomMin
  } else if raw > DiagramZoomMax {
    DiagramZoomMax
  } else {
    raw
  }
  { value, }
}

///|
/// Returns the clamped integer zoom percentage (`10..=300`).
pub fn ZoomPercent::value(self : ZoomPercent) -> Int32 {
  self.value
}

///|
/// Pure spatial navigation action derived from a keyboard press on a focused
/// diagram viewport.
#derive(Eq, Debug)
pub(all) enum DiagramPanAction {
  PanBy(Int32, Int32)
  PanToStart
  PanToEnd
  TriggerZoomIn
  TriggerZoomOut
  TriggerFit
}

///|
pub extend DiagramPanAction with Eq::{equal, not_equal}

///|
pub extend DiagramPanAction with @debug.Debug::{to_repr}

///|
/// Maps a keyboard event on a focused diagram canvas into a typed spatial
/// navigation or zoom action. Ignores modified browser shortcuts (`Ctrl`,
/// `Meta`, `Alt`).
pub fn DiagramPanAction::of_key(
  key~ : String,
  shift~ : Bool,
  ctrl~ : Bool,
  meta~ : Bool,
  alt~ : Bool,
  view_w~ : Int32 = 400,
  view_h~ : Int32 = 300,
) -> DiagramPanAction? {
  guard !ctrl && !meta && !alt else { return None }
  let step = if shift { DiagramPanFastStepPx } else { DiagramPanStepPx }
  let page_y = {
    let v = view_h * 4 / 5
    if v < 80 {
      80
    } else {
      v
    }
  }
  let page_x = {
    let v = view_w * 4 / 5
    if v < 80 {
      80
    } else {
      v
    }
  }
  match key {
    "ArrowLeft" => Some(PanBy(-step, 0))
    "ArrowRight" => Some(PanBy(step, 0))
    "ArrowUp" => Some(PanBy(0, -step))
    "ArrowDown" => Some(PanBy(0, step))
    "PageUp" => Some(if shift { PanBy(-page_x, 0) } else { PanBy(0, -page_y) })
    "PageDown" => Some(if shift { PanBy(page_x, 0) } else { PanBy(0, page_y) })
    "Home" => Some(PanToStart)
    "End" => Some(PanToEnd)
    "+" | "=" => Some(TriggerZoomIn)
    "-" | "_" => Some(TriggerZoomOut)
    "0" => Some(TriggerFit)
    _ => None
  }
}

///|
/// Large modal overlay state for inspecting a single rendered diagram.
/// Stores source inputs rather than cached SVG so appearance changes update live.
#derive(Eq, Debug)
pub(all) struct DiagramOverlay {
  id : String
  kind : DiagramFenceKind
  source : String
  zoom : DiagramZoom
}

///|
pub extend DiagramOverlay with Eq::{equal, not_equal}

///|
pub extend DiagramOverlay with @debug.Debug::{to_repr}

///|
/// Per-diagram zoom mode: `Fit` bounds the diagram cleanly inside the reading
/// card, while `Percent` scales the vector SVG to an exact clamped percentage.
#derive(Eq, Debug)
pub(all) enum DiagramZoom {
  Fit
  Percent(ZoomPercent)
}

///|
pub extend DiagramZoom with Eq::{equal, not_equal}

///|
pub extend DiagramZoom with @debug.Debug::{to_repr}

///|
/// Returns the default diagram zoom mode (`Fit`).
pub fn DiagramZoom::default() -> DiagramZoom {
  Fit
}

///|
/// Constructs a clamped explicit percentage zoom mode (`10..=300`).
pub fn DiagramZoom::percent(value : Int32) -> DiagramZoom {
  Percent(ZoomPercent::clamped(value))
}

///|
/// Parses a range slider string into a clamped `DiagramZoom`, falling back to
/// `Fit` when unparseable.
pub fn DiagramZoom::of_slider(text : String) -> DiagramZoom {
  let trimmed = text.trim().to_owned()
  if trimmed.is_empty() {
    return Fit
  }
  let mut acc = 0
  let mut has_digit = false
  for ch in trimmed {
    if ch is ('0'..<='9') {
      has_digit = true
      acc = acc * 10 + (ch.to_int() - '0'.to_int())
      if acc > DiagramZoomMax {
        return DiagramZoom::percent(DiagramZoomMax)
      }
    } else {
      return Fit
    }
  }
  if has_digit {
    DiagramZoom::percent(acc)
  } else {
    Fit
  }
}

///|
/// Returns the numeric position of the range slider (`100` while in `Fit`).
pub fn DiagramZoom::slider_value(self : DiagramZoom) -> Int32 {
  match self {
    Fit => 100
    Percent(p) => p.value()
  }
}

///|
/// Returns the human-readable zoom badge text (`"Fit"` or `"<N>%"`).
pub fn DiagramZoom::label(self : DiagramZoom) -> String {
  match self {
    Fit => "Fit"
    Percent(p) => "\{p.value()}%"
  }
}

///|
/// Steps zoom up cleanly relative to an actual measured rendered percentage.
pub fn DiagramZoom::step_in_from(current_pct : Int32) -> DiagramZoom {
  let raw = current_pct + DiagramZoomStep
  let snapped = (raw + 2) / DiagramZoomSliderStep * DiagramZoomSliderStep
  let ensured = if snapped <= current_pct {
    current_pct + DiagramZoomSliderStep
  } else {
    snapped
  }
  DiagramZoom::percent(ensured)
}

///|
/// Steps zoom down cleanly relative to an actual measured rendered percentage.
pub fn DiagramZoom::step_out_from(current_pct : Int32) -> DiagramZoom {
  let raw = current_pct - DiagramZoomStep
  let snapped = (raw + 2) / DiagramZoomSliderStep * DiagramZoomSliderStep
  let ensured = if snapped >= current_pct {
    current_pct - DiagramZoomSliderStep
  } else {
    snapped
  }
  DiagramZoom::percent(ensured)
}

///|
/// Decreases zoom by one step (`25%`), clamping at the minimum.
pub fn DiagramZoom::zoom_out(self : DiagramZoom) -> DiagramZoom {
  match self {
    Fit => DiagramZoom::step_out_from(100)
    Percent(p) => DiagramZoom::percent(p.value() - DiagramZoomStep)
  }
}

///|
/// Increases zoom by one step (`25%`), clamping at the maximum.
pub fn DiagramZoom::zoom_in(self : DiagramZoom) -> DiagramZoom {
  match self {
    Fit => DiagramZoom::step_in_from(100)
    Percent(p) => DiagramZoom::percent(p.value() + DiagramZoomStep)
  }
}

///|
/// Returns `true` when the zoom level can decrease further.
pub fn DiagramZoom::can_zoom_out(self : DiagramZoom) -> Bool {
  match self {
    Fit => true
    Percent(p) => p.value() > DiagramZoomMin
  }
}

///|
/// Returns `true` when the zoom level can increase further.
pub fn DiagramZoom::can_zoom_in(self : DiagramZoom) -> Bool {
  match self {
    Fit => true
    Percent(p) => p.value() < DiagramZoomMax
  }
}
