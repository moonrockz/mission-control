package missioncontrol.kit

class TextTests extends munit.FunSuite:
  private def named(index: String)(body: => Any): Unit =
    val error = intercept[IndexOutOfBoundsException](body)
    assert(error.getMessage.contains(s"index $index "), error.getMessage)

  test("Positions in code points: character outside the basic plane") {
    assertEquals(codePointIndex("a😀b", 3), 2)
  }

  test("Positions in code points: text between two code point indexes") {
    assertEquals(sliceCodePoints("a😀b", 1, 2), "😀")
  }

  test("Positions in code points: index in the middle of a pair") {
    named("2")(codePointIndex("a😀b", 2))
  }

  test("Positions in code points: index after the end of the text") {
    named("9")(codePointIndex("a😀b", 9))
  }

  test("Positions in code points: index of the end of the text") {
    assertEquals(codePointIndex("a😀b", 4), 3)
    assertEquals(sliceCodePoints("a😀b", 3, 3), "")
  }

  test("Positions in code points: negative index") {
    named("-1")(codePointIndex("ab", -1))
    named("-1")(sliceCodePoints("ab", -1, 1))
  }

  test("Positions in code points: code point index outside the text") {
    named("4")(sliceCodePoints("a😀b", 1, 4))
    named("5")(sliceCodePoints("a😀b", 5, 6))
    named("1")(sliceCodePoints("a😀b", 2, 1))
  }

  test("Positions in code points: surrogate that is not in a pair counts as one code point") {
    val text = "a\ud83db\ude00"
    assertEquals(codePointIndex(text, 2), 2)
    assertEquals(codePointIndex(text, 4), 4)
    assertEquals(sliceCodePoints(text, 1, 2), "\ud83d")
  }

  test("Positions in code points: the two functions agree with the code points of the text for each index") {
    val texts = Seq("", "abc", "a😀b", "😀😀", "x𝒳y😀", "é😀\n𐍈z", "👩‍👩‍👧")
    for text <- texts do
      val count = text.codePointCount(0, text.length)
      for index <- 0 to count do
        val utf16Index = text.offsetByCodePoints(0, index)
        assertEquals(codePointIndex(text, utf16Index), index)
        for end <- index to count do
          assertEquals(sliceCodePoints(text, index, end), text.substring(utf16Index, text.offsetByCodePoints(0, end)))
  }
