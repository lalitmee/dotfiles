import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

const root = new URL("../../../", import.meta.url);
const base = new URL("herdr-app/.config/herdr-app/", root);
const read = (path) => readFileSync(new URL(path, base), "utf8");
const load = (source) => import(`data:text/javascript;base64,${Buffer.from(source).toString("base64")}`);
const { ShortcutActions, TabHistory } = await load(read("mods/tmux-bridge/shortcuts.js"));
const { ActionDialog } = await load(read("mods/tmux-leader/dialogs.js"));
const modesSource = read("mods/tmux-leader/modes.js")
    .replace('import { home } from "herdr";', 'const home = () => "/tmp";').replace("export const MODES", "const MODES");
const MODES = new Function(`${modesSource}; return MODES;`)();
const clone = (value) => structuredClone(value);
const context = { space: "s1", tab: "t1", pane: "p1", terminal: "term1", cwd: "/work/a directory" };
const space = (id, ...tabs) => ({ id, tabs: tabs.map((id) => ({ id, name: id })) });

function fixture() {
    const state = {
        focus: clone(context), spaces: [space("s1", "t1", "t2", "t3"), space("s2", "u1", "u2")],
        panes: [
            { pane: "p1", tab: "t1", terminal: "term1", title: "one" },
            { pane: "p2", tab: "t1", terminal: "term2", title: "two" },
            { pane: "p3", tab: "t1", terminal: "term3", title: "three" },
            { pane: "outside", tab: "t2", terminal: "term4", title: "other tab" },
        ],
        terms: [1, 2, 3, 4].map((id) => ({ address: `term${id}`, selection: null })),
        clipboard: "untouched", allowFocus: true,
    };
    const calls = [], notices = [], pending = [];
    const api = {
        focused: () => state.focus, spaces: () => state.spaces, panes: () => state.panes,
        terminals: () => state.terms, notify: (notice) => notices.push(notice),
        run(name, args = {}) {
            calls.push({ name, args: clone(args) });
            pending.push(() => {
                if (name === "pane.focus" && state.allowFocus) state.focus.terminal = args.terminal;
                if (name === "terminal.select") {
                    state.terms.find((term) => term.address === args.terminal).selection = { start: { row: 4, col: 0 }, end: { row: 4, col: 9 } };
                }
                if (name === "terminal.clear_selection") {
                    const term = state.terms.find((term) => term.address === args.terminal);
                    if (term) term.selection = null;
                }
                if (name === "terminal.copy") {
                    assert.ok(state.terms.find((term) => term.address === state.focus.terminal)?.selection);
                    state.clipboard = "selected native line";
                }
                if (name === "tab.select") state.focus.tab = args.id;
                if (name === "tab.move") {
                    const tabs = state.spaces.find((entry) => entry.tabs.some((tab) => tab.id === args.id)).tabs;
                    const index = tabs.findIndex((entry) => entry.id === args.id);
                    const [tab] = tabs.splice(index, 1);
                    tabs.splice(args.index - 1, 0, tab);
                }
            });
        },
    };
    const settle = async () => { while (pending.length) pending.shift()(); };
    const write = (text) => { state.clipboard = text; };
    const shortcuts = new ShortcutActions(api);
    const execute = async (action, args = {}, source = context, customSettle = settle) => {
        const result = await shortcuts.execute(action, source, args, customSettle, write);
        await settle();
        return result;
    };
    return { api, state, calls, notices, settle, shortcuts, execute };
}

test("last-tab history ignores pane changes and keeps independent per-space pairs", () => {
    const history = new TabHistory();
    const spaces = [space("s1", "t1", "t2"), space("s2", "u1", "u2")];
    history.observe(context, spaces);
    history.observe({ ...context, pane: "p2" }, spaces);
    assert.equal(history.previous(context), null);
    history.observe({ ...context, tab: "t2" }, spaces);
    assert.equal(history.previous({ ...context, tab: "t2" }), "t1");
    history.observe({ space: "s2", tab: "u1" }, spaces);
    history.observe({ space: "s2", tab: "u2" }, spaces);
    history.observe({ ...context, tab: "t2" }, spaces);
    assert.equal(history.previous({ ...context, tab: "t2" }), "t1");
    assert.equal(history.previous({ space: "s2", tab: "u2" }), "u1");
});

test("last-tab action alternates repeatedly rather than walking pane history", async () => {
    const f = fixture();
    f.shortcuts.observe();
    f.state.focus.tab = "t2";
    f.shortcuts.observe();
    assert.equal(await f.execute("last_tab", {}, clone(f.state.focus)), true);
    assert.equal(f.state.focus.tab, "t1");
    assert.equal(await f.execute("last_tab", {}, clone(f.state.focus)), true);
    assert.equal(f.state.focus.tab, "t2");
});

