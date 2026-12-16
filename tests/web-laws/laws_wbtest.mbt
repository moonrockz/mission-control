// Property-based domain laws for the modularized Mission Control web UI packages.

///|
fn pick(choice : UInt32, length : Int32) -> Int32 {
  (choice % length.reinterpret_as_uint()).reinterpret_as_int()
}

///|
#derive(Debug)
priv struct LabelTokens {
  words : ReadOnlyArray[UInt32]
  lead_spaces : UInt32
  trail_spaces : UInt32
}

///|
let label_words : ReadOnlyArray[String] = [
  "Project", "Workspace", "Open", "Close", "Sidebar", "Settings", "Verify", "Gate",
  "Moonrockz", "42",
]

///|
impl @quickcheck.Arbitrary for LabelTokens with fn arbitrary(size, state) {
  let (first, rest, lead_spaces, trail_spaces) : (
    UInt32,
    Array[UInt32],
    UInt32,
    UInt32,
  ) = @quickcheck.Arbitrary::arbitrary(size, state)
  {
    words: ReadOnlyArray::from_iter([first, ..rest].iter().take(6)),
    lead_spaces: lead_spaces % 4U,
    trail_spaces: trail_spaces % 4U,
  }
}

///|
impl @shrink.Shrink for LabelTokens with fn shrink(self) {
  @shrink.Shrink::shrink(self.words)
  .filter(w => !w.is_empty())
  .map(words => { ..self, words, })
}

///|
test "law: AccessibleLabel trims valid single-line text and rejects empty, control chars, or overlong input" {
  @expect.for_all(
    (case_ : LabelTokens) => {
      let body = case_.words
        .map(w => label_words[pick(w, label_words.length())])
        .join(" ")
      let pad_left = " ".repeat(case_.lead_spaces.reinterpret_as_int())
      let pad_right = " ".repeat(case_.trail_spaces.reinterpret_as_int())
      let raw = "\{pad_left}\{body}\{pad_right}"
      let parsed = @assets.AccessibleLabel(raw) catch {
        _ => abort("generated single-line label must parse")
      }
      @expect.expect_all(s => {
        s.expect(parsed.as_str(), label="trimmed value").to_equal(body)
        let reparsed = @assets.AccessibleLabel(parsed.as_str()) catch {
          _ => {
            s.expect(false, label="parsed label must reparse").to_be_true()
            return
          }
        }
        s.expect(reparsed == parsed, label="idempotent parse").to_be_true()
        let empty_err : Bool = match
          (Ok(@assets.AccessibleLabel(pad_left)) catch {
            @assets.Empty => Err(true)
            _ => Err(false)
          }) {
          Err(true) => true
          _ => false
        }
        s.expect(empty_err, label="whitespace-only raises Empty").to_be_true()
        let lf_err : Bool = match
          (Ok(@assets.AccessibleLabel("\{body}\nmore")) catch {
            @assets.ContainsControlChar(_) => Err(true)
            _ => Err(false)
          }) {
          Err(true) => true
          _ => false
        }
        s.expect(lf_err, label="LF raises ContainsControlChar").to_be_true()
        let max_ok : Bool = match
          (Ok(@assets.AccessibleLabel("a".repeat(120))) catch {
            _ => Err(false)
          }) {
          Ok(lbl) => lbl.as_str().length() == 120
          Err(_) => false
        }
        s.expect(max_ok, label="120 chars parses cleanly").to_be_true()
        let long_err : Bool = match
          (Ok(@assets.AccessibleLabel("a".repeat(121))) catch {
            @assets.TooLong(121) => Err(true)
            _ => Err(false)
          }) {
          Err(true) => true
          _ => false
        }
        s.expect(long_err, label=">120 chars raises TooLong(121)").to_be_true()
      })
    },
    count=120,
    max_size=12,
    max_shrinks=40,
    seed=2026120501UL,
  )
}

///|
#derive(Debug)
priv struct IconCase {
  icon_idx : UInt32
  size_idx : UInt32
}

///|
impl @quickcheck.Arbitrary for IconCase with fn arbitrary(size, state) {
  let (icon_idx, size_idx) : (UInt32, UInt32) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  { icon_idx, size_idx, }
}

///|
impl @shrink.Shrink for IconCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.icon_idx)
  .map(icon_idx => { ..self, icon_idx, })
  .concat(
    @shrink.Shrink::shrink(self.size_idx).map(size_idx => { ..self, size_idx, }),
  )
}

///|
let all_icon_sizes : ReadOnlyArray[@assets.IconSize] = [
  @assets.IconSize::Xs,
  Sm,
  Md,
  Lg,
  Icon,
  Xl,
]

///|
test "law: every Icon variant and IconSize yields non-empty paths and valid accessibility specs" {
  let catalog = @assets.Icon::all()
  @expect.for_all(
    (case_ : IconCase) => {
      let icon = catalog[pick(case_.icon_idx, catalog.length())]
      let size = all_icon_sizes[pick(case_.size_idx, all_icon_sizes.length())]
      let label = try! @assets.AccessibleLabel("Status icon")
      let dec_spec = @assets.IconSpec::decorative(icon, size~)
      let lab_spec = @assets.IconSpec::labeled(icon, label, size~)
      @expect.expect_all(s => {
        s.expect(size.px() > 0, label="positive pixel size").to_be_true()
        s
        .expect(icon.path_data().length() > 0, label="non-empty SVG path")
        .to_be_true()
        s
        .expect(dec_spec.aria_hidden(), label="decorative aria-hidden")
        .to_equal(Some("true"))
        s.expect(dec_spec.role(), label="decorative has no role").to_equal(None)
        s
        .expect(lab_spec.aria_hidden(), label="labeled has no aria-hidden")
        .to_equal(None)
        s
        .expect(lab_spec.role(), label="labeled role=img")
        .to_equal(Some("img"))
        s
        .expect(lab_spec.aria_label(), label="labeled aria-label")
        .to_equal(Some("Status icon"))
        dec_spec.render() |> ignore
        lab_spec.render() |> ignore
        @assets.moonrockz_emblem(size~) |> ignore
      })
    },
    count=120,
    max_size=10,
    max_shrinks=20,
    seed=2026120502UL,
  )
}

///|
#derive(Debug)
priv struct RgbPair {
  r1 : UInt32
  g1 : UInt32
  b1 : UInt32
  r2 : UInt32
  g2 : UInt32
  b2 : UInt32
  alpha_pct : UInt32
}

///|
impl @quickcheck.Arbitrary for RgbPair with fn arbitrary(size, state) {
  let (r1, g1, b1, r2, g2, b2, alpha_pct) : (
    UInt32,
    UInt32,
    UInt32,
    UInt32,
    UInt32,
    UInt32,
    UInt32,
  ) = @quickcheck.Arbitrary::arbitrary(size, state)
  {
    r1: r1 % 256U,
    g1: g1 % 256U,
    b1: b1 % 256U,
    r2: r2 % 256U,
    g2: g2 % 256U,
    b2: b2 % 256U,
    alpha_pct: alpha_pct % 101U,
  }
}

///|
impl @shrink.Shrink for RgbPair with fn shrink(self) {
  @shrink.Shrink::shrink(self.r1)
  .map(r1 => { ..self, r1: r1 % 256U, })
  .concat(
    @shrink.Shrink::shrink(self.alpha_pct).map(alpha_pct => {
      ..self,
      alpha_pct: alpha_pct % 101U,
    }),
  )
}

