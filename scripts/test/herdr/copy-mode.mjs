import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';

const root = new URL('../../../', import.meta.url);
const mod = new URL('herdr-app/.config/herdr-app/mods/tmux-copy-mode/', root);
const controllerSource = readFileSync(new URL('controller.js', mod), 'utf8');
const { CopyController, copyKey } = await import(
  `data:text/javascript;base64,${Buffer.from(controllerSource).toString('base64')}`
);
const clone = (value) => structuredClone(value);

function fixture({ history = true, attached = true, deferred = false } = {}) {
  const calls = [];
  const pending = [];
  const state = {
    selection: null,
    scroll: history
      ? { offset: 80, len: 20, total: 100, from_bottom: 0 }
      : null,
  };
  function apply(name, args) {
    if (!attached) return;
    if (name === 'terminal.select') {
      const at = args.at === 'cursor' ? { row: 99, col: 5 } : clone(args.at);
      state.selection = { start: at, end: clone(args.to ?? at) };
    } else if (name === 'terminal.clear_selection') {
      state.selection = null;
    } else if (name === 'terminal.adjust_selection') {
      const end = state.selection.end;
      const directions = {
        left: () => end.col--,
        right: () => end.col++,
        up: () => end.row--,
        down: () => end.row++,
        home: () => {
          end.row = 0;
          end.col = 0;
        },
        end: () => {
          end.row = 99;
          end.col = 9;
        },
        line_start: () => {
          end.col = 0;
        },
        line_end: () => {
          end.col = 9;
        },
        page_up: () => {
          end.row -= 20;
        },
        page_down: () => {
          end.row += 20;
        },
      };
      directions[args.direction]();
      end.row = Math.max(0, Math.min(99, end.row));
      end.col = Math.max(0, Math.min(9, end.col));
    }
  }
  const api = {
    selection: () => clone(state.selection),
    scroll: () => state.scroll,
    rows: () => 20,
    run(name, args) {
      calls.push({ name, args: clone(args) });
      if (deferred) pending.push(() => apply(name, args));
      else apply(name, args);
    },
  };
  const settle = async () => {
    while (pending.length) pending.shift()();
  };
  return { api, calls, state, settle, controller: new CopyController(api) };
}

async function keys(f, ...values) {
  for (const key of values) await f.controller.key(key, f.settle);
  await f.settle();
}

test('entry starts at program cursor or the currently scrolled viewport, with optional page-up', async () => {
  const f = fixture();
  assert.equal(await f.controller.enter(), true);
  assert.deepEqual(f.controller.cursor(), { row: 99, col: 5 });
  f.state.scroll = { offset: 10, len: 20, total: 100, from_bottom: 70 };
  await f.controller.enter();
  assert.deepEqual(f.controller.cursor(), { row: 29, col: 0 });
  await f.controller.enter(true);
  assert.deepEqual(f.controller.cursor(), { row: 9, col: 0 });
});

test('entry fails safely with no attached terminal view', async () => {
  const f = fixture({ attached: false });
  assert.equal(await f.controller.enter(), false);
  assert.equal(await f.controller.key('y'), 'lost');
});

test('browse movements keep a one-cell cursor instead of growing a selection', async () => {
  const f = fixture();
  await f.controller.enter();
  await keys(f, 'k', 'h', '0', '$', 'g', 'G', 'home', 'end');
  assert.deepEqual(f.state.selection.start, f.state.selection.end);
  assert.deepEqual(f.controller.cursor(), { row: 99, col: 9 });
  assert.equal(f.controller.visual, null);
});

test('character/line selections preserve anchors, reverse endpoints and clear to a cursor', async () => {
  const f = fixture();
  await f.controller.enter();
  await keys(f, 'v', 'k', 'h');
  assert.deepEqual(f.state.selection, {
    start: { row: 99, col: 5 },
    end: { row: 98, col: 4 },
  });
  await keys(f, 'o');
  assert.deepEqual(f.state.selection, {
    start: { row: 98, col: 4 },
    end: { row: 99, col: 5 },
  });
  await keys(f, 'V', 'k');
  assert.equal(f.controller.visual, 'line');
  assert.equal(f.calls.at(-1).args.mode, 'line');
  await keys(f, 'ctrl-[');
  assert.equal(f.controller.visual, null);
  assert.deepEqual(f.state.selection.start, f.state.selection.end);
  await keys(f, 'space', 'space');
  assert.equal(f.controller.visual, null);
});

test('page/half-page movement, counts, and zero motion', async () => {
  const f = fixture();
  await f.controller.enter();
  await keys(f, '2', 'k');
  assert.equal(f.controller.cursor().row, 97);
  await keys(f, 'ctrl-u', 'ctrl-b', 'ctrl-f', 'ctrl-d');
  assert.equal(f.controller.cursor().row, 97);
  await keys(f, '1', '0', 'h');
  assert.equal(f.controller.cursor().col, 0);
  assert.equal(f.controller.count, '');
  await keys(f, '0');
  assert.equal(f.calls.at(-2).args.direction, 'line_start');
});

