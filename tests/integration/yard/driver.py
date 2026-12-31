#!/usr/bin/env python3
"""Integrated Portal Arcade yard recipes and Canopy socket qualification."""
from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

from playwright.sync_api import expect

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tests" / "hub"))
import common

TOYS = (
    ("Frogfall", 0, "spring"),
    ("Quiet Circuit", 2, "turn"),
    ("Twin Comets", 3, "sponge"),
    ("Last Light", 1, "blink"),  # leave the last earned recipe on Canopy
)
CELLS = (6, 18, 33)


def install_and_build(page, frame, name):
    frame.get_by_role("button", name=name).click()
    expect(frame.locator("#name")).to_have_text(name)
    frame.get_by_role("button", name="Call a vote →").click()
    frame.get_by_role("button", name="A · Admit").click()
    frame.get_by_role("button", name="Count now").click()
    expect(frame.locator("#headline")).to_contain_text("Cabinet installed")
    frame.get_by_role("button", name="Build 6×6 yard").click()
    expect(frame.locator("#timer")).to_have_text("Build yard")
    for cell in CELLS:
        row, col = divmod(cell, 6)
        frame.get_by_role("button", name=f"Yard cell row {row + 1} column {col + 1}, fixed route", exact=True).click()
    expect(frame.locator("#score")).to_have_text("Blocks 3 / 3")


def clear_yard(page, frame, name, toy, block, run_index, out):
    frame.locator("#game").evaluate("el=>el.focus()")
    page.screenshot(path=out / f"{run_index:02d}-{toy}-{name.lower().replace(' ', '-')}-build.png")
    frame.get_by_role("button", name="Start · 30 seconds").click()
    expect(frame.locator("#timer")).to_have_text("30s")
    before = common.snap(page)
    assert before["activeMode"] == "portal-arcade" and before["route"] == "standalone", before
    assert before["activeRunId"] and before["resultCount"] == run_index, before
    # Fixed-route movement uses the normal Space action and settles on the exit.
    for _ in range(14):
        if frame.locator("#headline").inner_text() == "Yard clear!":
            break
        page.keyboard.press("Space")
    expect(frame.locator("#headline")).to_have_text("Yard clear!")
    after = common.wait(page, lambda s: s["activeRunId"] is None and s["resultCount"] == run_index + 1)
    row = after["history"][-1]
    expected = {"type": "recipe", "toy": toy, "block": block, "cells": list(CELLS)}
    assert row["modeId"] == "portal-arcade" and row["outcome"] == "win", row
    assert row["qualifying"] is True and row["assisted"] is False, row
    stored = page.evaluate("""()=>Object.keys(localStorage).filter(k=>k.startsWith('ndwc.c1.patch.v2.'))
      .map(key=>({key,row:JSON.parse(localStorage.getItem(key))})).filter(x=>x.row.recipe)
      .map(x=>({runId:x.row.patch.result.runId,recipe:x.row.recipe}))""")
    saved = next((item for item in stored if item["runId"] == row["runId"]), None)
    assert saved == {"runId": row["runId"], "recipe": expected}, {"expected": expected, "stored": stored}
    assert after["profileRevision"] == run_index + 1 and after["durableWrites"] == run_index + 1, after
    page.screenshot(path=out / f"{run_index:02d}-{toy}-{name.lower().replace(' ', '-')}-clear.png")
    receipt = {
        "toy_name": name,
        "toy_id": toy,
        "recipe": expected,
        "saved_patch_run_id": saved["runId"],
        "outcome": row["outcome"],
        "assisted": row["assisted"],
        "count_before_after": [before["resultCount"], after["resultCount"]],
        "revision_after": after["profileRevision"],
        "visible_terminal": frame.locator("#headline").inner_text(),
    }
    frame.get_by_role("button", name="Back to cabinet").click()
    return receipt


