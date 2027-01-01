local M = {}
local activate = require("lib.activate")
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
                    local title = display:gsub("^%S+%s+", "")
                    local subtitle = "Existing Rex session"
                    if kind == "directory" then
                        title = target:gsub("/+$", ""):match("([^/]+)$") or "/"
                        subtitle = target
                        if HOME ~= "" and target == HOME then
                            subtitle = "~"
                        elseif HOME ~= "" and target:sub(1, #HOME + 1) == HOME .. "/" then
                            subtitle = "~" .. target:sub(#HOME + 1)
                        end
                    end
                    items[#items + 1] = {
                        id = id,
                        title = title,
                        subtitle = subtitle,
                        icon = kind == "session" and "terminal" or "folder",
                        detail = kind == "session" and "Switch" or "Create session",
                    }
                end
            end
        end
    end
    return items, targets
end

local function no_answer(why, detail)
    if why ~= "cancelled" then
        rex.log("warn", "Native picker: " .. tostring(why) .. " " .. (detail or ""))
    end
end

local function create_session(dir)
    local directory = rex.exec({ "test", "-d", dir }, { timeout = 2 })
    if not directory or not directory.ok then
        error("Directory no longer exists: " .. dir, 0)
    end
    local name = dir:gsub("/+$", ""):match("([^/]+)$") or "root"
    local created, err = rex.call("session.create", {
        label = name,
        initial_windows = {
            {
                window_label = "Terminal",
                layout = {
                    block = {
                        flavor = "com.superlogical.terminal.shell",
                        options = { cwd = dir },
                    },
                },
            },
        },
    })
    if not created or not created.session_id then
        error("Could not create the selected session: " .. tostring(err), 0)
    end
    local first = created.initial_windows and created.initial_windows[1]
    return created.session_id, first and first.window_id or nil
end

local function existing_session(dir)
    local result = rex.exec(
        { "zsh", HOME .. "/.config/rex/scripts/sesh/find-session-for-directory.sh", dir },
        { timeout = 10 }
    )
    if not result or not result.ok then
        error("Could not check for an existing session: " .. tostring(result and result.stderr), 0)
    end
    local session_id = (result.stdout or ""):match("^([^\t\r\n]+)")
    return session_id
end

local function pick_session(ctx, title, items, targets, allow_other)
    if #items == 0 and not allow_other then
        rex.log("warn", "No items were found for " .. title)
        return
    end
    -- Call directly inside the key-bound action (no pcall or nested rex do),
    -- so queued navigation retains the original local invocation.
    local picked, why, detail = rex.ui.pick({
        title = title,
        placeholder = allow_other and "Filter projects or enter an absolute directory…"
            or "Filter sessions or directories…",
        items = items,
        allow_other = allow_other or false,
    })
    if not picked then
        no_answer(why, detail)
        return
    end
    local entry
    if allow_other and type(picked) == "table" then
        local path = (picked.text or ""):match("^%s*(.-)%s*$")
        if path == "~" then
            path = HOME
        elseif path:sub(1, 2) == "~/" then
            path = HOME .. path:sub(2)
        end
        if path:sub(1, 1) ~= "/" then
            error("Enter an absolute directory or a path starting with ~/", 0)
        end
        entry = { kind = "directory", target = path }
    else
        entry = targets[picked]
    end
    if not entry then
        error("The native picker returned an unknown item", 0)
    end
    local sid, window_id = entry.target, nil
    if entry.kind == "directory" then
        sid = existing_session(entry.target)
        if not sid then
            sid, window_id = create_session(entry.target)
        end
    end
    -- Creating a session or picking an existing one only sets server state; the
    -- app still has to be told which window to show.
    activate.select(ctx, sid, window_id)
end

function M.run(ctx)
    local listing, err = rex.exec({ HOME .. "/.config/rex/scripts/sesh/list.sh", "all" }, { timeout = 5 })
    if not listing or not listing.ok then
        error("Could not load the session/zoxide list: " .. tostring(err or (listing and listing.stderr)), 0)
    end
    local items, targets = M.items(listing.stdout or "")
    pick_session(ctx, "Rex sessions and zoxide", items, targets)
end

function M.projects(ctx)
    local directory = rex.exec({ "test", "-d", HOME .. "/Projects" }, { timeout = 2 })
    local rows = {}
    if directory and directory.ok then
        -- Include hidden .git markers, including files used by git worktrees.
        local listing, err = rex.exec({
            "fd",
            "--hidden",
            "--no-ignore",
            "--max-depth",
            "3",
            "--type",
            "d",
            "--type",
            "f",
            "--glob",
            ".git",
            HOME .. "/Projects",
        }, { timeout = 5 })
        if not listing or not listing.ok then
            error("Could not list projects: " .. tostring(err or (listing and listing.stderr)), 0)
        end
        for marker in (listing.stdout or ""):gmatch("[^\r\n]+") do
            local dir = marker:gsub("/+$", ""):match("^(.*)/%.git$")
            if dir then
                rows[#rows + 1] = "📁 " .. dir .. "\t" .. dir
            end
        end
    end
    local items, targets = M.items(table.concat(rows, "\n"))
    -- A missing/empty Projects folder still allows a directory to be entered.
    pick_session(ctx, "Open project session", items, targets, true)
end

function M.tabs(ctx)
    local sessions, err = rex.call("session.list", {})
    if not sessions then
        error("Could not list sessions: " .. tostring(err), 0)
    end
    local items, targets = {}, {}
    for _, session in ipairs(sessions.sessions or {}) do
        if #items >= 2000 then
            break
        end
        -- Inspect through a short-lived CLI connection: do not attach the
        -- action's own connection to every session just to populate a list.
        local snapshot = rex.exec({
            "zsh",
            HOME .. "/.config/rex/scripts/sesh/cli-path.sh",
            "session",
            "inspect",
            session.session_id,
            "--json",
        }, { timeout = 3 })
        local view, decode_error
        if snapshot and snapshot.ok then
            view, decode_error = rex.json.decode(snapshot.stdout)
        end
        if view then
            for index, window in ipairs(view.windows or {}) do
                if window.window_id and not targets[window.window_id] and #items < 2000 then
                    local id = window.window_id
                    targets[id] = { session_id = session.session_id, window_id = id }
                    items[#items + 1] = {
                        id = id,
                        title = window.label or "Unnamed tab",
                        subtitle = session.label or session.session_id,
                        detail = "Tab " .. index,
                        icon = "terminal",
                    }
                end
            end
        else
            rex.log(
                "warn",
                "Could not inspect session "
                    .. session.session_id
                    .. ": "
                    .. tostring(decode_error or (snapshot and snapshot.stderr))
            )
        end
    end
    if #items == 0 then
        rex.log("warn", "No Rex tabs were found")
        return
    end
    local picked, why, detail = rex.ui.pick({
        title = "Tabs across Rex sessions",
        placeholder = "Filter tab or session names…",
        items = items,
    })
    if not picked then
        no_answer(why, detail)
        return
    end
    if not targets[picked] then
        error("The native tab picker returned an unknown item", 0)
    end
    local target = targets[picked]
    activate.select(ctx, target.session_id, target.window_id)
end

function M.named_tab(ctx, open_tab)
    local name, why, detail = rex.ui.input({ title = "New tab name", placeholder = "Tab name…" })
    if name == nil then
        no_answer(why, detail)
        return
    end
    if name:match("^%s*$") then
        return
    end
    if not ctx or not ctx.session_id then
        error("No Rex session is available for the new tab", 0)
    end
    local created, err = open_tab(ctx, name, nil)
    if not created then
        error("Could not create the named tab: " .. tostring(err), 0)
    end
end

-- Match the invoking tab by ID, never by label or a later focused tab.
local function tab_snapshot(ctx)
    if not ctx or not ctx.session_id or not ctx.window_id then
        error("No Rex tab is available to move", 0)
    end
    local view, err = rex.call("session.view", { session_id = ctx.session_id })
    if not view then
        error("Could not inspect the source session: " .. tostring(err), 0)
    end
    local windows = view.windows or {}
    for index, window in ipairs(windows) do
        if window.window_id == ctx.window_id then
            return windows, index
        end
    end
    error("The source tab no longer exists in this session", 0)
end

function M.move_tab(ctx)
    local windows, current = tab_snapshot(ctx)
    if #windows < 2 then
        return
    end
    local others, items, positions = {}, {}, {}
    for _, window in ipairs(windows) do
        if window.window_id ~= ctx.window_id then
            others[#others + 1] = window
        end
    end
    for index = 1, #windows do
        local id = "position:" .. index
        local anchor = others[index]
        positions[id] = index
        items[#items + 1] = {
            id = id,
            title = "Position " .. index,
            subtitle = index == current and "Current position"
                or (anchor and ("Before " .. (anchor.label or "Unnamed tab")) or "At end"),
            icon = "terminal",
        }
    end
    local picked, why, detail = rex.ui.pick({ title = "Move tab to position", items = items })
    if not picked then
        no_answer(why, detail)
        return
    end
    local position = positions[picked]
    if not position then
        error("Unknown tab position", 0)
    end
    if position == current then
        return
    end
    -- If tabs were reordered while the picker was open, don't guess a position.
    local fresh = tab_snapshot(ctx)
    if #fresh ~= #windows then
        error("Tab order changed; reopen the picker", 0)
    end
    for index, window in ipairs(fresh) do
        if window.window_id ~= windows[index].window_id then
            error("Tab order changed; reopen the picker", 0)
        end
    end
    local anchor = others[position]
    local result, err = rex.call("session.move_window", {
        session_id = ctx.session_id,
        window_id = ctx.window_id,
        before_window_id = anchor and anchor.window_id or nil,
    })
    if not result then
        error("Could not move the tab: " .. tostring(err), 0)
    end
end

function M.transfer_tab(ctx)
    tab_snapshot(ctx)
    local listing, err = rex.call("session.list", {})
    if not listing then
        error("Could not list sessions: " .. tostring(err), 0)
    end
    local items, targets = {}, {}
    for _, session in ipairs(listing.sessions or {}) do
        if session.session_id and session.session_id ~= ctx.session_id then
            targets[session.session_id] = true
            items[#items + 1] = {
                id = session.session_id,
                title = session.label or session.session_id,
                subtitle = "Move tab to end of session",
                icon = "terminal",
            }
        end
    end
    if #items == 0 then
        rex.log("warn", "No other Rex sessions are available")
        return
    end
    local picked, why, detail = rex.ui.pick({ title = "Move tab to session", items = items })
    if not picked then
        no_answer(why, detail)
        return
    end
    if not targets[picked] then
        error("Unknown destination session", 0)
    end
    tab_snapshot(ctx)
    -- The server checks destination existence, capacity, and source ownership atomically.
    local result, transfer_err = rex.call("session.transfer_window", {
        session_id = ctx.session_id,
        window_id = ctx.window_id,
        to_session_id = picked,
        focus = true,
    })
    if not result then
        error("Could not transfer the tab: " .. tostring(transfer_err), 0)
    end
    activate.select(ctx, picked, ctx.window_id)
end

return M
