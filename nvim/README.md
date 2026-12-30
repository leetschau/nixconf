# Neovim

Everything Neovim uses is declared in this directory and installed by Home Manager. Nothing under
`~/.config/nvim/` or `~/.local/share/nvim/` is edited by hand: both are read-only links into the
Nix store.

- [Layout](#layout)
- [Trying a change before switching](#trying-a-change-before-switching)
- [Three mechanisms, three roles](#three-mechanisms-three-roles)
- [For Python: analysing code with the LSP, a REPL and the debugger](#for-python-analysing-code-with-the-lsp-a-repl-and-the-debugger)
- [Troubleshooting](#troubleshooting)

## Layout

| File | Declares |
|---|---|
| `default.nix` | imports the others; Neovim itself and general tools (`python3`, `go`, `rustc`, ...) on Neovim's PATH |
| `options.nix` | options, window keys, toggles, file types |
| `ui.nix` | colorscheme, nvim-tree, lualine, treesitter (python, lua, go, rust), the aerial outline |
| `coding.nix` | autopairs, surround, comment, flash, parinfer, the zoom window, IME switching |
| `lsp.nix` | language servers and tools on Neovim's PATH; completion (nvim-cmp, lsp-zero); the debugger (nvim-dap, dap-ui, dap-python, dap-virtual-text); Conjure; iron |
| `utils.nix` | telescope, which-key, codecompanion, the git interfaces |

Each module contributes `programs.neovim.plugins` and a piece of Lua (`initLua`). Home Manager
concatenates the Lua into `~/.config/nvim/init.lua` and links the plugins into
`~/.local/share/nvim/site/pack/hm/`.

To change anything, edit the `.nix` file here and switch with the command given in the top-level
README (`nixup <host>`, or `home-manager switch --flake ~/.config/nixos#<target>`). Changes in
`nvim/` never need `sudo`.

In a Nix string `''...''` a `${` starts a Nix interpolation. A Lua snippet that needs a literal
`${` must write it as `''${`. The same applies to `vim.g` tables such as
`vim.g["conjure#filetypes"]`: they contain no `$`, so they are safe as they are.

## Trying a change before switching

A mistake in `initLua` takes effect at the next start, and an error half way through `init.lua`
silently disables everything after it. The edited module can be checked without switching:

```bash
# 1. evaluate the module (catches Nix errors and shows the Lua it produces)
nix eval --impure --raw --expr \
  'let f = builtins.getFlake "path:/home/leo/.config/nixos"; pkgs = f.inputs.nixpkgs.legacyPackages.x86_64-linux; in (import /home/leo/.config/nixos/nvim/lsp.nix { inherit pkgs; }).programs.neovim.initLua'

# 2. splice that Lua into a copy of the generated init.lua, then run Neovim on the copy
nvim --headless -n -u /path/to/the/copy.lua some/file.py +'lua ...'
```

`nvim -u file` runs the given file as `init.lua` with the installed plugins.

## Three mechanisms, three roles

| | LSP | REPL | Debugger (DAP) |
|---|---|---|---|
| Question it answers | What does the **source** say this is: definition, signature, docstring, inferred type? | What is the **value** of this object right now? | What happens, step by step? |
| Runs your code | no | yes | yes |
| Who does the work | a language server (pyright for Python), attached through nvim-lspconfig and lsp-zero | a real interpreter in a split, driven by iron | debugpy inside the interpreter, driven by nvim-dap, shown by nvim-dap-ui |
| Needs the project's Python | it must be able to **find** it | yes | yes |

A fourth plugin, Conjure, is a second REPL client. It is used for the Lisp family here and is kept
away from Python; see [Conjure](#conjure-lisp-family-only).

## For Python: analysing code with the LSP, a REPL and the debugger

### Start Neovim inside the project's environment

`pyright`, `python3` and `debugpy` come from nixpkgs and are put on **Neovim's own PATH** by
`extraPackages` (`lsp.nix`, `default.nix`). They are not on the shell's PATH: `which pyright` in
fish finds nothing, inside Neovim it resolves.

That `python3` is Nix's Python, without third-party packages. When Neovim is started from an
environment that puts another Python first on PATH, a project's `nix develop` shell or its FHS
sandbox, that one is used instead. For a project with its own Python, **start Neovim from inside
that environment**, or the LSP cannot resolve the imports, the REPL lacks the libraries and the
debugger starts the wrong interpreter:

```bash
cd <project> && nix develop                 # or: nix develop --command <sandbox shell>
nvim path/to/file.py
```

### LSP: what a name is

Hover and the other commands come from pyright reading the file and the imported libraries' source.
Nothing is executed. They show what the source states: the typed signature and docstring of
`read_file`, and `pop_points: GeoDataFrame` because geopandas says so. They cannot show values (those
are asked of the REPL with `<Space>rsw`, see [REPL: iron](#repl-iron)), and parameters without type
hints appear as `Unknown`.

| Key | Does |
|---|---|
| `K` | hover: typed signature and docstring |
| `gd` | go to the definition, also into an installed library; `<C-O>` comes back |
| `grr` | references; `grt` type definition; `gri` implementation; `gO` document symbols |
| `<C-S>` in select mode | signature help while typing a call |
| `[d` `]d` `<C-W>d` | previous, next, and show the diagnostic under the cursor |
| `<F2>` | rename symbol |
| `<F3>` | format the file (in visual mode: the selection); `<Space>cf` formats without saving, `<Space>tf` toggles format on save |
| `<F4>`, `<Space>ca` | code action |
| `:checkhealth vim.lsp` | which server is attached to the buffer, with which root, command and settings |
| `:lsp restart` | restart the server of the buffer; `:lsp stop` stops it, `:lsp enable <name>` starts it again |

`K`, `grr`, `grt`, `gri`, `gO` and the diagnostic keys are Neovim's own defaults. `gd` is set in
`lsp_zero.on_attach` (`lsp.nix`) because which-key maps the `g` prefix and that makes lsp-zero skip
all of its `g...` defaults; without it `gd` is Vim's builtin "go to local declaration", not the
LSP's.

There is no `:LspInfo` here. Neovim 0.12 ships the `:lsp` command, and nvim-lspconfig then defines
none of the commands its README still lists (`LspInfo`, `LspLog`, `LspStart`, `LspStop`,
`LspRestart`); their replacements are the two lines above.

### REPL: iron

iron opens a real interpreter in a split, here IPython for Python, and sends text to it. Nothing is
analysed: what gets sent is what you choose. The `<Space>r` groups are declared in `utils.nix`, the
keys in `lsp.nix`.

| Key | Does |
|---|---|
| `<Space>rr` | start the REPL, or focus it if it is running |
| `<Space>rR` `<Space>rh` | restart it; hide its window |
| `<Space>rsi` | send the current line |
| `<Space>rsu` | send everything from the top of the file to the cursor |
| `<Space>rsp` `<Space>rsb` | send the paragraph; the code block, delimited by lines starting with `# %%` (`block_dividers` in `lsp.nix`) |
| `<Space>rsf` | send the whole file |
| `<Space>rsm` + a motion | send what the motion covers, e.g. `<Space>rsm5j` |
| `<Space>rs` in visual mode | send the selection |
| `<Space>rsw` | the value of the name at the cursor, asked of the REPL: shown in the REPL and in a window next to the cursor, which closes when the cursor moves. Inside `a.b.c`, on `a` it asks for `a`, on `b` for `a.b`, on `c` for `a.b.c` |
| `<Space>rmm` + a motion, or in visual mode | mark a piece of code to send again later |
| `<Space>rme` | send the last mark |

A way to read a script with it:

1. Start Neovim in the directory the script expects (the REPL inherits Neovim's working directory).
2. `<Space>rr`, then `<C-H>` to come back to the code (`<C-L>` goes to the REPL).
3. Put the cursor further down the file and press `<Space>rsu`: everything up to there has run.
4. In the REPL window use IPython as it is: `obj?`, `%run script.py`, `%run -d script.py`,
   `%debug`, `!chafa out/1.png`.

Three things to know:

- **The values are the REPL's.** `<Space>rsw` shows what the REPL holds since the last time the code
  was sent. After editing a line, send it again (`<Space>rsi`) before asking; a name the REPL has
  not seen yet answers `NameError`.
- **The REPL keeps the modules it has imported.** After editing an imported file, a rerun keeps
  using the old module. Run `%load_ext autoreload` and `%autoreload 2` in the REPL before editing
  again, or `import importlib, name; importlib.reload(name)`.
- **The working directory matters.** Relative paths in the script resolve against the directory
  Neovim was started in; `:cd <dir>` changes it before the REPL starts.

### Debugger

| Key | Does |
|---|---|
| `<Space>db` | toggle a breakpoint on the current line |
| `<Space>dc` | start, or continue to the next breakpoint |
| `<Space>di` `<Space>do` `<Space>dO` | step into, over, out |
| `<Space>dd` | show or hide the debugger windows |
| `<Space>dr` | the debugger's own REPL: evaluate expressions in the stopped frame |
| `<Space>dq` | end the session |

What to expect:

- `<Space>dc` asks for a configuration first: **`file`** launches the current file, `file:args`
  passes arguments, `attach` connects to a running process, `file:doctest` runs doctests.
- The windows open by themselves when the session starts (scopes, stacks, watches, breakpoints, a
  console with the program's output, a REPL) and close when it ends.
- While stopped, the value of each variable in scope is shown inline, after its name on the line
  where it is defined (`nvim-dap-virtual-text`; options such as `commented` or `all_references` go
  into its `setup()` in `lsp.nix`).
- The variables in the "Scopes" window carry their runtime type.
- The line the program stopped on is highlighted with the selection colour, with an orange `→` in
  the sign column (`DebugPC` and `DapStopped`, defined in `ui.nix`: nvim-dap's own defaults are
  nearly invisible on tokyonight). After each step Neovim's cursor is on that line, and the focus
  returns to the code window even if it was in a debugger window.
- Each session is a new process: nothing persists from the previous run, and imported files are
  always the current ones.
- Processes started by the program are not followed. To debug a function that runs in a pool,
  call it directly: set a breakpoint inside it and run a one-line script that calls it.
- The "console" window is the terminal in which debugpy starts the program, in Neovim's own
  environment: its `print()` output is there, and the program is run with the command named by
  `pythonPath` in the `file` configuration. `lsp.nix` sets it to the same command that starts the
  adapter (`vim.fn.exepath("python")`), so that the program runs where the adapter runs.

### Four ways to run and inspect Python code

| | iron in Neovim | Conjure in Neovim | IPython in a separate terminal | the debugger in Neovim |
|---|---|---|---|---|
| What it is | the real IPython in a split | a hidden interpreter driven over pipes; results in a HUD and a log | the real IPython, full screen | breakpoints, stepping, variable windows |
| Type in it directly | yes | no | yes | in its REPL, while stopped |
| Completion menu, history, `%debug` prompts | yes | no (`--simple-prompt`) | yes | no |
| Send "up to the cursor" from the code | yes | no (whole forms) | by hand | n/a |
| Value of the name at the cursor, from the code | yes, `<Space>rsw` | `K` asks its own interpreter, which has not run the code | by hand | inline, while stopped |

When to use which:

| Situation | Use |
|---|---|
| Reading code: run it, then inspect objects with `?`, `%run`, helper functions | iron |
| The value of a variable at the cursor, without leaving the code | iron: `<Space>rsw`; the debugger shows them inline while stopped |
| Understanding an algorithm step by step, seeing every variable after each step | the debugger |
| Following calls into functions, the call stack, conditional breakpoints | the debugger |
| A program raised: see the frame and locals where it happened | iron or a terminal: `%debug`, or start with `--pdb` |
| A long investigation, or long output (big tables) | a separate terminal |
| A quick expression without leaving the code | Conjure (for the languages it handles) |

Conjure can be pointed at IPython too (`vim.g["conjure#client#python#stdio#command"]`), but it
still has no interactive terminal, and its `K` and `gd` collide with the LSP's.

### Conjure (Lisp family only)

Conjure evaluates code by syntactic form (through treesitter), shows results in the HUD at the top
right and in its log window, and is kept for the languages it was made for: Clojure, Fennel, Hy,
Julia, Scheme, Lua and the others listed in `vim.g["conjure#filetypes"]` (`lsp.nix`). There `<Space>`
is Conjure's `<localleader>`: `<Space>ee` evaluates the form under the cursor, `<Space>eb` the
buffer, `<Space>ls` opens the log, `K` shows the documentation of the word under the cursor and
`gd` its definition, both asked of the running REPL.

Python is not in that list. Conjure's Python client would start its own interpreter for every
Python file and bind `K` to `help(<word>)` in it, which answers `NameError: name '...' is not
defined` until that name has been evaluated, and hides the LSP's hover.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `K` shows `NameError: name '...' is not defined` | Conjure took `K` for Python | `"python"` must not be in `vim.g["conjure#filetypes"]` (`lsp.nix`); `:lua print(vim.inspect(vim.g["conjure#filetypes"]))` |
| `K` shows no signature, imports are underlined | the language server is not attached, or cannot find the Python | `:checkhealth vim.lsp`; start Neovim inside the project's environment |
| `E492: Not an editor command: LspInfo` | that command is not defined on Neovim 0.12 | `:checkhealth vim.lsp`; see the note under the LSP keys |
| `gd` does something odd | it is Vim's builtin `gd` | the explicit mapping from `lsp_zero.on_attach` is missing |
| `<Space>dc` fails with "command ... of adapter exited" | Neovim's `python` has no debugpy, or is the wrong interpreter | start Neovim inside the project's environment |
| "Debug adapter didn't respond", and the session starts anyway | the adapter took more than 4 s to answer | harmless; the line below is the real failure |
| `<Space>dc` shows "Debug adapter didn't respond", then "Error on launch: Timed out waiting for launcher to connect"; the breakpoint is never hit | debugpy started the program in Neovim's terminal with the interpreter's own path, which it reports from where the adapter runs. That path cannot run in Neovim's terminal when `python` is a launcher script for a sandboxed interpreter | `pythonPath` in the `file` configuration must be the command that starts the adapter (`vim.fn.exepath("python")`, `lsp.nix`); `:lua print(vim.inspect(require("dap").configurations.python[1].pythonPath))` |
| The REPL cannot import the project's modules | the REPL has the wrong interpreter or working directory | same, and `:pwd` before `<Space>rr` |
| A rerun uses old code after editing an imported file | imported modules are cached | `%autoreload 2` in the REPL |
| `<Space>rsw` says "No REPL yet" | no REPL is running for this file type | `<Space>rr`, send the code (`<Space>rsu`), then `<Space>rsw` |
| `<Space>rsw` shows `NameError: name '...' is not defined` | the REPL has not run the line that defines the name, or was restarted | put the cursor below that line and press `<Space>rsu` |
| `<Space>rsw` shows an old value | the line that changes it has not been sent since the edit | send it (`<Space>rsi`), then ask again |
| `<Space>rsw` shows no window | the REPL is busy, or waiting at a `...:` prompt; the answer, if any, is in the REPL window | `<Space>rr` to look at it, `Ctrl-C` there |
| Stepped, but the stop line is hard to find | nvim-dap marks it with `DebugPC` and the sign `DapStopped`; with tokyonight's own `DebugPC` the line is one step from the background | `dap_highlights` in `ui.nix` must have run: `:hi DebugPC` shows the `Visual` background, `:hi DapStopped` the `Debug` colour; the sign column must be visible (`signcolumn`) |
| A message "command ... of adapter `python` exited with 1" when a session ends | printed when the program is terminated at the end of a session; the session itself completed | harmless |
| An error half way through `init.lua` | a plugin is missing or a typo | check with [Trying a change before switching](#trying-a-change-before-switching) |
