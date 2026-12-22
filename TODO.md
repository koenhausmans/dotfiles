Dotfiles
=========

Neovim ToDo
------------

### Plugins to consider

- [ ] nvim-dap -> Debugger client (breakpoints, stepping, variable inspection) through
      debug adapters such as codelldb for Rust/C and debugpy for Python. Needs nvim-dap-ui
      or nvim-dap-view for a usable UI; replaces no current plugins.
      Look at kickstart.nvim `kickstart/plugins/debug.lua`
- [ ] dropbar.nvim -> Replacement for nvim-treesitter-context
- [ ] mini.nvim considerations:
  - [ ] Consider mini.hipatterns instead of todo-comments.nvim
  - [ ] Consider mini.cursorword instead of vim-illuminate, no more shortcuts for navigating (Is `]r/[r` useful?)
  - [ ] Consider mini.indentscope plus leadmultispace instead of indent-blankline
  - [ ] Consider mini.notify for vim.notify overridng
- [ ] NMAC427/guess-indent.nvim : Auto-recognize indentation of file
  - Is there another alternative from mini.nvim?

- [X] Add a `[T]oggle [T]odo` command with `<leader>tt` that toggles a todo item (when running Markview). It should add a [x] inside the []-brackets, or remove it when its already present.

- [X] Add same default models as for pi (plan-mode and normal mode)