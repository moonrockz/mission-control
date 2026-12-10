///|
/// A generated bundle and a folder to move it below. Some folders have names
/// that start with `.`, as a worktree below `~/.t3` has.
#derive(Debug)
priv struct UnderCase {
  bundle : BundleCase
  prefix : UInt32
}

///|
impl @quickcheck.Arbitrary for UnderCase with fn arbitrary(size, state) {
  {
    bundle: @quickcheck.Arbitrary::arbitrary(size, state),
    prefix: @quickcheck.Arbitrary::arbitrary(size, state),
  }
}

///|
impl @shrink.Shrink for UnderCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.bundle).map(bundle => { ..self, bundle, })
}

///|
let under_prefixes : Array[String] = [
  "w", "home/ana/.t3/worktrees/shop", ".dev", "C:/Users/ana/.claude/x", ".a/.b/c",
]

///|
fn UnderCase::prefix(self : UnderCase) -> String {
  under_prefixes[(self.prefix % under_prefixes.length().reinterpret_as_uint()).reinterpret_as_int()]
}

///|
/// The files of the bundle, with a stray file below a dot folder that the
/// search must ignore in both places.
fn UnderCase::files(self : UnderCase) -> Array[(String, String)] {
  let files = self.bundle.set().entries().map(e => (e.path.to_string(), e))
  let out = []
  for pair in files {
    match pair.1.content {
      Text(text) => out.push((pair.0, text))
      Bytes(_) => ()
    }
  }
  out.push((".hidden/stray.md", "# Stray\n"))
  out
}

///|
/// The store paths of the documents and of the strays of the knowledge,
/// sorted, each with `prefix` removed.
fn found_paths(knowledge : @okf.Knowledge, prefix : String) -> Array[String] {
  let out = []
  let cut = (text : String) => {
    if prefix == "" {
      text
    } else {
      text
      .strip_prefix(prefix + "/")
      .map(s => s.to_owned())
      .unwrap_or("!" + text)
    }
  }
  for pair in knowledge.documents() {
    out.push("doc " + cut(pair.1.store_path().to_string()))
  }
  for bundle in knowledge.bundles() {
    let root = bundle.root().to_string()
    out.push("root " + (if root == prefix { "" } else { cut(root) }))
  }
  for stray in knowledge.strays() {
    out.push("stray " + cut(stray.to_string()))
  }
  out.sort()
  out
}

///|
test "law: the dot rule of discover is relative to the folder of the search" {
  @expect.for_all(
    (input : UnderCase) => {
      let prefix = input.prefix()
      let files = input.files()
      let moved = files.map(f => (prefix + "/" + f.0, f.1))
      let base = @okf.discover(@okf.DocumentSet::of_texts(files)) catch {
        _ => panic()
      }
      let under = @okf.StoreDir(prefix) catch { _ => panic() }
      let below = @okf.discover(
        @okf.DocumentSet::of_texts(moved) catch {
          _ => panic()
        },
        under~,
      )
      @expect.expect_all(s => {
        s
        .expect(found_paths(below, prefix), label=prefix)
        .to_equal(found_paths(base, ""))
      })
    },
    count=200,
    max_size=12,
    max_shrinks=200,
    seed=2026,
  )
}
