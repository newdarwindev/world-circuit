'use strict';

async function tap(page, key, pause) {
  await page.keyboard.press(key);
  await pause(90);
}

async function hold(page, key, ms, pause) {
  await page.keyboard.down(key);
  await pause(ms);
  await page.keyboard.up(key);
}

module.exports = {
  'portal-arcade': async (frame, page, pause) => {
    // The play setup enters Frogfall; steer, hop, and re-aim without clearing it.
    await tap(page, 'ArrowRight', pause);
    await pause(650);
    await tap(page, 'Space', pause);
    await pause(900);
    await tap(page, 'ArrowLeft', pause);
    await pause(550);
    await tap(page, 'Space', pause);
    await pause(1000);
    await tap(page, 'ArrowRight', pause);
    await pause(700);
    await tap(page, 'Space', pause);
    await pause(1000);
    await hold(page, 'ArrowLeft', 700, pause);
    await pause(450);
  },

  'zoo-shift': async (frame, page, pause) => {
    // Single Hot Potato Pipeline: collect and deliver one parcel, then carry the next.
    await tap(page, 'ArrowLeft', pause);
    await pause(600);
    await tap(page, 'Space', pause);
    await pause(250);
    await tap(page, 'ArrowRight', pause);
    await pause(850);
    await tap(page, 'Space', pause);
    await pause(300);
    await tap(page, 'ArrowDown', pause);
    await pause(1150);
    await tap(page, 'Space', pause);
    await pause(250);
    await tap(page, 'ArrowRight', pause);
    await pause(900);
    await pause(1400);
  },

  'game-mutation': async (frame, page, pause) => {
    // Parcel Pinball: alter aim and launch two visible attempts, then keep moving.
    await tap(page, 'ArrowRight', pause);
    await pause(550);
    await tap(page, 'Space', pause);
    await pause(900);
    await tap(page, 'ArrowLeft', pause);
    await pause(500);
    await tap(page, 'Space', pause);
    await pause(1000);
    await tap(page, 'ArrowRight', pause);
    await pause(950);
    await hold(page, 'ArrowLeft', 600, pause);
    await pause(1100);
  },

  'camera-tag': async (frame, page, pause) => {
    // Local 2P: move Lion while Owl changes its framing and aim.
    await page.keyboard.down('j');
    await page.keyboard.down('w');
    await pause(850);
    await page.keyboard.up('w');
    await page.keyboard.down('d');
    await pause(650);
    await page.keyboard.up('d');
    await pause(250);
    await page.keyboard.down('l');
    await page.keyboard.down('w');
    await pause(850);
    await page.keyboard.up('w');
    await page.keyboard.up('j');
    await page.keyboard.down('d');
    await pause(650);
    await page.keyboard.up('d');
    await page.keyboard.up('l');
    await pause(850);
    await page.keyboard.down('a');
    await pause(700);
    await page.keyboard.up('a');
    await pause(1200);
  },

  'world-anarchy': async (frame, page, pause) => {
    // Keep moving across the first shelf and make two ordinary jumps.
    await hold(page, 'ArrowRight', 850, pause);
    await tap(page, 'Space', pause);
    await pause(1200);
    await hold(page, 'ArrowRight', 850, pause);
    await tap(page, 'ArrowUp', pause);
    await pause(650);
    await page.keyboard.down('ArrowRight');
    await pause(900);
    await tap(page, 'Space', pause);
    await pause(1350);
    await page.keyboard.up('ArrowRight');
  },

  'windowball': async (frame, page, pause) => {
    // Classic solo match: keep Cat moving, then adjust both paddle lanes and hit power.
    await hold(page, 'w', 700, pause);
    await tap(page, 'd', pause);
    await pause(550);
    await hold(page, 's', 650, pause);
    await pause(300);
    await hold(page, 'w', 900, pause);
    await tap(page, 'd', pause);
    await pause(600);
    await hold(page, 's', 700, pause);
    await pause(1500);
  },

  'perspective-break': async (frame, page, pause) => {
    // Seat 0 Lens turns into the first alignment; hold Primary to lock it.
    // Seat 1 Traveller then advances three steps, leaving the room unfinished.
    await tap(page, 'd', pause);
    await pause(180);
    await tap(page, 'd', pause);
    await hold(page, 'w', 650, pause);
    await pause(250);
    await tap(page, 'ArrowRight', pause);
    await pause(650);
    await tap(page, 'ArrowRight', pause);
    await pause(650);
    await tap(page, 'ArrowRight', pause);
    await pause(1000);
    await tap(page, 'a', pause);
    await pause(2100);
  },

  'director-cut': async (frame, page, pause) => {
    // Follow four visible scene cues with the matching ordinary pose buttons.
    // Cut changes the shot; the other cues animate the cast without finishing the scene.
    const names = ['Bow', 'Hop', 'Wave', 'Gasp', 'Grin', 'Cut'];
    const pads = frame.locator('#pads .pad');
    const cue = frame.locator('#cue');
    for (let shot = 0; shot < 4; shot++) {
      const label = (await cue.innerText()).toLowerCase();
      const index = names.findIndex(name => label.includes(name.toLowerCase()));
      await pause(400);
      if (index >= 0) await pads.nth(index).click();
      await pause(1150);
    }
  }
};
