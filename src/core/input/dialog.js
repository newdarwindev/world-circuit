/* Keep native modal dialogs keyboard-contained inside sandboxed game frames. */
(() => {
  'use strict';

  if (!window.HTMLDialogElement || window.__wcDialogFocusWrap) return;
  Object.defineProperty(window, '__wcDialogFocusWrap', { value: true });

  const dialogProto = window.HTMLDialogElement.prototype;
  if (window.WCGame?.replay) {
    // The host owns focus in a noninteractive replay, including during popups.
    document.documentElement.setAttribute('data-wc-film', '');
    dialogProto.showModal = function () { this.setAttribute('open', ''); };
    return;
  }
  const nativeShowModal = dialogProto.showModal;
  const focusableSelector = [
    'a[href]', 'area[href]', 'button', 'input:not([type="hidden"])',
    'select', 'textarea', 'iframe', 'object', 'embed', '[tabindex]',
    '[contenteditable="true"]'
  ].join(',');

  function activeModal() {
    return [...document.querySelectorAll('dialog')].reverse().find(dialog => {
      if(dialog.open&&dialog.hasAttribute('data-wc-entry'))return true;
      try { return dialog.matches(':modal'); } catch (_) { return dialog.open; }
    }) || null;
  }

  function canFocus(element) {
    if (element.tabIndex < 0 || element.matches(':disabled')) return false;
    if (element.closest('[hidden], [inert], [aria-hidden="true"]')) return false;
    for (let node = element; node && node.nodeType === 1; node = node.parentElement) {
      const style = getComputedStyle(node);
      if (style.display === 'none' || style.visibility === 'hidden' || style.visibility === 'collapse') return false;
    }
    return element.getClientRects().length > 0;
  }

  function tabStops(dialog) {
    const nodes = [...dialog.querySelectorAll(focusableSelector)].filter(canFocus);
    const radios = new Map();
    for (let i = nodes.length - 1; i >= 0; i--) {
      const node = nodes[i];
      if (node instanceof HTMLInputElement && node.type === 'radio' && node.name) {
        const key = `${node.form?.id || ''}\u0000${node.name}`;
        const group = radios.get(key) || [];
        group.push(node);
        radios.set(key, group);
      }
    }
    const skip = new Set();
    for (const group of radios.values()) {
      const chosen = group.find(node => node.checked) || group[group.length - 1];
      for (const node of group) if (node !== chosen) skip.add(node);
    }
    const ordered = nodes.filter(node => !skip.has(node));
    const positives = ordered.filter(node => node.tabIndex > 0)
      .sort((a, b) => a.tabIndex - b.tabIndex);
    return positives.concat(ordered.filter(node => node.tabIndex === 0));
  }

  function fallbackFor(opener) {
    if (!opener) return null;
    if (opener.id) return { id: opener.id };
    const root = opener.parentElement?.closest('[id]');
    if (!root) return null;
    const mode = opener.getAttribute('data-mode');
    if (mode !== null) return { rootId: root.id, mode };
    const path = [];
    for (let node = opener; node && node !== root; node = node.parentElement) {
      if (!node.parentElement) return null;
      path.unshift([...node.parentElement.children].indexOf(node));
    }
    return { rootId: root.id, path };
  }

  function restorationTarget(opener, fallback) {
    if (opener && opener.isConnected && canFocus(opener)) return opener;
    if (!fallback) return null;
    if (fallback.id) {
      const node = document.getElementById(fallback.id);
      return node && canFocus(node) ? node : null;
    }
    const root = document.getElementById(fallback.rootId);
    if (!root) return null;
    let node = root;
    if (fallback.mode !== undefined) {
      node = root.querySelector(`[data-mode="${CSS.escape(fallback.mode)}"]`);
    } else {
      for (const index of fallback.path || []) node = node?.children[index];
    }
    return node && canFocus(node) ? node : null;
  }

  document.addEventListener('keydown', event => {
    if (event.key !== 'Tab' || event.altKey || event.ctrlKey || event.metaKey || event.defaultPrevented) return;
    const dialog = activeModal();
    if (!dialog) return;
    const stops = tabStops(dialog);
    const current = document.activeElement;
    const index = stops.indexOf(current);
    const wrapBack = event.shiftKey && index <= 0;
    const wrapForward = !event.shiftKey && (index < 0 || index === stops.length - 1);
    if (!wrapBack && !wrapForward) return;

    event.preventDefault();
    const target = wrapBack ? stops[stops.length - 1] : stops[0];
    if (target) target.focus({ preventScroll: true });
    else {
      if (!dialog.hasAttribute('tabindex')) dialog.setAttribute('tabindex', '-1');
      dialog.focus({ preventScroll: true });
    }
  }, true);

  dialogProto.showModal = function (...args) {
    const opener = document.activeElement;
    const fallback = fallbackFor(opener);
    const result = nativeShowModal.apply(this, args);
    // A game that navigates to a different control on submit restores its own
    // opener synchronously on cancel. A delayed close here would steal focus.
    if (this.hasAttribute('data-wc-managed-focus')) return result;
    this.addEventListener('close', () => {
      queueMicrotask(() => {
        const target = restorationTarget(opener, fallback);
        if (target) target.focus({ preventScroll: true });
      });
    }, { once: true });
    return result;
  };
})();
