# Cases of the example extension `release-notes`

A case is one call of one export of the example, with the result that each language must give. The suite `tests/extension-kits-acceptance` reads each file of this folder at the time of the test, so a new case needs no new test.

## Form of a case

A case is a JSON object in UTF-8 with LF line ends. It has these keys and no other key:

| Key | Value |
| --- | --- |
| `export` | The name of the export: `outline_v1`, `classify_v1` or `check_v1`. Each case has it. |
| `document` | Only for `classify_v1` and `check_v1`, where each case has it: the Markdown text of the document that the request is for. The reader of Mission Control needs the document to read a reply. |
| `request` | The request, as a JSON value in the form of version 1 of the contract. Each case has it. |
| `reply` | The expected reply, as a JSON value. A case has this key or the next one, and not the two. |
| `error` | A text that the message of the error of the guest must have, for a request that makes the handler raise an error. The JavaScript engine puts its own text around the message of a handler. |

The file name is the name of the case, with lower-case letters, digits and hyphens, and then `.json`. The suite calls the cases in the order of their names, and in the opposite order.

The suite compares a reply with `reply` as a JSON value, so the order of the keys of an object does not count. For an error of the guest, the message must have the text of `error`.

## The cases

| Case | What it covers |
| --- | --- |
| `outline-fixes` | A section with a paragraph |
| `outline-character-outside-the-bmp` | A text with the character `😀` before a section. The positions count code points, and a text of JavaScript counts UTF-16 code units |
| `outline-empty-text` | An empty text, which gives an outline without a part |
| `outline-title-only` | Two sections without a paragraph |
| `outline-no-heading` | A block without a title, which makes the handler raise an error |
| `classify-fixes` | The facts of a fix, one of them with a range |
| `check-open-ticket` | A finding with a hint and points, and a finding with only a message |
| `check-no-targets` | A request without targets, which makes the handler raise an error |

The requests and the replies of `classify-fixes` and `check-open-ticket` are those of the conformance fixtures `kits/contract/v1/classify/reply-of-the-example.json` and `kits/contract/v1/check/reply-of-the-example.json`.
