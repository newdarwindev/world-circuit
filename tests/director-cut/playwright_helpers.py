"""Portable visible-control helpers for standalone or hub-hosted G08 frames."""
import re
import time


def text(scope, selector):
    return (scope.locator(selector).text_content() or "").strip()


def wait_for_text(scope, selector, expected, timeout=8.0):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        value = text(scope, selector)
        if expected(value):
            return value
        time.sleep(0.035)
    raise AssertionError(f"timed out waiting for {selector}; saw {text(scope, selector)!r}")


def wait_hint(scope, fragment, timeout=8.0):
    return wait_for_text(scope, "#hint", lambda value: fragment in value, timeout)


def click_action(scope, action):
    button = scope.locator("#pads").get_by_role("button", name=re.compile(rf"\b{re.escape(action)}$"))
    button.click()


def wait_for_center(scope, timeout=5.0):
    wait_for_text(scope, "#hint", lambda value: bool(value), timeout)
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        style = scope.locator("#needle").get_attribute("style") or ""
        match = re.search(r"left:\s*calc\(([0-9.]+)%", style)
        if match and 46.0 <= float(match.group(1)) <= 54.0:
            return float(match.group(1))
        time.sleep(0.012)
    raise AssertionError(f"needle never entered center window: {scope.locator('#needle').get_attribute('style')!r}")


def wait_beat_center(scope, timeout=2.0):
    def inside_visible_window(value):
        match = re.search(r"Beat window · tick (\d+)", value)
        return bool(match and 17 <= int(match.group(1)) <= 23)
    return wait_for_text(scope, "#notes", inside_visible_window, timeout)


def wait_replay_frame(scope, number, timeout=4.0):
    fragment = f"Replay {number} /"
    return wait_hint(scope, fragment, timeout)

