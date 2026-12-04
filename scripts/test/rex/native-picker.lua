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
            if argv[1] == "test" then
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
assert(items[2].title == "~/project with spaces" and items[2].icon == "folder")
assert(targets[items[2].id].target == "/home/test/project with spaces")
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

local init = assert(io.open("rex/.config/rex/init.lua")):read("*a")
assert(init:find('rex.bind("ctrl+a>ctrl+o", "sesh_native")', 1, true))
assert(init:find('rex.bind("ctrl+a>o", "sesh_fzf")', 1, true))
assert(init:find('rex.bind("ctrl+a>alt+o", "sesh_gum")', 1, true))
assert(not init:find("sesh_native_test", 1, true))
print("PASS: native, fzf and gum use the intended shortcuts without test bindings")
