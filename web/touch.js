(() => {
  const canvas = document.querySelector("canvas");
  const pad = document.querySelector("#pad");
  const stick = document.querySelector("#stick");
  const held = new Map();
  let menu = true;

  // Send the same physical keys as a keyboard to Godot's canvas listener.
  function key(code, down) {
    const key = code === "Space" ? " " : code.startsWith("Key") ? code.slice(3).toLowerCase() : code;
    canvas.dispatchEvent(new KeyboardEvent(down ? "keydown" : "keyup",
      {key, code, bubbles: true, cancelable: true}));
  }

  function change(id, codes) {
    const previous = held.get(id) || [];
    for (const code of previous) if (!codes.includes(code)) key(code, false);
    for (const code of codes) if (!previous.includes(code)) key(code, true);
    held.set(id, codes);
  }

  function move(event) {
    const rect = stick.getBoundingClientRect();
    const x = (event.clientX - rect.left) / rect.width - .5;
    const y = (event.clientY - rect.top) / rect.height - .5;
    const distance = Math.hypot(x, y);
    const scale = 27 / Math.max(.27, distance);
    stick.firstElementChild.style.transform = `translate(${x * scale * 2}%, ${y * scale * 2}%)`;
    const codes = [];
    if (distance > .1) {
      if (menu) {
        codes.push(Math.abs(x) > Math.abs(y) ? (x > 0 ? "ArrowRight" : "ArrowLeft")
          : (y > 0 ? "ArrowDown" : "ArrowUp"));
      } else {
        if (Math.abs(x) > distance * .38) codes.push(x > 0 ? "KeyD" : "KeyA");
        if (Math.abs(y) > distance * .38) codes.push(y > 0 ? "KeyS" : "KeyW");
      }
    }
    change(event.pointerId, codes);
  }

  function release(id) {
    if (!held.has(id)) return;
    change(id, []);
    held.delete(id);
    const target = pad.querySelector(`[data-pointer="${id}"]`);
    if (target === stick) stick.firstElementChild.style.transform = "";
    if (target) delete target.dataset.pointer;
  }
  function reset() {
    for (const id of held.keys()) release(id);
  }
  pad.oncontextmenu = event => event.preventDefault();
  pad.onpointerdown = event => {
    const target = event.target.closest("#stick, button");
    if (!target || target.dataset.pointer) return;
    event.preventDefault();
    canvas.focus({preventScroll: true});
    target.setPointerCapture(event.pointerId);
    target.dataset.pointer = event.pointerId;
    if (target === stick) move(event);
    else change(event.pointerId, [target.dataset.key]);
  };
  stick.onpointermove = event => {
    if (stick.hasPointerCapture(event.pointerId)) move(event);
  };
  pad.onlostpointercapture = pad.onpointerup = pad.onpointercancel = event => release(event.pointerId);
  window.addEventListener("blur", reset);
  document.addEventListener("visibilitychange", reset);
  document.addEventListener("fullscreenchange", reset);
  Object.defineProperty(window, "SMASH_MENU", {set(visible) {
    menu = visible;
    pad.classList.toggle("playing", !menu);
    queueMicrotask(reset);
  }});
})();