///|
test "law: Rgb contrast is symmetric, >= 1.0, and all 36 scheme, appearance and contrast combinations meet WCAG AA 4.5:1" {
  @expect.for_all(
    (pair : RgbPair) => {
      let c1 = try! @theme.Rgb(
        pair.r1.reinterpret_as_int(),
        pair.g1.reinterpret_as_int(),
        pair.b1.reinterpret_as_int(),
      )
      let c2 = try! @theme.Rgb(
        pair.r2.reinterpret_as_int(),
        pair.g2.reinterpret_as_int(),
        pair.b2.reinterpret_as_int(),
      )
      let alpha = pair.alpha_pct.reinterpret_as_int().to_double() / 100.0
      let blended = c1.blend_over(alpha, c2)
      let lum1 = c1.relative_luminance()
      let lum_b = blended.relative_luminance()
      let ab = c1.contrast_ratio(c2)
      let ba = c2.contrast_ratio(c1)
      let self_ratio = c1.contrast_ratio(c1)
      @expect.expect_all(s => {
        s
        .expect(lum1 >= 0.0 && lum1 <= 1.0, label="luminance in [0,1]")
        .to_be_true()
        s
        .expect(
          lum_b >= 0.0 && lum_b <= 1.0,
          label="blended luminance in [0,1]",
        )
        .to_be_true()
        s
        .expect(ab >= 1.0 && ab <= 21.0001, label="contrast in [1,21]")
        .to_be_true()
        s
        .expect((ab - ba).abs() < 0.000001, label="contrast symmetry")
        .to_be_true()
        s
        .expect((self_ratio - 1.0).abs() < 0.000001, label="self contrast is 1")
        .to_be_true()
      })
    },
    count=150,
    max_size=12,
    max_shrinks=30,
    seed=2026120503UL,
  )
  for scheme in @theme.ColorScheme::all() {
    for dark in [false, true] {
      for high in [false, true] {
        let tokens = @theme.SchemeTokens::of(scheme, dark~, high~)
        @expect.expect(tokens.min_required_contrast() >= 4.5).to_be_true()
      }
    }
  }
}

///|
test "law: Zen returns the same panes, format and visual preferences" {
  @expect.for_all(
    (input : (UInt32, UInt32, Bool)) => {
      let (color, contrast, hidden) = input
      let schemes = @theme.ColorScheme::all()
      let modes = [@theme.Contrast::System, Standard, High]
      let initial = @state.Model(
        surface=Browser,
        instance=@app.InstanceName::of_channel(Stable),
        primary_sidebar=if hidden { Hidden } else { Shown },
        window=@state.Wide,
        color_scheme=schemes[pick(color, schemes.length())],
        contrast=modes[pick(contrast, modes.length())],
      )
      let (zen, _) = @state.step(initial, FocusChanged(EnterZen))
      let (restored, _) = @state.step(zen, FocusChanged(Leave))
      @expect.expect_all(s => {
        s.expect(zen.focus_mode.name()).to_equal("zen")
        s.expect(restored.focus_mode).to_equal(initial.focus_mode)
        s.expect(restored.primary_sidebar).to_equal(initial.primary_sidebar)
        s.expect(restored.read_mode).to_equal(initial.read_mode)
        s.expect(restored.color_scheme).to_equal(initial.color_scheme)
        s.expect(restored.contrast).to_equal(initial.contrast)
      })
    },
    count=60,
    max_size=10,
    max_shrinks=20,
    seed=2026121501UL,
  )
}

///|
#derive(Debug)
priv struct RouteCase {
  kind : UInt32
  proj_num : UInt32
  ws_num : UInt32
}

///|
impl @quickcheck.Arbitrary for RouteCase with fn arbitrary(size, state) {
  let (kind, proj_num, ws_num) : (UInt32, UInt32, UInt32) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  { kind: kind % 4U, proj_num: proj_num % 9999U, ws_num: ws_num % 9999U, }
}

///|
impl @shrink.Shrink for RouteCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.proj_num)
  .map(proj_num => { ..self, proj_num: proj_num % 9999U, })
  .concat(
    @shrink.Shrink::shrink(self.ws_num).map(ws_num => {
      ..self,
      ws_num: ws_num % 9999U,
    }),
  )
}

///|
fn make_project_id(n : UInt32) -> @app.ProjectId {
  let suffix = n.to_string().pad_start(8, '0')
  try! @app.ProjectId("urn:mc:proj:p-\{suffix}")
}

///|
fn make_workspace_id(n : UInt32) -> @app.WorkspaceId {
  let suffix = n.to_string().pad_start(8, '0')
  try! @app.WorkspaceId("urn:mc:ws:w-\{suffix}")
}

///|
test "law: each route, also #/home, round-trips through its hash and percent-encoded colons" {
  @expect.for_all(
    (case_ : RouteCase) => {
      let route : @state.Route = match case_.kind {
        0U => NoRoute
        3U => HomeRoute
        1U => ProjectRoute(make_project_id(case_.proj_num))
        _ =>
          WorkspaceRoute(
            make_project_id(case_.proj_num),
            make_workspace_id(case_.ws_num),
          )
      }
      let hash = route.to_hash()
      let encoded = hash.replace_all(old=":", new="%3A")
      @expect.expect_all(s => {
        s
        .expect(@state.parse_route(hash) == route, label="canonical round-trip")
        .to_be_true()
        s
        .expect(
          @state.parse_route(encoded) == route,
          label="percent-encoded round-trip",
        )
        .to_be_true()
      })
    },
    count=150,
    max_size=12,
    max_shrinks=30,
    seed=2026120504UL,
  )
}

///|
#derive(Debug)
priv struct NavOps {
  ops : ReadOnlyArray[(UInt32, UInt32)]
}

///|
impl @quickcheck.Arbitrary for NavOps with fn arbitrary(size, state) {
  let raw : Array[(UInt32, UInt32)] = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  { ops: ReadOnlyArray::from_iter(raw.iter().take(90)), }
}

///|
impl @shrink.Shrink for NavOps with fn shrink(self) {
  @shrink.Shrink::shrink(self.ops).map(ops => { ops, })
}

///|
let all_perspectives : ReadOnlyArray[@state.Perspective] = [
  Plan,
  Build,
  Review,
  Knowledge,
]

///|
let all_plan_views : ReadOnlyArray[@state.PlanView] = [
  Board,
  Intents,
  Specs,
  StateMachine,
  Bpmn,
]

///|
let all_review_docs : ReadOnlyArray[@state.ReviewDocId] = [
  Proposal,
  Design,
  Spec,
  Tasks,
]

///|
fn target_from(code : UInt32) -> @state.NavTarget {
  let pid = make_project_id(code % 4U)
  let route : @state.Route = if code % 5U == 0U {
    NoRoute
  } else {
    ProjectRoute(pid)
  }
  @state.NavTarget(
    route~,
    perspective=all_perspectives[pick(code / 2U, all_perspectives.length())],
    plan_view=all_plan_views[pick(code / 7U, all_plan_views.length())],
    review_doc=all_review_docs[pick(code / 11U, all_review_docs.length())],
  )
}

