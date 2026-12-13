-- Run from the repository root: lua scripts/test/rex/native-picker.lua
local picker = dofile("rex/.config/rex/lib/session-picker.lua")
local listing = "🪟 \27[36mproject\27[0m\tsession:existing\n"
    .. "📁 \27[33m~/project with spaces\27[0m\t/home/test/project with spaces\n"
local calls, queued, selected, prompt, cancel, missing, failure

local function reset()
    calls, queued, selected, prompt = {}, {}, "session|session:existing", nil
    cancel, missing, failure = false, false, nil
    rex = {
        exec = function(argv)
            if argv[1] == "zsh" and argv[2]:match("find%-session%-for%-directory%.sh$") then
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
            calls[#calls + 1] = { method = method, args = args }
            if failure == "create" then
                return nil, "creation refused"
            end
            return { session_id = "session:created" }
        end,
        client = {
            queue = function(action, args)
                queued[#queued + 1] = { action = action, args = args }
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

reset()
picker.run()
assert(prompt.title and #prompt.items == 2)
assert(#calls == 0 and #queued == 1)
assert(queued[1].action == "session.select")
assert(queued[1].args.session_id == "session:existing")
print("PASS: existing session queues local selection without creation or CLI switching")

reset()
selected = "directory|/home/test/project with spaces"
picker.run()
assert(#calls == 1 and calls[1].method == "session.create")
assert(calls[1].args.label == "project with spaces")
assert(calls[1].args.initial_windows[1].layout.block.options.cwd == "/home/test/project with spaces")
assert(#queued == 1 and queued[1].args.session_id == "session:created")
print("PASS: directory creates once in the correct cwd and queues the new session")

reset()
cancel = true
picker.run()
assert(#calls == 0 and #queued == 0)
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
    local ok = pcall(picker.run)
    assert(not ok and #queued == 0, "failure must never queue selection: " .. kind)
end
print("PASS: list, directory, creation and unknown-selection errors fail closed")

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
selected = "directory|" .. home .. "/Projects/tree"
picker.projects()
assert(prompt.allow_other and #prompt.items == 2)
assert(prompt.items[2].title == "tree")
assert(prompt.items[2].subtitle == (home ~= "" and "~/Projects/tree" or "/Projects/tree"))
assert(#calls == 1 and calls[1].args.label == "tree")
assert(#queued == 1 and queued[1].args.session_id == "session:created")
assert(exec_calls[2][1] == "fd")
assert(table.concat(exec_calls[2], " "):find("--hidden --no-ignore", 1, true))
print("PASS: project markers include hidden repositories and git worktrees")

reset_actions()
project_output = ""
selected = { text = "~/custom folder" }
picker.projects()
assert(prompt.allow_other and #prompt.items == 0)
assert(calls[1].args.initial_windows[1].layout.block.options.cwd == home .. "/custom folder")
print("PASS: empty project list accepts a typed home-relative directory")

for _, problem in ipairs({ "cancel", "relative", "missing", "projects" }) do
    reset_actions()
    cancel = problem == "cancel"
    selected = problem == "relative" and { text = "relative/path" } or { text = "/gone" }
    directory_missing = problem == "missing"
    failure = problem
    local ok = pcall(picker.projects)
    assert(ok == cancel, "unexpected project outcome: " .. problem)
    assert(#calls == 0 and #queued == 0)
end
print("PASS: project cancellation and discovery/path errors create nothing")

reset_actions()
selected = "window:b"
picker.tabs()
assert(#prompt.items == 2 and prompt.items[1].subtitle == "Same label")
assert(#queued == 1 and queued[1].args.session_id == "session:second")
assert(queued[1].args.window_id == "window:b")
assert(#calls == 0, "tab picker must not create or attach sessions")
print("PASS: native tabs select stable session/window IDs despite duplicate labels")

reset_actions()
skip_view = true
selected = "window:a"
picker.tabs()
assert(#prompt.items == 1 and queued[1].args.window_id == "window:a")
reset_actions()
cancel = true
picker.tabs()
assert(#queued == 0 and #calls == 0)
reset_actions()
selected = "window:unknown"
assert(not pcall(picker.tabs) and #queued == 0)
print("PASS: tab inspection races, cancellation and unknown IDs fail safely")

reset_actions()
local opened = {}
local function open_tab(ctx, name, command)
    opened[#opened + 1] = { ctx = ctx, name = name, command = command }
    return { window_id = "window:new" }
end
local ctx = { session_id = "session:current", block_id = "block:current" }
picker.named_tab(ctx, open_tab)
assert(#opened == 1 and opened[1].ctx == ctx and opened[1].name == "My tab")
cancel = true
picker.named_tab(ctx, open_tab)
cancel = false
typed_name = "   "
picker.named_tab(ctx, open_tab)
assert(#opened == 1)
typed_name = "No session"
assert(not pcall(picker.named_tab, nil, open_tab))
assert(not pcall(picker.named_tab, ctx, function()
    return nil, "creation refused"
end))
print("PASS: native tab naming preserves context, cancellation and creation failures")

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
