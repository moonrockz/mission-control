package missioncontrol.kit

import scala.scalajs.js

class RepliesTests extends munit.FunSuite:
  private val paragraph = Part(PartKind.Paragraph, Selector.TextSpan(6, 24))

  private def text(value: js.Any): String = js.JSON.stringify(value)

  test("Reply in the encoding of the contract: part without a title") {
    assertEquals(
      text(Replies.outline(Outline(Seq(paragraph)))),
      """{"parts":[{"kind":"Paragraph","selector":{"TextSpan":{"start":6,"end":24}}}]}"""
    )
  }

  test("Reply in the encoding of the contract: section with a level") {
    val section = Part(PartKind.Section(2), Selector.TextSpan(0, 24), Some("Fixes"), Some(Seq(paragraph)))

    assertEquals(
      text(Replies.outline(Outline(Seq(section)))),
      """{"parts":[{"kind":{"Section":{"level":2}},"title":"Fixes","selector":{"TextSpan":{"start":0,"end":24}},""" +
        """"parts":[{"kind":"Paragraph","selector":{"TextSpan":{"start":6,"end":24}}}]}]}"""
    )
  }

  test("Reply in the encoding of the contract: each kind and each selector in the wrapper form") {
    val span = Selector.TextSpan(0, 1)
    val parts = Seq(
      Part(PartKind.Heading(3), span),
      Part(PartKind.List, span),
      Part(PartKind.ListItem, span),
      Part(PartKind.Table, span),
      Part(PartKind.CodeBlock, span),
      Part(PartKind.Quote, span),
      Part(PartKind.Custom("slide"), Selector.Scheme("office.selector/1", "slide[2]"))
    )
    val written = """"selector":{"TextSpan":{"start":0,"end":1}}"""

    assertEquals(
      text(Replies.outline(Outline(parts))),
      s"""{"parts":[{"kind":{"Heading":{"level":3}},$written},{"kind":"List",$written},""" +
        s"""{"kind":"ListItem",$written},{"kind":"Table",$written},{"kind":"CodeBlock",$written},""" +
        s"""{"kind":"Quote",$written},""" +
        """{"kind":{"Custom":{"name":"slide"}},"selector":{"Scheme":{"scheme":"office.selector/1","value":"slide[2]"}}}]}"""
    )
  }

  test("Reply in the encoding of the contract: empty list of parts inside a part") {
    val section = Part(PartKind.Section(1), Selector.TextSpan(0, 5), Some("Fixes"), Some(Seq.empty))

    assertEquals(
      text(Replies.outline(Outline(Seq(section)))),
      """{"parts":[{"kind":{"Section":{"level":1}},"title":"Fixes","selector":{"TextSpan":{"start":0,"end":5}},"parts":[]}]}"""
    )
  }

  test("Reply without a null value: title that is null") {
    val part = Part(PartKind.Paragraph, Selector.TextSpan(6, 24), Some(null))

    val error = intercept[ReplyError](Replies.outline(Outline(Seq(part))))

    assertEquals(error.key, "title")
    assertEquals(error.getMessage, "the key `title` of the reply is not a text")
  }

  test("Reply without a null value: value of a fact that is null") {
    val error = intercept[ReplyError](Replies.classify(ClassifyReply(Seq(Fact("0.0", "type", null)))))

    assertEquals(error.key, "value")
  }

  test("Reply in the encoding of the contract: finding without points") {
    val reply = CheckReply(Seq(Finding("the fix names no ticket", part = Some("0.1"))))

    assertEquals(text(Replies.check(reply)), """{"findings":[{"part":"0.1","message":"the fix names no ticket"}]}""")
  }

  test("Reply in the encoding of the contract: finding with each key") {
    val finding = Finding(
      "PAY-1042 is still open",
      part = Some("0.0"),
      line = Some(6),
      hint = Some("Close the ticket or move the fix."),
      points = Some("2")
    )

    assertEquals(
      text(Replies.check(CheckReply(Seq(finding)))),
      """{"findings":[{"part":"0.0","line":6,"message":"PAY-1042 is still open",""" +
        """"hint":"Close the ticket or move the fix.","points":"2"}]}"""
    )
  }

  test("Reply in the encoding of the contract: fact about a part and fact about a range") {
    val reply = ClassifyReply(
      Seq(Fact("0.0", "type", "Fix"), Fact("0.0", "ticket", "PAY-1042", Some(Span(37, 45))))
    )

    assertEquals(
      text(Replies.classify(reply)),
      """{"facts":[{"part":"0.0","key":"type","value":"Fix"},""" +
        """{"part":"0.0","start":37,"end":45,"key":"ticket","value":"PAY-1042"}]}"""
    )
  }
