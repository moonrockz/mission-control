// Generators of bundles and repository states for the laws of the install engine.

///|
fn pick(seed : UInt32, modulo : Int32) -> Int32 {
  (seed % modulo.reinterpret_as_uint()).reinterpret_as_int()
}

///|
/// Seeds of one generated case. Each law derives its bundle and its repository state from them.
#derive(@debug.Debug)
priv struct Seeds {
  a : UInt32
  b : UInt32
  c : UInt32
  d : UInt32
}

///|
impl @quickcheck.Arbitrary for Seeds with fn arbitrary(size, state) {
  {
    a: @quickcheck.Arbitrary::arbitrary(size, state),
    b: @quickcheck.Arbitrary::arbitrary(size, state),
    c: @quickcheck.Arbitrary::arbitrary(size, state),
    d: @quickcheck.Arbitrary::arbitrary(size, state),
  }
}

///|
impl @shrink.Shrink for Seeds with fn shrink(self) {
  @shrink.Shrink::shrink((self.a, self.b, self.c, self.d)).map(t => {
    a: t.0,
    b: t.1,
    c: t.2,
    d: t.3,
  })
}

///|
/// The bit `i` of `seed`.
fn bit(seed : UInt32, i : Int32) -> Bool {
  ((seed >> i) & 1U) == 1U
}

///|
let path_pool : ReadOnlyArray[String] = [
  ".agents/skills/alpha/SKILL.md", ".agents/skills/alpha/references/one.md", ".agents/skills/beta/SKILL.md",
  ".claude/skills/alpha/SKILL.md", ".cursor/skills/beta/SKILL.md", "docs/a.md", "docs/b/c.md",
  "openspec/schemas/x/schema.yaml",
]

///|
let content_pool : ReadOnlyArray[String] = [
  "one\n", "two lines\nhere\n", "---\nname: x\n---\n\nBody\n", "a\nb\nc\nd\n", "trailing\n\n",
  "x\ny\n",
]

///|
fn mpath(text : String) -> @bundle.ManagedPath {
  @bundle.ManagedPath(text) catch {
    error => abort("generator path \{text}: \{error}")
  }
}

///|
fn tool(version : String) -> @bundle.Tool {
  @bundle.Tool(
    "moonrockz/mission-control-tools",
    @contracts.Version::Version(version),
  ) catch {
    error => abort("generator tool: \{error}")
  }
}

///|
/// A generated bundle: a nonempty set of files of the pool, sorted by path, with generated
/// content. `variant` changes the content, as a later release does.
fn generated_bundle(
  name : @bundle.BundleName,
  mask : UInt32,
  contents : UInt32,
  variant : Int32,
) -> @bundle.Bundle {
  let files = []
  for i, text in path_pool {
    if bit(mask, i) || (i == 0 && (mask & 0xFFU) == 0U) {
      let content = content_pool[pick(contents >> i, content_pool.length())] +
        (if variant == 0 { "" } else { "v\{variant}\n" })
      files.push(@bundle.ManagedFile(mpath(text), @utf8.encode(content)))
    }
  }
  @bundle.Bundle(name, files~, known=path_pool.iter().map(mpath).collect()) catch {
    error => abort("generator bundle: \{error}")
  }
}

///|
fn factory_rules() -> Array[@bundle.SelectionRule] {
  [@bundle.SelectionRule("agents", ["claude", "codex"])]
}

///|
fn agents(ids : Array[String]) -> @bundle.Selection {
  @bundle.Selection::single("agents", ids)
}

///|
fn target_of(
  layout : @bundle.LockLayout,
  bundle : @bundle.Bundle,
  selection : @bundle.Selection,
) -> @bundle.LockTarget {
  @bundle.LockTarget(layout, bundle, selection) catch {
    error => abort("generator target: \{error}")
  }
}

///|
/// A repository as a map of paths to bytes.
fn disk_of(entries : Array[(String, Bytes)]) -> Map[String, Bytes] {
  Map::from_array(entries)
}

///|
/// Apply a plan to the map, as the host does: writes, deletes, then the lock.
fn apply(
  disk : Map[String, Bytes],
  layout : @bundle.LockLayout,
  plan : @bundle.InstallPlan,
) -> Unit {
  for file in plan.writes() {
    disk.set(file.path().text(), file.content())
  }
  for path in plan.deletes() {
    disk.remove(path.text())
  }
  disk.set(layout.path().text(), @utf8.encode(plan.lock()))
}

///|
fn lock_of(disk : Map[String, Bytes], layout : @bundle.LockLayout) -> String? {
  disk.get(layout.path().text()).map(b => @utf8.decode_lossy(b))
}

///|
fn install(
  disk : Map[String, Bytes],
  layout : @bundle.LockLayout,
  bundle : @bundle.Bundle,
  tool : @bundle.Tool,
  selection : @bundle.Selection,
) -> @bundle.InstallPlan raise @bundle.Refusal {
  let previous = @bundle.read_lock(layout, lock_of(disk, layout))
  @bundle.plan_install(
    target=target_of(layout, bundle, selection),
    tool~,
    previous~,
    current=p => disk.get(p.text()),
  )
}

///|
fn codes(problems : Array[@bundle.Problem]) -> Array[String] {
  problems.map(p => {
    p.code() + p.file_path().map(x => " " + x.text()).unwrap_or("")
  })
}

///|
/// Replace one byte of `content` at a position from `seed` with a byte that is neither the old
/// byte nor CR nor LF, so the result is never a CRLF-only difference.
fn replace_one_byte(content : Bytes, seed : UInt32) -> Bytes {
  let out = content.to_array()
  let i = pick(seed, out.length())
  out[i] = if out[i] == b'x' { b'y' } else { b'x' }
  Bytes::from_array(out)
}

///|
/// The CRLF form of LF bytes.
fn crlf(content : Bytes) -> Bytes {
  let out = []
  for b in content {
    if b == b'\n' {
      out.push(b'\r')
    }
    out.push(b)
  }
  Bytes::from_array(out)
}
