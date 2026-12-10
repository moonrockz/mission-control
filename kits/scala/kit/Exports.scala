// Mission Control guest kit for Scala. Extension contract version 1.
//
// The body of each export. This file is the one place of the kit that uses the
// Extism JavaScript kit.

package missioncontrol.kit

import scala.scalajs.js

/** The `Host` object of the Extism JavaScript kit, for the input and the output of a call. */
private object Host:
  def input(): String = js.Dynamic.global.Host.inputString().asInstanceOf[String]
  def output(text: String): Unit = js.Dynamic.global.Host.outputString(text)

private def messageOf(error: Throwable): String = error match
  // JavaScript can throw each value, also null.
  case js.JavaScriptException(thrown) if thrown == null || js.isUndefined(thrown) => String.valueOf(thrown)
  case js.JavaScriptException(thrown) =>
    val message = thrown.asInstanceOf[js.Dynamic].message
    if js.typeOf(message) == "string" then message.asInstanceOf[String] else String.valueOf(thrown)
  case _ =>
    Option(error.getMessage).getOrElse(error.toString)

/** Reports an error of the guest: the Extism JavaScript kit gives the message of a thrown `Error` to the host. */
private def fail(message: String): Nothing =
  throw js.JavaScriptException(new js.Error(message))

private def run[Request, Reply](
    name: String,
    read: js.Any => Request,
    handler: Request => Reply,
    write: Reply => js.Any
): Int =
  // An error of the host object is not an error of the request.
  val input = Host.input()
  val value =
    try js.JSON.parse(input)
    catch case _: Throwable => fail(s"$name: the request is not a JSON document")
  val request =
    try read(value)
    catch case error: RequestError => fail(s"$name: ${error.getMessage}")
  val reply =
    try write(handler(request))
    catch case error: Throwable => fail(messageOf(error))
  Host.output(js.JSON.stringify(reply))
  0

/** The body of the export `outline_v1`:
  *
  * {{{
  * @JSExportTopLevel("outline_v1")
  * def outlineV1(): Int = outline(request => Outline(partsOf(request.text)))
  * }}}
  *
  * It reads the request, gives it to `handler` and writes the reply. An error of the handler is an error of the guest
  * with the message of that error, and the call then has no reply.
  *
  * @return
  *   the result code of the export
  */
def outline(handler: OutlineRequest => Outline): Int =
  run("outline_v1", Requests.outline, handler, Replies.outline)

/** The body of the export `classify_v1`. See [[outline]]. */
def classify(handler: ClassifyRequest => ClassifyReply): Int =
  run("classify_v1", Requests.classify, handler, Replies.classify)

/** The body of the export `check_v1`. See [[outline]]. */
def check(handler: CheckRequest => CheckReply): Int =
  run("check_v1", Requests.check, handler, Replies.check)
