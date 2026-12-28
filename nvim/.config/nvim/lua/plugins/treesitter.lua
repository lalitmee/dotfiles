return {
    { -- 1. Main Treesitter Plugin
        "nvim-treesitter/nvim-treesitter",
        branch = "main",
        lazy = false,
        build = function()
            if vim.fn.executable("tree-sitter") == 0 then
                if vim.fn.executable("npm") == 1 then
                    vim.fn.system({ "npm", "install", "-g", "tree-sitter-cli" })
                elseif vim.fn.executable("yarn") == 1 then
                    vim.fn.system({ "yarn", "global", "add", "tree-sitter-cli" })
                elseif vim.fn.executable("cargo") == 1 then
                    vim.fn.system({ "cargo", "install", "tree-sitter-cli" })
                end
            end
            vim.cmd("TSUpdate")
        end,
        dependencies = {
            "nvim-treesitter/nvim-treesitter-context",
        },
        config = function()
            local parsers = {
                "angular",
                "bash",
                "c",
                "comment",
                "cpp",
                "css",
                "dart",
                "diff",
                "dockerfile",
                "editorconfig",
                "git_rebase",
                "gitattributes",
                "gitcommit",
                "gitignore",
                "go",
                "gomod",
                "gosum",
                "gowork",
                "graphql",
                "html",
                "http",
                "javascript",
                "jsdoc",
                "json",
                "kdl",
                "liquid",
                "lua",
                "markdown",
                "markdown_inline",
                "python",
                "query",
                "regex",
                "rust",
                "scss",
                "toml",
                "tsx",
                "typescript",
                "vim",
                "vimdoc",
                "xml",
                "yaml",
            }

            require("nvim-treesitter").setup()

            if #vim.api.nvim_list_uis() > 0 then
                local installed = require("nvim-treesitter").get_installed("parsers")
                local to_install = {}
                for _, p in ipairs(parsers) do
                    if p ~= "tmux" and not vim.list_contains(installed, p) then
                        table.insert(to_install, p)
                    end
                end
                if #to_install > 0 then
                    require("nvim-treesitter").install(to_install)
                end
            end

            vim.treesitter.language.register("markdown", "octo")
            vim.treesitter.language.register("bash", "zsh")

            vim.api.nvim_create_autocmd("FileType", {
                pattern = { "tmux", "tmuxconf", "tmux.conf.local" },
                callback = function()
                    pcall(vim.treesitter.stop)
                    vim.b.treesitter_highlight = false
                end,
            })

            vim.api.nvim_create_autocmd("FileType", {
                callback = function(ev)
                    local ft = ev.match
                    if
                        ft == "tmux"
                        or ft == "tmuxconf"
                        or ft == "tmux.conf.local"
                        or ft:match("^tmux")
                        or ft:find("tmux")
                    then
                        pcall(vim.treesitter.stop)
                        vim.b.treesitter_highlight = false
                        return
                    end
                    local lang = vim.treesitter.language.get_lang(ft)
                    if lang then
                        pcall(vim.treesitter.start)
                    end
                end,
            })
        end,
    },

    { -- 2. Autotag (Standalone)
        enabled = false,
        "windwp/nvim-ts-autotag",
        config = function()
            require("nvim-ts-autotag").setup()
        end,
    },

    { -- 3. Textobjects (Standalone Config)
        "nvim-treesitter/nvim-treesitter-textobjects",
        branch = "main",
        dependencies = { "nvim-treesitter/nvim-treesitter" },
        config = function()
            require("nvim-treesitter-textobjects").setup({
                select = {
                    lookahead = true,
                    include_surrounding_whitespace = false,
                },
                move = {
                    set_jumps = true,
                },
            })

            local ts_select = require("nvim-treesitter-textobjects.select")
            local ts_swap = require("nvim-treesitter-textobjects.swap")
            local ts_move = require("nvim-treesitter-textobjects.move")
            local ts_repeat = require("nvim-treesitter-textobjects.repeatable_move")

            vim.keymap.set({ "x", "o" }, "af", function()
                ts_select.select_textobject("@function.outer", "textobjects")
            end)
            vim.keymap.set({ "x", "o" }, "if", function()
                ts_select.select_textobject("@function.inner", "textobjects")
            end)
            vim.keymap.set({ "x", "o" }, "ac", function()
                ts_select.select_textobject("@class.outer", "textobjects")
            end)
            vim.keymap.set({ "x", "o" }, "ic", function()
                ts_select.select_textobject("@class.inner", "textobjects")
            end)
            vim.keymap.set({ "x", "o" }, "aC", function()
                ts_select.select_textobject("@conditional.outer", "textobjects")
            end)
            vim.keymap.set({ "x", "o" }, "iC", function()
                ts_select.select_textobject("@conditional.inner", "textobjects")
            end)

            vim.keymap.set("n", "]w", function()
                ts_swap.swap_next("@parameter.inner")
            end)
            vim.keymap.set("n", "[w", function()
                ts_swap.swap_previous("@parameter.inner")
            end)

            vim.keymap.set({ "n", "x", "o" }, "]m", function()
                ts_move.goto_next_start("@function.outer", "textobjects")
            end)
            vim.keymap.set({ "n", "x", "o" }, "]k", function()
                ts_move.goto_next_start("@class.outer", "textobjects")
            end)
            vim.keymap.set({ "n", "x", "o" }, "]M", function()
                ts_move.goto_next_end("@function.outer", "textobjects")
            end)
            vim.keymap.set({ "n", "x", "o" }, "]K", function()
                ts_move.goto_next_end("@class.outer", "textobjects")
            end)
            vim.keymap.set({ "n", "x", "o" }, "[m", function()
                ts_move.goto_previous_start("@function.outer", "textobjects")
            end)
            vim.keymap.set({ "n", "x", "o" }, "[k", function()
                ts_move.goto_previous_start("@class.outer", "textobjects")
            end)
            vim.keymap.set({ "n", "x", "o" }, "[M", function()
                ts_move.goto_previous_end("@function.outer", "textobjects")
            end)
            vim.keymap.set({ "n", "x", "o" }, "[K", function()
                ts_move.goto_previous_end("@class.outer", "textobjects")
            end)

            vim.keymap.set({ "n", "x", "o" }, ";", ts_repeat.repeat_last_move_next)
            vim.keymap.set({ "n", "x", "o" }, ",", ts_repeat.repeat_last_move_previous)
            vim.keymap.set({ "n", "x", "o" }, "f", ts_repeat.builtin_f_expr, { expr = true })
            vim.keymap.set({ "n", "x", "o" }, "F", ts_repeat.builtin_F_expr, { expr = true })
            vim.keymap.set({ "n", "x", "o" }, "t", ts_repeat.builtin_t_expr, { expr = true })
            vim.keymap.set({ "n", "x", "o" }, "T", ts_repeat.builtin_T_expr, { expr = true })

            vim.keymap.set("n", "<leader>lf", function()
                ts_move.goto_next_start("@function.outer", "textobjects")
            end)
            vim.keymap.set("n", "<leader>lc", function()
                ts_move.goto_next_start("@class.outer", "textobjects")
            end)
        end,
    },

    { --[[ treesj ]]
        "Wansmer/treesj",
        cmd = {
            "TSJToggle",
            "TSJSplit",
            "TSJJoin",
        },
        keys = {
            { "gS", "<cmd>TSJSplit<CR>", desc = "Split" },
            { "gJ", "<cmd>TSJJoin<CR>", desc = "Join" },
        },
        dependencies = {
            "nvim-treesitter/nvim-treesitter",
        },
        opts = {
            max_join_length = 500,
            use_default_keymaps = false,
        },
    },

    { --[[ ts-node-action ]]
        "ckolkey/ts-node-action",
        keys = {
            {
                "<leader>tk",
                function()
                    require("ts-node-action").node_action()
                end,
                desc = "Trigger Node Action",
                silent = true,
            },
        },
        config = function()
            local helpers = require("ts-node-action.helpers")

            require("ts-node-action").setup({
                javascript = {
                    ["update_expression"] = function(node)
                        local default_increment_operators = {
                            ["++"] = "+=1",
                            ["+=1"] = "++",
                            ["--"] = "-=1",
                            ["-=1"] = "--",
                        }
                        local replacement = {}
                        for child, _ in node:iter_children() do
                            local text = helpers.node_text(child)
                            if default_increment_operators[text] then
                                table.insert(replacement, default_increment_operators[text])
                            else
                                table.insert(replacement, text)
                            end
                        end
                        return table.concat(replacement, " ")
                    end,
                    ["augmented_assignment_expression"] = function(node)
                        local default_increment_operators = {
                            ["+="] = "++",
                            ["-="] = "--",
                        }
                        local replacement = {}
                        for child, _ in node:iter_children() do
                            local text = helpers.node_text(child)
                            if default_increment_operators[text] then
                                table.insert(replacement, default_increment_operators[text])
                            else
                                table.insert(replacement, text)
                            end
                        end
                        return table.concat(replacement, " ")
                    end,
                },
            })
        end,
    },
}
