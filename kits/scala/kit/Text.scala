// Mission Control guest kit for Scala. Extension contract version 1.
//
// A text of Scala.js counts UTF-16 code units, and the contract counts code
// points. These two functions change the one into the other.

package missioncontrol.kit

private def splitsPair(text: String, utf16Index: Int): Boolean =
  utf16Index > 0 && utf16Index < text.length &&
    Character.isHighSurrogate(text.charAt(utf16Index - 1)) &&
    Character.isLowSurrogate(text.charAt(utf16Index))

/** The code point index of the UTF-16 index `utf16Index` of `text`.
  *
  * The index of the end of the text, `text.length`, is in the text.
  *
  * @throws IndexOutOfBoundsException
  *   for an index in the middle of a surrogate pair or outside the text. The message names the index
  */
def codePointIndex(text: String, utf16Index: Int): Int =
  if utf16Index < 0 || utf16Index > text.length then
    throw IndexOutOfBoundsException(
      s"the UTF-16 index $utf16Index is outside the text, which has ${text.length} UTF-16 code units"
    )
  if splitsPair(text, utf16Index) then
    throw IndexOutOfBoundsException(s"the UTF-16 index $utf16Index is in the middle of a surrogate pair")
  (0 until utf16Index).count(index => !splitsPair(text, index))

/** The text of `text` from the code point index `start` to the code point index `end`, without the code point at `end`.
  *
  * @throws IndexOutOfBoundsException
  *   for an index outside the text, or an `end` before `start`. The message names the index
  */
def sliceCodePoints(text: String, start: Int, end: Int): String =
  if start < 0 then throw IndexOutOfBoundsException(s"the code point index $start is outside the text")
  if end < start then
    throw IndexOutOfBoundsException(s"the code point index $end is before the code point index $start")
  var count = 0
  var index = 0
  var from = -1
  var to = -1
  while to < 0 && index <= text.length do
    if count == start then from = index
    if count == end then to = index
    else
      index += (if splitsPair(text, index + 1) then 2 else 1)
      count += 1
  if to < 0 then
    val outside = if from < 0 then start else end
    throw IndexOutOfBoundsException(
      s"the code point index $outside is outside the text, which has ${count - 1} code points"
    )
  text.substring(from, to)
