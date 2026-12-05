// Small numeric prompts shared by keyboard and mouse selection. Number-to-id
// mappings are captured on entry so live pane changes cannot retarget a choice.
export class ActionDialog {
    constructor(mode, context, api) {
        this.mode = mode;
        this.context = context;
        this.input = "";
        this.error = "";
        const space = api.spaces().find((entry) => entry.id === context?.space);
        const tab = space?.tabs.find((entry) => entry.id === context?.tab);
        this.items = [];
        if (!tab) {
            this.error = "The original tab is no longer available.";
        } else if (mode === "move-tab") {
            this.title = "Move tab to position";
            this.items = space.tabs.map((entry, index) => ({
                number: index + 1,
                label: `${index + 1} · ${entry.name || "Tab"}${entry.id === context.tab ? " (current)" : ""}`,
            }));
        } else {
            this.title = "Swap pane with…";
            const panes = api.panes().filter((entry) => entry.tab === context.tab);
            if (!panes.some((entry) => entry.pane === context.pane)) {
                this.error = "The original pane is no longer in that tab.";
            } else {
                this.items = panes.map((entry, index) => ({
                    number: index + 1, target: entry.pane,
                    label: `${index + 1} · ${entry.name || entry.title || "Pane"}`,
                })).filter((entry) => entry.target !== context.pane);
                if (!this.items.length) this.error = "This tab has only one pane.";
            }
        }
        this.title = this.title ?? "Action unavailable";
    }

    choose(value, api) {
        const space = api.spaces().find((entry) => entry.id === this.context?.space);
        if (!space?.tabs.some((entry) => entry.id === this.context?.tab)) {
            this.error = "The original tab is no longer available.";
            return null;
        }
        const item = /^[1-9]\d*$/.test(value) && this.items.find((entry) => entry.number === Number(value));
        if (!item) {
            this.error = "Enter one of the listed numbers.";
            return null;
        }
        if (this.mode === "move-tab") {
            if (item.number > space.tabs.length) {
                this.error = "The tab list changed. Reopen this prompt.";
                return null;
            }
            return { kind: "shortcut", action: "move_tab", context: this.context, args: { index: item.number } };
        }
        const panes = api.panes().filter((entry) => entry.tab === this.context.tab);
        if (!panes.some((entry) => entry.pane === this.context.pane) ||
            !panes.some((entry) => entry.pane === item.target)) {
            this.error = "A selected pane moved or closed. Reopen this prompt.";
            return null;
        }
        return { kind: "shortcut", action: "swap_target", context: this.context, args: { target: item.target } };
    }

    key(key, api) {
        if (key === "escape" || key === "q") return "cancel";
        if (key === "enter") return this.choose(this.input, api);
        if (/^[0-9]$/.test(key) && this.input.length < 6) {
            this.input += key;
            this.error = "";
        } else if (key === "backspace") {
            this.input = this.input.slice(0, -1);
            this.error = "";
        }
        return null;
    }
}
