///|
/// Checks if the real path `path` is inside the real path `root`.
fn inside(path : String, root : String) -> Bool {
  RealPath(path).is_inside(RealPath(root))
}

///|
test "a Unix real path is inside its root" {
  assert_true(inside("/a/root", "/a/root"))
  assert_true(inside("/a/root/x.md", "/a/root"))
  assert_true(inside("/a/root/sub/x.md", "/a/root"))
  assert_true(inside("/", "/"))
  assert_true(inside("/a", "/"))
}

///|
test "a Unix real path is outside another root" {
  assert_false(inside("/a", "/a/root"))
  assert_false(inside("/a/other/x.md", "/a/root"))
  assert_false(inside("/a/root2", "/a/root"))
  assert_false(inside("/a/root2/x.md", "/a/root"))
}

///|
test "a backslash is part of a name in a Unix real path" {
  assert_false(inside("/a/root\\x", "/a/root"))
  assert_true(inside("/a/root/x\\y", "/a/root"))
  assert_true(inside("/a/root\\/x", "/a/root\\"))
  assert_false(inside("/a/root\\x", "/a/root\\"))
}

///|
test "a Windows real path is inside its root" {
  assert_true(inside("C:\\root", "C:\\root"))
  assert_true(inside("C:\\root\\x.md", "C:\\root"))
  assert_true(inside("C:\\root\\sub\\x.md", "C:\\root"))
  assert_true(inside("C:\\", "C:\\"))
  assert_true(inside("C:\\root", "C:\\"))
  assert_true(inside("\\\\server\\share\\x.md", "\\\\server\\share"))
  assert_true(inside("\\\\server\\share\\x.md", "\\\\server\\share\\"))
}

///|
test "a Windows real path is outside another root" {
  assert_false(inside("C:\\", "C:\\root"))
  assert_false(inside("C:\\other\\x.md", "C:\\root"))
  assert_false(inside("C:\\root2", "C:\\root"))
  assert_false(inside("C:\\root2\\x.md", "C:\\root"))
  assert_false(inside("D:\\root\\x.md", "C:\\"))
  assert_false(inside("\\\\server\\share2\\x.md", "\\\\server\\share"))
  assert_false(inside("C:\\root\\x.md", "\\\\server\\share"))
}

///|
test "the verbatim prefix does not change where a Windows path is" {
  // The host keeps `\\?\` only on some paths, such as a long one.
  assert_true(inside("\\\\?\\C:\\root\\long\\x.md", "C:\\root"))
  assert_true(inside("C:\\root\\x.md", "\\\\?\\C:\\root"))
  assert_false(inside("\\\\?\\C:\\root2\\x.md", "C:\\root"))
  assert_true(
    inside("\\\\?\\UNC\\server\\share\\long\\x.md", "\\\\server\\share"),
  )
  assert_false(inside("\\\\?\\UNC\\server\\share2\\x.md", "\\\\server\\share"))
}