test("closed tabs/spaces and stale source contexts are pruned safely", async () => {
    const f = fixture();
    f.shortcuts.observe();
    f.state.focus.tab = "t2";
    f.shortcuts.observe();
    f.state.spaces[0].tabs = [{ id: "t1" }];
    f.state.focus.tab = "t1";
    f.shortcuts.observe();
    assert.equal(f.shortcuts.tabs.previous(context), null);
    assert.equal(await f.execute("last_tab"), false);
    f.state.spaces = [];
    f.shortcuts.observe();
    assert.equal(f.shortcuts.tabs.bySpace.size, 0);
    assert.equal(await f.execute("move_tab", { index: 1 }), false);
    assert.equal(f.calls.length, 0);
});

test("paste targets the captured terminal and waits for native focus publication", async () => {
    const f = fixture();
    f.state.focus.terminal = "term2";
    assert.equal(await f.execute("paste"), true);
    assert.deepEqual(f.calls, [
        { name: "pane.focus", args: { terminal: "term1" } },
        { name: "terminal.paste", args: {} },
    ]);
});

test("failed focus/missing terminal never paste into a fallback terminal", async () => {
    const f = fixture();
    f.state.focus.terminal = "term2";
    f.state.allowFocus = false;
    assert.equal(await f.execute("paste"), false);
    f.state.terms = [];
    assert.equal(await f.execute("copy_line"), false);
    assert.equal(f.calls.some((call) => ["terminal.paste", "terminal.copy"].includes(call.name)), false);
    assert.equal(f.state.clipboard, "untouched");
});

test("copy-line waits for selection and copy before targeted cleanup", async () => {
    const f = fixture();
    assert.equal(await f.execute("copy_line"), true);
    assert.equal(f.state.clipboard, "selected native line");
    assert.equal(f.state.terms[0].selection, null);
    assert.deepEqual(f.calls, [
        { name: "terminal.select", args: { terminal: "term1", at: "cursor", mode: "line" } },
        { name: "terminal.copy", args: {} },
        { name: "terminal.clear_selection", args: { terminal: "term1" } },
    ]);
});

test("focus changes during native line selection cannot copy another terminal", async () => {
    const f = fixture();
    const settle = async () => {
        await f.settle();
        if (f.state.terms[0].selection) f.state.focus.terminal = "term2";
    };
    assert.equal(await f.execute("copy_line", {}, context, settle), false);
    assert.equal(f.state.clipboard, "untouched");
    assert.equal(f.state.terms[0].selection, null);
    assert.equal(f.calls.some((call) => call.name === "terminal.copy"), false);
});

test("copy-directory uses captured cwd verbatim, not shell interpolation or the new focus", async () => {
    const f = fixture();
    f.state.focus.cwd = "/different/place";
    const source = { ...context, cwd: "/work/spaces 'quotes' $(not-a-command)" };
    assert.equal(await f.execute("copy_cwd", {}, source), true);
    assert.equal(f.state.clipboard, source.cwd);
    assert.deepEqual(f.calls, []);
    assert.equal(await f.execute("copy_cwd", {}, { ...context, cwd: null }), false);
    assert.equal(f.state.clipboard, source.cwd);
});

test("tab movement uses the original explicit tab id and validates 1-based bounds", async () => {
    const f = fixture();
    f.state.focus.tab = "t2";
    assert.equal(await f.execute("move_tab", { index: 3 }), true);
    assert.deepEqual(f.state.spaces[0].tabs.map((tab) => tab.id), ["t2", "t3", "t1"]);
    assert.deepEqual(f.calls[0], { name: "tab.move", args: { id: "t1", index: 3 } });
    for (const index of [0, -1, 4, 1.2, "2", NaN]) assert.equal(await f.execute("move_tab", { index }), false);
    assert.equal(f.calls.length, 1);
});

test("previous/next pane swaps wrap within the original tab", async () => {
    const f = fixture();
    assert.equal(await f.execute("swap_prev"), true);
    assert.equal(await f.execute("swap_next"), true);
    assert.deepEqual(f.calls, [
        { name: "pane.swap", args: { pane: "p1", target: "p3" } },
        { name: "pane.swap", args: { pane: "p1", target: "p2" } },
    ]);
    assert.equal(await f.execute("swap_target", { target: "outside" }), false);
    assert.equal(await f.execute("swap_target", { target: "p1" }), false);
    f.state.panes = [f.state.panes[0]];
    assert.equal(await f.execute("swap_next"), false);
    f.state.panes = [];
    assert.equal(await f.execute("swap_target", { target: "p2" }), false);
    assert.equal(f.calls.length, 2);
});

