-- Run from the repository root; no real apps or compositor state are changed.
local config = "omarchy/.config/hypr/autostart.lua"
local classes = {
    [21] = "co.hyprlab.Hylki",
    [22] = "brave-browser",
    [11] = "com.mitchellh.ghostty",
    [1] = "slack",
    [2] = "vivaldi-stable",
    [13] = "dev.shuv.rex-rune",
}

local function scenario(restored)
    local hooks, launches, rules, windows = {}, {}, {}, {}
    if restored then
        windows[#windows + 1] = { class = classes[2] }
    end

    hl = {
        on = function(event, fn)
            hooks[event] = fn
        end,
        workspace_rule = function(rule)
            rules[tonumber(rule.workspace)] = rule.monitor
        end,
        get_windows = function()
            return windows
        end,
        exec_cmd = function(command, opts)
            local id = tonumber(opts.workspace:match("^(%d+) silent$"))
            assert(id and classes[id], "unexpected workspace: " .. tostring(opts.workspace))
            launches[#launches + 1] = { id = id, command = command }
            windows[#windows + 1] = { class = classes[id] }
        end,
    }
    o = {
        window = function(_match, _rules) end,
        launch = function(cmd)
            return "uwsm-app -- " .. cmd
        end,
        launch_on_start = function(command)
            assert(command == "hyprsunset")
        end,
    }

    dofile(config)
    hooks["hyprland.start"]()

    local expected = restored and { 21, 22, 11, 1, 13 } or { 21, 22, 11, 1, 2, 13 }
    assert(#launches == #expected, "expected " .. #expected .. " desktop apps to start, got " .. #launches)
    for i, id in ipairs(expected) do
        assert(launches[i].id == id, "desktop startup workspace order")
    end
    assert(launches[1].command:find("APPIMAGE_EXTRACT_AND_RUN=1", 1, true), "Hylki needs AppImage extraction")

    -- Repeated startup must not launch apps a second time.
    hooks["hyprland.start"]()
    assert(#launches == #expected, "repeated startup must not re-launch apps")

    -- Workspace rules bind each workspace to its physical monitor.
    assert(rules[1] == "eDP-1" and rules[2] == "eDP-1")
    assert(rules[11] == "desc:BNQ BenQ GW2480 ETD7L03841SL0" and rules[15] == "desc:BNQ BenQ GW2480 ETD7L03841SL0")
    assert(rules[21] == "desc:BNQ BenQ GW2480 C6K0150601Q" and rules[24] == "desc:BNQ BenQ GW2480 C6K0150601Q")
end

scenario(false)
scenario(true)
print("Autostart: desktop apps, restored-window skip, workspace rules, and repeated-start guard passed")
