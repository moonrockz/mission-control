// The last events that a page got, for the report of a test that failed. A press that has no
// effect leaves no other trace: the page has no error, and the server gets no request.
//
// The log of a CI run is public, and a link gives access to a server. So the record has no
// text of the page: no label, no address and no typed character. It names an element by its tag,
// its place under its parent, and the parts of its ID and classes that are only small words.

// Runs in the page, before its own script.
const install = () => {
  const events = [];
  const at = () => Math.round(performance.now());
  const add = entry => {
    events.push(entry);
    if (events.length > 80) events.shift();
  };
  // Only short words in small letters. A token has capitals or digits, and an address has colons.
  const words = /^[a-z]{1,16}(-[a-z]{1,16})*$/;
  const fixed = text => (words.test(text) ? text : "other");
  const name = node => {
    if (!(node instanceof Element)) return "document";
    const id = node.id ? "#" + fixed(node.id) : "";
    const classes = [...node.classList].slice(0, 3).map(part => "." + fixed(part)).join("");
    const place = node.parentElement ? `:${[...node.parentElement.children].indexOf(node) + 1}` : "";
    return node.localName + id + classes + place;
  };
  for (const type of ["mousedown", "mouseup", "click", "focusin", "scroll", "keydown", "keyup"]) {
    document.addEventListener(type, event => {
      const key = event.key === undefined ? "" : " " + (event.key.length > 1 ? event.key : "character");
      const point = event.clientY === undefined ? "" : ` (${Math.round(event.clientX)}, ${Math.round(event.clientY)})`;
      add([at(), type + key + point, name(event.target)]);
    }, true);
  }
  for (const type of ["blur", "focus", "hashchange", "resize"]) {
    addEventListener(type, () => add([at(), "window " + type, ""]));
  }
  document.addEventListener("visibilitychange", () => add([at(), document.visibilityState, ""]));
  new MutationObserver(changes => {
    const last = events.at(-1);
    if (last && last[1] === "redraw") {
      last[2] += changes.length;
      last[3] = at();
    } else {
      add([at(), "redraw", changes.length]);
    }
  }).observe(document, { attributes: true, characterData: true, childList: true, subtree: true });
  window.mcTestRecord = async () => {
    const frame = await Promise.race([
      new Promise(done => requestAnimationFrame(() => done(true))),
      new Promise(done => setTimeout(() => done(false), 1000)),
    ]);
    return {
      now: at(), draws: frame, visible: document.visibilityState, focused: document.hasFocus(),
      active: name(document.activeElement), events,
    };
  };
};

// The report of one page. A page that is closed or does not answer has no events, and the text
// of its error can have an address, so the report does not show it.
async function report(page) {
  let timer;
  const late = new Promise((_, fail) => {
    timer = setTimeout(() => fail(new Error("late")), 5000);
  });
  try {
    const { events, ...state } = await Promise.race([page.evaluate(() => window.mcTestRecord()), late]);
    return [
      "The last events of the page: " + JSON.stringify(state),
      ...events.map(([time, what, target, end]) => `  ${time}${end ? "-" + end : ""} ms ${what} ${target}`),
    ].join("\n");
  } catch {
    return "No events of the page: it is closed or does not answer.";
  } finally {
    clearTimeout(timer);
  }
}

module.exports = { install, report };
