// What the shared browser test (BBCGameKit/Web/test.mjs) needs to know about this game.
export default {
  // x is where the player's fighter is. The mouse only presses the strip, and a controller works as soon as it is plugged in.
  stepRight: 0, stickRight: 0, mouse: false, stickAlone: true, padKey: false,
  hiRes: ['F12'], titlePages: false, numberKeys: [],
  steady: 'webGame.game.test_set(0, 0)', keysSteady: true,        // the moment a fight begins
  saves: 'ExplodingFist', scores: 'records',
  goodScore: 'webGame.game.test_set(5, 0)',
  padStarts: false, padPause: 8, padResume: 9,       // Share pauses, and Options starts and carries on
  async play({ js, key, tap, check, sleep, shoot, open }) {
    const is = n => js('webGame.game.test_state(' + n + ')'), set = (n, v = 0) => js('webGame.game.test_set(' + n + ',' + v + ')');
    const picture = async (name, frames = 1) => { await js('window.testHold = true; for (let i = 0; i < ' + frames + '; i++) webGame.step(1/60)'); await shoot(name); await js('window.testHold = false'); };
    const held = async keys => { for (const [code, k] of keys) await key(code, k, true); await sleep(300); const move = await is(8), other = await is(18); for (const [code, k] of keys) await key(code, k, false); await sleep(80); return [move, other]; };
    const F = ['Space', ' '], U = ['ArrowUp', 'ArrowUp'], D = ['ArrowDown', 'ArrowDown'], L = ['ArrowLeft', 'ArrowLeft'], R = ['ArrowRight', 'ArrowRight'];
    // The title page: its pages and switches, by function key and by the digit that stands in for it
    await tap('F11', 'F11'); check('F11 goes to the title page', (await is(4)) === 0); await tap('F2', 'F2'); check('F2 does nothing there', (await is(6)) === 0);
    for (const [name, which, on, ...ways] of [['the scores', 10, 1, ['F5', 'F5'], ['Digit5', '5']], ['the controls', 10, 2, ['F6', 'F6'], ['Digit6', '6']], ['two players', 14, 2, ['F7', 'F7'], ['Digit7', '7']]])
      for (const [code, k] of ways) { await tap(code, k); check(k + ' shows ' + name, (await is(which)) === on); if (code[0] === 'F') await picture(name.replace(/ /g, '_'), 30); await tap(code, k); }
    await tap('F6', 'F6'); await tap('Escape', 'Escape'); check('Escape closes a page', (await is(10)) === 0);
    for (const [name, which, code, k] of [['the sound', 11, 'F3', 'F3'], ['the sound', 11, 'Digit3', '3'], ['the music', 12, 'F4', 'F4'], ['the effects', 15, 'F9', 'F9'], ['the effects', 15, 'Digit9', '9'], ['the picture', 5, 'Equal', '='], ['the picture', 5, 'F12', 'F12']]) {
      const v = await is(which); await tap(code, k); check(k + ' changes ' + name, (await is(which)) !== v); await tap(code, k); check('and back', (await is(which)) === v); }
    await tap('F12', 'F12'); await tap('F9', 'F9'); check('F9 changes the 1985 colours', (await is(16)) !== 0); await picture('classic_mono'); await tap('F9', 'F9'); await tap('F12', 'F12');
    await tap('F8', 'F8'); check('without a controller F8 stays with the keys', (await is(13)) === 0);
    // Every move has keys of its own: which move each of them gives at the start of a fight
    const seen = new Map();
    for (const [name, ...keys] of [['forward', R], ['back', L], ['up', U], ['down', D], ['up and forward', U, R], ['down and forward', D, R], ['up and back', U, L], ['down and back', D, L],
      ['fire and up', F, U], ['fire, up and forward', F, U, R], ['fire and forward', F, R], ['fire, down and forward', F, D, R], ['fire, up and back', F, U, L], ['fire and back', F, L]]) { await set(0); seen.set(name, (await held(keys))[0]); }
    for (const [name, ...keys] of [['fire', F], ['forward', R]]) { await set(0); await key(...D, true); await sleep(400); seen.set('from a crouch, ' + name, (await held(keys))[0]); await key(...D, false); }
    await set(0); await key(...D, true); await sleep(400); await js('webGame.game.game_key(49, 1, 32); webGame.game.game_key(123, 1, 0)'); await sleep(300); seen.set('from a crouch, fire and back', await is(8)); await js('webGame.game.game_key(49, 0, 0); webGame.game.game_key(123, 0, 0)'); await key(...D, false);
    check('seventeen ways to move give seventeen moves', new Set(seen.values()).size === 17, [...seen].map(([n, v]) => n + ' ' + v).join(', '));
    for (const [name, like, ...keys] of [['W A S D and F', 'fire, up and forward', ['KeyW', 'w'], ['KeyD', 'd'], ['KeyF', 'f']], ['left Shift', 'fire and up', ['ShiftLeft', 'Shift'], ['KeyW', 'w']]]) { await set(0); const [m] = await held(keys); check(name + ' work too', m === seen.get(like), String(m)); }
    await set(0); await tap('KeyQ', 'q'); await sleep(200); check('Q turns round', (await is(9)) === 1);
    // Two players at one keyboard
    await tap('F11', 'F11'); await tap('F7', 'F7'); await set(0); check('a fight for two', (await is(14)) === 2);
    for (const [name, one, two, ...keys] of [['D is the first player\'s', 'forward', null, ['KeyD', 'd']], ['the left arrow is the second\'s', null, 'forward', L], ['left Shift and W', 'fire and up', null, ['ShiftLeft', 'Shift'], ['KeyW', 'w']],
      ['right Shift and up', null, 'fire and up', ['ShiftRight', 'Shift'], U], ['Return and up', null, 'fire and up', ['Enter', 'Enter'], U], ['/ and I', null, 'fire and up', ['Slash', '/'], ['KeyI', 'i']], ['Q alone goes up and back', 'up and back', null, ['KeyQ', 'q']]]) {
      await set(0); const still = [await is(8), await is(18)], got = await held(keys), want = [one, two].map((n, i) => n ? seen.get(n) : still[i]); check(name, got.join() === want.join(), got.join() + ' for ' + want.join()); }
    await picture('two_players'); await tap('F11', 'F11'); await tap('F7', 'F7'); check('and one again', (await is(14)) === 1);
    // The stages, and the bull
    for (const n of [0, 1, 2, 3]) { await set(0); await set(4, n); await picture('stage_' + n, 40); }
    await set(1); check('the bull\'s round', (await is(24)) === 7); await picture('bull', 100); await tap('F12', 'F12'); await picture('bull_classic'); await tap('F12', 'F12'); await set(3); check('a blow in time stops it', (await is(26)) !== 1 || (await is(0)) > 0, 'score ' + await is(0));
    // Pages over a fight
    await set(0); await tap('F6', 'F6'); const x = await is(20); await sleep(1200); check('F6 in a fight holds it still', (await is(10)) === 2 && (await is(20)) === x); await tap('F6', 'F6');
    await tap('Escape', 'Escape'); check('Escape leaves a fight', (await is(4)) === 0); await tap('Enter', 'Enter'); check('Return starts one', (await is(4)) === 1); await sleep(300);
    check('the browser does not see Command and F', (await js("window.realFull = document.body.requestFullscreen; document.dispatchEvent(new Event('x')); (() => { const e = new KeyboardEvent('keydown', { code: 'KeyF', key: 'f', metaKey: true, bubbles: true, cancelable: true }); document.body.dispatchEvent(e); return !e.defaultPrevented; })()")) === false);
    // Two controllers, each its own player's
    await tap('F11', 'F11'); await js("window.madePad = (index, id) => ({ index, connected: true, mapping: 'standard', id, axes: [0,0,0,0], buttons: Array.from({ length: 17 }, () => ({ value: 0 })), vibrationActuator: { playEffect: async (_, e) => { window.shook = [...(window.shook ?? []), [index, e.duration]]; } } }); window.pads = [madePad(0, 'DualSense (054c)'), madePad(1, 'Xbox (045e)')]; window.realPads = navigator.getGamepads; navigator.getGamepads = () => pads");
    await sleep(150); check('two controllers', (await is(22)) === 2); for (let i = 0; i < 3 && (await is(13)) !== 2; i++) await tap('F8', 'F8'); check('F8 gives each player one', (await is(13)) === 2);
    await tap('F7', 'F7'); await set(0); await js('pads[1].axes[1] = -1; pads[1].buttons[0].value = 1'); await sleep(140); check('the second moves the second player', (await is(18)) === seen.get('fire and up'), await is(8) + ', ' + await is(18)); await js('pads[1].axes[1] = 0; pads[1].buttons[0].value = 0');
    await set(0); await js('pads[0].axes[1] = -1; pads[0].buttons[0].value = 1'); await sleep(140); check('and the first the first', (await is(8)) === seen.get('fire and up'), await is(8) + ', ' + await is(18)); await js('pads[0].axes[1] = 0; pads[0].buttons[0].value = 0');
    await js(`window.testHold = true; webGame.game.test_set(0, 0); for (let i = 0; i < 9000 && new Set((window.shook ?? []).map(s => s[0])).size < 2; i++) { const p = pads[i / 900 & 1]; p.axes[0] = i / 900 & 1 ? -1 : 1; p.buttons[0].value = i % 60 < 20 ? 1 : 0; webGame.step(1/60); if (webGame.game.test_state(4) === 0) webGame.game.test_set(0, 0); } window.testHold = false`);
    check('both rumble', (await js('new Set((window.shook ?? []).map(s => s[0])).size')) === 2, JSON.stringify(await js('(window.shook ?? []).slice(0, 4)'))); 
    await sleep(2000); await tap('F11', 'F11'); await js('pads[0].buttons[9].value = 1'); await sleep(120); await js('pads[0].buttons[9].value = 0'); check('Options starts a game', (await is(4)) === 1);
    await js('pads.pop(); 0'); await sleep(150); check('one unplugged', (await is(22)) === 1); await js('navigator.getGamepads = realPads.bind(navigator)'); await sleep(200);
    await tap('F11', 'F11'); if ((await is(14)) === 2) await tap('F7', 'F7'); while ((await is(13)) !== 0) await tap('F8', 'F8');
    await js(this.steady);
  },
  // Every frame of the forty minutes: fighting, one player and two, in every stage and with the bull, and changing the display.
  keepGoing: `if (i % 3600 === 1800) g.test_set(i % 7200 === 1800 ? 1 : 0, 0);
    if (i % 1200 === 600) g.test_set(4, i / 1200 & 3);
    if (i % 60 === 10) { const k = [126, 125, 13, 1, 38, 40][i / 60 % 6 | 0]; g.game_key(k, 1, 0); soak.held = k; }
    if (i % 60 === 40 && soak.held !== undefined) g.game_key(soak.held, 0, 0);
    if (i % 60 === 50) g.game_key(49, 0, 0);
    if (i % 70 === 20) g.game_key(36, 1, 13); if (i % 70 === 45) g.game_key(36, 0, 0);
    if (i % 900 === 450) press([12, 14, 56, 60, 101, 97, 97][i / 900 % 7 | 0]);
    if (i % 9000 === 4500) { press(103); press(98); press(122); soak.games++; }
    if (i % 5000 === 2500) press(111);`,
};
