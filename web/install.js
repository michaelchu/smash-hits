(() => {
  const install = document.querySelector("#install");
  const offer = document.querySelector("#offer");
  const canvas = document.querySelector("canvas");
  const ios = /iPhone|iPad|iPod/.test(navigator.userAgent) ||
    (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);
  const standalone = matchMedia("(display-mode: standalone)");
  const mobile = matchMedia("(pointer: coarse)");
  let promptEvent;
  let installed = navigator.standalone || standalone.matches;
  let menuReady = false;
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
    const available = !installed && (mobile.matches || ios || promptEvent);
    install.hidden = !available || !(mobile.matches || returning || finished);
    install.textContent = ios ? "Add to Home Screen" : "Install game";
    install.classList.toggle("highlight", (mobile.matches || returning) && !snoozed);
    const onMobile = mobile.matches || ios;
    offer.hidden = !available || snoozed || !(onMobile ? menuReady : finished);
    if (!offer.hidden && onMobile && !document.querySelector("#accept").hidden) {
      offer.querySelector("span").textContent = "One tap to play full screen.";
      document.querySelector("#accept").textContent = "Add to Home Screen";
    }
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
    } else if (ios || mobile.matches) {
      offer.querySelector("strong").textContent = "Add to Home Screen";
      offer.querySelector("span").textContent = ios
        ? "In Safari, tap Share ↑, choose Add to Home Screen, then tap Add."
        : "In Chrome, open the ⋮ menu, choose Add to Home screen, then Install.";
      document.querySelector("#accept").hidden = true;
      document.querySelector("#later").textContent = "Got it";
      offer.hidden = false;
    }
  }
  mobile.addEventListener("change", render);
  window.addEventListener("beforeinstallprompt", event => {
    event.preventDefault();
    promptEvent = event;
    installed = navigator.standalone || standalone.matches;
    render();
  });
  window.addEventListener("appinstalled", markInstalled);
  if (installed && (standalone.matches || navigator.standalone)) markInstalled();
  function dismissOffer() {
    if (!offer.hidden) later();
  }
  canvas.addEventListener("keydown", dismissOffer);
  canvas.addEventListener("pointerdown", dismissOffer);
  install.onclick = requestInstall;
  document.querySelector("#accept").onclick = requestInstall;
  document.querySelector("#later").onclick = later;
  Object.defineProperty(window, "SMASH_FINISHED", {set() {
    if (finished) return;
    finished = true;
    render();
  }});
  window.addEventListener("court-ready", () => {
    menuReady = !document.documentElement.classList.contains("invited");
    save("played", 1);
    render();
    if ("serviceWorker" in navigator) {
      navigator.serviceWorker.register("/sw.js").catch(error => console.warn("Offline cache unavailable", error));
    }
  });
  render();
})();
