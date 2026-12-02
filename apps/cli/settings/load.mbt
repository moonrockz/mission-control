///|
/// The store path of a file tree path, for a store rooted at the file system
/// root.
fn store_names(path : @config.FileTreePath) -> String {
  path.names().join("/")
}

///|
/// Runs the configuration search, answering each file request from `store`,
/// which is rooted at the file system root. A file or directory that the store
/// cannot read counts as missing.
pub async fn load_config(
  store : &@provider.DocumentStore,
  builder : @config.ConfigBuilder,
) -> @config.Config raise @config.ConfigError {
  let mut tree = @config.FileTree::new()
  while true {
    match @config.load(builder, tree) {
      Done(config) => return config
      Need(requests) =>
        for request in requests {
          match request {
            ReadFile(path) => {
              let text = Some(
                store.read_text(@okf.StorePath::StorePath(store_names(path))),
              ) catch {
                _ => None
              }
              tree = match text {
                Some(t) => tree.with_file(path, t)
                None => tree.with_missing(path)
              }
            }
            ListDir(dir) => {
              let entries = try {
                let names = store_names(dir)
                let store_dir = if names == "" {
                  @okf.StoreDir::root()
                } else {
                  @okf.StoreDir::StoreDir(names)
                }
                Some(store.list(store_dir))
              } catch {
                _ => None
              }
              tree = match entries {
                Some(list) =>
                  tree.with_listing(
                    dir,
                    list.map(e => {
                      name: e.name.to_string(),
                      kind: match e.kind {
                        File => File
                        Directory => Directory
                      },
                    }),
                  )
                None => tree.with_missing(dir)
              }
            }
          }
        }
    }
  }
  panic()
}
