package missioncontrol.kit

import scala.scalajs.js

import scala.collection.mutable

class ExportsTests extends munit.FunSuite:
  private val fixes = """{"media_type": "text/x-team-notes", "text": "Fixes\nNo crash on start."}"""

  private val paragraph = Part(PartKind.Paragraph, Selector.TextSpan(6, 24))

  private val view =
    """{
      |  "resource": {"facts": {"type": ["Release Note"]}},
      |  "parts": [
      |    {"key": "0", "kind": "section", "level": 2, "title": "Fixes", "start": 27, "end": 91,
      |     "first_line": 4, "last_line": 8, "facts": {}},
      |    {"key": "0.0", "parent": "0", "kind": "paragraph", "start": 37, "end": 64,
      |     "first_line": 6, "last_line": 6, "facts": {"type": ["Fix"]}},
      |    {"key": "1", "kind": "clause", "facts": {"__proto__": ["a", "b"]}}
      |  ],
      |  "lines": [
      |    {"number": 1, "start": 0, "end": 3, "text": "---"},
      |    {"number": 6, "part": "0.0", "start": 37, "end": 64, "text": "PAY-1042 No crash on start."}
      |  ],
      |  "ranges": [{"part": "0.0", "start": 37, "end": 45, "facts": {"ticket": ["PAY-1042"]}}]
      |}""".stripMargin

  test("Function of an export: outline handler in Scala") {
    val requests = mutable.Buffer.empty[OutlineRequest]

    val result = TestHost.call(fixes) {
      outline { request =>
        requests += request
        Outline(Seq(paragraph))
      }
    }

    assertEquals(requests.toSeq, Seq(OutlineRequest("text/x-team-notes", "Fixes\nNo crash on start.")))
    assertEquals(result.code, Some(0))
    assertEquals(result.reply, """{"parts":[{"kind":"Paragraph","selector":{"TextSpan":{"start":6,"end":24}}}]}""")
  }

  test("Function of an export: classify handler in Scala") {
    val requests = mutable.Buffer.empty[ClassifyRequest]

    val result = TestHost.call(s"""{"classifier": "release-note-fixes", "view": $view}""") {
      classify { request =>
        requests += request
        ClassifyReply(Seq(Fact("0.0", "type", "Fix")))
      }
    }

    assertEquals(result.reply, """{"facts":[{"part":"0.0","key":"type","value":"Fix"}]}""")
    val request = requests.head
    assertEquals(request.classifier, "release-note-fixes")
    assertEquals(request.view.facts, Map("type" -> Seq("Release Note")))
    assertEquals(
      request.view.parts,
      Seq(
        ViewPart("0", None, "section", Some(2), Some("Fixes"), Some(27), Some(91), Some(4), Some(8), Map.empty),
        ViewPart(
          "0.0",
          Some("0"),
          "paragraph",
          None,
          None,
          Some(37),
          Some(64),
          Some(6),
          Some(6),
          Map("type" -> Seq("Fix"))
        ),
        ViewPart("1", None, "clause", None, None, None, None, None, None, Map("__proto__" -> Seq("a", "b")))
      )
    )
    assertEquals(
      request.view.lines,
      Seq(ViewLine(1, None, 0, 3, "---"), ViewLine(6, Some("0.0"), 37, 64, "PAY-1042 No crash on start."))
    )
    assertEquals(request.view.ranges, Seq(ViewRange("0.0", 37, 45, Map("ticket" -> Seq("PAY-1042")))))
  }

  test("Function of an export: check handler in Scala") {
    val requests = mutable.Buffer.empty[CheckRequest]

    val result =
      TestHost.call(s"""{"rule": "release-note-fix-has-ticket", "view": $view, "targets": ["0.0", "0.1"]}""") {
        check { request =>
          requests += request
          CheckReply(Seq.empty)
        }
      }

    assertEquals(result.reply, """{"findings":[]}""")
    assertEquals(requests.head.rule, "release-note-fix-has-ticket")
    assertEquals(requests.head.view.parts.length, 3)
    assertEquals(requests.head.targets, Some(Seq("0.0", "0.1")))
  }

  test("Function of an export: check request of a rule without a part selector") {
    val requests = mutable.Buffer.empty[CheckRequest]

    val result = TestHost.call(s"""{"rule": "note-has-owner", "view": $view}""") {
      check { request =>
        requests += request
        CheckReply(Seq(Finding("the note has no owner")))
      }
    }

    assertEquals(result.reply, """{"findings":[{"message":"the note has no owner"}]}""")
    assertEquals(requests.head.targets, None)
  }

  private val unreadable = Seq(
    ("Text that is a number", """{"media_type": "text/x-team-notes", "text": 5}""", "`text`"),
    ("Media type that is absent", """{"text": "a"}""", "`media_type`"),
    ("Request that is a list", "[]", "`$`"),
    ("Request that is not JSON", "{", "not a JSON document")
  )
  for (name, input, named) <- unreadable do
    test(s"Request that a kit cannot read: $name") {
      var calls = 0

      val result = TestHost.call(input) {
        outline { _ =>
          calls += 1
          Outline(Seq.empty)
        }
      }

      assertEquals(result.output, None)
      assert(result.error.exists(_.contains("outline_v1")), result.error)
      assert(result.error.exists(_.contains(named)), result.error)
      assertEquals(calls, 0)
    }

  private val unreadableViews = Seq(
    ("View that is absent", """{"classifier": "c"}""", "`view`"),
    (
      "Key of a part that is a number",
      """{"classifier": "c", "view": {"resource": {"facts": {}}, "parts": [{"key": 0, "kind": "section", "facts": {}}], "lines": [], "ranges": []}}""",
      "`view.parts[0].key`"
    ),
    (
      "Line number with a fraction",
      """{"classifier": "c", "view": {"resource": {"facts": {}}, "parts": [], "lines": [{"number": 1.5, "start": 0, "end": 1, "text": "a"}], "ranges": []}}""",
      "`view.lines[0].number`"
    ),
    (
      "Fact value that is no list",
      """{"classifier": "c", "view": {"resource": {"facts": {"type": "Fix"}}, "parts": [], "lines": [], "ranges": []}}""",
      "`view.resource.facts.type`"
    ),
    (
      "Fact value that is a number",
      """{"classifier": "c", "view": {"resource": {"facts": {}}, "parts": [], "lines": [], "ranges": [{"part": "0", "start": 0, "end": 1, "facts": {"a": [1]}}]}}""",
      "`view.ranges[0].facts.a[0]`"
    )
  )
  for (name, input, named) <- unreadableViews do
    test(s"Request that a kit cannot read: $name") {
      var calls = 0

      val result = TestHost.call(input) {
        classify { _ =>
          calls += 1
          ClassifyReply(Seq.empty)
        }
      }

      assertEquals(result.output, None)
      assert(result.error.exists(_.contains("classify_v1")), result.error)
      assert(result.error.exists(_.contains(named)), result.error)
      assertEquals(calls, 0)
    }

  test("Request that a kit cannot read: target that is a number") {
    val result = TestHost.call(s"""{"rule": "r", "view": $view, "targets": ["0.0", 1]}""") {
      check(_ => CheckReply(Seq.empty))
    }

    assert(result.error.exists(_.contains("check_v1")), result.error)
    assert(result.error.exists(_.contains("`targets[1]`")), result.error)
  }

  test("Error of a handler: error in a Scala handler") {
    val result = TestHost.call(fixes) {
      outline(_ => throw IllegalArgumentException("line 3: no heading"))
    }

    assertEquals(result.output, None)
    assert(result.error.exists(_.contains("line 3: no heading")), result.error)
  }

  test("Error of a handler: next call after an error") {
    def exported(): Int = outline { request =>
      if request.text.isEmpty then throw IllegalStateException("no text")
      Outline(Seq(paragraph))
    }

    val first = TestHost.call("""{"media_type": "text/x-team-notes", "text": ""}""")(exported())
    val second = TestHost.call(fixes)(exported())

    assert(first.error.exists(_.contains("no text")), first.error)
    assertEquals(second.reply, """{"parts":[{"kind":"Paragraph","selector":{"TextSpan":{"start":6,"end":24}}}]}""")
  }

  test("Error of a handler: error without a message") {
    val result = TestHost.call(fixes) {
      outline(_ => throw java.util.NoSuchElementException())
    }

    assert(result.error.exists(_.contains("NoSuchElementException")), result.error)
  }

  test("Error of a handler: value that JavaScript throws and that is null") {
    val result = TestHost.call(fixes) {
      outline(_ => throw js.JavaScriptException(null))
    }

    assertEquals(result.output, None)
    assertEquals(result.error, Some("null"))
  }

  test("Reply without a null value: message that is null") {
    val result = TestHost.call("""{"rule": "r", "view": {"resource": {"facts": {}}, "parts": [], "lines": [], "ranges": []}}""") {
      check(_ => CheckReply(Seq(Finding(null))))
    }

    assertEquals(result.output, None)
    assertEquals(result.error, Some("the key `message` of the reply is not a text"))
  }
