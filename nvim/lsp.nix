{ pkgs, ... }: {
  programs.neovim = {
    extraPackages = with pkgs; [
      gopls
      lua-language-server
      pyright
      rust-analyzer
      harper

      cljfmt
      gotools
      stylua
      yapf

      python3Packages.debugpy
      delve
      vscode-extensions.vadimcn.vscode-lldb
    ];

    plugins = with pkgs.vimPlugins; [
      nvim-lspconfig
      neodev-nvim
      lsp-zero-nvim
      cmp-nvim-lsp
      nvim-cmp
      luasnip
      fidget-nvim
      
      nvim-dap
      nvim-dap-ui
      nvim-nio
      nvim-dap-go
      nvim-dap-python
      nvim-dap-virtual-text
      
      conform-nvim
      rustaceanvim
      
      conjure
      cmp-conjure
      vim-hy
      iron-nvim
    ];

    initLua = ''
      -- Conjure is for the Lisp family only. Its Python client binds K and gd to its own commands
      -- (K evaluates help(<word>) in its REPL, which answers NameError), hiding the LSP hover.
      -- Python's REPL is iron, see below. init.lua runs before the plugins, so this is in time.
      vim.g["conjure#filetypes"] = { "clojure", "elixir", "fennel", "janet", "javascript", "hy", "julia", "racket", "scheme", "lua", "lisp", "ruby", "rust", "sql", "typescript", "php", "r" }

      -- Conform (Formatting)
      _G.format_on_save_enabled = true
      require("conform").setup({
        formatters_by_ft = {
          clojure = { "cljfmt" },
          lua = { "stylua" },
          go = { "goimports", "gofmt" },
          python = { "yapf" },
        },
        format_on_save = function(bufnr)
          if _G.format_on_save_enabled then
            return { lsp_fallback = true, timeout_ms = 5000 }
          else
            return nil
          end
        end,
      })
      vim.keymap.set("n", "<leader>cf", function() require("conform").format() end, {desc = "Format codes"})

      -- LSP Zero Setup
      local lsp_zero = require("lsp-zero")
      lsp_zero.on_attach(function(_, bufnr)
        lsp_zero.default_keymaps({ buffer = bufnr })
        -- which-key maps the "g" prefix, so lsp-zero's "is this key taken?" check is true for every
        -- "g…" key and it silently skips gd, gr, gi, go and gs. Neovim's own defaults cover
        -- references (grr), type definition (grt), implementation (gri) and symbols (gO), not gd.
        vim.keymap.set("n", "gd", "<cmd>lua vim.lsp.buf.definition()<cr>", { buffer = bufnr, desc = "Go to definition" })
        vim.keymap.set("n", "<leader>ca", function() vim.lsp.buf.code_action() end, { buffer = bufnr, desc = "Code Action" })
      end)

      -- Diagnostics
      vim.diagnostic.config({
        virtual_text = true,
        signs = true,
        underline = true,
      })

      -- Harper toggle
      vim.keymap.set("n", "<leader>th", function()
        local clients = vim.lsp.get_clients({ name = "harper_ls" })
        if #clients > 0 then
          for _, c in ipairs(clients) do
            c:stop()
          end
          vim.notify("Harper off")
        else
          vim.lsp.start({
            name = "harper_ls",
            cmd = { "harper-ls", "--stdio" },
            root_markers = { ".git" },
            settings = {
              ["harper-ls"] = {
                diagnosticSeverity = "warning",
              },
            },
          })
          vim.notify("Harper on")
        end
      end, { desc = "Toggle Harper" })
      
      if vim.lsp.enable then
        vim.lsp.config('harper_ls', {
          cmd = { 'harper-ls', '--stdio' },
          filetypes = { 'markdown', 'gitcommit', 'text', 'plaintext' },
          root_markers = { '.git' },
          settings = {
            ["harper-ls"] = {
              diagnosticSeverity = "warning",
            },
          },
        })
        vim.lsp.enable('gopls')
        vim.lsp.enable('lua_ls')
        vim.lsp.enable('pyright')
        vim.lsp.enable('harper_ls')
      else
        local lspconfig = require('lspconfig')
        lspconfig.gopls.setup({})
        lspconfig.lua_ls.setup({})
        lspconfig.pyright.setup({})
        lspconfig.harper_ls.setup({
          settings = {
            ["harper-ls"] = {
              diagnosticSeverity = "warning",
            },
          },
        })
      end

      -- CMP
      local cmp = require("cmp")
      cmp.setup({
        mapping = {
          ["<TAB>"] = cmp.mapping.confirm({ select = true }),
        },
        sources = {
          { name = 'nvim_lsp' },
          { name = 'conjure' },
        }
      })

      -- Rustaceanvim
      vim.g.rustaceanvim = {
        server = {
          cmd = function()
            return { 'rust-analyzer' }
          end,
        },
        dap = {
          adapter = function()
            return {
              type = 'server',
              host = '127.0.0.1',
              port = '$' .. '{port}',
              executable = {
                command = '${pkgs.vscode-extensions.vadimcn.vscode-lldb}/share/vscode/extensions/vadimcn.vscode-lldb/adapter/codelldb',
                args = { '--port', '$' .. '{port}' },
              },
            }
          end,
        },
      }

      -- Dap (Go, Python, Rust)
      require("dap-go").setup()
      -- debugpy starts the debugged program in a terminal of Neovim, with the interpreter named by
      -- pythonPath. Use the same command that starts the adapter. The default is the interpreter's own
      -- sys.executable, which it reports from where it runs: if "python" on PATH is a launcher script for
      -- an interpreter that only works inside a sandbox, that path cannot run in Neovim's terminal, and
      -- the session fails with "Timed out waiting for launcher to connect".
      local python = vim.fn.exepath("python")
      require("dap-python").setup(python, { pythonPath = python })
      require("dapui").setup()
      local dap = require("dap")
      -- open the DAP UI with the session and close it when the session ends
      local dapui = require("dapui")
      dap.listeners.after.event_initialized["dapui_config"] = function()
        dapui.open()
      end
      dap.listeners.before.event_terminated["dapui_config"] = function()
        dapui.close()
      end
      dap.listeners.before.event_exited["dapui_config"] = function()
        dapui.close()
      end
      -- show the value of every variable at the end of its line while stepping
      require("nvim-dap-virtual-text").setup()
      dap.adapters.codelldb = {
        type = 'server',
        host = '127.0.0.1',
        port = '$' .. '{port}',
        executable = {
          command = '${pkgs.vscode-extensions.vadimcn.vscode-lldb}/share/vscode/extensions/vadimcn.vscode-lldb/adapter/codelldb',
          args = { '--port', '$' .. '{port}' },
        },
      }
      dap.configurations.rust = dap.configurations.rust or {
        {
          name = "Launch bin",
          type = "codelldb",
          request = "launch",
          program = function()
            return vim.fn.input('Path to executable: ', vim.fn.getcwd() .. '/target/debug/simhash-lsh-uf', 'file')
          end,
          args = function()
            local a = vim.fn.input('Args: ', '-i data/sample.csv')
            return vim.split(a, ' ')
          end,
          cwd = vim.fn.getcwd(),
          stopOnEntry = false,
        },
      }
      vim.keymap.set("n", "<leader>db", function() require("dap").toggle_breakpoint() end, {desc = "toggle Breakpoint"})
      vim.keymap.set("n", "<leader>dc", function() require("dap").continue() end, {desc = "Continue"})
      vim.keymap.set("n", "<leader>di", function() require("dap").step_into() end, {desc = "Step Into"})
      vim.keymap.set("n", "<leader>do", function() require("dap").step_over() end, {desc = "Step Over"})
      vim.keymap.set("n", "<leader>dO", function() require("dap").step_out() end, {desc = "Step Out"})
      vim.keymap.set("n", "<leader>dd", function() require("dapui").toggle() end, {desc = "Toggle DAP UI"})
      vim.keymap.set("n", "<leader>dr", function() require("dap").repl.toggle() end, {desc = "Toggle REPL"})
      vim.keymap.set("n", "<leader>dq", function() require("dap").terminate() end, {desc = "Terminate"})
      vim.api.nvim_create_autocmd("FileType", {
        pattern = "rust",
        callback = function()
          vim.keymap.set("n", "<leader>dR", function()
            vim.cmd('RustLsp debuggables')
          end, { buffer = true, desc = "Rust Debuggables" })
        end,
      })

      -- Iron REPL
      local cfn = vim.api.nvim_buf_get_name(0)
      require("iron.core").setup({
        config = {
          scratch_repl = true,
          repl_definition = {
            go = { command = { "bash" } },
            lua = { command = { "lua" } },
            python = { command = { "ipython" }, block_dividers = { "# %%", "#%%" } },
          },
          repl_open_cmd = require("iron.view").split.vertical.botright("50%"),
        },
      })
      -- Iron keys; the <leader>r groups are declared in utils.nix. The REPL runs in the working
      -- directory of Neovim, so open Neovim in the directory the code expects.
      local iron = require("iron.core")
      vim.keymap.set("n", "<leader>rr", "<cmd>IronRepl<cr>", { desc = "Start or focus the REPL" })
      vim.keymap.set("n", "<leader>rR", "<cmd>IronRestart<cr>", { desc = "Restart the REPL" })
      vim.keymap.set("n", "<leader>rh", "<cmd>IronHide<cr>", { desc = "Hide the REPL window" })
      vim.keymap.set("n", "<leader>rsi", iron.send_line, { desc = "Send the current line" })
      vim.keymap.set("n", "<leader>rsu", iron.send_until_cursor, { desc = "Send everything up to the cursor" })
      vim.keymap.set("n", "<leader>rsp", iron.send_paragraph, { desc = "Send the paragraph" })
      vim.keymap.set("n", "<leader>rsb", iron.send_code_block, { desc = "Send the code block (# %% cell)" })
      vim.keymap.set("n", "<leader>rsm", iron.send_motion, { desc = "Send a motion" })
      vim.keymap.set("n", "<leader>rsf", iron.send_file, { desc = "Send the whole file" })
      vim.keymap.set("v", "<leader>rs", iron.visual_send, { desc = "Send the selection" })
      vim.keymap.set("n", "<leader>rmm", iron.mark_motion, { desc = "Mark a motion" })
      vim.keymap.set("v", "<leader>rmm", iron.mark_visual, { desc = "Mark the selection" })
      vim.keymap.set("n", "<leader>rme", iron.send_mark, { desc = "Send the last mark" })

      -- <leader>rsw: the value of the name under the cursor, asked of the REPL. The LSP knows the source
      -- (types, docstrings); values only exist in the REPL's process. The answer appears in the REPL and
      -- in a window next to the cursor, which closes when the cursor moves.
      do
        local value_window = { win = nil, timer = nil }

        local function close_value_window()
          if value_window.timer then
            value_window.timer:stop()
            value_window.timer:close()
            value_window.timer = nil
          end
          vim.api.nvim_create_augroup("IronValue", { clear = true })
          if value_window.win and vim.api.nvim_win_is_valid(value_window.win) then
            vim.api.nvim_win_close(value_window.win, true)
          end
          value_window.win = nil
        end

        local function show_value_window(lines, anchor)
          close_value_window()
          while #lines > 0 and vim.trim(lines[#lines]) == "" do lines[#lines] = nil end
          if #lines == 0 then
            lines = { "(the REPL printed nothing: the value is None, or the input was not an expression)" }
          end
          local max_height = math.max(5, math.floor(vim.api.nvim_win_get_height(anchor.win) / 2))
          local width = 1
          for _, line in ipairs(lines) do width = math.max(width, vim.fn.strdisplaywidth(line)) end
          if #lines > max_height then
            local hidden = #lines - max_height + 1
            lines = vim.list_slice(lines, 1, max_height - 1)
            lines[#lines + 1] = "… " .. hidden .. " more lines, in the REPL window"
          end
          local buf = vim.api.nvim_create_buf(false, true)
          vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
          local ok, win = pcall(vim.api.nvim_open_win, buf, false, {
            relative = "win", win = anchor.win, row = anchor.row, col = anchor.col,
            width = math.min(width + 1, math.floor(vim.api.nvim_win_get_width(anchor.win) * 0.8)),
            height = #lines,
            style = "minimal", border = "rounded", focusable = false,
          })
          if not ok then return end
          value_window.win = win
          vim.api.nvim_create_augroup("IronValue", { clear = true })
          for _, event in ipairs({ "CursorMoved", "CursorMovedI", "BufLeave", "InsertEnter" }) do
            vim.api.nvim_create_autocmd(event, { group = "IronValue", callback = close_value_window })
          end
        end

        -- IPython's idle prompt, "In [12]: ", is the last line of the REPL buffer. Returns its number
        -- and the number of lines.
        local function prompt_number(buf)
          local count = vim.api.nvim_buf_line_count(buf)
          local last = vim.api.nvim_buf_get_lines(buf, count - 1, count, false)[1] or ""
          return tonumber(last:match("^In %[(%d+)%]:%s*$")), count
        end

        -- the name at the cursor. Inside "a.b.c" it is the chain up to the cursor: on "a" it is a,
        -- on "b" a.b, on "c" a.b.c.
        local function expression_at_cursor()
          local text = vim.fn.expand("<cword>")
          local row, col = unpack(vim.api.nvim_win_get_cursor(0))
          -- parse explicitly: vim.treesitter.get_node() returns nil in a buffer nobody has parsed yet
          local ok, parser = pcall(vim.treesitter.get_parser, 0)
          if not ok or not parser then return text end
          local found, node = pcall(function()
            return parser:parse()[1]:root():named_descendant_for_range(row - 1, col, row - 1, col + 1)
          end)
          if not found or not node then return text end
          local top = node
          while top:parent() and top:parent():type() == "attribute" do top = top:parent() end
          if top:type() == "identifier" or top:type() == "attribute" then
            local start_row, start_col = top:start()
            local end_row, end_col = node:end_()
            if end_row > start_row or end_col > start_col then
              text = table.concat(vim.api.nvim_buf_get_text(0, start_row, start_col, end_row, end_col, {}), "")
            end
          end
          return text
        end

        local function value_at_cursor()
          local iron = require("iron.core")
          local ft = vim.bo.filetype
          local meta = require("iron.state").get_repl(ft)
          if not meta or not vim.api.nvim_buf_is_valid(meta.bufnr) then
            vim.notify("No REPL yet: start it with <Space>rr and run the code that defines the variable", vim.log.levels.WARN, { title = "iron" })
            return
          end
          local expression = expression_at_cursor()
          if expression == "" then return end
          local anchor = { win = vim.api.nvim_get_current_win() }
          local before, line_before = prompt_number(meta.bufnr)
          iron.send(ft, { expression })
          close_value_window()
          local waited = 0
          value_window.timer = vim.uv.new_timer()
          value_window.timer:start(100, 100, vim.schedule_wrap(function()
            waited = waited + 100
            local now, line_now = prompt_number(meta.bufnr)
            if now and now ~= before and line_now > line_before then
              local lines = vim.api.nvim_buf_get_lines(meta.bufnr, line_before - 1, line_now - 1, false)
              -- the first line is the echoed input on the prompt line, "In [12]: world"
              if lines[1] and vim.trim(lines[1]:gsub("^In %[%d+%]:%s*", "")) == expression then table.remove(lines, 1) end
              if not vim.api.nvim_win_is_valid(anchor.win) then return end
              anchor.row, anchor.col = unpack(vim.api.nvim_win_get_cursor(anchor.win))
              show_value_window(lines, anchor)
            elseif waited >= 5000 then
              close_value_window()
            end
          end))
        end

        vim.keymap.set("n", "<leader>rsw", value_at_cursor, { desc = "Send the name at the cursor (value from the REPL)" })
      end
    '';
  };
}
