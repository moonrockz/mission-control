// The last events that a page got, for the report of a test that failed. A press that has no
// effect leaves no other trace: the page has no error, and the server gets no request.
//
// The log of a CI run is public, and a link gives access to a server. So the record has no
// text of the page: no label, no address, no typed character, and no ID, because the page makes
// some IDs from typed words. It names an element by its tag, by the classes of the style sheet of
// the page (`mc-...`), and by its place under its parents.

// Runs in the page, before its own script.
const install = () => {
  const events = [];
  const at = () => Math.round(performance.now());
  const add = entry => {
    events.push(entry);
    if (events.length > 80) events.shift();
  };
  const name = node => {
    if (!(node instanceof Element)) return "document";
    const parts = [];
    for (let at = node; at && at !== document.documentElement && parts.length < 4; at = at.parentElement) {
      const tag = /^[a-z][a-z0-9]{0,11}$/.test(at.localName) ? at.localName : "other";
      const classes = (at.getAttribute("class") || "").split(/\s+/).filter(part => /^mc(-[a-z]{1,16}){1,5}$/.test(part));
      const place = at.parentElement ? ":" + (Array.prototype.indexOf.call(at.parentElement.children, at) + 1) : "";
      parts.unshift(tag + classes.slice(0, 2).map(part => "." + part).join("") + place);
    }
    return parts.join(" > ");
  };
  const keyName = key => (/^[A-Z][A-Za-z0-9]{1,20}$/.test(key) ? key : "character");
  for (const type of ["mousedown", "mouseup", "click", "focusin", "scroll", "keydown", "keyup"]) {
    document.addEventListener(type, event => {
      // An error here would be an error of the page, and a test would fail because of the record.
      try {
        const key = event.key === undefined ? "" : " " + keyName(event.key);
        const point = event.clientY === undefined ? "" : ` (${Math.round(event.clientX)}, ${Math.round(event.clientY)})`;
        add([at(), type + key + point, name(event.target)]);
      } catch {
        add([at(), type, "unknown"]);
      }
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

const noEvents = "No events of the page: it is closed, has no record, or does not answer.";

// The report of one page. The text of an error can have an address, so the report does not show it.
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
    return noEvents;
  } finally {
    clearTimeout(timer);
  }
}

module.exports = { install, noEvents, report };
