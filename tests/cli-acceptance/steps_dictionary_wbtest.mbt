///|
/// The text of a file that a scenario gives in a doc string. The text of a
/// file ends with a line end, and a doc string does not.
fn file_text(doc : @moonspec.DocString) -> String {
  doc.content + "\n"
}

///|
/// A Markdown text with `text` in each line of `lines`, and a line without a
/// label of the dictionary in each other line.
fn text_with_lines(text : String, lines : Array[Int32]) -> String {
  let last = lines.fold(init=0, (most, line) => {
    if line > most {
      line
    } else {
      most
    }
  })
  let out : Array[String] = []
  for number in 1..<(last + 1) {
    out.push(if lines.contains(number) { text } else { "A line of the text." })
  }
  out.join("\n") + "\n"
}

///|
fn configure_dictionary_steps(
  world : DictionaryWorld,
  setup : @moonspec.Setup,
) -> Unit {
  setup.given0("the locked team vocabulary", () => {
    let fixture = @sample.example("1.0.0")
    world.add(PutFolder(".mission-control/dictionary"))
    world.add(
      PutFile(".mission-control/standards.lock.json", fixture.graph.encode()),
    )
    for file in fixture.snapshot.files {
      let path = ".mission-control/standards/\{fixture.snapshot.digest.text()}/\{file.path.text()}"
      world.add(PutFile(path, @utf8.decode(file.bytes)))
    }
  })
  setup.given2("the dictionary file {string}:", (
    file : String,
    doc : @moonspec.DocString,
  ) => world.add(PutFile(dictionary_path(file), file_text(doc))))
  setup.given1("the dictionary file {string} has CRLF line ends", (
    file : String,
  ) => {
    let path = dictionary_path(file)
    for index, step in world.script {
      if step is PutFile(found, text) && found == path {
        world.script[index] = PutFile(
          found,
          text.replace_all(old="\n", new="\r\n"),
        )
        return
      }
    }
    fail("the scenario has no dictionary file \{file}")
  })
  setup.given2("the file {string}:", (path : String, doc : @moonspec.DocString) => {
    world.add(PutFile(path, file_text(doc)))
  })
  setup.given3("the file {string} has the text {string} in line {int}", (
    path : String,
    text : String,
    line : Int32,
  ) => world.add(PutFile(path, text_with_lines(text, [line]))))
  setup.given4(
    "the file {string} has the text {string} in lines {int} and {int}",
    (path : String, text : String, first : Int32, second : Int32) => {
      world.add(PutFile(path, text_with_lines(text, [first, second])))
    },
  )
  setup.given2("the folder {string} has {int} Markdown files without a label", (
    folder : String,
    count : Int32,
  ) => {
    for number in 1..<(count + 1) {
      world.add(
        PutFile("\{folder}/page-\{number}.md", "A stage has a contract.\n"),
      )
    }
  })
  setup.given1("the folder {string} exists", (path : String) => {
    world.add(PutFolder(path))
  })
  setup.given2("{string} is a link to {string}", (
    path : String,
    target : String,
  ) => world.add(PutLink(path, target)))
  setup.given1("the system refuses the read of {string}", (path : String) => {
    world.add(RefuseRead(path))
  })
  setup.given0("the system refuses each change of a file", () => {
    world.add(RefuseChanges)
  })
  setup.given2(
    "a second program writes the dictionary file {string} while the command runs:",
    (file : String, doc : @moonspec.DocString) => {
      world.add(SecondWriter(dictionary_path(file), file_text(doc)))
    },
  )
  setup.given2(
    "a second program makes the dictionary file {string} while the command runs:",
    (file : String, doc : @moonspec.DocString) => {
      world.add(SecondMaker(dictionary_path(file), file_text(doc)))
    },
  )
  setup.given2("the environment variable {string} is {string}", (
    name : String,
    value : String,
  ) => world.add(SetEnv(name, value)))
  setup.given1(
    "the machine runs Windows and the working directory is {string}",
    (folder : String) => {
      world.platform = Windows
      world.working_dir = folder
      world.add(UseMachine(Windows, folder))
    },
  )
  setup.given1("the working directory is {string}", (folder : String) => {
    world.working_dir = folder
    world.add(UseMachine(world.platform, folder))
  })
  setup.when1("I run {string}", (command : String) => {
    guard command_words(command) is ["mission-control", .. rest] else {
      fail("a command starts with mission-control")
    }
    let step : ScriptStep = RunCommand(rest.to_owned())
    let key = world.recorded_key(step)
    world.add(step)
    if dictionary_phase.val is Check {
      world.ran = dictionary_runs.get(key)
    }
  })
  setup.then1("the exit code is {int}", (code : Int32) => {
    guard world.result() is Some(ran) else { return }
    @expect.expect(ran.outcome.exit.to_int(), label=stderr_text(ran.outcome)).to_equal(
      code,
    )
  })
  setup.then1("standard output is:", (doc : @moonspec.DocString) => {
    guard world.result() is Some(ran) else { return }
    @expect.expect(output_lines(ran.outcome).join("\n")).to_equal(doc.content)
  })
  setup.then0("standard output is empty", () => {
    guard world.result() is Some(ran) else { return }
    @expect.expect(stdout_lines(ran.outcome)).to_equal([])
  })
  setup.then1("standard output has the line {string}", (text : String) => {
    guard world.result() is Some(ran) else { return }
    let lines = output_lines(ran.outcome)
    @expect.expect(lines.contains(text), label=lines.join("\n")).to_equal(true)
  })
  setup.then1("standard output mentions {string}", (text : String) => {
    guard world.result() is Some(ran) else { return }
    let output = output_lines(ran.outcome).join("\n")
    @expect.expect(output.contains(text), label=output).to_equal(true)
  })
  setup.then1("standard output does not mention {string}", (text : String) => {
    guard world.result() is Some(ran) else { return }
    let output = output_lines(ran.outcome).join("\n")
    @expect.expect(output.contains(text), label=output).to_equal(false)
  })
  setup.then1("standard error is:", (doc : @moonspec.DocString) => {
    guard world.result() is Some(ran) else { return }
    @expect.expect(stderr_text(ran.outcome)).to_equal(doc.content)
  })
  setup.then0("standard error is empty", () => {
    guard world.result() is Some(ran) else { return }
    @expect.expect(stderr_text(ran.outcome)).to_equal("")
  })
  setup.then1("standard error mentions {string}", (text : String) => {
    guard world.result() is Some(ran) else { return }
    let errors = stderr_text(ran.outcome)
    @expect.expect(errors.contains(text), label=errors).to_equal(true)
  })
  setup.then1("standard error does not mention {string}", (text : String) => {
    guard world.result() is Some(ran) else { return }
    let errors = stderr_text(ran.outcome)
    @expect.expect(errors.contains(text), label=errors).to_equal(false)
  })
  setup.then2("the dictionary file {string} is:", (
    file : String,
    doc : @moonspec.DocString,
  ) => {
    guard world.result() is Some(ran) else { return }
    @expect.expect(ran.files.text(world.path(dictionary_path(file)))).to_equal(
      Some(file_text(doc)),
    )
  })
  setup.then2("the dictionary file {string} has the line {string}", (
    file : String,
    line : String,
  ) => {
    guard world.result() is Some(ran) else { return }
    guard ran.files.text(world.path(dictionary_path(file))) is Some(text) else {
      fail("no file \{file}")
    }
    @expect.expect(text_lines(text).contains(line), label=text).to_equal(true)
  })
  setup.then1("the dictionary file {string} has no CR character", (
    file : String,
  ) => {
    guard world.result() is Some(ran) else { return }
    guard ran.files.text(world.path(dictionary_path(file))) is Some(text) else {
      fail("no file \{file}")
    }
    @expect.expect(text.contains("\r"), label=text).to_equal(false)
  })
  setup.then2("the file {string} is:", (
    path : String,
    doc : @moonspec.DocString,
  ) => {
    guard world.result() is Some(ran) else { return }
    @expect.expect(ran.files.text(world.path(path))).to_equal(
      Some(file_text(doc)),
    )
  })
  setup.then0("the command changed no file", () => {
    guard world.result() is Some(ran) else { return }
    let after : Map[String, String] = Map([])
    for path in ran.files.file_paths() {
      if ran.files.text(path) is Some(text) {
        after[path.to_string()] = text
      }
    }
    @expect.expect(after.to_array()).to_equal(ran.before.to_array())
  })
  setup.then1("nothing is at {string}", (path : String) => {
    guard world.result() is Some(ran) else { return }
    let place = world.path(path)
    @expect.expect(
      (ran.files.text(place), ran.files.has_folder(place)),
      label=path,
    ).to_equal((None, false))
  })
  setup.then1("a folder is at {string}", (path : String) => {
    guard world.result() is Some(ran) else { return }
    @expect.expect(ran.files.has_folder(world.path(path)), label=path).to_equal(
      true,
    )
  })
  setup.then0("the command called no server", () => {
    guard world.result() is Some(ran) else { return }
    @expect.expect(ran.server_calls).to_equal([])
  })
  setup.then1("the last line of standard output is a {string} record", (
    key : String,
  ) => {
    guard world.result() is Some(ran) else { return }
    guard records_of(ran.outcome).last() is Some(last) else {
      fail("no output")
    }
    @expect.expect(last.record_type().key()).to_equal(key)
  })
  setup.then1(
    "the last line of standard output is an error record that mentions {string}",
    (text : String) => {
      guard world.result() is Some(ran) else { return }
      guard records_of(ran.outcome).last() is Some(Error(error)) else {
        fail("the last record is not an error record")
      }
      @expect.expect(error.message.contains(text), label=error.message).to_equal(
        true,
      )
    },
  )
  setup.then2("standard output has {int} {string} records", (
    count : Int32,
    key : String,
  ) => {
    guard world.result() is Some(ran) else { return }
    let found = records_of(ran.outcome).filter(record => {
      record.record_type().key() == key
    })
    @expect.expect(found.length(), label=key).to_equal(count)
  })
  setup.then1("the labels of the findings are {string}", (list : String) => {
    guard world.result() is Some(ran) else { return }
    let labels = records_of(ran.outcome).filter_map(record => {
      match record {
        DictionaryFinding(finding) => Some(finding.label)
        _ => None
      }
    })
    @expect.expect(labels).to_equal(items(list))
  })
  setup.then0("the server gives the same terms for the workspace", () => {
    let key = world.recorded_key(ServerTerms)
    guard world.result() is Some(ran) else { return }
    guard server_answers.get(key) is Some(answer) else {
      fail("the server gave no answer")
    }
    let terms = records_of(ran.outcome).filter_map(record => {
      match record {
        DictionaryTerm(term) => Some("\{term.iri}\t\{term.label}")
        _ => None
      }
    })
    @expect.expect(terms.is_empty()).to_equal(false)
    @expect.expect(sorted_distinct(terms)).to_equal(sorted_distinct(answer))
  })
  setup.then1("the server reports the same labels for {string}", (path : String) => {
    let key = world.recorded_key(ServerLabels(path))
    guard world.result() is Some(ran) else { return }
    guard server_answers.get(key) is Some(answer) else {
      fail("the server gave no answer")
    }
    let labels = records_of(ran.outcome).filter_map(record => {
      match record {
        DictionaryFinding(finding) => Some(finding.label)
        _ => None
      }
    })
    @expect.expect(labels.is_empty()).to_equal(false)
    @expect.expect(sorted_distinct(labels)).to_equal(sorted_distinct(answer))
  })
}
