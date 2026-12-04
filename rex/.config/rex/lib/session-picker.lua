local M = {}
local HOME = os.getenv("HOME") or ""

-- Reuse the same session/zoxide rows as fzf and gum, without ANSI in the UI.
function M.items(output)
    local items, targets, seen = {}, {}, {}
    for line in output:gmatch("[^\r\n]+") do
        local clean = line:gsub("\27%[[%d;]*m", "")
        local display, target = clean:match("^(.-)\t(.+)$")
        if display and target then
            local kind
            if display:sub(1, #"🪟 ") == "🪟 " then
                kind = "session"
            elseif display:sub(1, #"📁 ") == "📁 " or display:sub(1, #"🔎 ") == "🔎 " then
                kind = "directory"
            end
            if kind then
                local id = kind .. "|" .. target
                if not seen[id] and #items < 2000 then
                    seen[id] = true
                    targets[id] = { kind = kind, target = target }
                    items[#items + 1] = {
                        id = id,
                        title = display:gsub("^%S+%s+", ""),
                        subtitle = kind == "session" and "Existing Rex session" or target,
                        icon = kind == "session" and "terminal" or "folder",
                        detail = kind == "session" and "Switch" or "Create session",
                    }
                end
            end
        end
    end
    return items, targets
end

function M.run()
    local listing, err = rex.exec({ HOME .. "/.config/rex/scripts/sesh/list.sh", "all" }, { timeout = 5 })
    if not listing or not listing.ok then
        error("Could not load the session/zoxide list: " .. tostring(err or (listing and listing.stderr)), 0)
    end
    local items, targets = M.items(listing.stdout or "")
    if #items == 0 then
        rex.log("warn", "No Rex sessions or zoxide directories were found")
        return
    end

    -- Must run directly inside a key-bound action, not pcall or rex do:
    -- the returned client action retains the original local invocation.
    local picked, why, detail = rex.ui.pick({
        title = "Rex sessions and zoxide",
        placeholder = "Filter sessions or directories…",
        items = items,
    })
    if not picked then
        if why ~= "cancelled" then
            rex.log("warn", "Native session picker: " .. tostring(why) .. " " .. (detail or ""))
        end
        return
    end
    local entry = targets[picked]
    if not entry then
        error("The native picker returned an unknown item", 0)
    end
    local sid = entry.target
    if entry.kind == "directory" then
        local directory = rex.exec({ "test", "-d", entry.target }, { timeout = 2 })
        if not directory or not directory.ok then
            error("Directory no longer exists: " .. entry.target, 0)
        end
        local name = entry.target:gsub("/+$", ""):match("([^/]+)$") or "root"
        local created, create_error = rex.call("session.create", {
            label = name,
            initial_windows = {
                {
                    window_label = "Terminal",
                    layout = {
                        block = {
                            flavor = "com.superlogical.terminal.shell",
                            options = { cwd = entry.target },
                        },
                    },
                },
            },
        })
        if not created or not created.session_id then
            error("Could not create the selected session: " .. tostring(create_error), 0)
        end
        sid = created.session_id
    end
    rex.client.queue("session.select", { session_id = sid })
end

return M
