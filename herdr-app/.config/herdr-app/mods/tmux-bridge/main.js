import { View, div } from 'gpui-kit';
import {
  checking,
  focused,
  nextCommand,
  notify,
  openOverlay,
  panes,
  run,
  shared,
  spaces,
  terminals,
} from 'herdr';
import {
  captureScrollback,
  cyclePane,
  openFloatShell,
  openScratchpad,
  sendRawCtrl,
  togglePeek,
  vimAwareGo,
} from './actions.js';

import { ShortcutActions } from './shortcuts.js';

const MAX_HISTORY = 32;

// Mounted as a 1px block in the active layout JSON so shortcuts work across every tab and space.
export default class TmuxBridge extends View {
  init(_props, cx) {
    this.history = [];
    this.histIdx = -1;
    this.navigating = false;
    this.shortcuts = new ShortcutActions({
      focused,
      spaces,
      panes,
      terminals,
      run,
      notify,
    });
    this.shortcutQueue = Promise.resolve();
    // Shared jobs are persisted: never replay an old action after a hot reload.
    this.lastJobNonce = shared('tmux_bridge_job')?.nonce ?? null;

    if (checking()) return;

    // This 1px mount can be skipped by Herdr's renderer. Observe quietly without
    // requesting redraws, so tab history and leader handoffs work even offscreen.
    this.shortcuts.observe();
    this.recordFocus();
    cx.timer.every(100, (cx) => {
      this.shortcuts.observe();
      this.recordFocus();
      this.consumeSharedJob(cx);
    });

    cx.spawn(async (cx) => {
      for (;;) {
        const cmd = await nextCommand();
        await this.dispatch(cmd, cx);
      }
    });
  }

  recordFocus() {
    if (this.navigating) return;
    const f = focused();
    if (!f?.pane) return;
    const cur = this.history[this.histIdx];
    if (cur && cur.pane === f.pane) return;
    this.history = this.history.slice(0, this.histIdx + 1);
    this.history.push({ pane: f.pane, space: f.space });
    if (this.history.length > MAX_HISTORY) {
      this.history.shift();
    }
    this.histIdx = this.history.length - 1;
  }

  jumpHistory(delta) {
    if (this.history.length === 0) return;
    const nextIdx = Math.max(
      0,
      Math.min(this.history.length - 1, this.histIdx + delta)
    );
    if (nextIdx === this.histIdx) return;
    this.histIdx = nextIdx;
    const target = this.history[nextIdx];
    if (!target) return;
    this.navigating = true;
    try {
      if (target.space) run('space.select', { id: target.space });
      run('pane.focus', { pane: target.pane });
    } finally {
      this.navigating = false;
    }
  }

  consumeSharedJob(cx) {
    const job = shared('tmux_bridge_job');
    if (!job || !job.nonce || job.nonce === this.lastJobNonce) return;
    this.lastJobNonce = job.nonce;
    cx.spawn(async (cx) => {
      if (job.kind === 'scratchpad') await openScratchpad(job.name);
      else if (job.kind === 'float')
        await openFloatShell(job.sh, job.prefix ?? 'float');
      else if (job.kind === 'send_ctrl') await sendRawCtrl(job.letter);
      else if (job.kind === 'copy_mode')
        this.openCopyMode(job.terminal, job.pageUp);
      else if (job.kind === 'shortcut')
        await this.executeShortcut(job.action, job.context, job.args, cx);
    });
  }

  openCopyMode(terminal = focused()?.terminal, pageUp = false) {
    if (!terminal) return;
    openOverlay({
      mod: 'tmux-copy-mode',
      kind: 'window',
      frame: 'none',
      key: 'tmux-copy-mode',
      width: 620,
      height: 44,
      at: { x: 16, y: 16 },
      props: { terminal, pageUp },
    });
  }

  async executeShortcut(action, context, args, cx) {
    const previous = this.shortcutQueue;
    let release;
    this.shortcutQueue = new Promise((resolve) => {
      release = resolve;
    });
    try {
      await previous;
      const settle = () =>
        new Promise((done) => cx.timer.after(20, () => done()));
      return await this.shortcuts.execute(
        action,
        context,
        args,
        settle,
        (text) => cx.write_to_clipboard(text)
      );
    } finally {
      release();
    }
  }

  async dispatch(cmd, cx) {
    if (cmd === 'move_tab_prompt' || cmd === 'swap_pane_prompt') {
      openOverlay({
        mod: 'tmux-leader',
        kind: 'dialog',
        width: 680,
        height: 470,
        props: {
          mode: cmd === 'move_tab_prompt' ? 'move-tab' : 'swap-pane',
          context: focused(),
        },
      });
      return;
    }
    if (
      [
        'paste',
        'copy_line',
        'copy_cwd',
        'last_tab',
        'swap_prev',
        'swap_next',
      ].includes(cmd)
    ) {
      return this.executeShortcut(cmd, focused(), {}, cx);
    }
    if (cmd === 'copy_mode') return this.openCopyMode();
    if (cmd === 'copy_mode_page_up') return this.openCopyMode(undefined, true);
    if (cmd === 'vim_left') return vimAwareGo('left');
    if (cmd === 'vim_down') return vimAwareGo('down');
    if (cmd === 'vim_up') return vimAwareGo('up');
    if (cmd === 'vim_right') return vimAwareGo('right');
    if (cmd === 'pane_prev') return cyclePane(-1);
    if (cmd === 'pane_next') return cyclePane(1);
    if (cmd === 'history_back') return this.jumpHistory(-1);
    if (cmd === 'history_forward') return this.jumpHistory(1);
    if (cmd === 'capture_scrollback') return captureScrollback();
    if (cmd === 'toggle_peek') return togglePeek();
    if (cmd === 'leader_prefix') {
      openOverlay({
        mod: 'tmux-leader',
        kind: 'dialog',
        width: 680,
        height: 470,
        props: {
          mode: 'prefix',
          terminal: focused()?.terminal,
          context: focused(),
        },
      });
      return;
    }
    if (cmd === 'leader_layout') {
      openOverlay({
        mod: 'tmux-leader',
        kind: 'dialog',
        width: 680,
        height: 470,
        props: {
          mode: 'layout-mode',
          terminal: focused()?.terminal,
          context: focused(),
        },
      });
      return;
    }
    if (cmd.startsWith('scratchpad:')) {
      return openScratchpad(cmd.slice('scratchpad:'.length));
    }
  }

  render(cx) {
    this.shortcuts.observe();
    this.recordFocus();
    if (!checking()) this.consumeSharedJob(cx);
    return div();
  }
}