///|
test "law: NavHistory stays bounded, deduplicates, round-trips back/forward, and prunes cleanly" {
  @expect.for_all(
    (case_ : NavOps) => {
      let mut h = @state.NavHistory(target_from(0U))
      @expect.expect_all(s => {
        for op in case_.ops {
          let (kind, arg) = op
          match kind % 5U {
            0U | 1U => {
              let t = target_from(arg)
              let before_cur = h.current()
              let next = h.push(t)
              if t == before_cur {
                s
                .expect(next == h, label="duplicate push is a no-op")
                .to_be_true()
              } else {
                s
                .expect(next.current() == t, label="push updates current")
                .to_be_true()
                s
                .expect(next.can_go_back(), label="push enables back")
                .to_be_true()
                s
                .expect(next.can_go_forward(), label="push clears forward")
                .to_be_false()
                match next.go_back() {
                  Some((backed, prev)) => {
                    s
                    .expect(prev == before_cur, label="back returns previous")
                    .to_be_true()
                    match backed.go_forward() {
                      Some((_, fwd)) =>
                        s
                        .expect(
                          fwd == t,
                          label="forward restores pushed target",
                        )
                        .to_be_true()
                      None =>
                        s
                        .expect(false, label="forward must succeed after back")
                        .to_be_true()
                    }
                  }
                  None =>
                    s
                    .expect(false, label="back must succeed after push")
                    .to_be_true()
                }
              }
              h = next
            }
            2U =>
              match h.go_back() {
                Some((next, _)) => h = next
                None =>
                  s
                  .expect(h.can_go_back(), label="go_back None matches flag")
                  .to_be_false()
              }
            3U =>
              match h.go_forward() {
                Some((next, _)) => h = next
                None =>
                  s
                  .expect(
                    h.can_go_forward(),
                    label="go_forward None matches flag",
                  )
                  .to_be_false()
              }
            _ => {
              let pid = make_project_id(arg % 4U)
              let pruned = h.prune_project(pid)
              s
              .expect(
                pruned.current().route.project() != Some(pid),
                label="pruned current excludes removed project",
              )
              .to_be_true()
              h = pruned
            }
          }
          s
          .expect(
            h.back_len() <= 64 && h.forward_len() <= 64,
            label="history bounds (<= 64)",
          )
          .to_be_true()
        }
      })
    },
    count=120,
    max_size=90,
    max_shrinks=40,
    seed=2026120505UL,
  )
}

///|
#derive(Debug)
priv struct BrandCase {
  title_idx : UInt32
  mark_kind : UInt32
  mono_idx : UInt32
  emoji_idx : UInt32
}

///|
impl @quickcheck.Arbitrary for BrandCase with fn arbitrary(size, state) {
  let (title_idx, mark_kind, mono_idx, emoji_idx) : (
    UInt32,
    UInt32,
    UInt32,
    UInt32,
  ) = @quickcheck.Arbitrary::arbitrary(size, state)
  { title_idx, mark_kind: mark_kind % 4U, mono_idx, emoji_idx, }
}

///|
impl @shrink.Shrink for BrandCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.mark_kind).map(mark_kind => {
    ..self,
    mark_kind: mark_kind % 4U,
  })
}

///|
let brand_titles : ReadOnlyArray[String] = [
  "Mission Control", "Acme Platform", "Apollo Ops", "Starlight",
]

///|
let brand_monograms : ReadOnlyArray[String] = ["MC", "AC", "Z9", "OPS"]

///|
let brand_emojis : ReadOnlyArray[String] = ["🚀", "🌙", "⚡", "🧭"]

///|
let tiny_png_data_url : String = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="

///|
test "law: BrandConfig round-trips through browser storage encoding" {
  @expect.for_all(
    (case_ : BrandCase) => {
      let title = @state.BrandTitle::parse(
        brand_titles[pick(case_.title_idx, brand_titles.length())],
      ).unwrap()
      let mark : @state.BrandMark = match case_.mark_kind {
        0U => Moonrockz
        1U =>
          Monogram(
            @state.BrandMonogram::parse(
              brand_monograms[pick(case_.mono_idx, brand_monograms.length())],
            ).unwrap(),
          )
        2U =>
          Emoji(
            @state.BrandEmoji::parse(
              brand_emojis[pick(case_.emoji_idx, brand_emojis.length())],
            ).unwrap(),
          )
        _ =>
          CustomImage(@state.BrandImageUrl::parse(tiny_png_data_url).unwrap())
      }
      let cfg = @state.BrandConfig(mark~, title~)
      let decoded = @state.BrandConfig::of_stored(cfg.stored())
      @expect.expect(decoded == cfg, label="brand storage round-trip").to_be_true()
    },
    count=120,
    max_size=10,
    max_shrinks=20,
    seed=2026120506UL,
  )
}

///|
#derive(Debug)
priv struct ZoomCase {
  raw : Int32
}

///|
impl @quickcheck.Arbitrary for ZoomCase with fn arbitrary(size, state) {
  let v : Int32 = @quickcheck.Arbitrary::arbitrary(size, state)
  { raw: v % 450, }
}

///|
impl @shrink.Shrink for ZoomCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.raw).map(raw => { raw, })
}

///|
test "law: ZoomPercent clamps into [10, 300] and DiagramZoom stepping is bounded and monotonic" {
  @expect.for_all(
    (case_ : ZoomCase) => {
      let raw = case_.raw
      let zp = @diagrams.ZoomPercent::clamped(raw)
      let dz = @diagrams.DiagramZoom::percent(raw)
      let stepped_in = dz.zoom_in()
      let stepped_out = dz.zoom_out()
      let from_slider = @diagrams.DiagramZoom::of_slider(
        dz.slider_value().to_string(),
      )
      @expect.expect_all(s => {
        s
        .expect(
          zp.value() >= 10 && zp.value() <= 300,
          label="ZoomPercent::clamped in [10, 300]",
        )
        .to_be_true()
        if raw >= 10 && raw <= 300 {
          s.expect(zp.value(), label="in-range value preserved").to_equal(raw)
        }
        s
        .expect(
          stepped_in.slider_value() >= dz.slider_value() &&
          stepped_in.slider_value() <= 300,
          label="zoom_in monotonic and <= 300",
        )
        .to_be_true()
        s
        .expect(
          stepped_out.slider_value() <= dz.slider_value() &&
          stepped_out.slider_value() >= 10,
          label="zoom_out monotonic and >= 10",
        )
        .to_be_true()
        s.expect(from_slider == dz, label="slider round-trip").to_be_true()
      })
    },
    count=200,
    max_size=20,
    max_shrinks=40,
    seed=2026120507UL,
  )
}

///|
#derive(Debug)
priv struct LoopbackCase {
  host_idx : UInt32
  port : UInt32
  token_idx : UInt32
}

///|
impl @quickcheck.Arbitrary for LoopbackCase with fn arbitrary(size, state) {
  let (host_idx, port, token_idx) : (UInt32, UInt32, UInt32) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  { host_idx: host_idx % 2U, port: 1024U + port % 60000U, token_idx, }
}

///|
impl @shrink.Shrink for LoopbackCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.port).map(port => {
    ..self,
    port: 1024U + port % 60000U,
  })
}

///|
let loopback_hosts : ReadOnlyArray[String] = ["127.0.0.1", "localhost"]

///|
let sample_tokens : ReadOnlyArray[String] = [
  "abc12345", "TOKEN_XYZ-99", "deadbeef01234567",
]

