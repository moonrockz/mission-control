// Mission Control guest kit for Scala. Extension contract version 1.
//
// Reads a request. Mission Control writes a request, so a value that does not
// fit is a request of a different contract version, and the kit stops with an
// error that names the key.

package missioncontrol.kit

import scala.scalajs.js

/** A request that is not a request of contract version 1.
  *
  * @param key
  *   the key of the request that does not fit, such as `view.parts[0].key`
  */
final class RequestError(val key: String, problem: String)
    extends Exception(s"the key `$key` of the request $problem")

/** The readers of the three requests, from the JSON value of a request. */
object Requests:
  private type Object = js.Dictionary[js.Any]

  private def at(place: String, key: String): String =
    if place.isEmpty then key else s"$place.$key"

  private def asObject(value: js.Any, key: String): Object =
    if js.typeOf(value) != "object" || value == null || js.Array.isArray(value) then
      throw RequestError(if key.isEmpty then "$" else key, "is not an object")
    else value.asInstanceOf[Object]

  private def asText(value: js.Any, key: String): String =
    (value: Any) match
      case text: String => text
      case _            => throw RequestError(key, "is not a text")

  private def asInteger(value: js.Any, key: String): Int =
    (value: Any) match
      case number: Int => number
      case _           => throw RequestError(key, "is not an integer")

  private def asList[Item](value: js.Any, key: String, item: (js.Any, String) => Item): Seq[Item] =
    if !js.Array.isArray(value) then throw RequestError(key, "is not a list")
    else
      value
        .asInstanceOf[js.Array[js.Any]]
        .toSeq
        .zipWithIndex
        .map((entry, index) => item(entry, s"$key[$index]"))

  private def need(parent: Object, key: String, place: String): js.Any =
    parent.get(key).getOrElse(throw RequestError(at(place, key), "is absent"))

  private def text(parent: Object, key: String, place: String): String =
    asText(need(parent, key, place), at(place, key))

  private def optionalText(parent: Object, key: String, place: String): Option[String] =
    parent.get(key).map(asText(_, at(place, key)))

  private def integer(parent: Object, key: String, place: String): Int =
    asInteger(need(parent, key, place), at(place, key))

  private def optionalInteger(parent: Object, key: String, place: String): Option[Int] =
    parent.get(key).map(asInteger(_, at(place, key)))

  private def obj(parent: Object, key: String, place: String): Object =
    asObject(need(parent, key, place), at(place, key))

  private def list[Item](parent: Object, key: String, place: String, item: (js.Any, String) => Item): Seq[Item] =
    asList(need(parent, key, place), at(place, key), item)

  private def facts(parent: Object, place: String): Map[String, Seq[String]] =
    val value = obj(parent, "facts", place)
    js.Object
      .keys(value.asInstanceOf[js.Object])
      .toSeq
      .map(key => key -> list(value, key, at(place, "facts"), asText))
      .toMap

  private def part(value: js.Any, place: String): ViewPart =
    val part = asObject(value, place)
    ViewPart(
      key = text(part, "key", place),
      parent = optionalText(part, "parent", place),
      kind = text(part, "kind", place),
      level = optionalInteger(part, "level", place),
      title = optionalText(part, "title", place),
      start = optionalInteger(part, "start", place),
      end = optionalInteger(part, "end", place),
      firstLine = optionalInteger(part, "first_line", place),
      lastLine = optionalInteger(part, "last_line", place),
      facts = facts(part, place)
    )

  private def line(value: js.Any, place: String): ViewLine =
    val line = asObject(value, place)
    ViewLine(
      number = integer(line, "number", place),
      part = optionalText(line, "part", place),
      start = integer(line, "start", place),
      end = integer(line, "end", place),
      text = text(line, "text", place)
    )

  private def range(value: js.Any, place: String): ViewRange =
    val range = asObject(value, place)
    ViewRange(
      part = text(range, "part", place),
      start = integer(range, "start", place),
      end = integer(range, "end", place),
      facts = facts(range, place)
    )

  private def view(parent: Object): View =
    val view = obj(parent, "view", "")
    View(
      facts = facts(obj(view, "resource", "view"), "view.resource"),
      parts = list(view, "parts", "view", part),
      lines = list(view, "lines", "view", line),
      ranges = list(view, "ranges", "view", range)
    )

  /** The request of `outline_v1`. */
  def outline(value: js.Any): OutlineRequest =
    val root = asObject(value, "")
    OutlineRequest(mediaType = text(root, "media_type", ""), text = text(root, "text", ""))

  /** The request of `classify_v1`. */
  def classify(value: js.Any): ClassifyRequest =
    val root = asObject(value, "")
    ClassifyRequest(classifier = text(root, "classifier", ""), view = view(root))

  /** The request of `check_v1`. */
  def check(value: js.Any): CheckRequest =
    val root = asObject(value, "")
    CheckRequest(
      rule = text(root, "rule", ""),
      view = view(root),
      targets = root.get("targets").map(asList(_, "targets", asText))
    )
