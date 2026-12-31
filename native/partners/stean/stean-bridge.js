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
    "seek_cue",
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

  function snapshot() {
    const panel = byId("panel");
    const details = panel?.open
      ? [...panel.querySelectorAll("#panelBody details")].map((node) => ({
          label: (node.querySelector("summary")?.textContent || "").trim().slice(0, 160),
          result: (node.querySelector("em")?.textContent || "").trim().slice(0, 40),
        }))
      : [];
    return {
      fixture: "PB-01",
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
    };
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

  function dispatch(action, args) {
    const controls = {
      play_pause: () => byId("primary")?.click(),
      next_cue: () => byId("next")?.click(),
      repeat_fixture: () => byId("repeat")?.click(),
      stop_run: () => byId("stopRun")?.click(),
      open_receipts: () => byId("evidence")?.click(),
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
    if (action === "seek_cue" && dispatch.seek_cue(args) === false) {
      return { accepted: false, reason: "invalid_or_unavailable_cue" };
    }
    if (action !== "seek_cue") {
      const control = {
        play_pause: "primary",
        next_cue: "next",
        repeat_fixture: "repeat",
        stop_run: "stopRun",
        open_receipts: "evidence",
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
    const result = dispatch(message.action, message.args || {});
    emit("paper_bay.action_result", {
      request_id: requestId,
      action: ALLOWED.has(message.action) ? message.action : "unsupported",
      ...result,
    });
  });

  const observer = new MutationObserver(queueState);
  for (const id of ["chapter", "title", "mode", "shot", "active", "focusTitle", "rows", "caption", "count", "panel"]) {
    const element = byId(id);
    if (element) observer.observe(element, { subtree: true, childList: true, characterData: true, attributes: id === "panel" });
  }
  queueState();
})();