///|
test "law: LocalLaunchUrl accepts loopback HTTP launch URLs and rejects remote hosts or schemes" {
  @expect.for_all(
    (case_ : LoopbackCase) => {
      let host = loopback_hosts[pick(case_.host_idx, loopback_hosts.length())]
      let token = sample_tokens[pick(case_.token_idx, sample_tokens.length())]
      let url = "http://\{host}:\{case_.port}/#t=\{token}"
      @expect.expect_all(s => {
        match @reconnect.LocalLaunchUrl::parse(url) {
          Some(parsed) =>
            s
            .expect(parsed.as_str(), label="preserves valid loopback URL")
            .to_equal(url)
          None =>
            s.expect(false, label="valid loopback URL must parse").to_be_true()
        }
        s
        .expect(
          @reconnect.LocalLaunchUrl::parse(
            "https://example.com:\{case_.port}/#t=\{token}",
          )
          is None,
          label="rejects remote HTTPS host",
        )
        .to_be_true()
        s
        .expect(
          @reconnect.LocalLaunchUrl::parse("javascript:alert(1)") is None,
          label="rejects javascript scheme",
        )
        .to_be_true()
      })
    },
    count=120,
    max_size=10,
    max_shrinks=20,
    seed=2026120508UL,
  )
}

///|
#derive(Debug)
priv struct OtpCase {
  digits : ReadOnlyArray[UInt32]
}

///|
impl @quickcheck.Arbitrary for OtpCase with fn arbitrary(size, state) {
  let out : Array[UInt32] = Array(capacity=8)
  for _ in 0..<8 {
    let d : UInt32 = @quickcheck.Arbitrary::arbitrary(size, state)
    out.push(d % 10U)
  }
  { digits: ReadOnlyArray::from_array(out), }
}

///|
impl @shrink.Shrink for OtpCase with fn shrink(self) {
  let shrunk : Array[OtpCase] = []
  for i = 0; i < 8; i = i + 1 {
    if self.digits[i] > 0U {
      let next = self.digits.iter().to_array()
      next[i] = 0U
      shrunk.push({ digits: ReadOnlyArray::from_array(next), })
    }
  }
  shrunk.iter()
}

///|
test "law: ReconnectDraft OTP typing, paste, and backspace preserve 8-digit invariants" {
  let origin = "http://127.0.0.1:3090"
  @expect.for_all(
    (case_ : OtpCase) => {
      let code_str = case_.digits.map(d => d.to_string()).join("")
      let formatted = "\{code_str.clamped_view(start=0, end=4)}-\{code_str.clamped_view(start=4, end=8)}"
      let mut draft = @reconnect.ReconnectDraft::empty()
      for i in 0..<8 {
        let (next, _) = draft.with_digit_input(i, case_.digits[i].to_string())
        draft = next
      }
      let (pasted, _) = @reconnect.ReconnectDraft::empty().with_digit_input(
        0, code_str,
      )
      let (after_bs, bs_focus) = draft.with_backspace(7)
      @expect.expect_all(s => {
        s
        .expect(
          draft.formatted_code(),
          label="typed 8 digits format as XXXX-XXXX",
        )
        .to_equal(Some(formatted))
        s
        .expect(
          pasted.formatted_code(),
          label="pasted 8 digits format identically",
        )
        .to_equal(Some(formatted))
        s
        .expect(
          draft.submission(origin) == Some(@reconnect.RedeemOnOrigin(formatted)),
          label="submission carries formatted 8-digit code",
        )
        .to_be_true()
        s
        .expect(
          after_bs.formatted_code(),
          label="7-digit draft after backspace is incomplete",
        )
        .to_equal(None)
        s
        .expect(
          after_bs.submission(origin) is None,
          label="incomplete cannot submit",
        )
        .to_be_true()
        s
        .expect(
          bs_focus,
          label="backspace on filled slot keeps focus on slot 7",
        )
        .to_equal(Some(7))
      })
    },
    count=120,
    max_size=10,
    max_shrinks=20,
    seed=2026120509UL,
  )
}

///|
#derive(Debug)
priv struct DiagLogCase {
  capacity : Int32
  events : Int32
}

///|
impl @quickcheck.Arbitrary for DiagLogCase with fn arbitrary(size, state) {
  let (cap_raw, ev_raw) : (UInt32, UInt32) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  {
    capacity: (cap_raw % 25U).reinterpret_as_int() + 1,
    events: (ev_raw % 60U).reinterpret_as_int(),
  }
}

///|
impl @shrink.Shrink for DiagLogCase with fn shrink(self) {
  let out : Array[DiagLogCase] = []
  if self.capacity > 1 {
    out.push({ ..self, capacity: self.capacity - 1, })
  }
  if self.events > 0 {
    out.push({ ..self, events: self.events - 1, })
  }
  out.iter()
}

///|
test "law: ClientDiagnosticLog preserves bounded capacity, contiguous monotonic IDs, and summary length" {
  @expect.for_all(
    (case_ : DiagLogCase) => {
      let cap = try! @app.DiagnosticCapacity(case_.capacity)
      let mut log = @state.ClientDiagnosticLog::ClientDiagnosticLog(
        capacity=cap,
      )
      let long_summary = "x".repeat(300)
      for i in 0..<case_.events {
        let ts = try! @app.UnixMillis((i + 1).to_int64() * 10L)
        log = log.record(
          at=ts,
          source=ClientAction,
          severity=Info,
          name=@app.DiagnosticName::sanitized("action.\{i}"),
          summary=if i % 3 == 0 { long_summary } else { "short \{i}" },
        )
      }
      let entries = log.entries()
      let expected_len = if case_.events > case_.capacity {
        case_.capacity
      } else {
        case_.events
      }
      let mut monotonic = true
      let mut truncated_ok = true
      for i in 0..<entries.length() {
        if i > 0 &&
          entries[i].id.to_int64() != entries[i - 1].id.to_int64() + 1L {
          monotonic = false
        }
        if entries[i].summary.iter().count() > 241 {
          truncated_ok = false
        }
      }
      @expect.expect_all(s => {
        s
        .expect(entries.length(), label="bounded entry count")
        .to_equal(expected_len)
        s.expect(monotonic, label="contiguous monotonic IDs").to_be_true()
        s
        .expect(truncated_ok, label="summaries stay bounded <= 241 chars")
        .to_be_true()
      })
    },
    count=120,
    max_size=12,
    max_shrinks=20,
    seed=2026120510UL,
  )
}

///|
#derive(Debug)
priv struct WsDialogCase {
  kind : UInt32
  ops : ReadOnlyArray[(UInt32, UInt32)]
}

///|
impl @quickcheck.Arbitrary for WsDialogCase with fn arbitrary(size, state) {
  let (kind, raw_ops) : (UInt32, Array[(UInt32, UInt32)]) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  { kind: kind % 4U, ops: ReadOnlyArray::from_iter(raw_ops.iter().take(40)), }
}

///|
impl @shrink.Shrink for WsDialogCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.ops).map(ops => { ..self, ops, })
}

///|
let sample_ws_strings : ReadOnlyArray[String] = [
  "", "   ", "../wt-alpha", "feat/demo", "HEAD", "main", "  feat/trimmed  ",
]

