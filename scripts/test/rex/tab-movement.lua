-- Run from the repository root: lua scripts/test/rex/tab-movement.lua
package.path = "rex/.config/rex/?.lua;" .. package.path
local picker = require("lib.session-picker")
local ctx = { session_id = "session:source", window_id = "window:b", client_id = "client:app", origin = "key" }
local function reset(choice, options)
    options = options or {}
    local moved, queued, views = {}, {}, 0
    local prompt
    rex = {
        call = function(method, args)
            if method == "session.view" then
                assert(args.session_id == ctx.session_id)
                views = views + 1
                local windows = {
                    { window_id = "window:a", label = "A" },
                    { window_id = "window:b", label = "B" },
                    { window_id = "window:c", label = "C" },
                }
                if options.stale and views > 1 then
                    windows = { windows[1], windows[3] }
                end
                return { active_window_id = "window:b", windows = windows }
            elseif method == "session.list" then
                return {
                    sessions = {
                        { session_id = ctx.session_id, label = "Current" },
                        { session_id = "session:dest", label = "Destination" },
                    },
                }
            end
            assert(method == "session.move_window" or method == "session.transfer_window")
            moved[#moved + 1] = { method = method, args = args }
            if options.fail then
                return nil, "conflict"
            end
            return { revision = 1 }
        end,
        ui = {
            pick = function(spec)
                prompt = spec
                return choice, choice and nil or "cancelled"
            end,
        },
        client = {
            queue = function(action, args)
                queued[#queued + 1] = { action = action, args = args }
            end,
        },
        log = function() end,
    }
    return moved, queued, function()
        return prompt
    end
end

assert(type(picker.move_tab) == "function", "missing native position picker")
assert(type(picker.transfer_tab) == "function", "missing native session picker")
local moved, queued, prompt = reset("position:1")
picker.move_tab(ctx)
assert(#prompt().items == 3 and #moved == 1)
assert(moved[1].method == "session.move_window" and moved[1].args.before_window_id == "window:a")
assert(moved[1].args.window_id == ctx.window_id and #queued == 0)
moved = reset("position:3")
picker.move_tab(ctx)
assert(#moved == 1 and moved[1].args.before_window_id == nil)
moved = reset("position:2")
picker.move_tab(ctx)
assert(#moved == 0, "same position must not change anything")
for _, selection in ipairs({ "position:99", "position:1" }) do
    moved = reset(selection, { stale = selection == "position:1" })
    assert(not pcall(picker.move_tab, ctx) and #moved == 0)
end
moved = reset(nil)
picker.move_tab(ctx)
assert(#moved == 0)
print("PASS: position picker moves to final one-based index, handles no-op, cancellation and stale IDs")

moved, queued, prompt = reset("session:dest")
picker.transfer_tab(ctx)
assert(#prompt().items == 1 and prompt().items[1].id == "session:dest")
assert(#moved == 1 and moved[1].method == "session.transfer_window")
assert(moved[1].args.session_id == ctx.session_id and moved[1].args.window_id == ctx.window_id)
assert(moved[1].args.to_session_id == "session:dest" and moved[1].args.focus == true)
assert(#queued == 1 and queued[1].action == "session.select" and queued[1].args.window_id == ctx.window_id)
for _, choice in ipairs({ "session:source", "session:unknown" }) do
    moved, queued = reset(choice)
    assert(not pcall(picker.transfer_tab, ctx) and #moved == 0 and #queued == 0)
end
moved, queued = reset(nil)
picker.transfer_tab(ctx)
assert(#moved == 0 and #queued == 0)
moved, queued = reset("session:dest", { fail = true })
assert(not pcall(picker.transfer_tab, ctx) and #moved == 1 and #queued == 0)
moved, queued = reset("session:dest", { stale = true })
assert(not pcall(picker.transfer_tab, ctx) and #moved == 0 and #queued == 0)
print("PASS: transfer uses stable session IDs, follows moved tab, never navigates on failure")
