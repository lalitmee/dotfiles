-- Run from the repository root: nvim --headless -u NONE -l scripts/test/nvim/snippet-keymaps.lua
local config_path = vim.fn.getcwd() .. "/nvim/.config/nvim"
vim.opt.runtimepath:append(config_path)
for _, plugin in ipairs({ "LuaSnip", "blink.cmp", "supermaven-nvim" }) do
    local path = vim.fn.stdpath("data") .. "/lazy/" .. plugin
    assert(vim.fn.isdirectory(path) == 1, "Required installed plugin: " .. plugin)
    vim.opt.runtimepath:append(path)
end

_G.lk = {
    command = function(name, callback)
        vim.api.nvim_create_user_command(name, callback, { force = true })
    end,
}
package.loaded["plugins.ai.config"] = {}
-- Exercise real keymap installation without starting the cloud agent.
package.loaded["supermaven-nvim.api"] = { start = function() end }
local editor = dofile(config_path .. "/lua/plugins/editor.lua")
local misc = dofile(config_path .. "/lua/plugins/ai/misc.lua")
local blink, luasnip, supermaven = editor[1], editor[3], misc[#misc]
local mappings = require("blink.cmp.keymap").get_mappings(blink.opts.keymap, "default")
assert(mappings["<C-j>"] == nil, "Blink must leave Ctrl-J to LuaSnip")
assert(mappings["<C-k>"] == nil, "Blink must leave Ctrl-K to LuaSnip")
assert(supermaven.opts.disable_keymaps == true, "Supermaven must not overwrite snippet or Tab mappings")

local ls = require("luasnip")
for _, order in ipairs({ { luasnip, supermaven }, { supermaven, luasnip } }) do
    for _, plugin in ipairs(order) do
        plugin.config(plugin, plugin.opts)
    end
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "" })
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    ls.lsp_expand("${1:first} ${2:second}$0")
    assert(ls.session.current_nodes[vim.api.nvim_get_current_buf()].pos == 1)
    for _, mode in ipairs({ "i", "s" }) do
        local forward = vim.fn.maparg("<C-j>", mode, false, true)
        local backward = vim.fn.maparg("<C-k>", mode, false, true)
        assert(type(forward.callback) == "function")
        assert(type(backward.callback) == "function")
        forward.callback()
        assert(ls.session.current_nodes[vim.api.nvim_get_current_buf()].pos == 2, "Ctrl-J must jump forward")
        backward.callback()
        assert(ls.session.current_nodes[vim.api.nvim_get_current_buf()].pos == 1, "Ctrl-K must jump backward")
    end
    ls.unlink_current()
end
assert(type(vim.fn.maparg("<C-g>", "i", false, true).callback) == "function", "Keep AI accept shortcut")
assert(type(vim.fn.maparg("<C-x>", "i", false, true).callback) == "function", "Keep AI dismiss shortcut")
print("OK snippet keymaps: both plugin orders, Insert/Select navigation, and AI shortcuts")
vim.cmd("qa!")