///|
test "law: WorkspaceDialogState preserves draft across refusals, ignores edits while submitting, and enforces build_call invariants" {
  let project : @app.Project = {
    id: make_project_id(1U),
    title: try! @app.ProjectTitle("Demo"),
    caption: None,
    name: "demo",
    demo: false,
    registration: None,
    parent: None,
    backend: @app.BackendId::git(),
    path: "/tmp/demo",
    folder: Present,
    added: try! @app.UnixMillis(1000L),
    opened: None,
  }
  let workspace : @app.Workspace = {
    id: make_workspace_id(1U),
    name: try! @app.WorkspaceName("peer"),
    backend: @app.BackendId::git(),
    path: "/tmp/demo-peer",
    folder: Present,
    position: OnLine(
      line=try! @app.LineName("feat/peer"),
      revision=try! @app.RevisionId("0123456789abcdef0123456789abcdef01234567"),
    ),
    opened: None,
  }
  @expect.for_all(
    (case_ : WsDialogCase) => {
      let initial : @state.WorkspaceDialogState = match case_.kind {
        0U => @state.WorkspaceDialogState::create(project)
        1U => @state.WorkspaceDialogState::rename(project, workspace)
        2U => @state.WorkspaceDialogState::reset(project, workspace)
        _ => @state.WorkspaceDialogState::delete(project, workspace)
      }
      let mut st = initial
      @expect.expect_all(s => {
        // Destructive defaults are always safe (hard=false, force=false).
        match initial.kind {
          ResetWorktree(hard~, ..) =>
            s.expect(hard, label="reset defaults hard=false").to_be_false()
          DeleteWorktree(force~, ..) =>
            s.expect(force, label="delete defaults force=false").to_be_false()
          _ => ()
        }
        for op in case_.ops {
          let (code, arg) = op
          let text = sample_ws_strings[pick(arg, sample_ws_strings.length())]
          let flag = arg % 2U == 1U
          let prev = st
          match code % 10U {
            0U => {
              let next = st.with_path(text)
              if prev.phase is WsSubmitting(_) {
                s
                .expect(
                  next == prev,
                  label="with_path ignored while submitting",
                )
                .to_be_true()
              }
              st = next
            }
            1U => {
              let next = st.with_branch(text)
              if prev.phase is WsSubmitting(_) {
                s
                .expect(
                  next == prev,
                  label="with_branch ignored while submitting",
                )
                .to_be_true()
              }
              st = next
            }
            2U => {
              let next = st.with_start_point(text)
              if prev.phase is WsSubmitting(_) {
                s
                .expect(
                  next == prev,
                  label="with_start_point ignored while submitting",
                )
                .to_be_true()
              }
              st = next
            }
            3U => {
              let next = st.with_new_branch(text)
              if prev.phase is WsSubmitting(_) {
                s
                .expect(
                  next == prev,
                  label="with_new_branch ignored while submitting",
                )
                .to_be_true()
              }
              st = next
            }
            4U => {
              let next = st.with_target(text)
              if prev.phase is WsSubmitting(_) {
                s
                .expect(
                  next == prev,
                  label="with_target ignored while submitting",
                )
                .to_be_true()
              }
              st = next
            }
            5U => {
              let next = st.with_hard(flag)
              if prev.phase is WsSubmitting(_) {
                s
                .expect(
                  next == prev,
                  label="with_hard ignored while submitting",
                )
                .to_be_true()
              }
              st = next
            }
            6U => {
              let next = st.with_force(flag)
              if prev.phase is WsSubmitting(_) {
                s
                .expect(
                  next == prev,
                  label="with_force ignored while submitting",
                )
                .to_be_true()
              }
              st = next
            }
            7U => st = st.submitting()
            8U => {
              let next = st.refused("Refused by server")
              s
              .expect(
                next.kind == prev.kind,
                label="refused preserves every draft field",
              )
              .to_be_true()
              st = next
            }
            _ =>
              match (st.kind, st.build_call()) {
                (CreateWorktree(path~, branch~, ..), Ok(CreateWorkspace(_, req))
                ) =>
                  s
                  .expect(
                    !req.path.is_empty() &&
                    !req.branch.is_empty() &&
                    req.path == path.trim().to_owned() &&
                    req.branch == branch.trim().to_owned(),
                    label="CreateWorktree call trims non-empty inputs",
                  )
                  .to_be_true()
                (CreateWorktree(path~, branch~, ..), Err(_)) =>
                  s
                  .expect(
                    path.trim().is_empty() || branch.trim().is_empty(),
                    label="CreateWorktree rejects only empty path or branch",
                  )
                  .to_be_true()
                (RenameBranch(new_branch~, ..), Ok(RenameWorkspace(_, req))) =>
                  s
                  .expect(
                    !req.new_branch.is_empty() &&
                    req.new_branch == new_branch.trim().to_owned(),
                    label="RenameBranch call trims non-empty branch",
                  )
                  .to_be_true()
                (RenameBranch(new_branch~, ..), Err(_)) =>
                  s
                  .expect(
                    new_branch.trim().is_empty(),
                    label="RenameBranch rejects only empty branch",
                  )
                  .to_be_true()
                (ResetWorktree(hard~, ..), Ok(ResetWorkspace(_, req))) =>
                  s
                  .expect(req.hard, label="ResetWorktree preserves hard flag")
                  .to_equal(hard)
                (DeleteWorktree(force~, ..), Ok(DeleteWorkspace(_, req))) =>
                  s
                  .expect(
                    req.force,
                    label="DeleteWorktree preserves force flag",
                  )
                  .to_equal(force)
                _ =>
                  s
                  .expect(false, label="build_call matches dialog kind")
                  .to_be_true()
              }
          }
        }
      })
    },
    count=120,
    max_size=40,
    max_shrinks=30,
    seed=2026120511UL,
  )
}

///|
#derive(Debug)
priv struct DiagResizeCase {
  raw_px : Int32
  steps : ReadOnlyArray[Int32]
}

///|
impl @quickcheck.Arbitrary for DiagResizeCase with fn arbitrary(size, state) {
  let (raw, raw_steps) : (Int32, Array[Int32]) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  {
    raw_px: raw % 1200,
    steps: ReadOnlyArray::from_iter(raw_steps.iter().take(20).map(d => d % 200)),
  }
}

///|
impl @shrink.Shrink for DiagResizeCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.steps).map(steps => { ..self, steps, })
}

///|
test "law: DiagnosticsHeight clamps into [160, 720] and DiagnosticsLayout maximize toggle is an involution preserving docked height" {
  @expect.for_all(
    (case_ : DiagResizeCase) => {
      let mut h = @state.DiagnosticsHeight::clamped(case_.raw_px)
      let mut all_bounded = h.pixels() >= @state.min_diagnostics_height &&
        h.pixels() <= @state.max_diagnostics_height
      for delta in case_.steps {
        h = h.step_by(delta)
        if h.pixels() < @state.min_diagnostics_height ||
          h.pixels() > @state.max_diagnostics_height {
          all_bounded = false
        }
      }
      let docked = @state.DiagnosticsLayout::Docked(h)
      let maxed = docked.toggle_maximize()
      let restored = maxed.toggle_maximize()
      @expect.expect_all(s => {
        s
        .expect(all_bounded, label="clamped height stays in [160, 720]")
        .to_be_true()
        s
        .expect(maxed.is_maximized(), label="first toggle maximizes")
        .to_be_true()
        s
        .expect(maxed.height(), label="maximized preserves restore height")
        .to_equal(h)
        s
        .expect(
          restored == docked,
          label="second toggle restores docked layout",
        )
        .to_be_true()
      })
    },
    count=150,
    max_size=20,
    max_shrinks=30,
    seed=2026120512UL,
  )
}

///|
#derive(Debug)
priv struct SpecsLayoutSeqCase {
  choices : ReadOnlyArray[UInt32]
}

///|
impl @quickcheck.Arbitrary for SpecsLayoutSeqCase with fn arbitrary(size, state) {
  let raw : Array[UInt32] = @quickcheck.Arbitrary::arbitrary(size, state)
  { choices: ReadOnlyArray::from_iter(raw.iter().take(25).map(c => c % 5U)), }
}

