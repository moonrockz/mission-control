///|
/// Add the link to Telescope's main menu, including menus in older site archives.
/// Remove this adapter when Telescope supports custom top-level links.
pub fn with_releases_link(
  html : String,
  base : String,
  current~ : Bool = false,
) -> String {
  let marker = ">Articles</a>"
  guard html.find("id=\"site-links\"") is Some(start) &&
    html[start:].find("</nav>") is Some(size) else {
    return html
  }
  let menu = html[start:start + size]
  guard !menu.contains(">Releases</a>") && menu.find(marker) is Some(pos) else {
    return html
  }
  let at = start + pos + marker.length()
  let state = if current {
    " class=\"current\" aria-current=\"page\""
  } else {
    ""
  }
  let href = @content.escape(base + "releases/")
  "\{html[:at]}<a href=\"\{href}\" target=\"_self\"\{state}>Releases</a>\{html[at:]}"
}

///|
/// Use the shared page frame without marking another section as current.
async fn write_releases(
  source : String,
  out : String,
  config : @model.SiteConfig,
) -> Unit {
  let body = @content.map_urls(source, url => {
    if url.has_prefix("/") {
      config.href(url)
    } else {
      url
    }
  })
  let html = @views.render(
    {
      config,
      route: "/releases/",
      title: "Releases",
      description: "Browse Stable, Insiders and Dev releases of Mission Control.",
      section: Home,
    },
    @views.raw(body, class="mc-releases"),
  ).replace(old="<title>", new="<title>Releases · ")
  @fs.mkdir(out + "/releases", recursive=true, allow_exist=true)
  @fs.write_file(
    out + "/releases/index.html",
    with_releases_link(html, config.base_path, current=true),
    create_mode=CreateOrTruncate,
  )
}
