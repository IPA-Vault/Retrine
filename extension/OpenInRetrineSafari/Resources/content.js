(() => {
  const host = document.createElement("div");
  const shadow = host.attachShadow({ mode: "closed" });
  const style = document.createElement("style");
  style.textContent = `
    :host {
      all: initial !important;
      display: inline-flex !important;
      position: fixed !important;
      right: calc(env(safe-area-inset-right) + 8px) !important;
      bottom: calc(env(safe-area-inset-bottom) + 8px) !important;
      z-index: 2147483647 !important;
      border-radius: 20px !important;
      background: #173c31 !important;
    }
    button {
      appearance: none; border: 0; border-radius: 20px; background: transparent;
      color: white; font: 600 14px system-ui; min-height: 36px; padding: 0 10px; cursor: pointer;
    }
    button:focus-visible { outline: 2px solid white; outline-offset: -3px; }
  `;
  const button = document.createElement("button");
  button.type = "button";
  button.textContent = browser.i18n.getMessage("open");
  button.addEventListener("click", event => {
    const destination = retrineDestination(location.href);
    if (event.isTrusted && destination) location.assign(destination);
  });

  let dismissed = null;
  const close = document.createElement("button");
  close.type = "button";
  close.textContent = "×";
  close.setAttribute("aria-label", browser.i18n.getMessage("dismiss"));
  close.addEventListener("click", () => {
    dismissed = retrineDestination(location.href);
    host.remove();
  });
  shadow.append(style, button, close);

  function update() {
    const current = retrineDestination(location.href);
    if (current && dismissed !== current) dismissed = null;
    if (!current || dismissed) host.remove();
    else if (!host.isConnected) document.body?.append(host);
  }
  document.addEventListener("DOMContentLoaded", update, { once: true });
  window.addEventListener("pageshow", update);
  window.addEventListener("popstate", update);
  if (window.navigation) window.navigation.addEventListener("currententrychange", update);
  // Older Safari has no event for same-document pushState/replaceState.
  else setInterval(update, 250);
  update();
})();