///|
impl @shrink.Shrink for SpecsLayoutSeqCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.choices).map(choices => { choices, })
}

///|
test "law: PlanSpecsLayoutChosen updates layout and remembers last panel column count across switches" {
  let base = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  @expect.for_all(
    (case_ : SpecsLayoutSeqCase) => {
      let mut model = base
      let mut expected_cols : @state.SpecsPanelColumns = TwoCols
      let mut all_ok = true
      for choice in case_.choices {
        let layout : @state.SpecsLayout = match choice {
          0U => SmallCards
          1U => DataGrid
          2U => CardPanels(OneCol)
          3U => CardPanels(TwoCols)
          _ => CardPanels(ThreeCols)
        }
        match layout {
          CardPanels(cols) => expected_cols = cols
          SmallCards | DataGrid => ()
        }
        let (next, _) = @state.step(model, PlanSpecsLayoutChosen(layout))
        model = next
        if model.plan_specs_layout != layout ||
          model.plan_specs_panel_cols != expected_cols {
          all_ok = false
        }
      }
      @expect.expect(
        all_ok,
        label="SpecsLayout and remembered panel columns remain consistent",
      ).to_be_true()
    },
    count=120,
    max_size=20,
    max_shrinks=20,
    seed=2026120513UL,
  )
}

///|
#derive(Debug)
priv struct DockSlotCase {
  nav_slot : UInt32
  insp_slot : UInt32
  proj_slot : UInt32
  has_nav : Bool
  has_insp : Bool
  has_proj : Bool
  nav_open : Bool
  insp_open : Bool
  sec_mode : UInt32
  selected_role : UInt32
  raw_px : Int32
}

///|
impl @quickcheck.Arbitrary for DockSlotCase with fn arbitrary(size, state) {
  let (a, b, c, d, e) : (UInt32, UInt32, UInt32, UInt32, Int32) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  {
    nav_slot: a % 3U,
    insp_slot: a / 3U % 3U,
    proj_slot: a / 9U % 3U,
    has_nav: b % 2U == 1U,
    has_insp: b / 2U % 2U == 1U,
    has_proj: b / 4U % 2U == 1U,
    nav_open: c % 2U == 1U,
    insp_open: c / 2U % 2U == 1U,
    sec_mode: d % 3U,
    selected_role: d / 3U % 4U,
    raw_px: e % 1000,
  }
}

///|
impl @shrink.Shrink for DockSlotCase with fn shrink(_self) {
  Iter::empty()
}

///|
fn slot_of_u32(n : UInt32) -> @app.DockSlot {
  match n % 3U {
    0U => Navigation
    1U => Inspector
    _ => Secondary
  }
}

///|
test "law: four-slot dock assignment partitions available panels without loss or duplication and collapses empty slots" {
  @expect.for_all(
    (c : DockSlotCase) => {
      let cfg : @app.PanelDockConfig = {
        navigation: slot_of_u32(c.nav_slot),
        inspector: slot_of_u32(c.insp_slot),
        project: slot_of_u32(c.proj_slot),
      }
      let assigned = @state.assign_dock_roles(
        cfg,
        has_navigation=c.has_nav,
        has_inspector=c.has_insp,
        has_project=c.has_proj,
      )
      let nav_pane : @state.NavigationPane = if c.nav_open {
        NavigationShown
      } else {
        NavigationHidden
      }
      let insp_pane : @state.CompanionPanel = if c.insp_open {
        CompanionShown
      } else {
        CompanionHidden
      }
      let sec_sidebar : @state.SecondarySidebar = match c.sec_mode {
        0U => SecondaryByPerspective
        1U => SecondaryShown
        _ => SecondaryHidden
      }
      let selected : @state.DockPanelRole? = match c.selected_role {
        0U => None
        1U => Some(NavigationRole)
        2U => Some(InspectorRole)
        _ => Some(ProjectRole)
      }
      let expected_count = (if c.has_nav { 1 } else { 0 }) +
        (if c.has_insp { 1 } else { 0 }) +
        (if c.has_proj { 1 } else { 0 })
      let total_assigned = assigned.navigation.length() +
        assigned.inspector.length() +
        assigned.secondary.length()
      let nav_in_cfg = assigned
        .for_slot(cfg.navigation)
        .contains(NavigationRole) ==
        c.has_nav
      let insp_in_cfg = assigned.for_slot(cfg.inspector).contains(InspectorRole) ==
        c.has_insp
      let proj_in_cfg = assigned.for_slot(cfg.project).contains(ProjectRole) ==
        c.has_proj
      let mut empty_collapses = true
      let mut active_valid = true
      for slot in @app.DockSlot::all() {
        let roles = assigned.for_slot(slot)
        let vis = @state.slot_is_visible(
          slot,
          roles,
          navigation_pane=nav_pane,
          inspector_pane=insp_pane,
          secondary_sidebar=sec_sidebar,
        )
        let active = @state.resolve_slot_role(roles, selected)
        if roles.is_empty() {
          if vis || active is Some(_) {
            empty_collapses = false
          }
        } else {
          match active {
            Some(r) =>
              if !roles.contains(r) {
                active_valid = false
              } else if selected is Some(sel) && roles.contains(sel) && r != sel {
                active_valid = false
              }
            None => active_valid = false
          }
        }
      }
      let nav_w = @state.NavigationPaneWidth::clamped(c.raw_px)
      let insp_w = @state.InspectorWidth::clamped(c.raw_px)
      let widths_bounded = nav_w.pixels() >= @state.min_navigation_width &&
        nav_w.pixels() <= @state.max_navigation_width &&
        insp_w.pixels() >= @state.min_inspector_width &&
        insp_w.pixels() <= @state.max_inspector_width
      @expect.expect_all(s => {
        s
        .expect(total_assigned, label="exact partition count")
        .to_equal(expected_count)
        s
        .expect(
          nav_in_cfg && insp_in_cfg && proj_in_cfg,
          label="each present role lands in its configured slot",
        )
        .to_be_true()
        s
        .expect(empty_collapses, label="empty slots always collapse")
        .to_be_true()
        s
        .expect(
          active_valid,
          label="non-empty slots resolve a valid active role",
        )
        .to_be_true()
        s
        .expect(widths_bounded, label="slot widths stay clamped within bounds")
        .to_be_true()
      })
    },
    count=200,
    max_size=20,
    max_shrinks=20,
    seed=2026120601UL,
  )
}

///|
#derive(Debug)
priv struct PalettePrefixCase {
  kind : UInt32
  leading_spaces : UInt32
  cat_idx : UInt32
  term_idx : UInt32
}

///|
impl @quickcheck.Arbitrary for PalettePrefixCase with fn arbitrary(size, state) {
  let (a, b, c, d) : (UInt32, UInt32, UInt32, UInt32) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  { kind: a % 6U, leading_spaces: b % 3U, cat_idx: c % 6U, term_idx: d % 6U, }
}

///|
impl @shrink.Shrink for PalettePrefixCase with fn shrink(_self) {
  Iter::empty()
}

///|
let sample_palette_terms : ReadOnlyArray[String] = [
  "", "open", "user config", "toggle inspector", "launch", "account",
]

