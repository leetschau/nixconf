{ pkgs, ... }: {
  programs.neovim = {
    plugins = with pkgs.vimPlugins; [
      vim-moonfly-colors
      nightfly # Changed from vim-nightfly-colors
      tokyonight-nvim
      lualine-nvim
      nvim-web-devicons
      nvim-tree-lua
      aerial-nvim # outline
      (nvim-treesitter.withPlugins (p: [ p.python p.lua p.go p.rust ]))
    ];

    initLua = ''
      -- Colorscheme
      vim.cmd([[colorscheme tokyonight-night]])

      -- The debugger marks the line it stopped on with DebugPC, and its sign DapStopped takes its colour
      -- from SignColumn. tokyonight gives DebugPC the sidebar colour, barely a step from the background.
      -- The stop line gets the selection colour, the arrow the colour of Debug; set again whenever the
      -- colourscheme changes.
      local function dap_highlights()
        local visual = vim.fn.synIDtrans(vim.fn.hlID("Visual"))
        local visual_bg = vim.fn.synIDattr(visual, "bg#")
        vim.api.nvim_set_hl(0, "DebugPC", { bg = visual_bg ~= "" and visual_bg or "#2a3f5f" })
        vim.api.nvim_set_hl(0, "DapStopped", { link = "Debug" })
        vim.fn.sign_define("DapStopped", { text = "→", texthl = "DapStopped", linehl = "DebugPC" })
      end
      dap_highlights()
      vim.api.nvim_create_autocmd("ColorScheme", { callback = dap_highlights })

      -- Nvim-Tree
      vim.g.loaded_netrw = 1
      vim.g.loaded_netrwPlugin = 1
      vim.cmd([[ highlight NvimTreeFolderArrowClosed guifg=#3FC5FF ]])
      vim.cmd([[ highlight NvimTreeFolderArrowOpen guifg=#3FC5FF ]])
      require("nvim-tree").setup({
        view = { width = 35, relativenumber = true },
        renderer = { indent_markers = { enable = true } },
        actions = { open_file = { window_picker = { enable = false } } },
      })
      vim.keymap.set("n", "<leader>ee", "<cmd>NvimTreeToggle<cr>", {desc = "Toggle file explorer"})

      -- Lualine
      require('lualine').setup({ options = { theme = 'gruvbox_dark' } })

      -- Treesitter
      require("nvim-treesitter").setup({
        highlight = { enable = true },
        indent = { enable = true },
      })

      -- Aerial Outline
      require('aerial').setup({})
      vim.keymap.set("n", "<leader>ow", "<cmd>AerialToggle<cr>", {desc = "Toggle outline"})

      vim.keymap.set("n", "<leader>v", "<cmd>Telescope colorscheme<cr>", {desc = "Colorscheme picker"})
    '';
  };
}
