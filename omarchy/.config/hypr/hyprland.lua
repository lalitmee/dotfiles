-- Wispr Flow: starts it at login. Added by its installer, removed by its --uninstall.
hl.on("hyprland.start", function()
    hl.exec_cmd('"/home/lalitmee/.config/wispr-flow/hyprland-autostart"')
end)
-- Learn how to configure Hyprland: https://wiki.hypr.land/Configuring/Start/

-- Omarchy's bootstrap keeps path setup out of this user config.
dofile((os.getenv("OMARCHY_PATH") or "/usr/share/omarchy") .. "/default/hypr/bootstrap.lua")

-- Disable all Omarchy default bindings. Add your own in hypr/bindings.lua.
-- omarchy_default_bindings = false
--
-- Or disable only bindings for Omarchy's preinstalled apps/web apps while
-- keeping core window-manager bindings:
-- omarchy_preinstalled_bindings = false

-- Hyprland 0.56.2 crashes during cursor shape changes on this machine.
-- Skip Omarchy's temporary blank startup cursor and use the normal cursor.
package.loaded["default.hypr.startup-cursor"] = true

-- Load Omarchy defaults.
require("default.hypr.omarchy")

-- Put your personal overrides in these files. They're loaded after Omarchy's
-- defaults so package updates can improve the defaults without rewriting your
-- ~/.config/hypr files.
require("hypr.monitors")
require("hypr.input")
require("hypr.bindings")
require("hypr.looknfeel")
require("hypr.autostart")

-- Load settings written by OmaControl (omacontrol:managed).
-- It belongs above the toggles below: those turn the laptop
-- display off with a monitor rule, and a rule of ours read
-- afterwards would replace it and put the display back on.
require("hypr.omacontrol")

-- Toggle config flags dynamically.
require("default.hypr.toggles")

-- Add any other personal Hyprland configuration below.
-- o.window("qemu", { workspace = "5" })

-- Git hooks can briefly replace the files behind the Stow symlinks.
-- Use hyprctl reload after intentional config changes.
hl.config({ misc = { disable_autoreload = true } })

-- Load generated monitor rules last so they apply after the defaults and overrides.
do
    local path = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/hyprmoncfg-monitors.lua"
    local file = io.open(path, "r")
    if file then
        file:close()
        dofile(path)
    end
end

do
    local path = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/hyprmoncfg-monitors.lua"
    local file = io.open(path, "r")
    if file then
        file:close()
        dofile(path)
    end
end

do
    local path = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/hyprmoncfg-monitors.lua"
    local file = io.open(path, "r")
    if file then
        file:close()
        dofile(path)
    end
end

do
    local path = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/hyprmoncfg-monitors.lua"
    local file = io.open(path, "r")
    if file then
        file:close()
        dofile(path)
    end
end

do
    local path = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/hyprmoncfg-monitors.lua"
    local file = io.open(path, "r")
    if file then
        file:close()
        dofile(path)
    end
end

do
    local path = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/hyprmoncfg-monitors.lua"
    local file = io.open(path, "r")
    if file then
        file:close()
        dofile(path)
    end
end

do
    local path = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/hyprmoncfg-monitors.lua"
    local file = io.open(path, "r")
    if file then
        file:close()
        dofile(path)
    end
end

do
    local path = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/hyprmoncfg-monitors.lua"
    local file = io.open(path, "r")
    if file then
        file:close()
        dofile(path)
    end
end

do
    local path = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/hyprmoncfg-monitors.lua"
    local file = io.open(path, "r")
    if file then
        file:close()
        dofile(path)
    end
end

do
    local path = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/hyprmoncfg-monitors.lua"
    local file = io.open(path, "r")
    if file then
        file:close()
        dofile(path)
    end
end

do
    local path = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/hyprmoncfg-monitors.lua"
    local file = io.open(path, "r")
    if file then
        file:close()
        dofile(path)
    end
end

do
    local path = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/hyprmoncfg-monitors.lua"
    local file = io.open(path, "r")
    if file then
        file:close()
        dofile(path)
    end
end

do
    local path = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/hyprmoncfg-monitors.lua"
    local file = io.open(path, "r")
    if file then
        file:close()
        dofile(path)
    end
end

do
    local path = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/hyprmoncfg-monitors.lua"
    local file = io.open(path, "r")
    if file then
        file:close()
        dofile(path)
    end
end

do
    local path = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/hyprmoncfg-monitors.lua"
    local file = io.open(path, "r")
    if file then
        file:close()
        dofile(path)
    end
end

do
    local path = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/hyprmoncfg-monitors.lua"
    local file = io.open(path, "r")
    if file then
        file:close()
        dofile(path)
    end
end

do
    local path = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/hyprmoncfg-monitors.lua"
    local file = io.open(path, "r")
    if file then
        file:close()
        dofile(path)
    end
end

do
    local path = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/hyprmoncfg-monitors.lua"
    local file = io.open(path, "r")
    if file then
        file:close()
        dofile(path)
    end
end

do
    local path = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/hyprmoncfg-monitors.lua"
    local file = io.open(path, "r")
    if file then
        file:close()
        dofile(path)
    end
end

do
    local path = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/hyprmoncfg-monitors.lua"
    local file = io.open(path, "r")
    if file then
        file:close()
        dofile(path)
    end
end

do
    local path = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/hyprmoncfg-monitors.lua"
    local file = io.open(path, "r")
    if file then
        file:close()
        dofile(path)
    end
end

-- Added by hyprmoncfg: its generated monitor rules load last, so nothing before this can override the applied layout.
do
    local path = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/hyprmoncfg-monitors.lua"
    local file = io.open(path, "r")
    if file then
        file:close()
        dofile(path)
    end
end
