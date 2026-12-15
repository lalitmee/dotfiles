local M = {}

local activate = require("lib.activate")

local HOME = os.getenv("HOME") or ""
local FLOAT_BG = "#0b1926"
local FLOAT_NVIM_AUTOCMD =
    "lua vim.api.nvim_create_autocmd({'ColorScheme','VimEnter','UIEnter'}, { callback = function() for _, g in ipairs({'Normal','NormalNC','LineNr','SignColumn','EndOfBuffer','FoldColumn'}) do local ok, hl = pcall(vim.api.nvim_get_hl, 0, { name = g, link = false }); if ok then hl.bg = 0x0b1926; pcall(vim.api.nvim_set_hl, 0, g, hl) end end end })"

local function sh_quote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function build_env_prefix(ctx, sid, dir, is_float)
    local parts = {}
    if is_float then
        parts[#parts + 1] = string.format("printf '\\033]11;%s\\007'; export REX_FLOATING=1;", FLOAT_BG)
    end
    local target_block = ctx and ctx.block_id
    if target_block and target_block ~= "" then
        parts[#parts + 1] = "export REX_TARGET_BLOCK=" .. sh_quote(target_block) .. ";"
    end
    if sid and sid ~= "" then
        parts[#parts + 1] = "export REX_TARGET_SESSION=" .. sh_quote(sid) .. ";"
    end
    if dir and dir ~= "" then
        parts[#parts + 1] = "export REX_TARGET_DIR=" .. sh_quote(dir) .. ";"
    end
    if #parts == 0 then
        return ""
    end
    return table.concat(parts, " ") .. " "
end

local function build_floating_command(sh_cmd, ctx, sid, dir)
    if sh_cmd and sh_cmd ~= "" then
        local env_prefix = build_env_prefix(ctx, sid, dir, true)
        local nvim_fn = string.format('nvim() { command nvim --cmd %q "$@"; }; ', FLOAT_NVIM_AUTOCMD)
        return { "zsh", "-lc", env_prefix .. nvim_fn .. sh_cmd }
    end
    return nil
end

-- All 25 tmux-tpad instances + Tome playbook, normalized into one table.
M.ENTRIES = {
    ["lazygit"] = { title = "Lazygit", sh = "lazygit", per_dir = true },
    ["lazydocker"] = { title = "Lazydocker", sh = "lazydocker" },
    ["gh-dash"] = { title = "GitHub Dash", sh = "gh dash" },
    ["process-viewer"] = { title = "Process Viewer", sh = "btm" },
    ["grimoire"] = { title = "Grimoire Scratchpad", sh = nil },
    ["scratchpad"] = { title = "Scratchpad", sh = nil },
    ["espanso-edit"] = { title = "Espanso Edit", sh = "espanso edit" },
    ["cht-sh"] = { title = "Cht.sh", sh = HOME .. "/.config/tmux/scripts/cht-sh/cht.sh" },
    ["manpage"] = { title = "Man Page", sh = "man zsh" },
    ["git-help"] = { title = "Git Help", sh = "git help -a | less" },
    ["regex-test"] = { title = "Regex Help", sh = 'python3 -c "import re; help(re)" | less' },
    ["worktree-logs"] = { title = "Worktree Logs", sh = "nvim " .. HOME .. "/.local/share/tmux/logs/git-worktree.log" },
    ["tome-playbook"] = { title = "Tome Playbook", sh = "nvim .playbook.md", per_dir = true },

    -- Second-brain instances
    ["notes-personal"] = {
        title = "Personal Notes",
        sh = "nvim " .. HOME .. "/Projects/Personal/Github/second-brain/brain/notes/inbox.org",
    },
    ["notes-work"] = {
        title = "Work Notes",
        sh = "nvim " .. HOME .. "/Projects/Work/Github/second-brain/notes/inbox.org",
    },
    ["todos-personal"] = {
        title = "Personal Todos",
        sh = "nvim " .. HOME .. "/Projects/Personal/Github/second-brain/daily/agenda/todos.org",
    },
    ["todos-work"] = {
        title = "Work Todos",
        sh = "nvim " .. HOME .. "/Projects/Work/Github/second-brain/agenda/todos.org",
    },
    ["daily-personal-todo"] = {
        title = "Daily Personal Todos",
        sh = 'nvim "' .. HOME .. '/Projects/Personal/Github/second-brain/daily/agenda/daily/$(date +%Y-%m-%d).org"',
    },
    ["daily-work-todo"] = {
        title = "Daily Work Todos",
        sh = 'nvim "' .. HOME .. '/Projects/Work/Github/second-brain/agenda/daily/$(date +%Y-%m-%d).org"',
    },
    ["scratch-personal"] = {
        title = "Personal Scratchpad",
        sh = "nvim " .. HOME .. "/Projects/Personal/Github/second-brain/sandbox/scratch/inbox.org",
    },
    ["scratch-work"] = {
        title = "Work Scratchpad",
        sh = "nvim " .. HOME .. "/Projects/Work/Github/second-brain/scratch/inbox.org",
    },
    ["journal-personal"] = {
        title = "Personal Journal",
        sh = 'nvim "' .. HOME .. '/Projects/Personal/Github/second-brain/daily/journal/$(date +%Y-%m-%d).org"',
    },
    ["journal-work"] = {
        title = "Work Journal",
        sh = 'nvim "' .. HOME .. '/Projects/Work/Github/second-brain/journal/$(date +%Y-%m-%d).org"',
    },
    ["ai-notes"] = { title = "AI Notes", sh = "nvim " .. HOME .. "/Projects/Personal/Github/ai-brain/notes/inbox.md" },
    ["ai-journal"] = {
        title = "AI Journal",
        sh = 'mkdir -p "'
            .. HOME
            .. '/Projects/Personal/Github/ai-brain/journal/$(date +%Y/%m)" && nvim "'
            .. HOME
            .. '/Projects/Personal/Github/ai-brain/journal/$(date +%Y/%m/%d).md"',
    },
    ["backup-logs"] = { title = "Backup Logs", sh = "nvim " .. HOME .. "/.local/share/backup-logs/" },
}

function M.cwd(ctx)
    if not ctx or not ctx.session_id or not ctx.block_id then
        return HOME
    end
    local ok, proc = pcall(rex.block.call, "com.superlogical.terminal", "process", {
        session_id = ctx.session_id,
        block_id = ctx.block_id,
    })
    if ok and proc then
        if proc.foreground and proc.foreground.cwd and proc.foreground.cwd ~= "" then
            return proc.foreground.cwd
        end
        if proc.child and proc.child.cwd and proc.child.cwd ~= "" then
            return proc.child.cwd
        end
        if proc.home and proc.home ~= "" then
            return proc.home
        end
    end
    return HOME
end

local function matches_foreground(ctx, patterns)
    if not ctx or not ctx.session_id or not ctx.block_id then
        return false
    end
    local ok, proc = pcall(rex.block.call, "com.superlogical.terminal", "process", {
        session_id = ctx.session_id,
        block_id = ctx.block_id,
    })
    local fg = ok and proc and proc.foreground
    if not fg then
        return false
    end
    local argv0_base = (fg.argv0 or ""):match("[^/]*$") or ""
    for _, candidate in ipairs({ fg.name or "", argv0_base }) do
        for _, pat in ipairs(patterns) do
            if candidate:match(pat) then
                return true
            end
        end
    end
    return false
end

function M.is_vim(ctx)
    return matches_foreground(ctx, { "^n?vim$", "^n?vimdiff$" })
end

function M.should_passthrough_ctrl_nav(ctx)
    return matches_foreground(ctx, { "^n?vim$", "^n?vimdiff$", "^fzf$" })
end

local function git_root(dir)
    local ok, res = pcall(rex.exec, { "git", "-C", dir, "rev-parse", "--show-toplevel" })
    if ok and res and res.exit_code == 0 and res.stdout then
        local root = res.stdout:gsub("%s+$", "")
        if root ~= "" then
            return root
        end
    end
    return dir
end

local attached_sessions = {}

function M.ensure_attached(session_id)
    if not session_id then
        local list = rex.call("session.list")
        session_id = list and list.sessions and list.sessions[1] and list.sessions[1].session_id
    end
    if not session_id then
        return nil, nil
    end
    local res, err = rex.call("session.attach", { session_id = session_id })
    if res and res.view then
        attached_sessions[session_id] = true
        return session_id, res.view
    end
    return session_id, nil, err
end

local function call_session(method, args)
    local res, err = rex.call(method, args)
    if not res and args and args.session_id and tostring(err):find("conflict", 1, true) then
        local sid = M.ensure_attached(args.session_id)
        if sid then
            args.session_id = sid
            res, err = rex.call(method, args)
        end
    end
    return res, err
end

function M.get_view(session_id)
    if session_id then
        local v = rex.call("session.view", { session_id = session_id })
        if v and v.windows then
            return v, session_id
        end
    end
    local sid, view = M.ensure_attached(session_id)
    if view then
        return view, sid
    end
    if sid then
        local v = rex.call("session.view", { session_id = sid })
        if v and v.windows then
            return v, sid
        end
    end
    return nil, sid
end

function M.active_window(view, window_id)
    if not view or not view.windows then
        return nil
    end
    local target = window_id or view.active_window_id
    for _, w in ipairs(view.windows) do
        if w.window_id == target then
            return w
        end
    end
    return view.windows[1]
end

function M.open_floating(ctx, label, sh_cmd, opts)
    opts = opts or {}
    local sid = (ctx and ctx.session_id) or M.ensure_attached(nil)
    if not sid then
        return nil, "no session_id"
    end
    local dir = opts.cwd or M.cwd(ctx)
    local bounds = opts.bounds or { 0.05, 0.05, 0.9, 0.9 }
    local block_opts = {
        cwd = dir,
        theme = { background = FLOAT_BG },
        exit = { on_completion = opts.close_on_exit ~= false },
    }
    local cmd = build_floating_command(sh_cmd, ctx, sid, dir)
    if cmd then
        block_opts.shell = "none"
        block_opts.command = cmd
    end
    local res, err = call_session("session.new_layer", {
        session_id = sid,
        window_id = ctx and ctx.window_id or nil,
        bounds = bounds,
        focus = true,
        layout = {
            block = {
                flavor = "com.superlogical.terminal.shell",
                label = label,
                options = block_opts,
            },
        },
    })
    if not res and err and rex.log then
        rex.log("open_floating failed: " .. tostring(err))
    elseif res then
        -- new_layer reports the layer, not the window, so select resolves the
        -- window the layer was added to.
        activate.select(ctx, sid)
    end
    return res, err
end

function M.open_tab(ctx, label, sh_cmd, opts)
    opts = opts or {}
    local sid = (ctx and ctx.session_id) or M.ensure_attached(nil)
    if not sid then
        return nil, "no session_id"
    end
    local dir = opts.cwd or M.cwd(ctx)
    local block_opts = {
        cwd = dir,
        exit = { on_completion = opts.close_on_exit ~= false },
    }
    if sh_cmd and sh_cmd ~= "" then
        local env_prefix = build_env_prefix(ctx, sid, dir, false)
        block_opts.shell = "none"
        block_opts.command = { "zsh", "-lc", env_prefix .. sh_cmd }
    end
    local res, err = call_session("session.new_window", {
        session_id = sid,
        window_label = label,
        focus = true,
        layout = {
            block = {
                flavor = "com.superlogical.terminal.shell",
                label = label,
                options = block_opts,
            },
        },
    })
    if res and res.window_id then
        activate.select(ctx, sid, res.window_id)
    elseif not res and err and rex.log then
        rex.log("open_tab failed: " .. tostring(err))
    end
    return res, err
end

function M.toggle(ctx, name)
    local entry = M.ENTRIES[name]
    if not entry then
        return
    end

    local view, sid = M.get_view(ctx and ctx.session_id)
    if not sid then
        return
    end

    local dir = M.cwd(ctx)
    if entry.per_dir then
        dir = git_root(dir)
    end
    local label = "tpad:" .. name .. (entry.per_dir and (":" .. dir) or "")

    local win = M.active_window(view, ctx and ctx.window_id)
    if win and win.layers then
        for _, layer in ipairs(win.layers) do
            if layer.kind ~= "tiled" and layer.blocks then
                for _, blk in ipairs(layer.blocks) do
                    if blk.label == label then
                        local is_focused = false
                        for _, b in ipairs(layer.blocks) do
                            if b.block_id == win.focused_block_id then
                                is_focused = true
                                break
                            end
                        end
                        if layer.state == "minimized" or not is_focused then
                            rex.call("session.set_layer_state", {
                                session_id = sid,
                                layer_id = layer.layer_id,
                                state = "normal",
                                focus = true,
                            })
                            -- Restoring a layer only changes server state, so the
                            -- app still needs telling which window to show.
                            activate.select(ctx, sid, win.window_id)
                        else
                            rex.call("session.set_layer_state", {
                                session_id = sid,
                                layer_id = layer.layer_id,
                                state = "minimized",
                            })
                        end
                        return
                    end
                end
            end
        end
    end

    return M.open_floating(
        { session_id = sid, window_id = win and win.window_id, block_id = ctx and ctx.block_id },
        label,
        entry.sh,
        { cwd = dir, bounds = { 0.05, 0.05, 0.9, 0.9 } }
    )
end

return M
