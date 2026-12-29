// The shaders are in shaders.js. The game's sounds are made at this rate, and are this loud.
export const rate = 44100;
export const room = 0;          // it makes its own echo
export const volume = 0.85;

// Left and right Shift are the two players' attack keys, which the shared page doesn't tell apart. These are a Mac's numbers for them.
const SHIFTS = { ShiftLeft: 56, ShiftRight: 60 };
for (const type of ['keydown', 'keyup']) addEventListener(type, e => {
  const game = window.webGame?.game, code = SHIFTS[e.code];
  if (game && code && !e.repeat) game.game_key(code, type === 'keydown' ? 1 : 0, 0);
}, true);
