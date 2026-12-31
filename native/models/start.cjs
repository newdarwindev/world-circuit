'use strict';

async function waitForActive(frame, timeout = 6000) {
  await frame.waitForFunction(() => {
    const board = window.WCBoardRead?.();
    return board && (board.phase === 'play' || board.phase === 'watch');
  }, null, {timeout});
}

module.exports = {
  'portal-arcade': async (frame, page) => {
    await waitForActive(frame);
  },
  'zoo-shift': async (frame, page) => {
    const chooseGame = frame.getByRole('button', {name: 'Choose a game', exact: true});
    if (await chooseGame.isVisible().catch(() => false)) await chooseGame.click();
    const firstActivity = frame.locator('#cards > button').first();
    await firstActivity.waitFor({state: 'visible'});
    await firstActivity.click();
    await frame.getByRole('button', {name: 'Start shift', exact: true}).click();
    await waitForActive(frame);
  },
  'game-mutation': async (frame, page) => {
    await waitForActive(frame);
  },
  'camera-tag': async (frame, page) => {
    await waitForActive(frame, 6000);
  },
  'world-anarchy': async (frame, page) => {
    await waitForActive(frame);
  },
  'windowball': async (frame, page) => {
    await waitForActive(frame);
  },
  'perspective-break': async (frame, page) => {
    await waitForActive(frame);
  },
  'director-cut': async (frame, page) => {
    await waitForActive(frame, 6000);
  }
};