test('alternate-screen half pages use screen rows and repeated motions are bounded', async () => {
  const f = fixture({ history: false });
  await f.controller.enter();
  await keys(f, 'ctrl-u');
  assert.equal(f.controller.cursor().row, 89);
  await keys(f, '9', '9', '9', '9', '9');
  assert.equal(f.controller.count, '999');
  const before = f.calls.length;
  await keys(f, 'ctrl-d');
  assert.equal(f.calls.length - before, 1001);
});

test('scroll-only keys use the history API without changing the selection', async () => {
  const f = fixture();
  await f.controller.enter();
  const before = clone(f.state.selection);
  await keys(f, '3', 'K', 'J', 'ctrl-e', 'ctrl-y');
  assert.deepEqual(
    f.calls
      .filter((c) => c.name === 'terminal.scroll')
      .map((c) => c.args.lines),
    [-3, 1, 1, -1]
  );
  assert.deepEqual(f.state.selection, before);
});

test('copy/cancel signals, unknown keys and selection loss never send shell input', async () => {
  const f = fixture();
  await f.controller.enter();
  for (const key of ['y', 'enter'])
    assert.equal(await f.controller.key(key), 'copy');
  for (const key of ['escape', 'q', 'i', 'ctrl-c'])
    assert.equal(await f.controller.key(key), 'cancel');
  const before = f.calls.length;
  assert.equal(await f.controller.key('unknown'), 'handled');
  assert.equal(f.calls.length, before);
  f.state.selection = null;
  assert.equal(await f.controller.key('k'), 'lost');
  f.controller.stop();
  f.controller.stop();
  assert.equal(
    f.calls.filter((c) => c.name === 'terminal.clear_selection').length,
    1
  );
});

test('deferred host state settles before entry, movement and visual selection reads', async () => {
  const f = fixture({ deferred: true });
  assert.equal(await f.controller.enter(true, f.settle), true);
  await keys(f, 'k', 'v', '2', 'h');
  assert.deepEqual(f.state.selection, {
    start: { row: 78, col: 5 },
    end: { row: 78, col: 3 },
  });
});

test('dismissal during an outstanding command cannot resurrect copy mode', async () => {
  const f = fixture({ deferred: true });
  const entering = f.controller.enter(false, async () => {
    f.controller.stop();
    await f.settle();
  });
  assert.equal(await entering, false);
  assert.equal(f.state.selection, null);
});

test('keystroke normalization preserves Ctrl chords and shifted printable keys', () => {
  assert.equal(
    copyKey({
      key: 'v',
      keystroke: 'shift-v',
      key_char: 'V',
      modifiers: { shift: true },
    }),
    'V'
  );
  assert.equal(
    copyKey({
      key: '4',
      keystroke: 'shift-4',
      key_char: '$',
      modifiers: { shift: true },
    }),
    '$'
  );
  assert.equal(
    copyKey({
      key: 'b',
      keystroke: 'ctrl-b',
      key_char: '\u0002',
      modifiers: { control: true },
    }),
    'ctrl-b'
  );
  assert.equal(
    copyKey({ key: 'g', keystroke: 'shift-g', modifiers: { shift: true } }),
    'G'
  );
  assert.equal(
    copyKey({ key: 'space', keystroke: 'space', key_char: ' ', modifiers: {} }),
    'space'
  );
});

// Exercise the actual View with a minimal host adapter, no GUI or clipboard writes.
const viewSource = readFileSync(new URL('main.js', mod), 'utf8');
async function viewFixture({ check = false, canFocus = true } = {}) {
  const f = fixture({ deferred: true });
  const timers = [];
  const notices = [];
  let target = 'source';
  let keyboard = false;
  const handle = {
    focus: () => {
      keyboard = true;
    },
    is_focused: () => keyboard,
  };
  const host = {
    View: class {},
    CopyController,
    copyKey,
    div: () => {},
    checking: () => check,
    closeOverlay: (id) => f.calls.push({ name: 'closeOverlay', args: { id } }),
    focused: () => ({ terminal: target }),
    notify: (notice) => notices.push(notice),
    panes: () => [{ terminal: 'source', scroll: f.state.scroll }],
    props: () => ({ overlay: 'copy-window', terminal: 'source' }),
    run: (name, args) => {
      f.api.run(name, args ?? {});
      if (name === 'pane.focus' && canFocus) target = args.terminal;
    },
    terminalRows: () => ({ total: 20, rows: [] }),
    terminals: () => [
      { address: 'source', selection: clone(f.state.selection) },
    ],
    theme: () => ({}),
  };
  const source = viewSource
    .replace(/^import .*;\n/gm, '')
    .replace('export default class', 'return class');
  const View = new Function(...Object.keys(host), source)(
    ...Object.values(host)
  );
  const view = new View();
  const cx = {
    focus_handle: () => handle,
    notify() {},
    stop_propagation() {},
    spawn: (callback) => callback(cx),
    timer: {
      after: (ms, callback) => {
        if (ms === 20) f.settle().then(() => callback(cx));
        else timers.push(() => callback(cx));
      },
    },
  };
  view.init({ terminal: 'source' }, cx);
  await view.pending;
  return {
    ...f,
    view,
    timers,
    notices,
    cx,
    setTarget: (value) => {
      target = value;
    },
    blur: () => {
      keyboard = false;
    },
  };
}