///|
test "law: Command Palette prefix parser classifies >, @, #, <Category>:, and plain queries deterministically" {
  let cats = @state.ActionCategory::all()
  @expect.for_all(
    (c : PalettePrefixCase) => {
      let pad = " ".repeat(c.leading_spaces.reinterpret_as_int())
      let term = sample_palette_terms[c.term_idx.reinterpret_as_int()]
      let cat = cats[c.cat_idx.reinterpret_as_int()]
      let (raw, expected_mode, expected_term) : (
        String,
        @state.PaletteMode,
        String,
      ) = match c.kind {
        0U => ("\{pad}> \{term}", CommandsOnly, term.trim().to_owned())
        1U => ("\{pad}@ \{term}", SymbolsMode, term.trim().to_owned())
        2U => ("\{pad}# \{term}", DocumentsMode, term.trim().to_owned())
        3U =>
          (
            "\{pad}\{cat.prefix()} \{term}",
            CategoryFilter(cat),
            term.trim().to_owned(),
          )
        4U =>
          (
            "\{pad}> \{cat.label().to_lower()}: \{term}",
            CategoryFilter(cat),
            term.trim().to_owned(),
          )
        _ => (term, Unified, term)
      }
      let parsed = @state.PaletteQuery::parse(raw)
      @expect.expect_all(s => {
        s
        .expect(parsed.mode, label="parsed palette mode")
        .to_equal(expected_mode)
        s
        .expect(parsed.term, label="parsed palette term")
        .to_equal(expected_term)
      })
    },
    count=200,
    max_size=20,
    max_shrinks=20,
    seed=2026120602UL,
  )
}

///|
#derive(Debug)
priv struct SourceRangeCase {
  pieces : ReadOnlyArray[UInt32]
  a : UInt32
  b : UInt32
}

///|
/// Text pieces with line breaks, non-BMP characters (two UTF-16 code units)
/// and a BMP accent, so lines and columns differ from code points.
let source_pieces : ReadOnlyArray[String] = [
  "a", "b", " ", "\n", "🚀", "é", "𝄞", "SHALL", "\n\n",
]

///|
impl @quickcheck.Arbitrary for SourceRangeCase with fn arbitrary(size, state) {
  let (first, rest, a, b) : (UInt32, Array[UInt32], UInt32, UInt32) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  { pieces: ReadOnlyArray::from_iter([first, ..rest].iter().take(40)), a, b, }
}

///|
impl @shrink.Shrink for SourceRangeCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.pieces)
  .filter(p => !p.is_empty())
  .map(pieces => { ..self, pieces, })
}

///|
test "law: Source view line and UTF-16 column points round-trip to code point ranges, and mark segments cover the range" {
  @expect.for_all((case_ : SourceRangeCase) => {
    let raw = case_.pieces
      .map(p => source_pieces[pick(p, source_pieces.length())])
      .join("")
    let text = @text.document_text(raw)
    let length = text.length()
    guard length > 0 else { return }
    let x = pick(case_.a, length + 1)
    let y = pick(case_.b, length + 1)
    let (start, end) = if x <= y { (x, y) } else { (y, x) }
    guard start < end else { return }
    let range = @text.TextRange(start~, end~) catch {
      _ => abort("generated range must be valid")
    }
    let first = text.line_column_of(start) catch {
      _ => abort("start must be in the text")
    }
    let last = text.line_column_of(end) catch {
      _ => abort("end must be in the text")
    }
    let points : @ui.SourceSelectionPoints = { start: first, end: last, }
    let reversed : @ui.SourceSelectionPoints = { start: last, end: first, }
    let id = @ui.SourceMarkId("m")
    let segments = @ui.source_mark_segments(text, [@ui.SourceMark(id~, range~)])
    let covered = segments
      .values()
      .fold(init=0, (sum, line) => {
        line.fold(init=sum, (acc, seg) => acc + seg.end - seg.start)
      })
    let slice = text.slice(range) catch { _ => abort("slice") }
    let newlines = slice.iter().filter(c => c == '\n').count()
    @expect.expect_all(s => {
      s
      .expect(
        @ui.source_selection_range(text, points) == Some(range),
        label="points of the range give the range",
      )
      .to_be_true()
      s
      .expect(
        @ui.source_selection_range(text, reversed) == Some(range),
        label="reversed points give the same range",
      )
      .to_be_true()
      s
      .expect(
        covered,
        label="segments cover the UTF-16 units of the range except line breaks",
      )
      .to_equal(slice.length() - newlines)
      s
      .expect(
        !segments.is_empty(),
        label="a range has a segment, also a range of only line breaks",
      )
      .to_be_true()
    })
  })
}

///|
#derive(Debug)
priv struct CommentRangeCase {
  words : Array[UInt32]
  from : UInt32
  span : UInt32
}

///|
impl @quickcheck.Arbitrary for CommentRangeCase with fn arbitrary(size, state) {
  let (words, from, span) : (Array[UInt32], UInt32, UInt32) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  { words: words.map(word => word % 6U), from, span: span % 40U + 1U, }
}

///|
impl @shrink.Shrink for CommentRangeCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.span).map(span => {
    ..self,
    span: span % 40U + 1U,
  })
}

///|
/// A text with repeated words, a line break and a character outside the BMP,
/// so that a quote can occur more than once.
fn comment_law_text(words : Array[UInt32]) -> String {
  let parts = ["alpha", "beta", "🚀", "SHALL", "\n", "80"]
  "# Comments\n" + words.map(word => parts[word.reinterpret_as_int()]).join(" ")
}

///|
test "law: a thread on the selectors of a range of a text has the place of that range" {
  @expect.for_all(
    (case_ : CommentRangeCase) => {
      let text = @text.document_text(comment_law_text(case_.words))
      let length = text.length()
      let start = (case_.from % length.reinterpret_as_uint()).reinterpret_as_int()
      let reach = start + case_.span.reinterpret_as_int()
      let end = if reach > length { length } else { reach }
      let range = @text.TextRange(start~, end~) catch { _ => return }
      let selectors = @text.select(text, range) catch { _ => return }
      let quote = selectors.quote()
      let comment_id = try! @app.CommentId(
        "urn:mc:comment:00000000000000000000000001",
      )
      let thread : @app.WireCommentThread = {
        state: Open,
        range: Some({
          exact: quote.exact(),
          prefix: quote.prefix(),
          suffix: quote.suffix(),
          position: selectors
          .position()
          .map(at => { start: at.start(), end: at.end(), }),
        }),
        root: {
          id: comment_id,
          by: "human:ana@example.org",
          at: "",
          text: "A comment",
        },
        preview: None,
        replies: [],
      }
      @expect.expect_all(s => {
        s
        .expect(@state.thread_place(Some(text), thread), label="with text")
        .to_equal(OnRange(range))
        s
        .expect(@state.thread_place(None, thread), label="without text")
        .to_equal(QuoteOnly)
      })
    },
    count=150,
    max_size=40,
    max_shrinks=30,
    seed=2026120701UL,
  )
}

///|
#derive(Debug)
priv struct KeptLinesCase {
  total : UInt32
  marked : Array[UInt32]
  add_comment : UInt32?
}

///|
impl @quickcheck.Arbitrary for KeptLinesCase with fn arbitrary(size, state) {
  let (total, marked, add_comment) : (UInt32, Array[UInt32], UInt32?) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  { total: total % 1200U + 1U, marked, add_comment, }
}

///|
impl @shrink.Shrink for KeptLinesCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.total).map(total => {
    ..self,
    total: total % 1200U + 1U,
  })
}

