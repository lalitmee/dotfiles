local wk = require("which-key")
wk.add({
    { "<leader>k", group = "scratch" },

    {
        "<leader>jn",
        function()
            Snacks.words.jump(1, true)
        end,
        desc = "Snacks: Jump to Word Reference Next",
    },
})

-- terminal commands
lk.command("Serpl", function()
    Snacks.terminal("serpl")
end)
lk.command("LazyDocker", function()
    Snacks.terminal("lazydocker")
end)
lk.command("Bottom", function()
    Snacks.terminal("btm")
end)
lk.command("ChatGPTSh", function()
    Snacks.terminal("chatgpt -i")
end)
lk.command("GhDash", function()
    Snacks.terminal("gh dash")
end)
lk.command("Sqlit", function()
    Snacks.terminal("sqlit")
end)
lk.command("Tig", function()
    Snacks.terminal("tig")
end)
lk.command("SetWallpaper", function()
    require("plugins.snacks.picker.sources").set_wallpaper()
end)

-- which-key groups for picker
wk.add({
    { "<leader>s", group = "search" },
    { "<leader>v", group = "vim" },
    { "<leader>gh", group = "git-hunks", desc = "Git Hunks" },
})

vim.api.nvim_create_autocmd("User", {
    pattern = "OilActionsPost",
    callback = function(event)
        for _, action in ipairs((event.data and event.data.actions) or {}) do
            if action.type == "move" then
                Snacks.rename.on_rename_file(action.src_url, action.dest_url)
            end
        end
    end,
})

vim.api.nvim_create_autocmd("User", {
    pattern = "VeryLazy",
    callback = function()
        -- Setup some globals for debugging (lazy-loaded)
        _G.dd = function(...)
            Snacks.debug.inspect(...)
        end
        _G.bt = function()
            Snacks.debug.backtrace()
        end
        vim.print = _G.dd

        -- Create some toggle mappings
        Snacks.toggle.option("spell", { name = "Spelling" }):map("<leader>ts")
        Snacks.toggle.option("wrap", { name = "Wrap" }):map("<leader>tw")
        Snacks.toggle.option("relativenumber", { name = "Relative Number" }):map("<leader>tL")
        Snacks.toggle.diagnostics():map("<leader>td")
        Snacks.toggle.line_number():map("<leader>tl")
        Snacks.toggle
            .option("conceallevel", { off = 0, on = vim.o.conceallevel > 0 and vim.o.conceallevel or 2 })
            :map("<leader>tC")
        Snacks.toggle.treesitter():map("<leader>tt")
        Snacks.toggle.option("background", { off = "light", on = "dark", name = "Dark Background" }):map("<leader>tb")
        Snacks.toggle.inlay_hints():map("<leader>th")
        Snacks.toggle.indent():map("<leader>ti")
        Snacks.toggle.dim():map("<leader>tD")
    end,
})
