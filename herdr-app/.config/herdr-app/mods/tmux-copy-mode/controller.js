// Pure keyboard state machine. The adapter always addresses the captured terminal;
// a one-cell native selection is the cursor until a visual selection is started.
export class CopyController {
    constructor(api) {
        this.api = api;
        this.visual = null;
        this.anchor = null;
        this.count = "";
        this.active = false;
        this.disposed = false;
        this.started = false;
    }

    async enter(pageUp = false, settle = async () => {}) {
        const scroll = this.api.scroll();
        const at = scroll?.from_bottom > 0
            ? { row: scroll.offset + scroll.len - 1, col: 0 }
            : "cursor";
        this.started = true;
        this.api.run("terminal.select", { at, mode: "cell" });
        await settle();
        if (this.disposed) return false;
        this.active = Boolean(this.api.selection());
        if (this.active && pageUp) await this.move("page_up", 1, settle);
        return this.active;
    }

    cursor() {
        return this.api.selection()?.end ?? null;
    }

    collapse() {
        const at = this.cursor();
        if (at) this.api.run("terminal.select", { at, to: at, mode: "cell" });
        this.visual = null;
        this.anchor = null;
    }

    async move(direction, count, settle) {
        // Bound work per key event, including half-page motions with a count.
        for (let i = 0; i < Math.min(count, 1000); i += 1) {
            this.api.run("terminal.adjust_selection", { direction });
        }
        await settle();
        if (!this.active) return;
        const to = this.cursor();
        if (!to) return;
        if (this.visual) {
            this.api.run("terminal.select", { at: this.anchor, to, mode: this.visual });
        } else {
            this.collapse();
        }
    }

    select(mode) {
        const cursor = this.cursor();
        if (!cursor) return;
        if (this.visual === mode) {
            this.collapse();
            return;
        }
        this.anchor = this.anchor ?? cursor;
        this.visual = mode;
        this.api.run("terminal.select", { at: this.anchor, to: cursor, mode });
    }

    stop() {
        if (this.disposed) return;
        this.disposed = true;
        this.active = false;
        if (this.started) this.api.run("terminal.clear_selection", {});
    }

    async key(key, settle = async () => {}) {
        await settle();
        if (!this.active || !this.api.selection()) return "lost";
        if (["escape", "q", "i", "ctrl-c"].includes(key)) return "cancel";
        if (["y", "enter"].includes(key)) return "copy";
        if (/^[0-9]$/.test(key) && (key !== "0" || this.count)) {
            this.count = String(Math.min(999, Number(this.count + key)));
            return "handled";
        }

        const count = Number(this.count) || 1;
        this.count = "";
        const directions = {
            h: "left", left: "left", backspace: "left",
            j: "down", down: "down", k: "up", up: "up", l: "right", right: "right",
            "0": "line_start", home: "line_start", "$": "line_end", end: "line_end",
            g: "home", G: "end",
            pageup: "page_up", "ctrl-b": "page_up",
            pagedown: "page_down", "ctrl-f": "page_down",
        };
        if (directions[key]) {
            await this.move(directions[key], count, settle);
        } else if (key === "ctrl-u" || key === "ctrl-d") {
            const rows = this.api.scroll()?.len ?? this.api.rows();
            await this.move(key === "ctrl-u" ? "up" : "down", count * Math.max(1, Math.floor(rows / 2)), settle);
        } else if (["J", "K", "ctrl-e", "ctrl-y"].includes(key)) {
            const sign = key === "J" || key === "ctrl-e" ? 1 : -1;
            this.api.run("terminal.scroll", { lines: sign * count });
        } else if (key === "v" || key === "space") {
            this.select("cell");
        } else if (key === "V") {
            this.select("line");
        } else if (key === "ctrl-[") {
            // Keep a single-cell navigation cursor, but discard the visual range.
            this.collapse();
        } else if (key === "o" && this.visual) {
            const end = this.anchor;
            this.anchor = this.cursor();
            this.api.run("terminal.select", { at: this.anchor, to: end, mode: this.visual });
        }
        // Unmapped keys stay in the controller; never type them into the shell.
        return "handled";
    }
}

export function copyKey(event) {
    const modifiers = event.modifiers ?? {};
    if (modifiers.control || modifiers.alt || modifiers.platform) return event.keystroke;
    if (event.key_char === " ") return "space";
    if (event.key_char) return event.key_char;
    if (modifiers.shift && event.key?.length === 1) return event.key.toUpperCase();
    return event.keystroke ?? event.key;
}
