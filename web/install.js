(() => {
  const install = document.querySelector("#install");
  const offer = document.querySelector("#offer");
  const canvas = document.querySelector("canvas");
  const ios = /iPhone|iPad|iPod/.test(navigator.userAgent) ||
    (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);
  const standalone = matchMedia("(display-mode: standalone)");
  let promptEvent;
  let installed = navigator.standalone || standalone.matches;
  let finished = false;
  let returning = false;
  let snoozed = false;

  function save(key, value) {
    try { localStorage.setItem("smash." + key, value); } catch {}
  }
  try {
    returning = !!localStorage.getItem("smash.played");
    snoozed = Number(localStorage.getItem("smash.later")) > Date.now();
    installed ||= !!localStorage.getItem("smash.installed");
  } catch {}

  function render() {
    const available = !installed && (ios || promptEvent);
    install.hidden = !available || !(returning || finished);
    install.classList.toggle("highlight", returning && !snoozed);
    offer.hidden = !available || !finished || snoozed;
  }
  function later() {
    snoozed = true;
    save("later", Date.now() + 7 * 86400000);
    render();
    if (document.querySelector("#cover").hidden) canvas.focus({preventScroll: true});
  }
  function markInstalled() {
    installed = true;
    save("installed", 1);
    render();
  }
  async function requestInstall() {
    if (promptEvent) {
      const event = promptEvent;
      promptEvent = null;
      later();
      try {
        await event.prompt();
        if ((await event.userChoice).outcome === "accepted") markInstalled();
      } catch { render(); }
    } else if (ios) {
      offer.querySelector("strong").textContent = "Add to Home Screen";
      offer.querySelector("span").textContent = "In Safari, tap Share ↑ then Add to Home Screen, then Add.";
      document.querySelector("#accept").hidden = true;
      document.querySelector("#later").textContent = "Got it";
      offer.hidden = false;
    }
  }
  window.addEventListener("beforeinstallprompt", event => {
    event.preventDefault();
    promptEvent = event;
    installed = standalone.matches;
    render();
  });
  window.addEventListener("appinstalled", markInstalled);
  if (installed && (standalone.matches || navigator.standalone)) markInstalled();
  canvas.addEventListener("keydown", () => {
    if (!offer.hidden) later();
  });
  install.onclick = requestInstall;
  document.querySelector("#accept").onclick = requestInstall;
  document.querySelector("#later").onclick = later;
  Object.defineProperty(window, "SMASH_FINISHED", {set() {
    if (finished) return;
    finished = true;
    render();
  }});
  window.addEventListener("court-ready", () => {
    save("played", 1);
    if ("serviceWorker" in navigator) {
      navigator.serviceWorker.register("/sw.js").catch(error => console.warn("Offline cache unavailable", error));
    }
  });
  render();
})();
