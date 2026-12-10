// A test double for the `Host` object of the Extism JavaScript kit.

package missioncontrol.kit

import scala.scalajs.js

/** The result of one call of an export.
  *
  * @param output
  *   the reply that the export wrote
  * @param error
  *   the message of the error of the guest
  * @param code
  *   the result code of the export
  */
final case class Call(output: Option[String], error: Option[String], code: Option[Int]):
  /** The reply as a JSON text with the keys in the order of the writer. */
  def reply: String = output.getOrElse(throw AssertionError(s"the call wrote no reply: $error"))

object TestHost:
  /** Calls the body of an export with `input` as the request, as the host does. */
  def call(input: String)(body: => Int): Call =
    var output = Option.empty[String]
    val inputString: js.Function0[String] = () => input
    val outputString: js.Function1[String, Unit] = text => output = Some(text)
    val global = js.Dynamic.global.globalThis
    global.Host = js.Dynamic.literal(inputString = inputString, outputString = outputString)
    try
      val code = body
      Call(output, None, Some(code))
    catch
      case js.JavaScriptException(thrown) =>
        Call(output, Some(String.valueOf(thrown.asInstanceOf[js.Dynamic].message)), None)
    finally global.Host = js.undefined

  /** A JSON value with the keys of each object in one order, so that two equal values give one text. */
  def ordered(value: js.Any): String =
    if js.Array.isArray(value) then value.asInstanceOf[js.Array[js.Any]].map(ordered).mkString("[", ",", "]")
    else if js.typeOf(value) == "object" && value != null then
      val fields = value.asInstanceOf[js.Dictionary[js.Any]]
      js.Object
        .keys(value.asInstanceOf[js.Object])
        .toSeq
        .sorted
        .map(key => s"${js.JSON.stringify(key)}:${ordered(fields(key))}")
        .mkString("{", ",", "}")
    else js.JSON.stringify(value)
