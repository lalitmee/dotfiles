local tnoremap = lk.tnoremap
local augroup = lk.augroup

local opts = { silent = false, buffer = 0 }

--------------------------------------------------------------------------------
-- -- NOTE: terminal autocmds {{{
--------------------------------------------------------------------------------

-- Terminal keymaps and settings: custom mappings for terminal buffers,
-- disables signcolumn, and handles terminal mode transitions.
augroup("terminal_au", {
    {
        event = { "TermOpen" },
        pattern = { "term://*" },
        command = function()
            if vim.bo.filetype == "" or vim.bo.filetype == "snacks_terminal" or vim.bo.filetype == "BufTerm" then
                tnoremap("<esc>", [[<C-\><C-n>]], opts)
                tnoremap("jk", [[<C-\><C-n>]], opts)
                tnoremap("<C-h>", [[<C-\><C-n><cmd>NavigatorLeft<cr>]], opts)
                tnoremap("<C-j>", [[<C-\><C-n><cmd>NavigatorDown<cr>]], opts)
                tnoremap("<C-k>", [[<C-\><C-n><cmd>NavigatorUp<cr>]], opts)
                tnoremap("<C-l>", [[<C-\><C-n><cmd>NavigatorRight<cr>]], opts)
                tnoremap("<BS>", [[<BS>]], opts)
            end
            --  NOTE: this was putting cursor after overseer commands in insert
            --  mode
            -- vim.cmd([[startinsert]])
            vim.opt_local.signcolumn = "no"
        end,
    },
    --  NOTE: this was putting cursor after overseer commands in insert
    --  mode
    -- {
    --     event = { "TermEnter" },
    --     pattern = { "term://*" },
    --     command = function()
    --         vim.cmd([[startinsert]])
    --     end,
    -- },
    {
        event = { "TermLeave", "TermClose" },
        pattern = { "term://*" },
        command = function()
            vim.cmd([[stopinsert]])
        end,
    },
    {
        event = { "FileType" },
        pattern = { "fzf" },
        command = function()
            vim.cmd([[tunmap <buffer> <ESC>]])
            tnoremap("<C-j>", "<Down>", opts)
            tnoremap("<C-k>", "<Up>", opts)
        end,
    },
    {
        event = { "BufRead" },
        pattern = { ".env", ".env.*" },
        command = function()
            vim.bo.filetype = "dosini"
        end,
    },
})

--------------------------------------------------------------------------------
-- }}}
--------------------------------------------------------------------------------

--------------------------------------------------------------------------------
-- -- NOTE: reload config autocmds {{{
--------------------------------------------------------------------------------

-- Auto-reload configuration files after saving.
augroup("reload_config_au", {
    {
        event = { "BufWritePost" },
        pattern = { "ginit.vim" },
        command = function()
            vim.cmd([[so %]])
        end,
    },
    {
        event = { "BufWritePost" },
        pattern = { "kitty.conf" },
        command = function()
            vim.cmd([[:silent !kill -SIGUSR1 $(pgrep kitty)]])
        end,
    },
    {
        event = { "BufWritePost" },
        pattern = { "*/espanso/match/*.yml", "*/espanso/config/*.yml", "base.yml" },
        command = function()
            local cmd = vim.fn.exepath("espanso-reload")
            if cmd == "" then
                cmd = vim.fn.expand("~/.config/bin/espanso-reload")
            end
            if vim.fn.executable(cmd) == 1 then
                vim.fn.jobstart({ cmd }, { detach = true })
            end
        end,
    },
})

--------------------------------------------------------------------------------
-- }}}
--------------------------------------------------------------------------------

--------------------------------------------------------------------------------
-- -- NOTE: filetype autocmds {{{
--------------------------------------------------------------------------------

-- Filetype-specific options: disables spell checking in checkhealth.
augroup("filetype_au", {
    {
        event = { "FileType" },
        pattern = { "checkhealth" },
        command = function()
            vim.o.spell = false
        end,
    },
    {
        event = { "FileType" },
        pattern = {
            "OverseerForm",
            "OverseerList",
            "checkhealth",
            "floggraph",
            "fugitive",
            "git",
            "gitcommit",
            "help",
            "log",
            "lspinfo",
            "man",
            "neotest-output",
            "neotest-summary",
            "oil",
            "qf",
            "query",
            "redir_output",
            "spectre_panel",
            "startuptime",
            "snacks_terminal",
            "tsplayground",
            "vim",
        },
        command = function(event)
            vim.bo[event.buf].buflisted = false
            vim.keymap.set("n", "q", "<cmd>q<cr>", {
                buffer = event.buf,
                silent = true,
            })
        end,
    },
    {
        event = { "BufEnter" },
        pattern = { "*.scriptease-verbose" },
        command = function(args)
            vim.keymap.set("n", "q", "<cmd>bd<cr>", {
                buffer = args.buf,
                silent = true,
            })
        end,
    },
    {
        event = { "BufWinEnter" },
        pattern = { "*" },
        command = function()
            vim.opt_local.formatoptions:remove("o")
        end,
    },
})

--------------------------------------------------------------------------------
-- }}}
--------------------------------------------------------------------------------

