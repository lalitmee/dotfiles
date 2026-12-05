import { View, div } from "gpui-kit";
import { checking, closeOverlay, focused, notify, panes, props, run, terminalRows, terminals, theme } from "herdr";
import { CopyController, copyKey } from "./controller.js";

export default class TmuxCopyMode extends View {
    init(initialProps, cx) {
        this.terminal = initialProps?.terminal ?? props()?.terminal;
        this.overlay = props()?.overlay;
        this.closed = false;
        this.pending = Promise.resolve();
        this.handle = cx.focus_handle();
        this.controller = new CopyController({
            run: (name, args) => run(name, { ...args, terminal: this.terminal }),
            selection: () => terminals().find((t) => t.address === this.terminal)?.selection,
            scroll: () => panes().find((p) => p.terminal === this.terminal)?.scroll,
            rows: () => terminalRows(this.terminal, 0, 0)?.total ?? 24,
        });
        // `check` executes init: do not select text, open overlays or take focus there.
        if (checking()) return;
        this.handle.focus();
        this.enqueue(async (settle) => {
            if (!this.terminal || !await this.controller.enter(Boolean(initialProps?.pageUp ?? props()?.pageUp), settle)) {
                if (this.closed) return;
                notify({ title: "Copy mode unavailable", body: "The source terminal no longer has an attached view.", level: "warning" });
                await this.finish(false, false, settle);
            }
        }, cx);
        // The first focus call may precede painting the tracked handle.
        cx.timer.after(40, (cx) => {
            if (this.closed) return;
            this.handle.focus();
            this.watchFocus(cx);
        });
    }

    enqueue(operation, cx) {
        const previous = this.pending;
        this.pending = new Promise((resolve) => {
            cx.spawn(async (cx) => {
                try {
                    await previous;
                    if (this.closed) return;
                    // Commands and live selection snapshots cross the host event loop.
                    // Use this task's context, never a saved init/event context.
                    const settle = () => new Promise((done) => cx.timer.after(20, () => done()));
                    await operation(settle);
                    cx.notify();
                } catch (error) {
                    notify({ title: "Copy mode stopped", body: String(error), level: "warning" });
                    await this.finish(false, false);
                } finally {
                    resolve();
                }
            });
        });
    }

    watchFocus(cx) {
        cx.timer.after(150, (cx) => {
            if (this.closed) return;
            if (!this.handle.is_focused() || (this.controller.active && !this.controller.cursor())) {
                // Clicking another terminal/tab or opening another UI ends the mode
                // without taking the keyboard back from the new owner.
                this.finish(false, false);
                return;
            }
            this.watchFocus(cx);
        });
    }

    async finish(copy, restore = true, settle = async () => {}) {
        if (this.closed) return;
        this.closed = true;
        // Copy has no explicit terminal argument: verify its target first. Keep
        // this view alive until all queued work is done; closing cancels its tasks.
        if (restore && focused()?.terminal !== this.terminal) {
            run("pane.focus", { terminal: this.terminal });
            await settle();
        }
        if (copy) {
            if (focused()?.terminal === this.terminal) {
                run("terminal.copy");
            } else {
                notify({ title: "Nothing copied", body: "The source terminal could not be focused safely.", level: "warning" });
            }
        }
        this.controller.stop();
        if (restore && focused()?.terminal === this.terminal) {
            run("terminal.scroll", { terminal: this.terminal, to: "bottom" });
        }
        if (this.overlay) closeOverlay(this.overlay);
    }

    close() {
        // Also covers external overlay dismissal, layout switches and hot reload.
        if (checking()) return;
        this.closed = true;
        this.controller.stop();
    }

    onKeyDown(event, cx) {
        cx.stop_propagation();
        this.handleKey(copyKey(event), cx);
    }

    handleKey(key, cx) {
        this.enqueue(async (settle) => {
            const result = await this.controller.key(key, settle);
            if (result === "copy") await this.finish(true, true, settle);
            else if (result === "cancel") await this.finish(false, true, settle);
            else if (result === "lost") await this.finish(false, false, settle);
        }, cx);
    }

    render() {
        const t = theme();
        const mode = this.controller?.visual === "line" ? "VISUAL LINE"
            : this.controller?.visual ? "VISUAL" : "COPY";
        const count = this.controller?.count ? ` · ${this.controller.count}` : "";
        return div()
            .id("tmux-copy-mode")
            .track_focus(this.handle)
            .on_key_down((event, cx) => this.onKeyDown(event, cx))
            .size_full()
            .p(10)
            .bg(t.popover)
            .text_color(t.foreground)
            .text_size(12)
            .child(`${mode}${count} · hjkl move · v/V select · y/Enter copy · Esc/q exit`);
    }
}
