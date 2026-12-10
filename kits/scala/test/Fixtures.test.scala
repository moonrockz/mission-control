// The conformance fixtures of the contract, `kits/contract/v1/`. The test
// lists the files when it runs, so a new fixture needs no change here.

package missioncontrol.kit

import scala.scalajs.js
import scala.scalajs.js.annotation.JSImport

@js.native
@JSImport("node:fs", JSImport.Namespace)
private object Fs extends js.Object:
  def existsSync(path: String): Boolean = js.native
  def readdirSync(path: String): js.Array[String] = js.native
  def readFileSync(path: String, encoding: String): String = js.native

/** Readers of a reply of the contract: a fixture gives a reply as a JSON value, and the test needs it as a value of
  * the types of the kit.
  */
private object ReplyReaders:
  private type Object = js.Dictionary[js.Any]

  private def obj(value: js.Any): Object =
    if js.typeOf(value) != "object" || value == null || js.Array.isArray(value) then
      throw IllegalArgumentException("the value is not an object")
    else value.asInstanceOf[Object]

  private def list(value: js.Any): Seq[js.Any] =
    if !js.Array.isArray(value) then throw IllegalArgumentException("the value is not a list")
    else value.asInstanceOf[js.Array[js.Any]].toSeq

  private def text(value: js.Any): String = (value: Any) match
    case text: String => text
    case _            => throw IllegalArgumentException("the value is not a text")

  private def integer(value: js.Any): Int = (value: Any) match
    case number: Int => number
    case _           => throw IllegalArgumentException("the value is not an integer")

  /** The name and the value of a case in the wrapper form: a text, or an object with one key. */
  private def wrapped(value: js.Any): (String, Object) = (value: Any) match
    case name: String => (name, js.Dictionary.empty)
    case _ =>
      val fields = obj(value)
      js.Object.keys(value.asInstanceOf[js.Object]).toSeq match
        case Seq(name) => (name, obj(fields(name)))
        case _         => throw IllegalArgumentException("the case is not in the wrapper form")

  private def kind(value: js.Any): PartKind = wrapped(value) match
    case ("Section", inner)  => PartKind.Section(integer(inner("level")))
    case ("Heading", inner)  => PartKind.Heading(integer(inner("level")))
    case ("Custom", inner)   => PartKind.Custom(text(inner("name")))
    case ("Paragraph", _)    => PartKind.Paragraph
    case ("List", _)         => PartKind.List
    case ("ListItem", _)     => PartKind.ListItem
    case ("Table", _)        => PartKind.Table
    case ("CodeBlock", _)    => PartKind.CodeBlock
    case ("Quote", _)        => PartKind.Quote
    case (name, _)           => throw IllegalArgumentException(s"the kit has no kind $name")

  private def selector(value: js.Any): Selector = wrapped(value) match
    case ("TextSpan", inner) => Selector.TextSpan(integer(inner("start")), integer(inner("end")))
    case ("Scheme", inner)   => Selector.Scheme(text(inner("scheme")), text(inner("value")))
    case (name, _)           => throw IllegalArgumentException(s"the kit has no selector $name")

  private def part(value: js.Any): Part =
    val fields = obj(value)
    Part(
      kind = kind(fields("kind")),
      selector = selector(fields("selector")),
      title = fields.get("title").map(text),
      parts = fields.get("parts").map(list(_).map(part))
    )

  def outline(value: js.Any): Outline = Outline(list(obj(value)("parts")).map(part))

  private def fact(value: js.Any): Fact =
    val fields = obj(value)
    val span =
      if fields.contains("start") || fields.contains("end") then
        Some(Span(integer(fields("start")), integer(fields("end"))))
      else None
    Fact(text(fields("part")), text(fields("key")), text(fields("value")), span)

  def classify(value: js.Any): ClassifyReply = ClassifyReply(list(obj(value)("facts")).map(fact))

  private def finding(value: js.Any): Finding =
    val fields = obj(value)
    Finding(
      message = text(fields("message")),
      part = fields.get("part").map(text),
      line = fields.get("line").map(integer),
      hint = fields.get("hint").map(text),
      points = fields.get("points").map(text)
    )

  def check(value: js.Any): CheckReply = CheckReply(list(obj(value)("findings")).map(finding))

class FixturesTests extends munit.FunSuite:
  /** The folder of the fixtures, from the folder of the repository or from the folder of the kit. */
  private val contract: String =
    Seq("kits/contract/v1", "../contract/v1", "contract/v1")
      .find(Fs.existsSync)
      .getOrElse(throw AssertionError("no folder kits/contract/v1: run the tests in the folder of the repository"))

  /** A call of the contract: its folder, the reader of its request, and the reader and the writer of its reply. */
  private val calls: Seq[(String, js.Any => Any, js.Any => js.Any)] = Seq(
    ("outline", Requests.outline, value => Replies.outline(ReplyReaders.outline(value))),
    ("classify", Requests.classify, value => Replies.classify(ReplyReaders.classify(value))),
    ("check", Requests.check, value => Replies.check(ReplyReaders.check(value)))
  )

  /** A fixture whose expected result is an error is a case for the reader of Mission Control. */
  private def expectsAnError(fixture: js.Dictionary[js.Any]): Boolean =
    fixture.get("expected").exists(expected => expected.asInstanceOf[js.Dictionary[js.Any]].contains("Error"))

  for (folder, request, reply) <- calls do
    val files = Fs.readdirSync(s"$contract/$folder").toSeq.filter(_.endsWith(".json")).sorted

    test(s"Conformance fixtures of ${folder}_v1: the folder has fixtures") {
      assert(files.nonEmpty)
    }

    for file <- files do
      test(s"Conformance fixtures of ${folder}_v1: $folder/$file") {
        val fixture =
          js.JSON.parse(Fs.readFileSync(s"$contract/$folder/$file", "utf8")).asInstanceOf[js.Dictionary[js.Any]]

        request(fixture("request"))

        if fixture.contains("reply") && !expectsAnError(fixture) then
          assertEquals(TestHost.ordered(reply(fixture("reply"))), TestHost.ordered(fixture("reply")))
      }
