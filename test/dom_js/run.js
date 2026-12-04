// Bootstrap jsdom globals, then load the js_of_ocaml test bundle.
// Usage: node run.js <path-to-test_dom_js.bc.js>
// Exits 0 with a SKIP notice when jsdom is not installed
// (`npm install` in this directory); never fails the suite for it.

const path = require("path");

let JSDOM;
try {
  ({ JSDOM } = require("jsdom"));
} catch (_) {
  console.log("SKIP: jsdom not installed — run `npm install` in test/dom_js");
  process.exit(0);
}

const dom = new JSDOM("<!doctype html><html><body></body></html>", {
  url: "http://localhost/",
});
const { window } = dom;

globalThis.window = window;
globalThis.document = window.document;

// Expose the DOM constructors js_of_ocaml bindings may reference.
for (const key of [
  "Node", "Element", "HTMLElement", "HTMLInputElement",
  "HTMLTextAreaElement", "Event", "CustomEvent", "MouseEvent",
  "KeyboardEvent", "DocumentFragment", "DOMParser", "XMLSerializer",
  "MutationObserver", "NodeFilter", "NodeList", "HTMLCollection",
  "DOMTokenList", "getComputedStyle", "requestAnimationFrame",
  "cancelAnimationFrame", "FileReader", "Blob", "FormData",
  "Location", "History", "Navigator", "Screen",
]) {
  if (window[key] !== undefined) globalThis[key] = window[key];
}

// Test helper: dispatch a bubbling Event of type `ty` at `el`.
// (js_of_ocaml's typed surface exposes event types but no constructor,
// and class constructors can't be invoked via Js.Unsafe.call.)
globalThis.__ax_fire = (el, ty) => {
  el.dispatchEvent(new window.Event(ty, { bubbles: true }));
};

try {
  require(path.resolve(process.argv[2]));
} catch (e) {
  console.error(e && e.stack ? e.stack : e);
  process.exit(1);
}
