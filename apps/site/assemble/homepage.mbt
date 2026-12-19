///|
/// The source is the rendered page before Telescope adds tree metadata.
/// Only rebase URL attributes. The phone sources are relative to the page.
fn root_page(source : String, plan : Plan, route~ : String = "") -> String {
  let next = plan.base + "next/"
  let assets = plan.base + "homepage/"
  let mut html = @model.without_banner(source)
  for key in ["href", "src", "srcset", "data-base"] {
    let attr = key + "=\""
    html = html
      .replace_all(old=attr + next + "assets/", new=attr + assets)
      .replace_all(old=attr + next, new=attr + plan.base)
  }
  html = html.replace_all(old="srcset=\"assets/", new="srcset=\"" + assets)
  if plan.site_url != "" {
    // A second assembly can receive the previously labelled next tree.
    let url = @content.escape(plan.site_url)
    html = html
      .replace(
        old="<link rel=\"canonical\" href=\"\{url}latest/\{route}\">",
        new="",
      )
      .replace(
        old="</head>",
        new="<link rel=\"canonical\" href=\"\{url}\{route}\"></head>",
      )
  }
  html
}

///|
/// Keep the shell and landing resources together. The root search index,
/// documentation assets and every version tree still belong to Telescope.
async fn publish_homepage(input : String, dir : String, plan : Plan) -> Unit {
  let target = dir + "/homepage"
  if @fs.exists(target) {
    raise @model.Invalid([
      @model.problem(target, "release uses the reserved homepage directory"),
    ])
  }
  let next = input + "/next"
  stage_tree(
    next + "/assets",
    target,
    only=Some([
      "brand", "fonts", "front-page", "landing.css", "releases.css", "releases.js",
      "site.css", "islands.js",
    ]),
  )
  let releases = next + "/releases/index.html"
  if @fs.exists(releases) {
    write_text(
      dir + "/releases/index.html",
      root_page(@fs.read_file(releases).text(), plan, route="releases/"),
    )
  }
  let html = root_page(@fs.read_file(next + "/index.html").text(), plan)
  write_text(dir + "/index.html", label_previews(dir, plan, html))
}

///|
/// The pictures have a desktop and a phone crop for each theme.
/// A release must include all four before its guide can describe the pictures.
async fn same_pictures(dir : String, name : String) -> Bool {
  for variant in ["light", "dark", "phone-light", "phone-dark"] {
    let path = "/assets/front-page/\{name}-\{variant}.webp"
    if !@fs.exists(dir + path) ||
      @fs.read_file(dir + path).binary() !=
      @fs.read_file(dir + "/next" + path).binary() {
      return false
    }
  }
  true
}

///|
/// Telescope checks each tree in isolation. The browser test checks these
/// explicit cross-tree links against the local copy of the development site.
fn preview_link(plan : Plan, guide : String, title : String) -> String {
  let url = @content.escape(plan.site_url + "next/docs/guides/" + guide)
  "<p class=\"mc-preview\">Unreleased preview · <a href=\"\{url}\">\{title}</a></p>"
}

///|
async fn label_previews(dir : String, plan : Plan, page : String) -> String {
  let mut html = page
  for
    (name, guide, title) in [
      ("home", "home/", "Home in the development version"),
      ("review", "review-documents/", "Review in the development version"),
    ] {
    let marker = "<!-- preview:\{name} -->"
    if html.contains(marker) && !same_pictures(dir, name) {
      html = html.replace(old=marker, new=preview_link(plan, guide, title))
    }
  }
  let review = "docs/guides/review-documents/"
  let href = "href=\"\{plan.base}\{review}#delivery-checks\""
  if html.contains(href) {
    let ids = @content.ids_in(
      @fs.read_file(dir + "/" + review + "index.html").text(),
    )
    if !ids.contains("delivery-checks") {
      // The previous name of Delivery checks was Decision and DRY.
      html = html
        .replace(
          old=href,
          new="href=\"\{plan.base}\{review}#decision-and-dry-in-review\"",
        )
        .replace(
          old="<!-- preview:delivery -->",
          new=preview_link(
            plan, "review-documents/#delivery-checks", "Delivery checks in the development version",
          ),
        )
    }
  }
  html
}
