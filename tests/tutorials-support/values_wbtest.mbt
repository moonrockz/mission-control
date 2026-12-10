///|
test "an exit code is a number from 0 to 255" {
  @expect.expect_all(s => {
    s.expect(ExitCode("0").code()).to_equal(0)
    s.expect(ExitCode("255").code()).to_equal(255)
    for text in ["256", "-1", "", "1a", "0001"] {
      s.expect_call(() => ExitCode(text)).to_raise()
    }
  })
}

///|
test "a tutorial path is relative and has slashes" {
  @expect.expect_all(s => {
    s
    .expect(path("docs/index.md").names().to_owned())
    .to_equal(["docs", "index.md"])
    s
    .expect(path("./extension//kit").names().to_owned())
    .to_equal(["extension", "kit"])
    s.expect_call(() => path("")).to_raise()
    s.expect_call(() => path("/etc")).to_raise()
    s.expect_call(() => path("C:/docs")).to_raise()
    s.expect_call(() => path("docs\\index.md")).to_raise()
  })
}

///|
test "a folder stays in the folder of the chain" {
  let notes = Folder::root().join(path("notes"))
  @expect.expect_all(s => {
    s.expect("\{notes}").to_equal("notes")
    s.expect("\{notes.join(path("../build"))}").to_equal("build")
    s.expect(notes.parent()).to_equal(Some(Folder::root()))
    s.expect_call(() => Folder::root().join(path(".."))).to_raise()
  })
}

///|
test "a tutorial name is a file name with the ending .md" {
  @expect.expect_all(s => {
    s.expect("\{TutorialName("start-here.md")}").to_equal("start-here.md")
    for text in [".md", "docs/a.md", "a.txt", "a\\b.md"] {
      s.expect_call(() => TutorialName(text)).to_raise()
    }
  })
}

///|
test "the folders of a PATH are absolute" {
  @expect.expect_all(s => {
    s
    .expect(
      path_folders(
        "C:\\tools;relative;/x;\"C:\\Program Files\\bun\";D:/bin/",
        Windows,
      )
      .iter()
      .map(folder => folder.to_string())
      .collect(),
    )
    .to_equal(["C:\\tools", "C:\\Program Files\\bun", "D:\\bin"])
    s
    .expect(
      path_folders("/usr/bin:relative:/opt/bin:C:\\x", Linux)
      .iter()
      .map(folder => folder.to_string())
      .collect(),
    )
    .to_equal(["/usr/bin", "/opt/bin"])
  })
}

///|
test "a program without a file extension needs a copy on Windows" {
  let folders = path_folders("C:\\tools;C:\\bin", Windows).iter().collect()
  let unix = path_folders("/usr/bin:/opt/bin:/", MacOs).iter().collect()
  @expect.expect_all(s => {
    s
    .expect(program_files(folders[0], "extism-js").iter().collect())
    .to_equal(["C:\\tools\\extism-js.exe", "C:\\tools\\extism-js"])
    s
    .expect(program_files(unix[0], "bun").iter().collect())
    .to_equal(["/usr/bin/bun"])
    s.expect(program_files(unix[2], "bun").iter().collect()).to_equal(["/bun"])
    s
    .expect(find_program("extism-js", folders[:], ["C:\\bin\\extism-js"][:]))
    .to_equal(NeedsCopy("C:\\bin\\extism-js"))
    s
    .expect(
      find_program("bun", folders[:], ["C:\\tools\\bun.exe", "C:\\bin\\bun"][:]),
    )
    .to_equal(Found("C:\\tools\\bun.exe"))
    s
    .expect(find_program("bun", unix[:], ["/opt/bin/bun"][:]))
    .to_equal(Found("/opt/bin/bun"))
    s.expect(find_program("scala-cli", folders[:], [][:])).to_equal(Absent)
  })
}
