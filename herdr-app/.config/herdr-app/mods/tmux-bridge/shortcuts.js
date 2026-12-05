// Host-independent actions: every delayed operation uses the context captured
// before the leader opened, never an implicit "current" tab/pane/terminal.
export class TabHistory {
    constructor() {
        this.bySpace = new Map();
    }

    observe(focus, spaces) {
        const liveSpaces = new Set(spaces.map((space) => space.id));
        for (const id of this.bySpace.keys()) {
            if (!liveSpaces.has(id)) this.bySpace.delete(id);
        }
        for (const space of spaces) {
            const record = this.bySpace.get(space.id);
            if (!record) continue;
            const ids = new Set(space.tabs.map((tab) => tab.id));
            if (!ids.has(record.current)) record.current = null;
            if (!ids.has(record.previous)) record.previous = null;
        }
        const space = spaces.find((entry) => entry.id === focus?.space);
        if (!space?.tabs.some((tab) => tab.id === focus?.tab)) return;
        const record = this.bySpace.get(space.id) ?? { current: null, previous: null };
        if (record.current !== focus.tab) {
            record.previous = record.current ?? (record.previous !== focus.tab ? record.previous : null);
            record.current = focus.tab;
        }
        this.bySpace.set(space.id, record);
    }

    previous(context) {
        const record = this.bySpace.get(context?.space);
        return record?.current === context?.tab ? record.previous : null;
    }
}

export class ShortcutActions {
    constructor(api) {
        this.api = api;
        this.tabs = new TabHistory();
    }

    observe() {
        this.tabs.observe(this.api.focused(), this.api.spaces());
    }

    sourceTab(context) {
        const space = this.api.spaces().find((entry) => entry.id === context?.space);
        const tab = space?.tabs.find((entry) => entry.id === context?.tab);
        if (!tab) throw new Error("The original tab is no longer available.");
        return { space, tab };
    }

    sourcePane(context) {
        this.sourceTab(context);
        const pane = this.api.panes().find((entry) => entry.pane === context?.pane && entry.tab === context.tab);
        if (!pane) throw new Error("The original pane is no longer in that tab.");
        return pane;
    }

    async focusTerminal(context, settle) {
        const terminal = context?.terminal;
        if (!terminal || !this.api.terminals().some((entry) => entry.address === terminal)) {
            throw new Error("The original terminal is no longer available.");
        }
        if (this.api.focused()?.terminal !== terminal) {
            this.api.run("pane.focus", { terminal });
            await settle();
        }
        if (this.api.focused()?.terminal !== terminal) {
            throw new Error("The original terminal could not be focused safely.");
        }
        return terminal;
    }

    async copyLine(context, settle) {
        const terminal = await this.focusTerminal(context, settle);
        try {
            this.api.run("terminal.select", { terminal, at: "cursor", mode: "line" });
            await settle();
            // Copy has no target argument. Recheck both target and selection after
            // the asynchronous native selection command before touching clipboard.
            if (this.api.focused()?.terminal !== terminal ||
                !this.api.terminals().find((entry) => entry.address === terminal)?.selection) {
                throw new Error("The terminal lost focus or could not select its current line.");
            }
            this.api.run("terminal.copy");
            // Let copying finish before clearing the selection it reads.
            await settle();
        } finally {
            this.api.run("terminal.clear_selection", { terminal });
        }
    }

    swap(context, target) {
        this.sourcePane(context);
        const other = this.api.panes().find((entry) => entry.pane === target && entry.tab === context.tab);
        if (!other || other.pane === context.pane) throw new Error("Choose another pane in the original tab.");
        this.api.run("pane.swap", { pane: context.pane, target: other.pane });
    }

    async execute(action, context, args, settle, writeClipboard) {
        try {
            // Leader dismissal and command state publication need a host turn.
            await settle();
            if (action === "paste") {
                await this.focusTerminal(context, settle);
                this.api.run("terminal.paste");
            } else if (action === "copy_line") {
                await this.copyLine(context, settle);
            } else if (action === "copy_cwd") {
                if (!context?.terminal || typeof context.cwd !== "string" || !context.cwd) {
                    throw new Error("The original terminal did not report a working directory.");
                }
                if (!this.api.terminals().some((entry) => entry.address === context.terminal)) {
                    throw new Error("The original terminal is no longer available.");
                }
                writeClipboard(context.cwd);
            } else if (action === "last_tab") {
                this.sourceTab(context);
                this.observe();
                const previous = this.tabs.previous(context);
                if (!previous) throw new Error("No previous tab in this space yet. Switch tabs once first.");
                this.api.run("tab.select", { id: previous });
                await settle();
                this.observe();
            } else if (action === "move_tab") {
                const { space } = this.sourceTab(context);
                if (!Number.isInteger(args?.index) || args.index < 1 || args.index > space.tabs.length) {
                    throw new Error(`Choose a tab position from 1 to ${space.tabs.length}.`);
                }
                this.api.run("tab.move", { id: context.tab, index: args.index });
            } else if (action === "swap_target") {
                this.swap(context, args?.target);
            } else if (action === "swap_prev" || action === "swap_next") {
                this.sourcePane(context);
                const panes = this.api.panes().filter((entry) => entry.tab === context.tab);
                if (panes.length < 2) throw new Error("This tab has only one pane.");
                const index = panes.findIndex((entry) => entry.pane === context.pane);
                const delta = action === "swap_prev" ? -1 : 1;
                this.swap(context, panes[(index + delta + panes.length) % panes.length].pane);
            } else {
                throw new Error("Unknown shortcut action.");
            }
            return true;
        } catch (error) {
            this.api.notify({ title: "Shortcut unavailable", body: String(error.message ?? error), level: "warning" });
            return false;
        }
    }
}
