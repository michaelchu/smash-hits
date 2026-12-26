// Check that web/touch.js recovers when the browser loses a lifted thumb.
// Run with: node tools/web/test_touch.js
const assert = require("node:assert");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

// A real dataset turns every value into a string.
const strings = () => new Proxy({}, {
  set: (values, key, value) => { values[key] = String(value); return true; },
});

function load() {
  const timers = [];
  const listeners = {};
  const nodes = {};
  const element = name => {
    const node = {
      name, dataset: strings(), hidden: true, offsetWidth: 100, textContent: "",
      style: {setProperty() {}, removeProperty() {}},
      classList: {add() {}, remove() {}, toggle() {}},
      setAttribute() {}, focus() {}, setPointerCapture() {}, dispatchEvent() {},
      contains: () => false,
      getBoundingClientRect: () => ({left: 0, top: 0, width: 100, height: 100}),
      querySelector: () => element("child"),
      closest: () => ["#stick", "#hit"].includes(name) ? node : null,
    };
    return node;
  };
  const find = name => nodes[name] ??= element(name);
  find("#stick").firstElementChild = element("knob");
  find("#hit").dataset.key = "Space";
  find("#pad").querySelector = selector => ["#stick", "#hit"].map(find)
    .find(node => String(node.dataset.pointer) === selector.match(/"(.+)"/)[1]);
  const window = {addEventListener() {}};
  vm.runInNewContext(fs.readFileSync(path.join(__dirname, "../../web/touch.js"), "utf8"), {
    window, setTimeout: run => timers.push(run), clearTimeout() {}, queueMicrotask() {},
    matchMedia: () => ({addEventListener() {}}), KeyboardEvent: class {},
    document: {
      querySelector: find,
      addEventListener: (type, run) => (listeners[type] ??= []).push(run),
    },
  });
  const pad = find("#pad");
  const at = (target, pointerId, x, isPrimary) =>
    ({target, pointerId, clientX: x, clientY: 50, isPrimary, preventDefault() {}});
  return {
    window, stick: find("#stick"), hit: find("#hit"),
    down: (target, id, x, primary = true) => pad.onpointerdown(at(target, id, x, primary)),
    drag: (id, x) => find("#stick").onpointermove(at(find("#stick"), id, x, true)),
    touches: (type, ...targets) => {
      timers.length = 0;
      listeners[type].forEach(run => run({type, touches: targets.map(target => ({target}))}));
      return () => timers.splice(0).forEach(run => run());
    },
    up: (target, id, x) => pad.onpointerup({...at(target, id, x, true), type: "pointerup"}),
  };
}

let page = load();
page.down(page.stick, 1, 100);
assert.equal(page.window.SMASH_MOVE.x, 1);
page.down(page.stick, 2, 50);
page.drag(2, 0);
assert.equal(page.window.SMASH_MOVE.x, -1, "A new thumb takes over a stuck stick");
page.drag(1, 100);
assert.equal(page.window.SMASH_MOVE.x, -1, "The old thumb no longer steers");

page = load();
page.down(page.stick, 1, 100);
page.down(page.hit, 2, 50, false);
page.touches("touchend", page.stick)();
assert.equal(page.window.SMASH_MOVE.x, 1, "Releasing Hit keeps a held stick");
assert.equal(page.hit.dataset.pointer, undefined, "A lost Hit release is recovered");
page.touches("touchend")();
assert.equal(page.window.SMASH_MOVE, null, "A lost stick release stops the player");

page = load();
page.down(page.hit, 1, 50);
page.down(page.hit, 2, 50, false);
assert.equal(page.hit.dataset.pointer, "1", "A second finger does not cancel a charge");
assert.equal(page.window.SMASH_HIT.cancelled, false);
const settle = page.touches("touchend");
page.up(page.hit, 1, 50);
settle();
assert.equal(page.window.SMASH_HIT.cancelled, false, "A touchend before pointerup keeps the shot");
console.log("Touch controls recover from lost releases");
