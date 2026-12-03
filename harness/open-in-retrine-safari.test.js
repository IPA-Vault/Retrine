const test = require("node:test");
const assert = require("node:assert/strict");
const map = require("../extension/OpenInRetrineSafari/Resources/mapping.js");
const fs = require("node:fs");
const vm = require("node:vm");

const id = "0123456789abcdefghijKL";
const origin = "https://open.spotify.com";

test("dismissal survives navigation until a different supported item appears", () => {
  const document = new EventTarget();
  const window = new EventTarget();
  window.navigation = new EventTarget();
  const labels = new Map();
  const visible = new Set();
  let root;
  document.createElement = () => Object.assign(new EventTarget(), {
    attachShadow() { return { append() {} }; },
    setAttribute(key, value) { if (key === "aria-label") labels.set(value, this); },
    remove() { visible.delete(this); },
  });
  const location = { href: `${origin}/track/${id}` };
  vm.runInNewContext(fs.readFileSync(require.resolve("../extension/OpenInRetrineSafari/Resources/content.js"), "utf8"),
    { document, window, location, retrineDestination: map, browser: { i18n: { getMessage: key => key } } });

  document.body = { append(host) { root = host; visible.add(host); } };
  document.dispatchEvent(new Event("DOMContentLoaded"));
  assert.equal(visible.size, 1);
  labels.get("dismiss").dispatchEvent(new Event("click"));
  assert.equal(visible.size, 0);
  function navigate(path, eventTarget, eventType) {
    location.href = origin + path;
    eventTarget.dispatchEvent(new Event(eventType));
  }
  navigate("/search", window.navigation, "currententrychange");
  navigate(`/intl-ko/track/${id}?si=x`, window, "popstate");
  assert.equal(visible.size, 0);
  navigate(`/album/${id}`, window.navigation, "currententrychange");
  assert.equal(visible.has(root), true);
});

test("hands off just the current item", () => {
  for (const type of ["track", "album", "artist", "playlist", "show", "episode"]) {
    for (const prefix of ["", "intl-fr/", "intl-pt-BR/"]) {
      assert.equal(map(`${origin}/${prefix}${type}/${id}?si=x#section`),
        `retrine://open.spotify.com/${type}/${id}`);
    }
  }
  assert.equal(map(`${origin}:443/album/${id}`), `retrine://open.spotify.com/album/${id}`);
});

test("rejects other origins, credentials and unsupported paths", () => {
  for (const base of ["http://open.spotify.com", "https://spotify.link", "https://example.com",
    "https://open.spotify.com.example.org", "https://user:pass@open.spotify.com",
    "https://@open.spotify.com", `${origin}:444`]) {
    assert.equal(map(`${base}/track/${id}`), null, base);
  }
  for (const path of [`track/${id.slice(1)}`, `track/${id}0`, `track/-${id.slice(1)}`,
    `track/${id}/`, `track/${id}/more`, `user/${id}`, `socialsession/${id}`, `embed/track/${id}`,
    `intl-por/track/${id}`, `intl-pt-1A/track/${id}`, `intl-pt-BR-x/track/${id}`]) {
    assert.equal(map(`${origin}/${path}`), null, path);
  }
});
