-- Run from the repository root: lua scripts/test/rex/native-picker.lua
package.path = "rex/.config/rex/?.lua;" .. package.path
local picker = dofile("rex/.config/rex/lib/session-picker.lua")
local listing = "🪟 \27[36mproject\27[0m\tsession:existing\n"
    .. "📁 \27[33m~/project with spaces\27[0m\t/home/test/project with spaces\n"
local calls, queued, performed, view_calls, selected, prompt, cancel, missing, failure

local function reset()
    calls, queued, performed, view_calls = {}, {}, {}, {}
    selected, prompt = "session|session:existing", nil
    cancel, missing, failure = false, false, nil
    rex = {
        exec = function(argv)
            if argv[1] == "sleep" then
                return { ok = true, stdout = "" }
            elseif argv[1] == "zsh" and argv[2]:match("find%-session%-for%-directory%.sh$") then
                return { ok = true, stdout = "" }
            elseif argv[1] == "test" then
                assert(argv[2] == "-d")
                return { ok = not missing }
            end
            assert(argv[1]:match("/scripts/sesh/list%.sh$"))
            assert(argv[2] == "all")
            if failure == "list" then
                return nil, "fixture unavailable"
            end
            return { ok = true, stdout = listing }
        end,
        ui = {
            pick = function(options)
                prompt = options
                if cancel then
                    return nil, "cancelled"
                end
                return selected
            end,
        },
        call = function(method, args)
            if method == "session.view" then
                view_calls[#view_calls + 1] = args
                return { active_window_id = "window:active" }
            end
            calls[#calls + 1] = { method = method, args = args }
            if failure == "create" then
                return nil, "creation refused"
            end
            return {
                session_id = "session:created",
                initial_windows = { { window_id = "window:created" } },
            }
        end,
        client = {
            queue = function(action, args)
                queued[#queued + 1] = { action = action, args = args }
            end,
            perform = function(args)
                performed[#performed + 1] = args
                if failure == "perform" then
                    return nil, "not_supported: the client has no such action"
                end
                if failure == "refused" then
                    return nil, "refused: the person is typing"
                end
                if failure == "permanent" then
                    return nil, "not_found: no such window"
                end
                return { performed_by = args.client_id }
            end,
        },
        log = function() end,
    }
end

local items, targets = picker.items(listing .. listing .. "malformed\n")
assert(#items == 2, "deduplicate by kind and target")
assert(items[1].title == "project" and items[1].icon == "terminal")
assert(items[2].title == "project with spaces" and items[2].icon == "folder")
assert(targets[items[2].id].target == "/home/test/project with spaces")
assert(items[1].subtitle == "Existing Rex session")

local home = os.getenv("HOME") or ""
local path_rows = {
    { "/tmp/team/app/", "app", "/tmp/team/app/" },
    { "/", "/", "/" },
    { "/tmp/other/app", "app", "/tmp/other/app" },
}
if home ~= "" then
    path_rows[#path_rows + 1] = { home .. "/Projects/my app", "my app", "~/Projects/my app" }
    path_rows[#path_rows + 1] = { home, home:match("([^/]+)$") or "/", "~" }
    path_rows[#path_rows + 1] = { home .. "-other/app", "app", home .. "-other/app" }
end
local rows = { "🪟 /named/session\tsession:path-label" }
for _, row in ipairs(path_rows) do
    rows[#rows + 1] = "🔎 " .. row[1] .. "\t" .. row[1]
end
local path_items, path_targets = picker.items(table.concat(rows, "\n"))
assert(path_items[1].title == "/named/session", "preserve explicit session labels")
for index, row in ipairs(path_rows) do
    local item = path_items[index + 1]
    assert(item.title == row[2] and item.subtitle == row[3], "compact path labels: " .. row[1])
    assert(item.id == "directory|" .. row[1])
    assert(path_targets[item.id].target == row[1], "preserve absolute selection targets")
end
assert(path_items[2].id ~= path_items[4].id, "same folder names retain unique targets")
print("PASS: folder titles, home-relative subtitles, root, trailing slashes and unchanged targets")
local many = {}
for i = 1, 2001 do
    many[i] = "📁 folder\t/tmp/folder-" .. i
end
assert(#picker.items(table.concat(many, "\n")) == 2000, "respect native item limit")
print("PASS: ANSI parsing, malformed rows, deduplication and item limit")

local ctx = { client_id = "client:app", session_id = "session:current", block_id = "block:current" }

reset()
picker.run(ctx)
assert(prompt.title and #prompt.items == 2)
assert(#calls == 0)
-- An existing session has no window from creation, so the session's active
-- window is resolved and passed explicitly.
assert(#performed == 1 and #queued == 0)
assert(performed[1].action == "session.select")
assert(performed[1].args.session_id == "session:existing")
assert(performed[1].args.window_id == "window:active")
assert(performed[1].client_id == "client:app")
print("PASS: existing session asks the app to switch without creating anything")

reset()
selected = "directory|/home/test/project with spaces"
picker.run(ctx)
assert(#calls == 1 and calls[1].method == "session.create")
assert(calls[1].args.label == "project with spaces")
assert(calls[1].args.initial_windows[1].layout.block.options.cwd == "/home/test/project with spaces")
-- The window that was just created must be the one shown, not the app's guess.
assert(#performed == 1 and #queued == 0)
assert(performed[1].args.session_id == "session:created")
assert(performed[1].args.window_id == "window:created")
print("PASS: directory creates once in the correct cwd and shows the created window")

reset()
cancel = true
picker.run(ctx)
assert(#calls == 0 and #queued == 0 and #performed == 0)
print("PASS: cancellation has no side effects")

for _, kind in ipairs({ "list", "create", "missing", "unknown" }) do
    reset()
    failure = kind
    if kind == "create" or kind == "missing" then
        selected = "directory|/home/test/project with spaces"
    elseif kind == "unknown" then
        selected = "unrecognized"
    end
    missing = kind == "missing"
    local ok = pcall(picker.run, ctx)
    assert(not ok and #queued == 0, "failure must never queue selection: " .. kind)
    assert(#performed == 0, "failure must never switch the app: " .. kind)
end
print("PASS: list, directory, creation and unknown-selection errors fail closed")

-- A client that cannot perform is still asked through queue, so older Rex
-- versions keep their previous behaviour instead of losing the switch.
reset()
failure = "perform"
picker.run(ctx)
-- There is no point retrying a client that cannot perform: fall straight back.
assert(#performed == 1, "an unavailable perform is not retried")
assert(#queued == 1 and queued[1].action == "session.select")
assert(queued[1].args.session_id == "session:existing")
print("PASS: clients without perform fall back to queueing the switch")

-- A refusal that a retry might fix is retried, then reported rather than
-- silently queued, so a dropped switch stays visible.
reset()
failure = "refused"
picker.run(ctx)
assert(#performed == 3, "transient refusals are retried")
assert(#queued == 0, "a refused switch must not be queued behind the user's back")
print("PASS: transient refusals are retried without queueing")

-- An error that a retry cannot fix is reported at once and never queued.
reset()
failure = "permanent"
picker.run(ctx)
assert(#performed == 1, "a permanent error is not retried")
assert(#queued == 0, "a permanent error must not be queued behind the user's back")
print("PASS: permanent errors fail once without queueing")

-- Additional native actions use their own fixture API, never a live server.
local project_output, typed_name, exec_calls, views, skip_view, directory_missing
local function reset_actions()
    reset()
    exec_calls = {}
    project_output = home .. "/Projects/app/.git/\n" .. home .. "/Projects/tree/.git\n"
    typed_name = "My tab"
    directory_missing = false
    skip_view = false
    views = {
        first = { windows = { { window_id = "window:a", label = "Editor" } } },
        second = { windows = { { window_id = "window:b", label = "Editor" } } },
    }
    rex.exec = function(argv)
        exec_calls[#exec_calls + 1] = argv
        if argv[1] == "zsh" and argv[2]:match("find%-session%-for%-directory%.sh$") then
            return { ok = true, stdout = "" }
        elseif argv[1] == "test" then
            return { ok = not directory_missing }
        elseif argv[1] == "fd" then
            if failure == "projects" then
                return nil, "fd unavailable"
            end
            return { ok = true, stdout = project_output }
        end
        assert(argv[1] == "zsh" and argv[3] == "session" and argv[4] == "inspect")
        if skip_view and argv[5] == "session:second" then
            return { ok = false, stderr = "Session closed" }
        end
        return { ok = true, stdout = argv[5] == "session:first" and "first" or "second" }
    end
    rex.json = {
        decode = function(text)
            return views[text]
        end,
    }
    local create = rex.call
    rex.call = function(method, args)
        if method == "session.list" then
            return {
                sessions = {
                    { session_id = "session:first", label = "Same label" },
                    { session_id = "session:second", label = "Same label" },
                },
            }
        end
        return create(method, args)
    end
    rex.ui.input = function(options)
        assert(options.title and not options.prompt)
        if cancel then
            return nil, "cancelled"
        end
        return typed_name
    end
end

reset_actions()
local actions_ctx = { client_id = "client:app", session_id = "session:current", block_id = "block:current" }
selected = "directory|" .. home .. "/Projects/tree"
picker.projects(actions_ctx)
assert(prompt.allow_other and #prompt.items == 2)
assert(prompt.items[2].title == "tree")
assert(prompt.items[2].subtitle == (home ~= "" and "~/Projects/tree" or "/Projects/tree"))
assert(#calls == 1 and calls[1].args.label == "tree")
assert(#performed == 1 and performed[1].args.window_id == "window:created")
assert(exec_calls[2][1] == "fd")
assert(table.concat(exec_calls[2], " "):find("--hidden --no-ignore", 1, true))
print("PASS: project markers include hidden repositories and git worktrees")

reset_actions()
project_output = ""
selected = { text = "~/custom folder" }
picker.projects(actions_ctx)
assert(prompt.allow_other and #prompt.items == 0)
assert(calls[1].args.initial_windows[1].layout.block.options.cwd == home .. "/custom folder")
print("PASS: empty project list accepts a typed home-relative directory")

for _, problem in ipairs({ "cancel", "relative", "missing", "projects" }) do
    reset_actions()
    cancel = problem == "cancel"
    selected = problem == "relative" and { text = "relative/path" } or { text = "/gone" }
    directory_missing = problem == "missing"
    failure = problem
    local ok = pcall(picker.projects, actions_ctx)
    assert(ok == cancel, "unexpected project outcome: " .. problem)
    assert(#calls == 0 and #queued == 0 and #performed == 0)
end
print("PASS: project cancellation and discovery/path errors create nothing")

reset_actions()
selected = "window:b"
picker.tabs(actions_ctx)
assert(#prompt.items == 2 and prompt.items[1].subtitle == "Same label")
assert(#performed == 1)
assert(performed[1].args.session_id == "session:second")
assert(performed[1].args.window_id == "window:b")
assert(#calls == 0, "tab picker must not create or attach sessions")
print("PASS: native tabs select stable session/window IDs despite duplicate labels")

reset_actions()
skip_view = true
selected = "window:a"
picker.tabs(actions_ctx)
assert(#prompt.items == 1, "a session whose view fails is left out of the list")
assert(#performed == 1 and performed[1].args.window_id == "window:a")
reset_actions()
cancel = true
picker.tabs(actions_ctx)
assert(#performed == 0 and #calls == 0)
reset_actions()
selected = "window:unknown"
assert(not pcall(picker.tabs, actions_ctx) and #performed == 0)
print("PASS: tab inspection races, cancellation and unknown IDs fail safely")

reset_actions()
local opened = {}
local function open_tab(tab_ctx, name, command)
    opened[#opened + 1] = { ctx = tab_ctx, name = name, command = command }
    return { window_id = "window:new" }
end
local tab_ctx = { session_id = "session:current", block_id = "block:current" }
picker.named_tab(tab_ctx, open_tab)
assert(#opened == 1 and opened[1].ctx == tab_ctx and opened[1].name == "My tab")
cancel = true
picker.named_tab(tab_ctx, open_tab)
cancel = false
typed_name = "   "
picker.named_tab(tab_ctx, open_tab)
assert(#opened == 1)
typed_name = "No session"
assert(not pcall(picker.named_tab, nil, open_tab))
assert(not pcall(picker.named_tab, tab_ctx, function()
    return nil, "creation refused"
end))
print("PASS: native tab naming preserves context, cancellation and creation failures")

-- The scratchpad helpers create a window or a floating layer, then must tell
-- the app which window to show. A floating layer's window is not in its reply.
package.path = "rex/.config/rex/?.lua;" .. package.path
local scratchpad = dofile("rex/.config/rex/lib/scratchpad.lua")
local created_calls, created_performed, created_queued, created_exec, activation_blocked

local function reset_scratchpad()
    created_calls, created_performed, created_queued, created_exec = {}, {}, {}, {}
    activation_blocked = false
    rex = {
        call = function(method, args)
            created_calls[#created_calls + 1] = { method = method, args = args }
            if method == "session.new_window" then
                return { window_id = "window:tab", block_ids = { "block:tab" } }
            elseif method == "session.new_layer" then
                -- A layer reply names the layer and blocks, never the window.
                return { layer_id = "layer:float", block_ids = { "block:float" } }
            elseif method == "session.view" then
                return { active_window_id = "window:float" }
            end
            return nil, "unknown method"
        end,
        block = {
            call = function()
                return { foreground = { cwd = "/tmp" } }
            end,
        },
        client = {
            perform = function(args)
                created_performed[#created_performed + 1] = args
                if activation_blocked then
                    return nil, "timeout: the app defers client requests until this action returns"
                end
                return { performed_by = args.client_id }
            end,
            queue = function(action, args)
                created_queued[#created_queued + 1] = { action = action, args = args }
            end,
        },
        exec = function(argv)
            created_exec[#created_exec + 1] = argv
            return { ok = true, stdout = "" }
        end,
        log = function() end,
    }
end

local scratch_ctx = { client_id = "client:app", session_id = "session:current", block_id = "block:current" }

reset_scratchpad()
local tab, tab_err = scratchpad.open_tab(scratch_ctx, "named", nil)
assert(tab and not tab_err, "open_tab should succeed")
assert(created_calls[1].method == "session.new_window")
assert(#created_performed == 1, "open_tab must ask the app to switch")
assert(created_performed[1].args.session_id == "session:current")
assert(created_performed[1].args.window_id == "window:tab", "open_tab must name its new window")
print("PASS: open_tab shows the tab it created")

reset_scratchpad()
local layer = scratchpad.open_floating(scratch_ctx, "lazygit", "lazygit")
assert(layer, "open_floating should succeed")
assert(created_calls[1].method == "session.new_layer")
assert(#created_performed == 1, "open_floating must ask the app to switch")
assert(created_performed[1].args.window_id == "window:float", "open_floating must resolve the layer's window")
print("PASS: open_floating shows the floating pane's window")

-- Rune defers client.perform requests while a key/palette action is running.
for _, origin in ipairs({ "key", "palette" }) do
    local interactive_ctx = {
        client_id = "client:app",
        session_id = "session:current",
        block_id = "block:current",
        origin = origin,
    }
    for _, floating in ipairs({ true, false }) do
        reset_scratchpad()
        activation_blocked = true
        local created
        if floating then
            created = scratchpad.open_floating(interactive_ctx, "probe", "true")
        else
            created = scratchpad.open_tab(interactive_ctx, "probe", "true")
        end
        assert(created, "interactive creation should succeed")
        assert(#created_performed == 0, origin .. " must not wait for its own client")
        assert(#created_exec == 0, origin .. " must not sleep/retry activation")
        assert(#created_queued == 1 and created_queued[1].action == "session.select")
        assert(created_queued[1].args.session_id == "session:current")
        assert(created_queued[1].args.window_id == (floating and "window:float" or "window:tab"))
    end

    reset_scratchpad()
    rex.client.queue = function()
        error("queue unavailable")
    end
    local ok = require("lib.activate").select(interactive_ctx, "session:current", "window:tab")
    assert(not ok and #created_performed == 0, "queue failure must not fall back to a blocking perform")
end
print("PASS: key/palette floating and tab actions queue activation without timeout retries")

for _, origin in ipairs({ "api", "cli", "script", "event" }) do
    reset_scratchpad()
    local ok =
        require("lib.activate").select({ client_id = "client:app", origin = origin }, "session:current", "window:tab")
    assert(ok and #created_performed == 1 and #created_queued == 0, origin .. " retains acknowledged selection")
end
print("PASS: external callers keep acknowledged window selection")

local init = assert(io.open("rex/.config/rex/init.lua")):read("*a")
assert(init:find('rex.bind("ctrl+a>ctrl+o", "sesh_native")', 1, true))
assert(init:find('rex.bind("ctrl+a>o", "sesh_native")', 1, true))
assert(init:find('rex.bind("ctrl+a>alt+shift+o", "sesh_fzf")', 1, true))
assert(init:find('rex.bind("ctrl+a>alt+o", "sesh_gum")', 1, true))
assert(init:find('rex.bind("ctrl+a>tab", "sesh_tabs_native")', 1, true))
assert(init:find('rex.bind("ctrl+a>alt+tab", "sesh_tabs")', 1, true))
assert(not init:find("pcall(rex.ui", 1, true))
assert(not init:find("sesh_native_test", 1, true))
print("PASS: native primary shortcuts retain terminal fallbacks and direct prompt calls")

-- A nil macOS mapping must not fall through to a Linux-only action.
for _, entry in ipairs({
    { "rex/.config/rex/init.lua", "is_mac" },
    { "rex/.config/rex/lib/modes.lua", "IS_MAC" },
}) do
    local file = assert(io.open(entry[1]))
    local source = file:read("*a")
    file:close()
    local helper = assert(source:match("local function act%(mac, linux%)(.-)\nend"))
    for _, mac in ipairs({ true, false }) do
        local choose = assert(
            loadstring(
                "local " .. entry[2] .. " = " .. tostring(mac) .. "; return function(mac, linux) " .. helper .. " end"
            )
        )()
        assert(choose(nil, "linux-only") == (not mac and "linux-only" or nil))
        assert(choose("mac-action", "linux-action") == (mac and "mac-action" or "linux-action"))
    end
end
print("PASS: both platform selectors preserve nil on macOS and Linux action mappings")
