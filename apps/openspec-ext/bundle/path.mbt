///|
/// The name of a managed bundle. The set is closed.
#derive(Eq, Hash, Compare, Debug)
pub(all) enum BundleName {
  HtmlDesign
  MoonrockzDesign
  Factory
}

///|
/// Each bundle name, in a fixed order.
fn BundleName::all() -> Array[BundleName] {
  [HtmlDesign, MoonrockzDesign, Factory]
}

///|
/// The name as it is in a lock and on the command line.
pub fn BundleName::text(self : BundleName) -> String {
  match self {
    HtmlDesign => "html-design"
    MoonrockzDesign => "moonrockz-design"
    Factory => "factory"
  }
}

///|
/// The bundle with this name, or `None` for a text that names no bundle.
pub fn BundleName::parse(text : String) -> BundleName? {
  BundleName::all().iter().find_first(name => name.text() == text)
}

///|
pub impl Show for BundleName with fn output(self, logger) {
  logger.write_string(self.text())
}
