///|
/// Apply the profiles in order when loading a bundle.
pub fn load_bundle(
  set : @okf.DocumentSet,
  root~ : @okf.StoreDir = @okf.StoreDir::root(),
  label? : @okf.BundleLabel,
  options~ : @okf.Options = @okf.Options::default(),
  profiles~ : ArrayView[&Profile] = [],
) -> @okf.Bundle {
  @okf.load_bundle(
    set,
    root~,
    label?,
    options~,
    as_asset=path => profiles.iter().any(p => p.treats_as_asset(path)),
    derive_metadata=doc => derive_with(profiles, doc),
  )
}

///|
/// Discover bundles and apply the same profiles to each one.
pub fn discover(
  set : @okf.DocumentSet,
  under~ : @okf.StoreDir = @okf.StoreDir::root(),
  options~ : @okf.Options = @okf.Options::default(),
  profiles~ : ArrayView[&Profile] = [],
) -> @okf.Knowledge {
  @okf.discover(
    set,
    under~,
    options~,
    as_asset=path => profiles.iter().any(p => p.treats_as_asset(path)),
    derive_metadata=doc => derive_with(profiles, doc),
  )
}

///|
/// Reuse unchanged documents. Pass the same profiles as for the initial load.
/// If their definitions change, load the bundle again.
pub fn update_bundle(
  bundle : @okf.Bundle,
  set : @okf.DocumentSet,
  profiles~ : ArrayView[&Profile],
  on_parse? : (@okf.StorePath) -> Unit,
) -> @okf.Bundle {
  bundle.update(
    set,
    on_parse?,
    as_asset=path => profiles.iter().any(p => p.treats_as_asset(path)),
    derive_metadata=doc => derive_with(profiles, doc),
  )
}

///|
/// Add profile relations to the ordinary OKF links.
pub fn build_graph(
  knowledge : @okf.Knowledge,
  resolver? : &@okf.LinkResolver,
  profiles~ : ArrayView[&Profile],
) -> @okf.Graph {
  @okf.Graph::build(knowledge, resolver?, relations=(bundle, doc) => {
    let links = []
    for profile in profiles {
      for link in profile.relations(bundle, doc) {
        links.push(link)
      }
    }
    links
  })
}

///|
/// Invalid definitions are reported during validation and add no references.
pub fn typed_references(
  knowledge : @okf.Knowledge,
  bundle : @okf.Bundle,
  doc : @okf.Document,
  profiles~ : ArrayView[&Profile],
  resolver? : &@okf.LinkResolver,
) -> Array[@okf.TypedReference] {
  let fields = []
  for profile in profiles {
    let definitions = profile.reference_fields() catch { _ => [] }
    for field in definitions {
      fields.push(field)
    }
  }
  @okf.typed_references(
    knowledge,
    bundle,
    doc,
    registers=registers_of(profiles)[:],
    fields=fields[:],
    resolver?,
  )
}
