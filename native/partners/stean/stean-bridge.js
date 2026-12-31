/* Typed host bridge for the synthetic, local-only Paper Bay player. */
(() => {
  "use strict";
  const CHANNEL = "stean.paper-bay.bridge/1";
  const ALLOWED = new Set([
    "play_pause",
    "next_cue",
    "repeat_fixture",
    "stop_run",
    "open_receipts",
    "close_receipts",
    "seek_cue",
    "advance_to",
    "lock_seek",
  ]);
  const byId = (id) => document.getElementById(id);
  const emit = (type, payload) => {
    if (window.parent === window) return;
    window.parent.postMessage({ channel: CHANNEL, type, payload }, "*");
  };
  const clockSeconds = (value) => {
    const match = /^(\d{2}):(\d{2})\s*\//.exec(value || "");
    return match ? Number(match[1]) * 60 + Number(match[2]) : 0;
  };
  const safeText = (id) => (byId(id)?.textContent || "").trim().slice(0, 512);

  // A branch can return to R17. The serial still advances so a queued
  // edit from the first R17 cannot be applied to the restored scene.
  let viewSerial = 0;
  let priorView = "";
  function viewRevision() {
    const key = JSON.stringify([
      Math.floor(clockSeconds(safeText("timer")) / 5), safeText("shot"),
      safeText("active"), safeText("mode"), safeText("count"), Boolean(byId("panel")?.open),
    ]);
    if (key !== priorView) { priorView = key; viewSerial += 1; }
    return viewSerial;
  }

  function snapshot() {
    const panel = byId("panel");
    const details = panel?.open
      ? [...panel.querySelectorAll("#panelBody details")].map((node) => ({
          slip: (node.querySelector("summary b")?.textContent || "").trim().slice(0, 8),
          label: (node.querySelector("summary")?.textContent || "").trim().slice(0, 160),
          result: (node.querySelector("em")?.textContent || "").trim().slice(0, 40),
        }))
      : [];
    return {
      fixture: "PB-01",
      view_revision: viewRevision(),
      viewport: {
        width: innerWidth, height: innerHeight, top: Math.round(scrollY),
        documentHeight: document.documentElement.scrollHeight,
        focused: ["primary","next","repeat","evidence","dismiss","scrub","stopRun"].includes(document.activeElement?.id)
          ? document.activeElement.id : ""
      },
      source: "synthetic / offline",
      time_seconds: clockSeconds(safeText("timer")),
      chapter: safeText("chapter"),
      shot: safeText("shot"),
      title: safeText("title"),
      focus: safeText("focusTitle"),
      caption: safeText("caption"),
      mode: safeText("mode"),
      visible_fixture_text: safeText("active").slice(0, 240),
      receipt_count: safeText("count"),
      receipts: details,
      live_work: "ON HOLD",
      live_attempts: 0,
      delivery: "UNKNOWN",
      seek_locked: seekLocked,
    };
  }

  let seekLocked = false;
  function applySeekLock() {
    const scrub = byId("scrub");
    if (!scrub) return;
    scrub.setAttribute("aria-disabled", seekLocked ? "true" : "false");
    scrub.title = seekLocked ? "Cue seeking is locked while this scored run is active." : "";
    scrub.classList.toggle("seek-locked", seekLocked);
    scrub.style.opacity = seekLocked ? "0.55" : "";
    scrub.style.cursor = seekLocked ? "not-allowed" : "";
    if (seekLocked) scrub.tabIndex = -1;
    else scrub.removeAttribute("tabindex");
  }
  const scrubControl = byId("scrub");
  if (scrubControl) {
    for (const type of ["pointerdown", "mousedown", "touchstart", "click", "keydown", "keyup", "input", "change"]) {
      scrubControl.addEventListener(type, (event) => {
        if (!seekLocked) return;
        event.preventDefault();
        event.stopImmediatePropagation();
      }, true);
    }
  }

  let lastState = "";
  let emitQueued = false;
  function queueState() {
    if (emitQueued) return;
    emitQueued = true;
    queueMicrotask(() => {
      emitQueued = false;
      const state = snapshot();
      const serialized = JSON.stringify(state);
      if (serialized === lastState) return;
      lastState = serialized;
      emit("paper_bay.state", state);
      if (state.receipts.length) {
        emit("paper_bay.receipts", {
          fixture: state.fixture,
          source: state.source,
          records: state.receipts,
          live_attempts: 0,
        });
      }
    });
  }

  // The original scrubber is read-only inspection. A directed rehearsal
  // uses the real Run and Next buttons, including the player's skip gates.
  // Never edit elapsed time, receipts, or scene state from this adapter.
  function advanceTo(seconds) {
    if (seekLocked || !Number.isInteger(seconds) ||
        ![0, 115, 150, 165, 285, 315, 440, 450].includes(seconds)) {
      return { accepted: false, reason: "unavailable_directed_cue" };
    }
    const mode = () => safeText("mode");
    const at = () => clockSeconds(safeText("timer"));
    const primary = byId("primary"), next = byId("next");
    if (!primary || !next || byId("panel")?.open) return { accepted: false, reason: "close_panel_first" };
    if (["Inspect only", "Fixture replay"].includes(mode())) primary.click();
    if (["Stopped", "Complete"].includes(mode())) return { accepted: false, reason: "new_run_required" };
    if (["Ready", "Step mode"].includes(mode())) primary.click();
    if (mode() === "Playing") primary.click();
    if (mode() !== "Paused" || at() > seconds) return { accepted: false, reason: "forward_only" };
    let steps = 0;
    while (at() < seconds && steps < 96 && !next.disabled) {
      const before = at();
      next.click();
      steps++;
      if (at() <= before || mode() !== "Paused") break;
    }
    const reached = at() === seconds && mode() === "Paused";
    queueState();
    return reached ? { accepted: true, steps } : { accepted: false, reason: "cue_unreachable" };
  }

  function dispatch(action, args) {
    const controls = {
      play_pause: () => byId("primary")?.click(),
      next_cue: () => byId("next")?.click(),
      repeat_fixture: () => byId("repeat")?.click(),
      stop_run: () => byId("stopRun")?.click(),
      open_receipts: () => byId("evidence")?.click(),
      close_receipts: () => byId("dismiss")?.click(),
      seek_cue: () => {
        const seconds = args?.time_seconds;
        if (!Number.isInteger(seconds) || seconds < 0 || seconds > 475 || seconds % 5 !== 0) return false;
        const scrub = byId("scrub");
        if (!scrub || scrub.disabled) return false;
        scrub.value = String(seconds);
        scrub.dispatchEvent(new Event("input", { bubbles: true }));
      },
    };
    if (!ALLOWED.has(action)) return { accepted: false, reason: "unsupported_action" };
    if (action === "advance_to") return advanceTo(args?.time_seconds);
    if (action === "lock_seek") {
      if (typeof args?.locked !== "boolean") return { accepted: false, reason: "invalid_lock" };
      seekLocked = args.locked;
      applySeekLock();
      queueState();
      return { accepted: true, locked: seekLocked };
    }
    if (action === "seek_cue") {
      const seconds = args?.time_seconds;
      const scrub = byId("scrub");
      if (seekLocked) return { accepted: false, reason: "seek_locked" };
      if (!Number.isInteger(seconds) || seconds < 0 || seconds > 475 || seconds % 5 !== 0 || !scrub || scrub.disabled) {
        return { accepted: false, reason: "invalid_or_unavailable_cue" };
      }
      scrub.value = String(seconds);
      scrub.dispatchEvent(new Event("input", { bubbles: true }));
    } else {
      const control = {
        play_pause: "primary",
        next_cue: "next",
        repeat_fixture: "repeat",
        stop_run: "stopRun",
        open_receipts: "evidence",
        close_receipts: "dismiss",
      }[action];
      if (!byId(control) || byId(control).disabled) return { accepted: false, reason: "control_unavailable" };
      controls[action]();
    }
    queueState();
    return { accepted: true };
  }

  window.addEventListener("message", (event) => {
    if (event.source !== window.parent) return;
    const message = event.data;
    if (!message || message.channel !== CHANNEL || message.type !== "action") return;
    const requestId = typeof message.request_id === "string" ? message.request_id.slice(0, 64) : "";
    const current = viewRevision();
    const stale = message.expected_revision !== undefined &&
      (!Number.isSafeInteger(message.expected_revision) || message.expected_revision !== current);
    const result = stale ? {accepted: false, reason: "stale_revision"} :
      dispatch(message.action, message.args || {});
    if (stale) queueState();
    emit("paper_bay.action_result", {
      request_id: requestId,
      view_revision: viewRevision(),
      action: ALLOWED.has(message.action) ? message.action : "unsupported",
      ...result,
    });
  });

  // Reading or focusing is observable without invalidating the content revision.
  for (const type of ["scroll", "resize", "focusin", "focusout"]) {
    window.addEventListener(type, queueState, { passive: true });
  }
  const observer = new MutationObserver(queueState);
  for (const id of ["chapter", "title", "mode", "shot", "active", "focusTitle", "rows", "caption", "count", "panel"]) {
    const element = byId(id);
    if (element) observer.observe(element, { subtree: true, childList: true, characterData: true, attributes: id === "panel" });
  }
  queueState();
})();
