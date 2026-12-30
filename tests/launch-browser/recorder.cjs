// The last events that a page got, for the report of a test that failed. A press that has no
// effect leaves no other trace: the page has no error, and the server gets no request.
//
// The record has no address, no typed character and no secret, because the log of a CI run is
// public and a link gives access to a server.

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
    const label = node.getAttribute("aria-label") || (node.closest("button, a") ? node.textContent : "") || "";
    return node.tagName.toLowerCase() + (node.id ? "#" + node.id : "") + (label ? ` "${label.trim().slice(0, 30)}"` : "");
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

// The report of one page. A page that is closed or does not answer gives the reason.
async function report(page, hideSecrets) {
  let timer;
  const late = new Promise((_, fail) => {
    timer = setTimeout(() => fail(new Error("the page does not answer")), 5000);
  });
  try {
    const record = await Promise.race([page.evaluate(() => window.mcTestRecord()), late]);
    const { events, ...state } = record;
    return hideSecrets([
      "The last events of the page: " + JSON.stringify(state),
      ...events.map(([time, what, target, end]) => `  ${time}${end ? "-" + end : ""} ms ${what} ${target}`),
    ].join("\n"));
  } catch (error) {
    return hideSecrets("No events of the page: " + String(error.message).split("\n")[0]);
  } finally {
    clearTimeout(timer);
  }
}

module.exports = { install, report };