--------------------------------------------------------------------------------
-- -- NOTE: commandline autocmds {{{
--------------------------------------------------------------------------------

---@return function
local function clear_commandline()
    --- Track the timer object and stop any previous timers before setting
    --- a new one so that each change waits for 10secs and that 10secs is
    --- deferred each time
    local timer
    return function()
        if timer then
            timer:stop()
        end
        timer = vim.defer_fn(function()
            if vim.fn.mode() == "n" then
                vim.cmd([[echon '']])
            end
        end, 10000)
    end
end

-- Automatically clear commandline messages after a delay.
augroup("commandline_au", {
    {
        event = { "CmdlineLeave", "CmdlineChanged" },
        pattern = { ":" },
        command = clear_commandline(),
    },
})

--------------------------------------------------------------------------------
-- }}}
--------------------------------------------------------------------------------

--------------------------------------------------------------------------------
-- -- NOTE: buffer autocmds {{{
--------------------------------------------------------------------------------

-- Manage cursorline visibility based on window and file type.
augroup("buffer_au", {
    {
        event = { "WinLeave" },
        command = function()
            vim.opt_local.cursorline = false
        end,
    },
    {
        event = { "WinEnter" },
        command = function()
            vim.opt_local.cursorline = true
        end,
    },
    {
        event = { "FileType" },
        pattern = { "snacks_picker" },
        command = function()
            vim.opt_local.cursorline = false
        end,
    },
    {
        event = { "BufReadPost" },
        command = function()
            local ignore_buftype = { "quickfix", "nofile", "help", "terminal", "snacks_terminal" }
            local ignore_filetype = { "gitcommit", "gitrebase", "svn", "hgcommit", "snacks_picker", "oil" }

            vim.schedule(function()
                -- Skip if in terminal mode
                if vim.fn.mode():match("t") then
                    return
                end

                local buftype = vim.bo.buftype
                local filetype = vim.bo.filetype

                if vim.tbl_contains(ignore_buftype, buftype) or vim.tbl_contains(ignore_filetype, filetype) then
                    return
                end

                -- Don't interfere if the cursor has already moved
                if vim.api.nvim_win_get_cursor(0)[1] > 1 then
                    return
                end

                local last_line = vim.fn.line([['']])
                local buffer_last_line = vim.fn.line("$")

                if last_line > 0 and last_line <= buffer_last_line then
                    local win_last_line = vim.fn.line("w$")
                    local win_first_line = vim.fn.line("w0")

                    if win_last_line == buffer_last_line then
                        vim.cmd.normal({ [[g`"]], bang = true })
                    elseif buffer_last_line - last_line > ((win_last_line - win_first_line) / 2) - 1 then
                        vim.cmd.normal({ [[g`"zz]], bang = true })
                    else
                        vim.cmd.normal({ [[G'"<c-e>]], bang = true })
                    end
                end
            end)
        end,
    },
    {
        -- don't execute silently in case of errors
        event = { "TextYankPost" },
        command = function()
            vim.hl.on_yank({
                timeout = 40,
                on_visual = false,
                higroup = "IncSearch",
            })
        end,
    },
})

--------------------------------------------------------------------------------
-- }}}
--------------------------------------------------------------------------------

--------------------------------------------------------------------------------
-- -- NOTE: windows autocmds {{{
--------------------------------------------------------------------------------

augroup("windows_au", {
    {
        event = { "VimResized", "TermEnter", "TermLeave" },
        description = "Automatically resize splits, when terminal window is closed",
        command = "wincmd =",
    },
})

--------------------------------------------------------------------------------
-- }}}
--------------------------------------------------------------------------------

-- vim:fdm=marker
