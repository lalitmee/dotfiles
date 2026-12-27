-- Run from the repository root; does not launch apps or alter the compositor.
local windows, launches, moves, toggles, hooks, binds, monitors = {}, {}, {}, {}, {}, {}, {}
hl = {
    on = function(event, fn)
        hooks[event] = fn
    end,
    get_windows = function()
        return windows
    end,
    get_monitors = function()
        return monitors
    end,
    exec_cmd = function(command, options)
        launches[#launches + 1] = { command, options }
    end,
    dispatch = function(action)
        action()
    end,
    dsp = {
        global = function()
            return function() end
        end,
        window = {
            move = function(options)
                return function()
                    moves[#moves + 1] = options
                end
            end,
        },
        workspace = {
            toggle_special = function(name)
                return function()
                    toggles[#toggles + 1] = name
                end
            end,
        },
    },
}
o = {
    bind_expressions = {},
    bind = function(key, _, action)
        binds[key] = action
    end,
    launch = function(command)
        return command
    end,
    launch_webapp = function(url)
        return url
    end,
}
o.rebind = o.bind
dofile("omarchy/.config/hypr/bindings.lua")
assert(#launches == 0, "configuration must not launch scratchpads")
for _, name in ipairs({
    "gemini",
    "chatgpt",
    "youtube",
    "spotify",
    "discord",
    "whatsapp",
    "zapfast",
    "files",
    "bitwarden",
}) do
    local before = #launches
    local action = toggle_app_scratchpad(name)
    assert(#launches == before + 1, name .. " must launch on first summon")
    if name == "files" then
        assert(launches[#launches][1] == "folio", "Files must launch Folio, not removed Nautilus")
    end
    hl.dispatch(action)
    assert(launches[#launches][2].workspace == "special:app-" .. name .. " silent")
    local count = #launches
    hl.dispatch(toggle_app_scratchpad(name))
    assert(#launches == count, "rapid summon must not duplicate launch")
end
local web = { class = "brave-chatgpt.com__-Default" }
hooks["window.open"](web)
assert(moves[#moves].workspace == "special:app-chatgpt")
windows = { web, { class = "chatgpt" }, { class = "antigravity" } }
local count, moved = #launches, #moves
binds["SUPER + CTRL + ALT + C"]()
assert(#launches == count and #moves == moved + 1, "adopt web only; leave desktop apps alone")
assert(moves[#moves].window == web and moves[#moves].follow == false)
assert(toggles[#toggles] == "app-chatgpt")
assert(binds["SUPER + Z"].menu == "scratchpads")
for _, app in ipairs({
    { name = "discord", key = "I", class = "brave-discord.com__channels_@me-Default" },
    { name = "whatsapp", key = "A", class = "brave-web.whatsapp.com__-Default" },
    { name = "zapfast", key = "P", class = "zapfast" },
    { name = "files", key = "F", class = "folio" },
    { name = "bitwarden", key = "B", class = "Bitwarden" },
}) do
    local window = { class = app.class }
    hooks["window.open"](window)
    assert(moves[#moves].workspace == "special:app-" .. app.name, "route new " .. app.name)
    windows = { window }
    local before = #launches
    binds["SUPER + CTRL + ALT + " .. app.key]()
    assert(#launches == before, "adopt existing " .. app.name)
    assert(moves[#moves].window == window)
    assert(toggles[#toggles] == "app-" .. app.name)
end
local menu_file = assert(io.open("omarchy/.config/omarchy/extensions/omarchy-menu.jsonc"))
local menu = menu_file:read("*a")
menu_file:close()
local bound_count = 0
for _ in pairs(binds) do
    bound_count = bound_count + 1
end
for _, app in ipairs({
    {
        name = "earstride",
        key = "L",
        class = "brave-earstride.lalitmee.com__-Default",
        url = "https://earstride.lalitmee.com",
    },
    {
        name = "expenses",
        key = "M",
        class = "brave-expenses.lalitmee.com__-Default",
        url = "https://expenses.lalitmee.com",
    },
    {
        name = "hackernews",
        key = "H",
        class = "brave-hn-revamped.vercel.app__-Default",
        url = "https://hn-revamped.vercel.app",
    },
    { name = "x", key = "X", class = "brave-x.com__-Default", url = "https://x.com/" },
    { name = "youtubevideo", key = "U", class = "brave-youtube.com__-Default", url = "https://youtube.com/" },
    { name = "keep", key = "K", class = "brave-keep.google.com__-Default", url = "https://keep.google.com" },
    { name = "tasks", key = "J", class = "brave-tasks.google.com__-Default", url = "https://tasks.google.com" },
    {
        name = "notebook",
        key = "N",
        class = "brave-notebook.google.com__-Default",
        url = "https://notebook.google.com",
    },
    { name = "photos", key = "O", class = "brave-photos.google.com__-Default", url = "https://photos.google.com/" },
}) do
    windows = {}
    local before = #launches
    binds["SUPER + CTRL + ALT + " .. app.key]()
    assert(#launches == before + 1 and launches[#launches][1] == app.url, "launch " .. app.name)
    assert(launches[#launches][2].workspace == "special:app-" .. app.name .. " silent")
    hl.dispatch(toggle_app_scratchpad(app.name))
    assert(#launches == before + 1, "rapid summon must not duplicate " .. app.name)
    local window = { class = app.class }
    hooks["window.open"](window)
    assert(moves[#moves].workspace == "special:app-" .. app.name, "route new " .. app.name)
    windows = { window }
    binds["SUPER + CTRL + ALT + " .. app.key]()
    assert(#launches == before + 1 and moves[#moves].window == window, "adopt existing " .. app.name)
    assert(toggles[#toggles] == "app-" .. app.name)
    assert(menu:find('"scratchpads.' .. app.name .. '"', 1, true), "menu entry for " .. app.name)
    assert(menu:find('toggle_app_scratchpad(\\"' .. app.name .. '\\")', 1, true), "menu action for " .. app.name)
end
assert(bound_count == 26, "all scratchpad keybindings must be unique")
count = #launches
toggle_app_scratchpad("unknown")
assert(#launches == count, "unknown names must do nothing")
assert(type(hooks["window.close"]) == "function", "closing the last app window must dismiss its scratchpad")
local workspace = { name = "special:app-keep", windows = 1 }
local dismissed = 0
local monitor = {
    active_special_workspace = workspace,
    set_special_workspace = function(self, target)
        assert(target == nil, "dismiss without opening a replacement workspace")
        self.active_special_workspace = nil
        dismissed = dismissed + 1
    end,
}
monitors = { monitor }
local closing = { workspace = workspace, mapped = true }
windows = { closing }
hooks["window.close"](closing)
assert(dismissed == 1, "dismiss the last window even while stale workspace counts still include it")
monitor.active_special_workspace = workspace
local remaining = { workspace = workspace, mapped = true }
windows = { closing, remaining }
hooks["window.close"](closing)
assert(dismissed == 1, "keep scratchpads containing another mapped window visible")
remaining.mapped = false
hooks["window.close"](closing)
assert(dismissed == 2, "unmapped windows must not keep a scratchpad visible")
windows = {}
hooks["window.close"](closing)
assert(dismissed == 2, "never reopen an already hidden scratchpad")
monitor.active_special_workspace = { name = "special:qconsole" }
hooks["window.close"](closing)
assert(dismissed == 2, "leave unrelated special workspaces alone")
monitor.active_special_workspace = { name = "special:app-unknown" }
hooks["window.close"](closing)
assert(dismissed == 2, "leave unconfigured app workspaces alone")
monitor.active_special_workspace = workspace
local unrelated = { workspace = { name = "13" }, mapped = true }
windows = { remaining, unrelated }
remaining.mapped = true
hooks["window.close"](unrelated)
assert(dismissed == 2, "closing a normal window must not dismiss a populated scratchpad on another monitor")
print("Scratchpads: launch, routing, adoption, bindings, and last-window dismissal passed")