///|
test "law: the clamp of the Source view keeps the head, the tail, each marked line and the add-comment line" {
  @expect.for_all(
    (case_ : KeptLinesCase) => {
      let total = case_.total.reinterpret_as_int()
      let marked = case_.marked.map(line => {
        (line % case_.total).reinterpret_as_int()
      })
      let add_comment = case_.add_comment.map(line => {
        (line % case_.total).reinterpret_as_int()
      })
      match @ui.source_kept_lines(total, marked, add_comment) {
        None => @expect.expect(total <= 501, label="short text").to_be_true()
        Some(kept) =>
          @expect.expect_all(s => {
            s.expect(total > 501, label="long text").to_be_true()
            s.expect(kept.length(), label="one flag per line").to_equal(total)
            s
            .expect(
              (0).until(400).iter().all(line => kept[line]) &&
              (total - 100).until(total).iter().all(line => kept[line]),
              label="head and tail",
            )
            .to_be_true()
            s
            .expect(marked.iter().all(line => kept[line]), label="marked lines")
            .to_be_true()
            s
            .expect(
              add_comment.map(line => kept[line]).unwrap_or(true),
              label="add-comment line",
            )
            .to_be_true()
          })
      }
    },
    count=150,
    max_size=20,
    max_shrinks=30,
    seed=2026120702UL,
  )
}

///|
/// The drafts of new threads before a reply of `add_comment`, and the sent
/// thread of the reply. Revisions are small, so that equal revisions are
/// frequent.
#derive(Debug)
priv struct DraftsCase {
  document_revision : UInt32
  /// The revision of the range draft, or `None` for no range draft.
  range_revision : UInt32?
  /// The range draft is on another document than the sent thread.
  range_elsewhere : Bool
  composer : UInt32
  sent_on_range : Bool
  sent_revision : UInt32
}

///|
impl @quickcheck.Arbitrary for DraftsCase with fn arbitrary(size, state) {
  let (document_revision, range_revision, range_elsewhere) : (
    UInt32,
    UInt32?,
    Bool,
  ) = @quickcheck.Arbitrary::arbitrary(size, state)
  let (composer, sent_on_range, sent_revision) : (UInt32, Bool, UInt32) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  {
    document_revision: document_revision % 4U,
    range_revision: range_revision.map(revision => revision % 4U),
    range_elsewhere,
    composer: composer % 4U,
    sent_on_range,
    sent_revision: sent_revision % 4U,
  }
}

///|
impl @shrink.Shrink for DraftsCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.sent_revision).map(sent_revision => {
    ..self,
    sent_revision: sent_revision % 4U,
  })
}

///|
test "law: a reply clears only the draft of its target with the sent revision" {
  let workspace = make_workspace_id(1)
  let key : @state.CommentDocKey = { workspace, path: "docs/guide.md", }
  let other : @state.CommentDocKey = { workspace, path: "docs/other.md", }
  let range = try! @text.TextRange(start=0, end=4)
  @expect.for_all(
    (case_ : DraftsCase) => {
      let range_draft = case_.range_revision.map(revision => @state.CommentRangeDraft::{
        key: if case_.range_elsewhere {
          other
        } else {
          key
        },
        range,
        exact: "Text",
        text: "Too strict?",
        revision: revision.reinterpret_as_int(),
      })
      let drafts : @state.CommentDrafts = {
        document: "Needs a diagram.",
        document_revision: case_.document_revision.reinterpret_as_int(),
        range: range_draft,
        composer: match case_.composer {
          0U => NoComposer
          1U => RangeComposer
          2U => CardComposer(key, "section-0")
          _ => CardComposer(other, "section-0")
        },
        composer_error: Some("An earlier refusal."),
        revisions: 10,
      }
      let sent : @state.SentThread = {
        key,
        target: if case_.sent_on_range {
          Range(path=key.path, start=0, end=4, exact="Text")
        } else {
          Document(path=key.path)
        },
        revision: case_.sent_revision.reinterpret_as_int(),
      }
      let after = drafts.after_written(sent)
      let revision = sent.revision
      @expect.expect_all(s => {
        s.expect(after.revisions, label="revisions").to_equal(drafts.revisions)
        if case_.sent_on_range {
          let hit = range_draft is Some(draft) &&
            draft.key == key &&
            draft.revision == revision
          let closes = hit && drafts.composer is RangeComposer
          s.expect(after.document, label="document").to_equal(drafts.document)
          s
          .expect(after.document_revision, label="document revision")
          .to_equal(drafts.document_revision)
          s
          .expect(after.range, label="range")
          .to_equal(if hit { None } else { drafts.range })
          s
          .expect(after.composer, label="composer")
          .to_equal(if closes { NoComposer } else { drafts.composer })
          s
          .expect(after.composer_error, label="composer error")
          .to_equal(if closes { None } else { drafts.composer_error })
        } else {
          let hit = drafts.document_revision == revision
          let closes = hit && drafts.composer == CardComposer(key, "section-0")
          s.expect(after.range, label="range").to_equal(drafts.range)
          s
          .expect(after.document, label="document")
          .to_equal(if hit { "" } else { drafts.document })
          s
          .expect(after.composer, label="composer")
          .to_equal(if closes { NoComposer } else { drafts.composer })
          s
          .expect(after.composer_error, label="composer error")
          .to_equal(if closes { None } else { drafts.composer_error })
        }
      })
    },
    count=300,
    max_size=10,
    max_shrinks=30,
    seed=2026120703UL,
  )
}

///|
/// Markdown lines from a small set of line kinds, so that each kind of block,
/// a fence without its end, and a table without rows are frequent.
#derive(Debug)
priv struct MdLinesCase {
  lines : Array[String]
}

///|
let md_line_kinds : ReadOnlyArray[String] = [
  "", "   ", "# Title", "## Section", "### Part", "Some words of text.", "- item",
  "* item", "  continued item", "1. step", "> quoted", "| a | b |", "|---|---|",
  "```", "```mermaid", "---", "plain `code` and **bold**",
]

///|
impl @quickcheck.Arbitrary for MdLinesCase with fn arbitrary(size, state) {
  let codes : Array[UInt32] = @quickcheck.Arbitrary::arbitrary(size, state)
  {
    lines: codes.map(code => md_line_kinds[pick(code, md_line_kinds.length())]),
  }
}

///|
impl @shrink.Shrink for MdLinesCase with fn shrink(self) {
  let n = self.lines.length()
  if n == 0 {
    return Iter::empty()
  }
  let rest = self.lines.copy()
  rest.remove(0) |> ignore
  let front = self.lines.copy()
  front.pop() |> ignore
  [{ lines: rest, }, { lines: front, }].iter()
}

///|
test "law: the line spans of the Markdown blocks are in order, apart, and inside the lines" {
  @expect.for_all(
    (case_ : MdLinesCase) => {
      let lines = ReadOnlyArray::from_array(case_.lines)
      let spans = @ui.md_block_spans(lines)
      @expect.expect_all(s => {
        for index, span in spans {
          s
          .expect(
            0 <= span.first &&
            span.first <= span.last &&
            span.last < lines.length(),
            label="span \{index} inside the lines",
          )
          .to_equal(true)
          // A block starts on a line with text.
          if span.first >= 0 && span.first < lines.length() {
            s
            .expect(
              lines[span.first].trim().is_empty(),
              label="blank start \{index}",
            )
            .to_equal(false)
          }
          if index > 0 {
            s
            .expect(
              spans[index - 1].last < span.first,
              label="span \{index} after the last",
            )
            .to_equal(true)
          }
        }
      })
    },
    count=400,
    max_size=24,
    max_shrinks=60,
    seed=2026120704UL,
  )
}