test("tab prompt supports multi-digit input, backspace, cancellation and invalid values", () => {
    const f = fixture();
    f.state.spaces[0] = space("s1", ...Array.from({ length: 12 }, (_, i) => `t${i + 1}`));
    const dialog = new ActionDialog("move-tab", context, f.api);
    assert.equal(dialog.key("enter", f.api), null);
    assert.match(dialog.error, /listed numbers/);
    for (const key of ["1", "3", "backspace", "2"]) dialog.key(key, f.api);
    assert.equal(dialog.key("enter", f.api).args.index, 12);
    assert.equal(dialog.key("q", f.api), "cancel");
    assert.equal(dialog.choose("01", f.api), null);
    assert.equal(dialog.choose("2.5", f.api), null);
    for (const key of "999999999999") dialog.key(key, f.api);
    assert.equal(dialog.input.length, 6);
});

test("pane picker freezes numbered ids; closed/reparented targets never retarget", () => {
    const f = fixture();
    const dialog = new ActionDialog("swap-pane", context, f.api);
    assert.deepEqual(dialog.items.map((item) => [item.number, item.target]), [[2, "p2"], [3, "p3"]]);
    f.state.panes.reverse();
    assert.equal(dialog.choose("2", f.api).args.target, "p2");
    f.state.panes.find((pane) => pane.pane === "p2").tab = "t2";
    assert.equal(dialog.choose("2", f.api), null);
    assert.match(dialog.error, /moved or closed/);
    f.state.spaces = [];
    assert.equal(dialog.choose("3", f.api), null);
});

test("empty/single-pane prompts and shrinking tab bounds fail without actions", () => {
    const f = fixture();
    f.state.panes = [f.state.panes[0]];
    const single = new ActionDialog("swap-pane", context, f.api);
    assert.match(single.error, /only one pane/);
    assert.equal(single.choose("1", f.api), null);
    const move = new ActionDialog("move-tab", context, f.api);
    f.state.spaces[0].tabs.pop();
    assert.equal(move.choose("3", f.api), null);
    assert.match(move.error, /list changed/);
    const missing = new ActionDialog("move-tab", null, f.api);
    assert.match(missing.error, /no longer available/);
});

function element() {
    const target = { children: [] };
    const proxy = new Proxy(target, { get(object, key) {
        if (key === "children") return (children) => { object.children.push(...children); return proxy; };
        return (...args) => { if (key === "child") object.children.push(args[0]); return proxy; };
    } });
    return proxy;
}

function leaderFixture(mode = "prefix") {
    const f = fixture();
    const jobs = [], closed = [], tasks = [];
    const host = {
        View: class {}, div: element, v_flex: element, h_flex: element, MODES, ActionDialog,
        checking: () => false, closeOverlay: (id) => closed.push(id), exec: async () => {},
        props: () => ({ overlay: "our-leader" }), run: f.api.run,
        setShared: (_key, job) => jobs.push(job), theme: () => ({}), spaces: f.api.spaces, panes: f.api.panes,
    };
    const source = read("mods/tmux-leader/main.js").replace(/^import .*;\n/gm, "").replace("export default class", "return class");
    const Leader = new Function(...Object.keys(host), source)(...Object.values(host));
    const view = new Leader();
    const cx = {
        focus_handle: () => ({ focus() {} }), timer: { after() {} }, notify() {}, stop_propagation() {},
        spawn: (callback) => { tasks.push(callback(cx)); },
    };
    view.init({ mode, context: clone(context), terminal: context.terminal }, cx);
    const key = (value) => view.onKeyDown({ key: value, keystroke: value, key_char: value.length === 1 ? value : undefined }, cx);
    return { ...f, view, cx, jobs, closed, tasks, key };
}

test("leader routes clipboard/last-tab/swap bindings with the original captured context", async () => {
    for (const [key, action] of [["]", "paste"], ["y", "copy_line"], ["Y", "copy_cwd"], ["a", "last_tab"], ["{", "swap_prev"], ["}", "swap_next"]]) {
        const f = leaderFixture();
        f.state.focus = { ...context, terminal: "term2", tab: "t2" };
        f.key(key);
        await Promise.all(f.tasks);
        assert.equal(f.jobs[0].action, action);
        assert.deepEqual(f.jobs[0].context, context);
        assert.deepEqual(f.closed, ["our-leader"]);
    }
});

test("direct action dialogs initialize and render without changing tabs/panes", () => {
    for (const mode of ["move-tab", "swap-pane"]) {
        const f = leaderFixture(mode);
        assert.equal(f.view.dialog.mode, mode);
        f.view.render();
        assert.deepEqual(f.calls, []);
        assert.deepEqual(f.jobs, []);
    }
});