def run(cli):
    with common.session(cli, "portal-yard") as (page, report):
        portal = common.enter(page, "portal-arcade")
        initial = common.snap(page)
        assert initial["resultCount"] == 0 and initial["history"] == [] and initial["block"] is None, initial
        out = cli.out
        recipes = []
        for index, (name, toy, block) in enumerate(TOYS):
            install_and_build(page, portal, name)
            recipes.append(clear_yard(page, portal, name, toy, block, index, out))
        earned = common.snap(page)
        assert earned["resultCount"] == 4 and earned["profileRevision"] == 4, earned
        assert earned["badges"] == ["portal-arcade"] and earned["block"] == "blink", earned
        expected_recipes = [
            {"type": "recipe", "toy": toy, "block": block, "cells": list(CELLS)}
            for _, toy, block in TOYS
        ]
        stored_rows = page.evaluate("""()=>Object.keys(localStorage).filter(k=>k.startsWith('ndwc.c1.patch.v2.'))
          .map(key=>JSON.parse(localStorage.getItem(key))).filter(row=>row.recipe)
          .sort((a,b)=>a.completedAt-b.completedAt).map(row=>row.recipe)""")
        saved_recipes = stored_rows
        assert saved_recipes == expected_recipes, saved_recipes
        report["yards"] = recipes
        report["saved_recipe_rows"] = saved_recipes
        report["profile_before_reload"] = {
            "result_count": earned["resultCount"],
            "revision": earned["profileRevision"],
            "durable_writes": earned["durableWrites"],
            "badges": earned["badges"],
            "block": earned["block"],
        }

        page.reload(wait_until="load")
        loaded = common.snap(page)
        assert loaded["resultCount"] == 0 and loaded["persistence"] == "local", loaded
        assert loaded["profileRevision"] == 4 and loaded["block"] == "blink", loaded
        loaded_recipes = page.evaluate("""()=>Object.keys(localStorage).filter(k=>k.startsWith('ndwc.c1.patch.v2.'))
          .map(key=>JSON.parse(localStorage.getItem(key))).filter(row=>row.recipe)
          .sort((a,b)=>a.completedAt-b.completedAt).map(row=>row.recipe)""")
        assert loaded_recipes == expected_recipes and loaded["badges"] == ["portal-arcade"], loaded
        after_reload = {"result_count": loaded["resultCount"], "revision": loaded["profileRevision"],
                        "block": loaded["block"], "recipes": loaded_recipes, "badges": loaded["badges"]}

        windowball = common.enter(page, "windowball")
        challenge = windowball.get_by_label("Game rules")
        challenge.select_option("circuit")
        expect(windowball.locator("#circuitVenue")).to_have_text("Canopy · socket")
        instructions = windowball.locator("#help p").nth(2).inner_text()
        assert "G01 block: Canopy blink opens a wider rail for 120 ticks." in instructions, instructions
        assert windowball.locator("#gate0").is_visible() and windowball.locator("#gate1").is_visible()
        page.screenshot(path=out / "05-windowball-canopy-socket.png")
        active_circuit = common.snap(page)
        assert active_circuit["activeMode"] == "windowball" and active_circuit["block"] == "blink", active_circuit
        assert active_circuit["resultCount"] == 0 and active_circuit["profileRevision"] == 4, active_circuit
        report["after_reload"] = after_reload
        report["windowball_socket"] = {"venue_text": windowball.locator("#circuitVenue").inner_text(),
                                       "block_text": instructions, "result_count": active_circuit["resultCount"],
                                       "profile_revision": active_circuit["profileRevision"],
                                       "saved_latest_recipe": loaded_recipes[-1]}
        assert report["windowball_socket"]["saved_latest_recipe"] == expected_recipes[-1]
        report["no_repeat_award_check"] = {"result_count_before_reload": earned["resultCount"],
                                           "result_count_after_reload": loaded["resultCount"],
                                           "revision_after_reload": loaded["profileRevision"],
                                           "revision_after_windowball_entry": active_circuit["profileRevision"],
                                           "portal_recipe_rows": len(loaded_recipes)}


if __name__ == "__main__":
    cli = common.inputs()
    cli.app = cli.app if cli.app.is_absolute() else ROOT / cli.app
    run(cli)