test('View copies the captured source before clearing and closing its task-owning overlay', async () => {
  const f = await viewFixture();
  f.view.onKeyDown({ key: 'y', keystroke: 'y' }, f.cx);
  await f.view.pending;
  await f.settle();
  assert.deepEqual(
    f.calls.map((c) => c.name),
    [
      'terminal.select',
      'terminal.copy',
      'terminal.clear_selection',
      'terminal.scroll',
      'closeOverlay',
    ]
  );
  assert.equal(f.calls[0].args.terminal, 'source');
  f.view.close();
  assert.equal(
    f.calls.filter((c) => c.name === 'terminal.clear_selection').length,
    1
  );
});

test('View refuses to copy another terminal when focus cannot be restored', async () => {
  const f = await viewFixture({ canFocus: false });
  f.setTarget('other');
  await f.view.finish(true);
  assert.equal(
    f.calls.some((c) => c.name === 'terminal.copy'),
    false
  );
  assert.equal(f.notices.length, 1);
});

test('View restores the captured source before copying when focus needs help', async () => {
  const f = await viewFixture();
  f.setTarget('other');
  await f.view.finish(true);
  const names = f.calls.map((c) => c.name);
  assert.ok(names.indexOf('pane.focus') < names.indexOf('terminal.copy'));
});

test('rapid input is serialized across deferred selection updates', async () => {
  const f = await viewFixture();
  for (const key of ['k', 'v', 'h', 'y'])
    f.view.onKeyDown({ key, keystroke: key }, f.cx);
  await f.view.pending;
  assert.equal(f.calls.filter((c) => c.name === 'terminal.copy').length, 1);
  assert.equal(f.view.closed, true);
});

test('focus loss/external dismissal clear selection without stealing focus or copying', async () => {
  const f = await viewFixture();
  f.timers.shift()();
  f.blur();
  f.timers.shift()();
  assert.equal(f.view.closed, true);
  assert.equal(
    f.calls.some((c) =>
      ['terminal.copy', 'pane.focus', 'terminal.scroll'].includes(c.name)
    ),
    false
  );
  const external = await viewFixture();
  external.view.close();
  await external.settle();
  assert.equal(external.state.selection, null);
});

test('check mode has no selection, focus, timer or clipboard side effects', async () => {
  const f = await viewFixture({ check: true });
  f.view.close();
  assert.deepEqual(f.calls, []);
  assert.deepEqual(f.timers, []);
});

test('prefix entries are unique, advertised and capture the original terminal', () => {
  const leader = new URL('herdr-app/.config/herdr-app/mods/tmux-leader/', root);
  const source = readFileSync(new URL('modes.js', leader), 'utf8')
    .replace('import { home } from "herdr";', 'const home = () => "/tmp";')
    .replace('export const MODES', 'const MODES');
  const modes = new Function(`${source}; return MODES;`)();
  const entries = modes.prefix.items.filter(
    (item) => item.kind === 'copy_mode'
  );
  assert.deepEqual(
    entries.map((item) => item.key),
    ['[', 'enter', 'pageup']
  );
  assert.equal(entries.at(-1).pageUp, true);
  const allKeys = modes.prefix.items.map((item) => item.key);
  assert.equal(new Set(allKeys).size, allKeys.length);
  assert.match(
    readFileSync(new URL('main.js', leader), 'utf8'),
    /kind: "copy_mode", terminal: this\.terminal/
  );
  const bridge = readFileSync(
    new URL('herdr-app/.config/herdr-app/mods/tmux-bridge/main.js', root),
    'utf8'
  );
  assert.match(bridge, /this\.openCopyMode\(job\.terminal, job\.pageUp\)/);
  assert.match(
    bridge,
    /this\.lastJobNonce = shared\("tmux_bridge_job"\)\?\.nonce \?\? null/
  );
  assert.match(bridge, /mode: "prefix", terminal: focused\(\)\?\.terminal/);
});