test("leader q opens a picker, not the old close fallback; submit/cancel are safe", async () => {
    const f = leaderFixture();
    f.key("q");
    await Promise.all(f.tasks);
    assert.equal(f.view.dialog.mode, "swap-pane");
    assert.equal(f.closed.length, 0);
    f.view.render();
    f.key("2");
    f.key("enter");
    assert.equal(f.jobs[0].args.target, "p2");
    assert.deepEqual(f.closed, ["our-leader"]);
    const cancelled = leaderFixture();
    cancelled.key(".");
    await Promise.all(cancelled.tasks);
    cancelled.key("escape");
    assert.equal(cancelled.jobs.length, 0);
    assert.deepEqual(cancelled.closed, ["our-leader"]);
});

function bridgeFixture() {
    const f = fixture();
    const ticks = [], tasks = [], overlays = [];
    let job = null;
    const host = {
        View: class {}, div: element, ShortcutActions,
        checking: () => false, focused: f.api.focused, spaces: f.api.spaces,
        panes: f.api.panes, terminals: f.api.terminals, run: f.api.run, notify: f.api.notify,
        shared: () => job, nextCommand: () => new Promise(() => {}), openOverlay: (spec) => overlays.push(spec),
    };
    const source = read("mods/tmux-bridge/main.js").replace(/^import .*;\n/gm, "").replace("export default class", "return class");
    const Bridge = new Function(...Object.keys(host), source)(...Object.values(host));
    const cx = {
        timer: {
            every: (_ms, callback) => ticks.push(() => callback(cx)),
            after: (_ms, callback) => f.settle().then(() => callback(cx)),
        },
        spawn: (callback) => tasks.push(callback(cx)),
        write_to_clipboard: (text) => { f.state.clipboard = text; },
    };
    const bridge = new Bridge();
    bridge.init({}, cx);
    return { ...f, bridge, cx, ticks, tasks, overlays, setJob: (value) => { job = value; } };
}

test("bridge prompt commands capture source context before opening a dialog", async () => {
    const f = bridgeFixture();
    await f.bridge.dispatch("move_tab_prompt", f.cx);
    await f.bridge.dispatch("swap_pane_prompt", f.cx);
    assert.deepEqual(f.overlays.map((entry) => entry.props.mode), ["move-tab", "swap-pane"]);
    assert.deepEqual(f.overlays[0].props.context, context);
});

test("bridge records tab history even when its 1px view is not rendered", async () => {
    const f = bridgeFixture();
    assert.equal(f.bridge.shortcuts.tabs.bySpace.get("s1")?.current, "t1");
    f.state.focus.tab = "t2";
    f.ticks[0]();
    assert.equal(f.bridge.shortcuts.tabs.previous(f.state.focus), "t1");
    await f.bridge.dispatch("last_tab", f.cx);
    assert.equal(f.state.focus.tab, "t1");
});

test("bridge consumes captured shortcut jobs without a render and serializes native actions", async () => {
    const f = bridgeFixture();
    f.setJob({ kind: "shortcut", nonce: "new-job", action: "copy_cwd", context });
    f.ticks[0]();
    await Promise.all(f.tasks.slice(1));
    assert.equal(f.state.clipboard, context.cwd);
    await Promise.all([
        f.bridge.executeShortcut("copy_line", context, {}, f.cx),
        f.bridge.executeShortcut("paste", context, {}, f.cx),
    ]);
    await f.settle();
    const names = f.calls.map((entry) => entry.name);
    assert.ok(names.indexOf("terminal.clear_selection") < names.indexOf("terminal.paste"));
});

test("new shortcuts have unique keys, keep existing history/navigation, and add Linux select-all", () => {
    const prefix = MODES.prefix.items;
    assert.equal(new Set(prefix.map((entry) => entry.key)).size, prefix.length);
    for (const key of ["]", "y", "Y", "a", ".", "q", "{", "}"]) assert.ok(prefix.some((entry) => entry.key === key));
    assert.equal(prefix.find((entry) => entry.key === ";").action, "history_back");
    assert.equal(prefix.find((entry) => entry.key === "j").cmd, "pane.go");
    assert.equal(prefix.find((entry) => entry.key === "J").kind, "resize_enter");
    assert.equal(prefix.find((entry) => entry.key === "r").mode, "resize");
    const config = JSON.parse(read("keys.json"));
    assert.equal(config.terminal["ctrl-shift-a"], "terminal.select_all");
    assert.equal(config.global["alt-,"], "tmux-bridge.history_back");
    assert.equal(config.global["alt-."], "tmux-bridge.history_forward");
    assert.equal(config.global["alt-shift-h"], "pane.swap:left");
});
