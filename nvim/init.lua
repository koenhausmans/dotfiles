-- vim: foldmethod=marker

--- OPTIONS {{{
do
    -- Enable faster startup by caching compiled Lua modules
    vim.loader.enable()

    -- Set comma as the leader key
    vim.g.mapleader = ','
    vim.g.maplocalleader = ','

    -- Make line numbers default and add relative
    vim.o.number         = true
    vim.o.relativenumber = true

    -- Enable mouse mode, can be useful for resizing splits for example!
    vim.o.mouse = 'a'

    -- Don't show the mode, since it's already in the status line
    vim.o.showmode  = false

    -- Sync clipboard between OS and Neovim.
    vim.schedule(function() vim.o.clipboard = 'unnamedplus' end)

    -- Enable undo/redo changes even after closing and reopening a file
    vim.o.undofile = true

    -- Keep signcolumn on by default
    vim.o.signcolumn = 'yes'

    -- Decrease update time
    vim.o.updatetime = 300

    -- Decrease mapped sequence wait time
    vim.o.timeoutlen = 300

    -- Configure how new splits should be opened
    vim.o.splitright = true
    vim.o.splitbelow = true

    -- Sets how neovim will display certain whitespace characters in the editor.
    vim.o.list = true
    vim.opt.listchars = { tab = '» ', trail = '•', nbsp = '␣', precedes = '⟨', extends = '⟩' }

    -- Preview substitutions live, as you type!
    -- TODO: Change?
    vim.o.inccommand = 'split'

    -- Show which line your cursor is on
    vim.o.cursorline = true

    -- Rounded borders for floating windows (LSP hover, diagnostics, Git previews)
    vim.o.winborder = 'rounded'

    -- Minimal number of screen lines to keep above and below the cursor.
    vim.o.scrolloff = 5
    vim.o.sidescrolloff = 2

    -- If performing an operation that would fail due to unsaved changes raise a dialog asking if you wish to save the current file(s)
    vim.o.confirm = true

    -- Case-insensitive searching
    vim.o.ignorecase = true
    vim.o.smartcase = true

    -- Highlight search
    vim.o.hlsearch = true

    --
    -- Indentation behavior
    --
    vim.o.expandtab = true
    vim.o.shiftround = true
    vim.o.shiftwidth = 4
    vim.o.softtabstop = 4
    vim.o.tabstop = 4

    vim.api.nvim_create_user_command('Indent', function(args)
        local n = tonumber(args.args)
        if not n or n <= 0 or n % 1 ~= 0 then
            error('Indent requires a positive integer')
        end
        vim.bo.shiftwidth = n
        vim.bo.softtabstop = n
        vim.bo.tabstop = n
    end, { nargs = 1 })

    -- Enable break indent
    vim.o.breakindent = true

    -- Enable break character display
    vim.o.showbreak = '↪ '

    -- FOLD BEHAVIOR
    vim.o.foldmethod = 'marker'
    vim.opt.foldopen:append('jump')

    --
    -- WINDOW BEHAVIOR
    --
    vim.opt.fillchars:append({ vert = '┃', horiz = '━', horizup = '┻', horizdown = '┳',
        vertleft = '┫', vertright = '┣', verthoriz = '╋' })

    -- [ Format options ]
    -- Recognize numbered lists when joining lines
    vim.opt.formatoptions:append('n')

    -- ctags from git dir or project root
    vim.opt.tags:prepend('./.git/tags;')

    -- Complete files and directories without regard to case
    vim.o.wildignorecase = true

    -- Abbreviation for current folder in commandline
    vim.cmd("cabbr <expr> %% expand('%:p:h')")

    -- Cursor shape per mode.
    -- Non-blinking: steady block in normal/visual, bar in insert, underline in replace.
    -- Blinking in insert mode (700 ms delay before first blink, 400 ms on, 250 ms off).
    vim.o.guicursor = 'n-v-c:block,i-ci-ve:ver40-blinkwait700-blinkon400-blinkoff250,r-cr:hor20,o:hor50'
    vim.o.termguicolors = true

    -- Load trusted project-local configuration from .nvim.lua.
    vim.o.exrc = true

end

--- END OPTIONS }}}
--- FILE CHANGES {{{
do
    local api = vim.api
    local group = api.nvim_create_augroup('ExternalFileChanges', { clear = true })
    local files = {}
    local max_size = 4 * 1024 * 1024

    local function read_disk(path)
        local stat = vim.uv.fs_stat(path)
        if not stat or stat.type ~= 'file' or stat.size > max_size then return end
        local file = io.open(path, 'rb')
        if not file then return end
        local text = file:read(max_size + 1)
        file:close()
        if text == nil and stat.size == 0 then return '' end
        if text and #text <= max_size then return text end
    end

    local function decode(text, fileformat)
        if text:sub(1, 3) == '\239\187\191' then return end
        if fileformat == 'dos' then
            if text:sub(1, 1) == '\n' or text:find('[^\r]\n') then return end
            text = text:gsub('\r\n', '\n')
        end
        if text:find('[%z\r]') then return end
        local eol = text:sub(-1) == '\n'
        local lines = vim.split(eol and text:sub(1, -2) or text, '\n', { plain = true })
        return lines, eol
    end

    local function remember_disk(buf)
        files[buf] = nil
        local path = api.nvim_buf_get_name(buf)
        local bo = vim.bo[buf]
        if path == '' or bo.buftype ~= '' or bo.binary or bo.bomb
            or (bo.fileencoding ~= '' and bo.fileencoding ~= 'utf-8')
            or (bo.fileformat ~= 'unix' and bo.fileformat ~= 'dos') then return end
        local base = read_disk(path)
        if base == nil then return end
        local lines, eol = decode(base, bo.fileformat)
        -- The file may have changed again since Neovim read or wrote it.
        if lines and (base == '' or eol == bo.endofline)
            and vim.deep_equal(lines, api.nvim_buf_get_lines(buf, 0, -1, false)) then
            files[buf] = { path = path, base = base, fileformat = bo.fileformat }
        end
    end

    local function merge_file(local_text, base, disk)
        local dir = vim.fn.tempname()
        vim.fn.mkdir(dir, '', 448) -- 0700: the snapshots can contain private text.
        local ok, result = pcall(function()
            local argv = { 'git', 'merge-file', '-p', '--' }
            for i, text in ipairs { local_text, base, disk } do
                local path = dir .. '/' .. i
                if vim.fn.writefile(vim.split(text, '\n', { plain = true }), path, 'b') ~= 0 then
                    error('Could not write merge input')
                end
                argv[#argv + 1] = path
            end
            return vim.system(argv):wait()
        end)
        vim.fn.delete(dir, 'rf')
        if not ok then error(result, 0) end
        return result
    end

    local function show_disk_diff(path, lines)
        local snapshot = api.nvim_create_buf(false, true)
        api.nvim_buf_set_name(snapshot, ('Disk snapshot: %s (%d)'):format(vim.fn.fnamemodify(path, ':t'), snapshot))
        api.nvim_buf_set_lines(snapshot, 0, -1, false, lines)
        vim.bo[snapshot].bufhidden = 'wipe'
        vim.bo[snapshot].modifiable = false
        vim.bo[snapshot].readonly = true
        vim.cmd('tab split') -- Keep this comparison separate from other diff windows.
        vim.cmd.diffthis()
        vim.cmd('vertical sbuffer ' .. snapshot)
        vim.cmd.diffthis()
        vim.cmd.wincmd('p')
    end

    local function reload(buf, manual)
        local state = files[buf]
        if not state or state.path ~= api.nvim_buf_get_name(buf) then
            if manual then vim.cmd.checktime({ args = { tostring(buf) } }) end
            return
        end
        state.pending = false
        local disk = read_disk(state.path)
        if disk == state.base then
            state.seen, state.reviewed = nil, nil
            if manual then vim.notify('File has not changed on disk') end
            return
        end
        if not manual and disk == state.seen and disk ~= nil then return end
        state.seen = disk
        if disk == nil then
            vim.notify('Cannot read changed file: ' .. state.path, vim.log.levels.WARN)
            return
        end
        local bo = vim.bo[buf]
        if not bo.modified then vim.cmd.edit(); return end

        local choice = vim.fn.confirm(('File changed on disk:\n%s'):format(state.path),
            '&Merge\n&Discard local edits and reload\n&Not now', 3)
        if choice ~= 1 and choice ~= 2 then return end
        if read_disk(state.path) ~= disk then
            vim.notify('File changed again; run :reload to review the latest version', vim.log.levels.WARN)
            return
        end
        if choice == 2 then vim.cmd('edit!'); return end

        local disk_lines = decode(disk, state.fileformat)
        local sep = state.fileformat == 'dos' and '\r\n' or '\n'
        local text = table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), sep)
        if not disk_lines or not bo.modifiable or bo.binary or bo.bomb or bo.fileformat ~= state.fileformat
            or (bo.fileencoding ~= '' and bo.fileencoding ~= 'utf-8') or text:find('%z') then
            vim.notify('This buffer or disk format cannot be merged automatically', vim.log.levels.WARN)
            return
        end
        if bo.endofline then text = text .. sep end
        local result = merge_file(text, state.base, disk)
        if result.code == 0 then
            local lines, eol = decode(result.stdout, state.fileformat)
            if not lines then error('Unexpected merge output', 0) end
            -- Break any current undo block before applying the merged text.
            vim.cmd('let &l:undolevels = &l:undolevels')
            api.nvim_buf_set_lines(buf, 0, -1, false, result.stdout == '' and {} or lines)
            bo.endofline = eol or result.stdout == ''
            state.base, state.seen, state.reviewed = disk, nil, nil
            vim.notify('Disk changes merged into buffer; not written')
        elseif result.code > 0 and result.code <= 127 and result.stdout ~= '' then
            show_disk_diff(state.path, disk_lines)
            state.reviewed = disk
            vim.notify('Merge conflict. Review the disk snapshot before writing.')
        else
            vim.notify('git merge-file failed: ' .. (result.stderr or ''), vim.log.levels.ERROR)
        end
    end

    local function guard_write(buf)
        local state = files[buf]
        if not state or state.path ~= api.nvim_buf_get_name(buf) then return end
        local disk = read_disk(state.path)
        if disk ~= state.base and (disk == nil or disk ~= state.reviewed) then
            error('File changed on disk; run :reload before writing', 0)
        end
    end

    vim.o.autoread = true
    api.nvim_create_autocmd({ 'BufReadPost', 'BufWritePost' }, {
        group = group,
        callback = function(ev) remember_disk(ev.buf) end,
    })
    api.nvim_create_autocmd({ 'BufUnload', 'BufFilePost' }, {
        group = group,
        callback = function(ev) files[ev.buf] = nil end,
    })
    api.nvim_create_autocmd('BufWritePre', {
        group = group,
        callback = function(ev)
            if vim.fn.fnamemodify(ev.file, ':p') == api.nvim_buf_get_name(ev.buf) then guard_write(ev.buf) end
        end,
    })

    local function prompt_when_current(buf)
        vim.schedule(function()
            local state = files[buf]
            if state and state.pending and api.nvim_get_current_buf() == buf and vim.fn.mode() == 'n' then
                reload(buf, false)
            end
        end)
    end
    api.nvim_create_autocmd('FileChangedShell', {
        group = group,
        callback = function(ev)
            local state = files[ev.buf]
            if not state or not vim.bo[ev.buf].modified then
                vim.v.fcs_choice = 'ask'
                return
            end
            state.pending = true
            prompt_when_current(ev.buf)
        end,
    })
    api.nvim_create_autocmd({ 'FocusGained', 'BufEnter', 'CursorHold' }, {
        group = group,
        callback = function()
            vim.cmd.checktime()
            local buf = api.nvim_get_current_buf()
            if files[buf] and files[buf].pending then prompt_when_current(buf) end
        end,
    })
    api.nvim_create_user_command('Reload', function() reload(api.nvim_get_current_buf(), true) end,
        { desc = 'Review or merge changes on disk' })
    vim.cmd("cnoreabbrev <expr> reload getcmdtype() ==# ':' && getcmdline() ==# 'reload' ? 'Reload' : 'reload'")

    api.nvim_create_user_command('SudoWrite', function()
        local buf = api.nvim_get_current_buf()
        local name = api.nvim_buf_get_name(buf)
        if name == '' or vim.bo.buftype ~= '' then
            error('SudoWrite requires a named file buffer')
        end
        guard_write(buf)
        vim.cmd('write !sudo tee -- ' .. vim.fn.shellescape(name, true) .. ' >/dev/null')
        if vim.v.shell_error ~= 0 then
            error('SudoWrite failed; buffer has not been marked saved')
        end
        vim.bo.modified = false
        remember_disk(buf)
    end, {})
    vim.cmd("cnoreabbrev <expr> w!! getcmdtype() ==# ':' && getcmdline() ==# 'w!!' ? 'SudoWrite' : 'w!!'")
end

--- END FILE CHANGES }}}
--- PLUGINS SETUP {{{

--- Because most plugins are hosted on GitHub, you can use the helper
--- function to have less repetition in the following sections.
---@param repo string
---@return string
local function gh(repo) return 'https://github.com/' .. repo end

do
    local function run_build(name, cmd, cwd)
        local result = vim.system(cmd, { cwd = cwd }):wait()
        if result.code ~= 0 then
            local output = result.stderr or ''
            if output == '' then output = result.stdout or '' end
            if output == '' then output = 'No output from build command.' end
            vim.notify(('Build failed for %s:\n%s'):format(name, output), vim.log.levels.ERROR)
        end
    end

    -- This autocommand runs after a plugin is installed or updated and
    --  runs the appropriate build command for that plugin if necessary.
    vim.api.nvim_create_autocmd('PackChanged', {
        callback = function(ev)
            local name = ev.data.spec.name
            local kind = ev.data.kind
            if kind ~= 'install' and kind ~= 'update' then return end

            if name == 'LuaSnip' then
                if vim.fn.has 'win32' ~= 1 and vim.fn.executable 'make' == 1 then
                    run_build(name, { 'make', 'install_jsregexp' }, ev.data.path)
                end
                return
            end

            if name == 'nvim-treesitter' then
                if not ev.data.active then vim.cmd.packadd 'nvim-treesitter' end
                vim.cmd 'TSUpdate'
                return
            end
        end,
    })
end

--- END PLUGINS SETUP }}}
--- KEYMAPS & AUTOCMDS {{{

do
    -- Per-buffer diagnostic display: 'text', 'lines', or 'off'
    local function diagnostic_display(bufnr)
        local display = vim.b[bufnr].diagnostic_display
        if display ~= nil then return display end
        return vim.bo[bufnr].filetype == 'markdown' and 'off' or 'text'
    end

    vim.diagnostic.config {
        update_in_insert  = false,
        severity_sort = true,
        float = { source = 'if_many' },
        underline = { severity = { min = vim.diagnostic.severity.WARN } },

        virtual_text = function(_, bufnr)
            -- Neovim accepts boolean results, but its annotation requires an options table.
            return (diagnostic_display(bufnr) == 'text') --[[@as vim.diagnostic.Opts.VirtualText]]
        end,
        virtual_lines = function(_, bufnr)
            return (diagnostic_display(bufnr) == 'lines') --[[@as vim.diagnostic.Opts.VirtualLines]]
        end,

        -- Auto open the float, so you can easily read the errors when jumping with `[d` and `]d`
        jump = {
            on_jump = function(_, bufnr)
                vim.diagnostic.open_float {
                    bufnr = bufnr,
                    scope = 'cursor',
                    focus = false,
                }
            end,
        },
    }

    -- Highlight when yanking (copying) text
    vim.api.nvim_create_autocmd('TextYankPost', {
        desc = 'Highlight when yanking (copying) text',
        group = vim.api.nvim_create_augroup('highlight-yank', { clear = true }),
        callback = function()
            local highlight = vim.hl.hl_op or vim.hl.on_yank
            highlight()
        end,
    })

    vim.api.nvim_create_autocmd('VimResized', {
        desc = 'Equalize splits when the terminal is resized',
        group = vim.api.nvim_create_augroup('equalize-on-resize', { clear = true }),
        callback = function()
            local tab = vim.api.nvim_get_current_tabpage()
            vim.cmd('tabdo wincmd =')
            vim.api.nvim_set_current_tabpage(tab)
        end,
    })

    vim.keymap.set('n', '<leader>,', ',', { desc = 'Repeat character motion backward' })

    vim.keymap.set('n', '<leader>q', '<cmd>quit<cr>', { silent = true, desc = '[Q]uit this window' })
    vim.keymap.set('n', '<leader>z', '<cmd>b#<cr>',      { silent = true, desc = 'Switch to alternate buffer' })
    vim.keymap.set('n', '<leader>w', '<cmd>write<cr>', { silent = true, desc = '[W]rite this buffer' })

    --
    -- When changing indentation, stay in visual mode if applicable
    --
    vim.keymap.set('v', '<', '<gv', { desc = 'Indent left and keep selection' })
    vim.keymap.set('v', '>', '>gv', { desc = 'Indent right and keep selection' })
    vim.keymap.set('v', '=', '=gv', { desc = 'Reindent and keep selection' })

    --
    -- Toggle wrapping, spell checking, and diagnostics through leader shortcuts
    --
    vim.keymap.set('n', '<leader>tw', function() vim.wo.wrap = not vim.wo.wrap end, { desc = '[T]oggle [W]rap' })
    vim.keymap.set('n', '<leader>ts', function() vim.wo.spell = not vim.wo.spell end, { desc = '[T]oggle [S]pell checking' })
    vim.keymap.set('n', '<leader>tv', function()
        local bufnr = vim.api.nvim_get_current_buf()
        local next_display = { text = 'lines', lines = 'off', off = 'text' }
        vim.b[bufnr].diagnostic_display = next_display[diagnostic_display(bufnr)]
        vim.diagnostic.show(nil, bufnr)
        vim.notify('Diagnostic display: ' .. vim.b[bufnr].diagnostic_display)
    end, { desc = '[T]oggle diagnostic [V]irtual text / lines' })
    vim.keymap.set('n', '<leader>td', function()
        local filter = { bufnr = vim.api.nvim_get_current_buf() }
        local enabled = not vim.diagnostic.is_enabled(filter)
        vim.diagnostic.enable(enabled, filter)
        vim.notify('Diagnostics ' .. (enabled and 'enabled' or 'disabled'))
    end, { desc = '[T]oggle [D]iagnostics' })

    --
    -- Cursorline setting follows window focus
    --
    local highlight_group = vim.api.nvim_create_augroup('HighlightFollowsFocus', { clear = true })
    vim.api.nvim_create_autocmd({ 'WinEnter', 'FocusGained' }, {
        desc = "Cursorline when window is active",
        group = highlight_group,
        callback = function() vim.wo.cursorline = true end,
    })
    vim.api.nvim_create_autocmd({ 'WinLeave', 'FocusLost' }, {
        desc = "No cursorline when window is inactive",
        group = highlight_group,
        callback = function() vim.wo.cursorline = false end,
    })

    --
    -- Relativenumber setting follows window focus
    --
    local numbers_group = vim.api.nvim_create_augroup('SmartNumbers', { clear = true })
    vim.api.nvim_create_autocmd({ 'WinEnter', 'FocusGained' }, {
        group = numbers_group,
        callback = function() vim.wo.relativenumber = vim.wo.number end,
    })
    vim.api.nvim_create_autocmd({ 'WinLeave', 'FocusLost' }, {
        group = numbers_group,
        callback = function() vim.wo.relativenumber = false end,
    })

    --
    -- Enable automatic spell checking
    --
    vim.api.nvim_create_autocmd('FileType', {
        group = vim.api.nvim_create_augroup('FileTypeSpell', { clear = true }),
        pattern = { 'markdown', 'gitcommit', 'todo' },
        callback = function() vim.o.spell = true end,
    })

    vim.api.nvim_create_autocmd('BufReadPost', {
        group = vim.api.nvim_create_augroup('LastBufferPosition', { clear = true }),
        callback = function()
            local mark = vim.api.nvim_buf_get_mark(0, '"')
            if mark[1] > 0 and mark[1] <= vim.api.nvim_buf_line_count(0) then
                vim.api.nvim_win_set_cursor(0, mark)
            end
        end,
    })
end

--- END KEYMAPS & AUTOCMDS }}}
--- UI & CORE PLUGINS {{{

do
    --
    -- mini.nvim: A collection of various small independent plugins/modules
    --
    vim.pack.add { gh 'nvim-mini/mini.nvim' }

    -- Support for pairs
    require('mini.pairs').setup()

    -- Toggle bracketed arguments between single-line and multiline layouts.
    require('mini.splitjoin').setup()

    -- Highlight trailing whitespace and trim it on demand.
    local trailspace = require('mini.trailspace')
    trailspace.setup()
    vim.keymap.set('n', '<leader>lt', trailspace.trim, { desc = '[T]rim trailing whitespace' })

    -- Support for icons
    require('mini.icons').setup()
    require('mini.icons').mock_nvim_web_devicons()

    -- Better Around/Inside textobjects
    --
    -- Examples:
    --  - va)  - [V]isually select [A]round [)]paren
    --  - yiiq - [Y]ank [I]nside [I]+1 [Q]uote
    --  - ci'  - [C]hange [I]nside [']quote
    require('mini.ai').setup {
        -- NOTE: Avoid conflicts with the built-in incremental selection mappings on Neovim>=0.12 (see `:help treesitter-incremental-selection`)
        mappings = {
            around_next = 'aa',
            inside_next = 'ii',
        },
        n_lines = 500,
    }

    -- Easier navigation with brackets; ]t / [t navigate tabs instead of treesitter nodes
    require('mini.bracketed').setup { treesitter = { suffix = '' } }
    vim.keymap.set('n', ']t', '<cmd>tabnext<cr>', { desc = 'Next tab' })
    vim.keymap.set('n', '[t', '<cmd>tabprevious<cr>', { desc = 'Previous tab' })

    -- Preserves window layout when deleting/wiping buffers (replaces vim-bbye)
    local bufremove = require('mini.bufremove')
    bufremove.setup  { silent = true }

    -- Close buffer, keep window split (equivalent to :Bdelete)
    vim.keymap.set('n', '<leader>c', function() bufremove.delete(0, false) end, { desc = '[C]lose buffer (keep layout)' })
    -- TODO: Consider adding a command abbreviation for :bd to call bufremove.delete(0, false). Maybe add :bd! for a forced bufremove as well

    --
    -- Statusline configuration
    --
    vim.pack.add { gh 'nvim-lualine/lualine.nvim' }
    require('lualine').setup {
        options = {
            theme                = 'auto',
            section_separators   = { left = '', right = '' },
            component_separators = { left = '', right = '' },
            globalstatus         = true,
        },
        sections = {
            lualine_a = { 'mode' },
            lualine_b = {
                'branch',
                { 'diff', symbols = { added = ' +', modified = ' ~', removed = ' -' } },
            },
            lualine_c = { { 'filename', path = 1 } },
            lualine_x = {
                { 'diagnostics', sources = { 'nvim_diagnostic' } },
                'filetype',
            },
            lualine_y = { 'progress' },
            lualine_z = { 'location' },
        },
    }

    --
    -- Smarter split pane management
    --
    vim.pack.add {
        gh 'smart-splits-nvim/smart-splits.nvim',
        gh 'smart-splits-nvim/backend-tmux',
    }

    require('smart-splits').setup {
        resize = { amount = 3 },
        mux = {
            backend = 'smart-splits-backend-tmux'
        }
    }

    local ss = require('smart-splits')
    vim.keymap.set('n', '<C-h>', ss.move_cursor_left, { desc = 'Move to left split or tmux pane' })
    vim.keymap.set('n', '<C-j>', ss.move_cursor_down, { desc = 'Move to lower split or tmux pane' })
    vim.keymap.set('n', '<C-k>', ss.move_cursor_up, { desc = 'Move to upper split or tmux pane' })
    vim.keymap.set('n', '<C-l>', ss.move_cursor_right, { desc = 'Move to right split or tmux pane' })
    vim.keymap.set('n', '<A-h>', ss.resize_left, { desc = 'Resize split or tmux pane left' })
    vim.keymap.set('n', '<A-j>', ss.resize_down, { desc = 'Resize split or tmux pane down' })
    vim.keymap.set('n', '<A-k>', ss.resize_up, { desc = 'Resize split or tmux pane up' })
    vim.keymap.set('n', '<A-l>', ss.resize_right, { desc = 'Resize split or tmux pane right' })
    vim.keymap.set('n', '<A-H>', function() ss.resize_left(6) end, { desc = 'Resize split or tmux pane left (large)' })
    vim.keymap.set('n', '<A-J>', function() ss.resize_down(6) end, { desc = 'Resize split or tmux pane down (large)' })
    vim.keymap.set('n', '<A-K>', function() ss.resize_up(6) end, { desc = 'Resize split or tmux pane up (large)' })
    vim.keymap.set('n', '<A-L>', function() ss.resize_right(6) end, { desc = 'Resize split or tmux pane right (large)' })

    --
    -- gitsigns: Adds git related signs to the gutter
    --
    vim.pack.add { gh 'lewis6991/gitsigns.nvim' }
    local gitsigns = require 'gitsigns'

    local diff_views, pending_diff = {}, {}

    local function close_index_diff(view)
        for _, entry in ipairs(view.revisions) do
            if vim.api.nvim_win_is_valid(entry.win)
                and vim.api.nvim_win_get_buf(entry.win) == entry.buf
                and vim.wo[entry.win].diff and vim.bo[entry.buf].modified then
                vim.notify('Write or discard index buffer changes before closing the diff', vim.log.levels.WARN)
                return
            end
        end
        for _, entry in ipairs(view.revisions) do
            if vim.api.nvim_win_is_valid(entry.win)
                and vim.api.nvim_win_get_buf(entry.win) == entry.buf and vim.wo[entry.win].diff then
                local ok, err = pcall(vim.api.nvim_win_close, entry.win, false)
                if not ok then
                    vim.notify(err, vim.log.levels.ERROR)
                    return
                end
            end
            diff_views[entry.win] = nil
        end
        diff_views[view.source_win] = nil
        if vim.api.nvim_win_is_valid(view.source_win)
            and vim.api.nvim_win_get_buf(view.source_win) == view.source_buf
            and vim.wo[view.source_win].diff then
            vim.api.nvim_win_call(view.source_win, function() vim.cmd.diffoff() end)
        end
    end

    local function toggle_index_diff()
        local win = vim.api.nvim_get_current_win()
        local bufnr = vim.api.nvim_get_current_buf()
        local view = diff_views[win]
        if view then
            local matches = win == view.source_win and bufnr == view.source_buf
            local active = false
            for _, entry in ipairs(view.revisions) do
                if win == entry.win and bufnr == entry.buf then matches = true end
                if vim.api.nvim_win_is_valid(entry.win)
                    and vim.api.nvim_win_get_buf(entry.win) == entry.buf and vim.wo[entry.win].diff then
                    active = true
                end
            end
            if matches then
                close_index_diff(view)
                if active then return end
            end
            diff_views[win] = nil
        end
        if pending_diff[win] then
            pending_diff[win].cancelled = not pending_diff[win].cancelled
            return
        end
        if vim.wo[win].diff then return end

        local status = vim.b[bufnr].gitsigns_status_dict
        local relpath = status and status.root and status.gitdir
            and vim.fs.relpath(status.root, vim.api.nvim_buf_get_name(bufnr))
        if not relpath then return end
        local prefix = 'gitsigns://' .. status.gitdir .. '//'
        local suffix = ':' .. relpath
        local tab = vim.api.nvim_get_current_tabpage()
        local existing = {}
        for _, w in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do existing[w] = true end
        local request = { cancelled = false }
        pending_diff[win] = request
        gitsigns.diffthis(nil, nil, function(err)
            pending_diff[win] = nil
            if err then
                vim.notify(err, vim.log.levels.ERROR)
                return
            end
            if not vim.api.nvim_tabpage_is_valid(tab) then return end
            local revisions = {}
            for _, w in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
                local b = vim.api.nvim_win_get_buf(w)
                local name = vim.api.nvim_buf_get_name(b)
                if not existing[w] and vim.wo[w].diff
                    and name:sub(1, #prefix) == prefix and name:sub(-#suffix) == suffix then
                    table.insert(revisions, { win = w, buf = b })
                end
            end
            if #revisions == 0 then return end
            local opened = { source_win = win, source_buf = bufnr, revisions = revisions }
            diff_views[win] = opened
            for _, entry in ipairs(revisions) do
                diff_views[entry.win] = opened
                vim.keymap.set('n', '<leader>gd', toggle_index_diff, { buffer = entry.buf, desc = 'Toggle Git index [D]iff' })
            end
            if request.cancelled then close_index_diff(opened) end
        end)
    end

    local pending_blame = {}
    local function find_blame(bufnr)
        for _, win in ipairs(vim.api.nvim_list_wins()) do
            if vim.w[win].gitsigns_blame_source_buf == bufnr
                and vim.bo[vim.api.nvim_win_get_buf(win)].filetype == 'gitsigns-blame' then
                return win
            end
        end
    end

    local function toggle_blame()
        local bufnr = vim.api.nvim_get_current_buf()
        local blame_win = find_blame(bufnr)
        if blame_win then
            vim.api.nvim_win_close(blame_win, true)
        elseif pending_blame[bufnr] then
            pending_blame[bufnr].cancelled = not pending_blame[bufnr].cancelled
        else
            local request = { cancelled = false }
            pending_blame[bufnr] = request
            gitsigns.blame(nil, function(err)
                pending_blame[bufnr] = nil
                if err then
                    vim.notify(err, vim.log.levels.ERROR)
                elseif request.cancelled then
                    local win = find_blame(bufnr)
                    if win then vim.api.nvim_win_close(win, true) end
                end
            end)
        end
    end

    vim.api.nvim_create_autocmd('FileType', {
        pattern = 'gitsigns-blame',
        callback = function(args)
            local blame_win = vim.api.nvim_get_current_win()
            local source_win = vim.fn.win_getid(vim.fn.winnr('#'))
            if source_win ~= 0 and vim.api.nvim_win_is_valid(source_win) then
                vim.w[blame_win].gitsigns_blame_source_buf = vim.api.nvim_win_get_buf(source_win)
            end
            vim.keymap.set('n', 'q', '<cmd>close<cr>', { buffer = args.buf, desc = 'Close Git blame' })
            vim.keymap.set('n', '<leader>gb', '<cmd>close<cr>', { buffer = args.buf, desc = 'Close Git blame' })
        end,
    })

    gitsigns.setup({
        on_attach = function(bufnr)
            -- Navigation
            vim.keymap.set('n', ']h', function()
                gitsigns.nav_hunk 'next'
            end, { desc = 'Next Git [H]unk', buf = bufnr })

            vim.keymap.set('n', '[h', function()
                gitsigns.nav_hunk 'prev'
            end, { desc = 'Previous Git [H]unk', buf = bufnr })

            -- Visual mode actions
            vim.keymap.set('v', '<leader>hs', function() gitsigns.stage_hunk { vim.fn.line '.', vim.fn.line 'v' } end, { desc = '[S]tage Git [H]unk selection', buf = bufnr })
            vim.keymap.set('v', '<leader>hr', function() gitsigns.reset_hunk { vim.fn.line '.', vim.fn.line 'v' } end, { desc = '[R]eset Git [H]unk selection', buf = bufnr })
            -- Normal mode actions
            vim.keymap.set('n', '<leader>hs', gitsigns.stage_hunk, { desc = '[S]tage Git [H]unk', buf = bufnr })
            vim.keymap.set('n', '<leader>hr', gitsigns.reset_hunk, { desc = '[R]eset Git [H]unk', buf = bufnr })
            vim.keymap.set('n', '<leader>hS', gitsigns.stage_buffer, { desc = '[S]tage Git buffer', buf = bufnr })
            vim.keymap.set('n', '<leader>hR', gitsigns.reset_buffer, { desc = '[R]eset Git buffer', buf = bufnr })
            vim.keymap.set('n', '<leader>hp', gitsigns.preview_hunk, { desc = '[P]review Git [H]unk', buf = bufnr })
            vim.keymap.set('n', '<leader>hi', gitsigns.preview_hunk_inline, { desc = 'Preview Git [H]unk [I]nline', buf = bufnr })
            vim.keymap.set('n', '<leader>hQ', function() gitsigns.setqflist 'all' end, { desc = 'Git [H]unks to [Q]uickfix (repository)', buf = bufnr })
            vim.keymap.set('n', '<leader>hq', gitsigns.setqflist, { desc = 'Git [H]unks to [Q]uickfix (current file)', buf = bufnr })
            -- File-level Git actions
            vim.keymap.set('n', '<leader>gb', toggle_blame, { desc = 'Toggle Git [B]lame', buf = bufnr })
            vim.keymap.set('n', '<leader>gl', function() gitsigns.blame_line { full = true } end, { desc = 'Git blame [L]ine', buf = bufnr })
            vim.keymap.set('n', '<leader>gd', toggle_index_diff, { desc = 'Toggle Git index [D]iff', buf = bufnr })
            vim.keymap.set('n', '<leader>gD', function() gitsigns.diffthis '~' end, { desc = 'Git [D]iff against parent commit', buf = bufnr })
            vim.keymap.set('n', '<leader>gt', gitsigns.toggle_current_line_blame, { desc = '[T]oggle Git line blame', buf = bufnr })
            vim.keymap.set('n', '<leader>gw', gitsigns.toggle_word_diff, { desc = 'Toggle Git [W]ord diff', buf = bufnr })
            -- Text object
            vim.keymap.set({ 'o', 'x' }, 'ih', gitsigns.select_hunk, { desc = '[I]nside Git [H]unk', buf = bufnr })
        end,
    })

    --
    -- Highlight todo, notes, etc in comments
    --
    vim.pack.add { gh 'folke/todo-comments.nvim' }
    require('todo-comments').setup()

    --
    -- Surround keybinding support
    --
    -- Keep visual gS for mini.splitjoin; restore only ordinary visual surround.
    vim.g.nvim_surround_no_visual_mappings = true
    vim.pack.add { gh 'kylechui/nvim-surround' }
    require('nvim-surround').setup()
    vim.keymap.set('x', 'S', '<Plug>(nvim-surround-visual)', { desc = 'Add surrounding characters' })

    --
    -- Add indentation guides even on blank lines
    --
    vim.pack.add { gh 'lukas-reineke/indent-blankline.nvim' }
    require('ibl').setup()

    --
    -- File Navigation & Buffer-based Editing (oil.nvim)
    --
    vim.pack.add { gh 'stevearc/oil.nvim' }
    require('oil').setup {
        default_file_explorer = true,
        view_options = { show_hidden = true },
        keymaps = {
            ['<C-h>'] = false,
            ['<C-l>'] = false,
            ['<C-x>'] = { 'actions.select', opts = { horizontal = true } },
            ['gR'] = { 'actions.refresh', mode = 'n' },
        },
    }
    vim.keymap.set('n', '-', '<cmd>Oil<cr>', { desc = 'Open parent directory' })

    --
    -- Automatic highlight of word under cursor
    --
    vim.pack.add { gh 'RRethy/vim-illuminate' }
    local illuminate = require('illuminate')
    illuminate.configure()
    vim.keymap.set('n', ']r', function()
        illuminate.goto_next_reference()
    end, { desc = 'Next reference' })
    vim.keymap.set('n', '[r', function()
        illuminate.goto_prev_reference()
    end, { desc = 'Previous reference' })

    --
    -- Diffview:
    --
    vim.pack.add { gh 'sindrets/diffview.nvim' }
    local diffview_actions = require('diffview.actions')
    local function diffview_keymaps(conflict_keys)
        local mappings = {
            { 'n', '<leader>b', false },
            { 'n', '<leader>gB', diffview_actions.toggle_files, { desc = 'Toggle [G]it file panel' } },
        }
        local versions = { o = 'ours', t = 'theirs', b = 'base', a = 'all' }
        for suffix in conflict_keys:gmatch('.') do
            local version = versions[suffix:lower()]
            local whole_file = suffix ~= suffix:lower()
            local action = whole_file and diffview_actions.conflict_choose_all or diffview_actions.conflict_choose
            table.insert(mappings, { 'n', '<leader>c' .. suffix, false })
            table.insert(mappings, {
                'n', '<leader>gc' .. suffix, action(version),
                { desc = 'Choose ' .. version:upper() .. (whole_file and ' for whole file' or ' for current conflict') },
            })
        end
        return mappings
    end
    require('diffview').setup {
        use_icons = true,
        keymaps = {
            view = diffview_keymaps('otbaOTBA'),
            file_panel = diffview_keymaps('OTBA'),
            file_history_panel = diffview_keymaps(''),
        },
    }

    --
    -- Markview:
    --
    vim.pack.add { gh 'OXY2DEV/markview.nvim' }
    require('markview').setup()
    vim.keymap.set('n', '<leader>tm', '<cmd>Markview toggle<cr>', { desc = '[T]oggle [M]arkview' })

    -- Toggle a todo checkbox state, e.g. [ ] <-> [X], on the current or selected lines
    local function toggle_checkbox(state)
        return function()
            local from, to = vim.fn.line('v'), vim.fn.line('.')
            if from > to then from, to = to, from end
            local lines = vim.api.nvim_buf_get_lines(0, from - 1, to, false)
            for i, line in ipairs(lines) do
                lines[i] = line:gsub('^([%s>]*[-+*%d.)]+%s+%[)(.)(%])', function(pre, cur, post)
                    return pre .. (cur == state and ' ' or state) .. post
                end, 1)
            end
            vim.api.nvim_buf_set_lines(0, from - 1, to, false, lines)
        end
    end
    for _, state in ipairs { 'X', '-', '/', '?', '!', '*' } do
        vim.keymap.set({ 'n', 'x' }, 'gt' .. state:lower(), toggle_checkbox(state), { desc = 'Toggle todo [' .. state .. ']' })
    end

    --
    -- vim-cool: Smarter highlighting support
    --
    vim.pack.add { gh 'romainl/vim-cool' }

end

--- END UI & CORE PLUGINS }}}
--- WHICH-KEY CONFIGURATION {{{

do
    vim.pack.add { gh 'folke/which-key.nvim' }

    require('which-key').setup {
        -- Delay between pressing a key and opening which-key (milliseconds)
        delay = 0,
        icons = { mappings = true },
    }
    require('which-key').add({
        { '<leader>g', group = '[G]it' },
        { '<leader>gc', group = 'Git [C]onflicts' },
        { '<leader>h', group = 'Git [H]unks', mode = { 'n', 'x' } },
        { '<leader>l', group = '[L]ocal editing', mode = { 'n', 'x' } },
        { '<leader>s', group = '[S]earch', mode = { 'n', 'x' } },
        { '<leader>t', group = '[T]oggle' },
        { 'g', group = 'Go to / actions', mode = { 'n', 'x', 'o' } },
        { 'gr', group = 'LSP Actions', mode = { 'n', 'x' } },
        { 'gt', group = '[T]odo checkbox', mode = { 'n', 'x' } },
        { '[', group = 'Previous', mode = { 'n', 'x', 'o' } },
        { ']', group = 'Next', mode = { 'n', 'x', 'o' } },
        {
            mode = { 'n', 'x', 'o' }, preset = true,
            { 'f', desc = 'Find character forward', real = true },
            { 'F', desc = 'Find character backward', real = true },
            { 't', desc = 'Move before character forward', real = true },
            { 'T', desc = 'Move after character backward', real = true },
            { ';', desc = 'Repeat character motion forward', real = true },
        },
        { '<A-i>', desc = 'Select reference', mode = { 'x', 'o' }, preset = true, real = true },
    })

end

--- END WHICH-KEY CONFIGURATION }}}
--- COLORSCHEME PLUGINS {{{

do
    vim.pack.add {
        gh 'sainnhe/gruvbox-material',
        gh 'sainnhe/sonokai',
        gh 'rebelot/kanagawa.nvim',
        gh 'folke/tokyonight.nvim'
    }

    -- Enable default colorscheme
    vim.cmd.colorscheme 'kanagawa-wave'

    -- Dark background by default
    vim.o.background  = 'dark'

    -- Gruvbox material
    vim.g.gruvbox_material_background    = 'hard'
    vim.g.gruvbox_material_foreground    = 'original'
    vim.g.gruvbox_material_enable_bold   = 1
    vim.g.gruvbox_material_enable_italic = 1

    -- Sonokai
    vim.g.sonokai_style          = 'shusia'
    vim.g.sonokai_enable_italic  = 1

    --
    -- [ Colorful winsep ]
    -- Enable colorful window separators
    --
    vim.pack.add { gh 'nvim-zh/colorful-winsep.nvim' }
    require('colorful-winsep').setup { animate = { enabled = false } }

end

--- END COLORSCHEME SETTINGS }}}
--- SEARCH & NAVIGATION PLUGINS {{{

do
    -- Enable ripgrep usage within vim
    vim.o.grepprg    = 'rg --vimgrep --smart-case $*'
    vim.o.grepformat = '%f:%l:%c:%m'

    --
    -- Fzf-Lua:
    --
    vim.pack.add { gh 'ibhagwan/fzf-lua' }
    require('fzf-lua').setup {
        files = {
            fzf_opts = {
                ['--scheme'] = 'default',
            },
        },
    }

    require('fzf-lua').register_ui_select()

    local unicode_rows, cached_digraphs
    local function pick_unicode()
        if not vim.bo.modifiable then
            vim.notify('Unicode picker needs an editable buffer', vim.log.levels.WARN)
            return
        end
        local digraphs = {}
        for _, pair in ipairs(vim.fn.digraph_getlist(true)) do
            local code = ('%X'):format(vim.fn.char2nr(pair[2]))
            digraphs[code] = digraphs[code] or {}
            table.insert(digraphs[code], vim.fn.keytrans(pair[1]))
        end
        if not unicode_rows or not vim.deep_equal(digraphs, cached_digraphs) then
            if vim.fn.executable('python3') ~= 1 then
                vim.notify('Unicode picker requires python3', vim.log.levels.WARN)
                return
            end
            local result = vim.system({ 'python3', '-X', 'utf8', '-c', [[
import json
import sys
import unicodedata

digraphs = json.load(sys.stdin)
for cp in range(sys.maxunicode + 1):
    char = chr(cp)
    name = unicodedata.name(char, '')
    if name:
        glyph = char if char.isprintable() and not char.isspace() else '·'
        keys = digraphs.get(f'{cp:X}')
        hint = '\tCtrl-K ' + ', '.join(keys) if keys else ''
        print(f'{glyph}\tU+{cp:04X}\t{name}{hint}')
]] }, { stdin = vim.json.encode(digraphs), text = true }):wait()
            if result.code ~= 0 then
                vim.notify('Could not load Unicode names: ' .. vim.trim(result.stderr), vim.log.levels.ERROR)
                return
            end
            unicode_rows = vim.split(result.stdout, '\n', { plain = true, trimempty = true })
            cached_digraphs = digraphs
        end
        require('fzf-lua').fzf_exec(unicode_rows, {
            prompt = 'Unicode> ',
            fzf_opts = { ['--no-multi'] = true, ['--tiebreak'] = 'index' },
            actions = {
                ['enter'] = function(selected)
                    local code = selected[1] and selected[1]:match('^[^\t]+\tU%+(%x+)\t')
                    if code then vim.api.nvim_put({ vim.fn.nr2char(tonumber(code, 16)) }, 'c', false, true) end
                end,
            },
        })
    end
    vim.api.nvim_create_user_command('Unicode', pick_unicode, { desc = 'Search Unicode names and insert a character' })

    vim.keymap.set('n', '<leader>b',  '<cmd>FzfLua buffers<cr>', { silent = true, desc = 'Find [B]uffers' })
    vim.keymap.set('n', '<leader>f',  '<cmd>FzfLua files<cr>', { silent = true, desc = '[F]ind file' })
    vim.keymap.set('n', '<leader>gf', '<cmd>FzfLua git_files<cr>', { silent = true, desc = 'Find [G]it [F]iles' })
    vim.keymap.set('n', '<leader>gs', '<cmd>FzfLua git_status<cr>', { silent = true, desc = '[G]it [S]tatus' })

    vim.keymap.set('n', '<leader>/',  '<cmd>FzfLua live_grep<cr>', { silent = true, desc = 'Live grep' })
    vim.keymap.set('n', '<leader>s.', '<cmd>FzfLua oldfiles<cr>', { silent = true, desc = '[S]earch recent files' })
    vim.keymap.set('n', '<leader>sb', '<cmd>FzfLua blines<cr>', { silent = true, desc = '[S]earch [B]uffer' })
    vim.keymap.set('n', '<leader>sc', '<cmd>FzfLua command_history<cr>', { silent = true, desc = '[S]earch [C]ommand history' })
    vim.keymap.set('n', '<leader>so', '<cmd>FzfLua lines<cr>', { silent = true, desc = '[S]earch [O]pen Buffers' })
    vim.keymap.set('n', '<leader>sd', '<cmd>FzfLua diagnostics_workspace<cr>', { silent = true, desc = '[S]earch [D]iagnostics' })
    vim.keymap.set('n', '<leader>ss', '<cmd>FzfLua builtin<cr>', { silent = true, desc = '[S]earch [S]elect picker' })
    vim.keymap.set('n', '<leader>sr', '<cmd>FzfLua resume<cr>', { silent = true, desc = '[S]earch [R]esume last picker' })
    vim.keymap.set('n', '<leader>st', '<cmd>TodoFzfLua<cr>', { silent = true, desc = '[S]earch [T]ODO comments' })
    vim.keymap.set('n', '<leader>sT', '<cmd>FzfLua tags<cr>', { silent = true, desc = '[S]earch [T]ags' })
    vim.keymap.set('n', '<leader>su', '<cmd>Unicode<cr>', { silent = true, desc = '[S]earch [U]nicode characters' })
    vim.keymap.set('n', '<leader>sw', '<cmd>FzfLua grep_cword<cr>', { silent = true, desc = '[S]earch [W]ord under cursor' })
    vim.keymap.set('x', '<leader>sw', '<cmd>FzfLua grep_visual<cr>', { silent = true, desc = '[S]earch selected [W]ords' })

    --
    -- flash.nvim: Navigate with search labels
    --
    vim.pack.add { gh 'folke/flash.nvim' }
    require('flash').setup()
    vim.keymap.set({'n', 'x', 'o'}, 's', function() require('flash').jump() end, { desc = 'Flash jump' })
    vim.keymap.set({'n', 'o'}, 'S', function() require('flash').treesitter() end, { desc = 'Flash Treesitter select' })

    -- TODO: Consider further extensions:
    --  - Search diagnostics
end

--- END SEARCH & NAVIGATION PLUGINS }}}
--- LSP CONFIGURATION {{{

do
    -- Useful status updates for LSP.
    vim.pack.add { gh 'j-hui/fidget.nvim' }
    require('fidget').setup {}

    vim.pack.add {
        gh 'neovim/nvim-lspconfig',
    }

    vim.api.nvim_create_autocmd('LspAttach', {
        group = vim.api.nvim_create_augroup('UserLspMappings', { clear = true }),
        callback = function(event)
            local fzf = require('fzf-lua')
            vim.bo[event.buf].omnifunc = 'v:lua.vim.lsp.omnifunc'

            local client = vim.lsp.get_client_by_id(event.data.client_id)
            if client and client:supports_method('textDocument/inlayHint', event.buf) then
                vim.keymap.set('n', '<leader>th', function()
                    local filter = { bufnr = event.buf }
                    vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled(filter), filter)
                end, { buffer = event.buf, desc = '[T]oggle inlay [H]ints' })
            end

            -- Find references for the word under your cursor
            vim.keymap.set('n', 'grr', function() fzf.lsp_references({ jump1 = false }) end, { buffer = event.buf, silent = true, desc = '[G]oto [R]eferences' })

            -- Jump to the implementation of the word under your cursor
            vim.keymap.set('n', 'gri', fzf.lsp_implementations, { buffer = event.buf, silent = true, desc = '[G]oto [I]mplementation' })

            -- Jump to the definition of the word under your cursor
            vim.keymap.set('n', 'grd', fzf.lsp_definitions, { buffer = event.buf, silent = true, desc = '[G]oto [D]efinition' })

            -- Jump to the declaration of the word under your cursor
            vim.keymap.set('n', 'grD', fzf.lsp_declarations, { buffer = event.buf, silent = true, desc = '[G]oto [D]eclaration' })

            -- Jump to the type of the word under your cursor
            vim.keymap.set('n', 'grt', fzf.lsp_typedefs, { buffer = event.buf, silent = true, desc = '[G]oto [T]ype Definition' })

            -- Fuzzy find all the symbols in your current document
            vim.keymap.set('n', 'gO', function() fzf.lsp_document_symbols({ jump1 = false }) end, { buffer = event.buf, silent = true, desc = 'Open Document Symbols' })

            -- Fuzzy find all the symbols in your current workspace
            vim.keymap.set('n', 'gW', function() fzf.lsp_live_workspace_symbols({ jump1 = false }) end, { buffer = event.buf, silent = true, desc = 'Open Workspace Symbols' })

            -- Code actions with diff preview
            vim.keymap.set({ 'n', 'x' }, 'gra', fzf.lsp_code_actions, { buffer = event.buf, silent = true, desc = 'Code [A]ctions' })

            -- Combined picker: definitions, references, implementations, calls, ...
            vim.keymap.set('n', 'grf', fzf.lsp_finder, { buffer = event.buf, silent = true, desc = 'LSP [F]inder' })

            -- Call hierarchy
            vim.keymap.set('n', 'grc', fzf.lsp_incoming_calls, { buffer = event.buf, silent = true, desc = 'Incoming [C]alls' })
            vim.keymap.set('n', 'grC', fzf.lsp_outgoing_calls, { buffer = event.buf, silent = true, desc = 'Outgoing [C]alls' })

            vim.keymap.set('n', '<leader>lq', vim.diagnostic.setloclist, { buffer = event.buf, silent = true, desc = 'Diagnostics to location list' })
            vim.keymap.set('n', '<leader>lr', '<cmd>lsp restart<cr>', { buffer = event.buf, silent = true, desc = '[R]estart LSP' })
            vim.keymap.set('n', '<leader>ll', '<cmd>checkhealth vim.lsp<cr>', { buffer = event.buf, silent = true, desc = '[L]SP info' })
        end,
    })

    vim.api.nvim_create_autocmd('LspDetach', {
        group = 'UserLspMappings',
        callback = function(event)
            local clients = vim.lsp.get_clients({ bufnr = event.buf, method = 'textDocument/inlayHint' })
            for _, client in ipairs(clients) do
                if client.id ~= event.data.client_id then return end
            end
            pcall(vim.keymap.del, 'n', '<leader>th', { buffer = event.buf })
        end,
    })

    vim.lsp.enable('basedpyright')

    vim.lsp.config('rust_analyzer', {
        settings = {
            ['rust-analyzer'] = {
                checkOnSave = true,
                check = { command = 'clippy' },
            },
        },
    })
    vim.lsp.enable('rust_analyzer')
    vim.lsp.config('clangd', {
        cmd = { 'clangd', '--clang-tidy=false' },
    })
    vim.lsp.enable('clangd')
    vim.lsp.enable('tinymist')

    vim.lsp.config('lua_ls', {
        on_init = function(client)
            local root = client.config.root_dir
            if root and (vim.uv.fs_stat(root .. '/.luarc.json') or vim.uv.fs_stat(root .. '/.luarc.jsonc')) then
                return
            end
            client.config.settings.Lua = vim.tbl_deep_extend('force', client.config.settings.Lua or {}, {
                runtime = { version = 'LuaJIT' },
                diagnostics = { globals = { 'vim' } },
                workspace = {
                    checkThirdParty = false,
                    library = { vim.env.VIMRUNTIME },
                },
            })
        end,
    })
    vim.lsp.enable('lua_ls')
    vim.lsp.enable('tsc')

    vim.lsp.config('jsonls', {
        settings = {
            json = {
                validate = { enable = true },
                schemas = {
                    { fileMatch = { 'package.json' }, url = 'https://json.schemastore.org/package.json' },
                    { fileMatch = { 'tsconfig*.json', 'jsconfig.json' }, url = 'https://json.schemastore.org/tsconfig.json' },
                },
            },
        },
    })
    vim.lsp.enable('jsonls')

    vim.lsp.config('yamlls', {
        settings = {
            yaml = {
                validate = true,
                hover = true,
                completion = true,
                keyOrdering = false,
                schemaStore = { enable = true, url = 'https://www.schemastore.org/api/json/catalog.json' },
            },
            redhat = { telemetry = { enabled = false } },
        },
    })
    vim.lsp.enable('yamlls')
    vim.lsp.enable('rumdl')

end

--- END LSP CONFIGURATION }}}
--- FORMATTING CONFIGURATION {{{

do
    --
    -- Formatter plugin for Neovim
    --
    vim.pack.add { gh 'stevearc/conform.nvim' }

    -- TODO: Consider having a shortcut to enable auto formatting
    require('conform').setup {
        format_on_save = function(bufnr)
            -- Filetypes that will be autoformatted
            local enabled_filetypes = {
                python = true,
            }
            if enabled_filetypes[vim.bo[bufnr].filetype] then
                return { timeout_ms = 500 }
            else
                return nil
            end
        end,
        default_format_opts = { lsp_format = 'fallback' },
        -- External formatters specified
        formatters_by_ft = {
            c      = { 'clang_format' },
            cpp    = { 'clang_format' },
            rust   = { 'rustfmt' },
            python = { 'ruff_format', 'ruff_organize_imports' },
            lua    = { 'stylua' },
            typst  = { 'typstyle' },
            sh     = { 'shfmt' },
            bash   = { 'shfmt' },
            javascript      = { 'prettier' },
            javascriptreact = { 'prettier' },
            typescript      = { 'prettier' },
            typescriptreact = { 'prettier' },
            json   = { 'prettier' },
            jsonc  = { 'prettier' },
            yaml   = { 'prettier' },
        },
    }

    vim.keymap.set({ 'n', 'v' }, '<leader>lf', function() require('conform').format { async = true } end, { desc = '[F]ormat buffer' })
end

--- END FORMATTING CONFIGURATION }}}
--- LINT CONFIGURATION {{{

do
    vim.pack.add { gh 'mfussenegger/nvim-lint' }

    local lint = require('lint')

    -- Resolve ESLint from the buffer's ancestors, including monorepo dependencies.
    lint.linters.eslint.cmd = function()
        local dir = vim.fs.dirname(vim.api.nvim_buf_get_name(0)) or vim.fn.getcwd()
        while dir do
            local command = dir .. '/node_modules/.bin/eslint'
            if vim.fn.executable(command) == 1 then return command end
            local parent = vim.fs.dirname(dir)
            if parent == dir then break end
            dir = parent
        end
        return 'eslint'
    end

    lint.linters_by_ft = {
        bash     = { 'shellcheck' },
        c        = { "clangtidy" },
        cpp      = { "clangtidy" },
        javascript      = { 'eslint' },
        javascriptreact = { 'eslint' },
        typescript      = { 'eslint' },
        typescriptreact = { 'eslint' },
        python   = { 'ruff' },
        sh       = { 'shellcheck' },
        yaml     = { 'yamllint' },
    }

    local lint_augroup = vim.api.nvim_create_augroup('lint', { clear = true })
    vim.api.nvim_create_autocmd({ 'FileType', 'BufWritePost', 'InsertLeave' }, {
        group = lint_augroup,
        callback = function()
            -- Only run the linter in buffers that you can modify in order to
            -- avoid superfluous noise, notably within the handy LSP pop-ups that
            -- describe the hovered symbol using Markdown.
            if not vim.bo.modifiable then return end
            local cwd
            if vim.tbl_contains(lint.linters_by_ft[vim.bo.filetype] or {}, 'eslint') then
                cwd = vim.fs.dirname(vim.api.nvim_buf_get_name(0))
            end
            lint.try_lint(nil, {
                cwd = cwd,
                filter = function(linter)
                    local command = type(linter.cmd) == 'function'
                        and linter.cmd() or linter.cmd
                    if vim.fn.executable(command) == 1 then return true end

                    vim.schedule(function()
                        vim.notify_once(
                            'Skipping linter: executable not found: ' .. command,
                            vim.log.levels.WARN
                        )
                    end)
                    return false
                end,
            })
        end,
    })
end

--- END LINT CONFIGURATION }}}
--- AUTOCOMPLETE & SNIPPETS {{{

do
    vim.opt.completeopt = { 'menuone', 'noinsert', 'noselect' }
    vim.opt.shortmess:append('c')

    --
    -- [[ Snipper Engine ]]
    --
    vim.pack.add { { src = gh 'L3MON4D3/LuaSnip', version = vim.version.range '2.*' } }
    require('luasnip').setup {}

    -- `friendly-snippets` contains a variety of premade snippets.
    vim.pack.add { gh 'rafamadriz/friendly-snippets' }
    require('luasnip.loaders.from_vscode').lazy_load()

    --
    -- [[ Autocomplete Engine ]]
    --
    vim.pack.add { { src = gh 'saghen/blink.cmp', version = vim.version.range('1.*') } }
    require('blink.cmp').setup({
        keymap = {
            -- 'default' (recommended) for mappings similar to built-in completions
            --   <c-y> to accept ([y]es) the completion.
            --    This will auto-import if your LSP supports it.
            --    This will expand snippets if the LSP sent a snippet.
            preset  = 'default',
            ['<C-k>'] = false, -- Keep Neovim's Insert-mode digraph prefix.
        },

        appearance = {
            -- 'mono' (default) for 'Nerd Font Mono' or 'normal' for 'Nerd Font'
            -- Adjusts spacing to ensure icons are aligned
            nerd_font_variant = 'normal',
        },

        completion = {
            ghost_text = { enabled = true },
            -- By default, you may press `<c-space>` to show the documentation.
            -- Optionally, set `auto_show = true` to show the documentation after a delay.
            documentation = { auto_show = false, auto_show_delay_ms = 500 },
        },

        sources = {
            default = { 'lsp', 'path', 'snippets' },
        },

        snippets = { preset = 'luasnip' },

        -- Blink.cmp includes an optional, recommended rust fuzzy matcher,
        -- which automatically downloads a prebuilt binary when enabled.
        --
        -- By default, we use the Lua implementation instead, but you may enable
        -- the rust implementation via `'prefer_rust_with_warning'`
        --
        -- See `:help blink-cmp-config-fuzzy` for more information
        fuzzy = { implementation = 'lua' },

        -- Shows a signature help window while you type arguments for a function
        signature = { enabled = true },
    })
end

--- END CODE COMPLETION BEHAVIOR }}}
--- TREESITTER {{{

do
    --
    -- [[ Configure Treesitter ]]
    --  Used to highlight, edit, and navigate code
    --
    vim.pack.add { { src = gh 'nvim-treesitter/nvim-treesitter', version = 'main' } }
        -- gh 'nvim-treesitter/nvim-treesitter-textobjects',
        -- gh 'nvim-treesitter/nvim-treesitter-context',

    local parsers = { 'bash', 'c', 'cpp', 'diff', 'html', 'javascript', 'json', 'lua', 'luadoc', 'markdown', 'markdown_inline', 'python', 'query', 'rust', 'toml', 'tsx', 'typescript', 'typst', 'vim', 'vimdoc', 'yaml', }
    require('nvim-treesitter').install(parsers)

    ---@param buf integer
    ---@param language string
    local function treesitter_try_attach(buf, language)
        -- Check if the buffer is valid (might not be after install completes)
        if not vim.api.nvim_buf_is_valid(buf) then return end

        -- Check if a parser exists and load it
        if not vim.treesitter.language.add(language) then return end

        -- Enable syntax highlighting and other treesitter features
        vim.treesitter.start(buf, language)

        -- Enable treesitter based folds
        -- For more info on folds see `:help folds`
        -- vim.wo.foldexpr = 'v:lua.vim.treesitter.foldexpr()'
        -- vim.wo.foldmethod = 'expr'

        -- Check if treesitter indentation is available for this language, and if so enable it
        -- in case there is no indent query, the indentexpr will fallback to the vim's built in one
        local has_indent_query = vim.treesitter.query.get(language, 'indents') ~= nil

        -- Enable treesitter based indentation
        if has_indent_query then vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()" end
    end

    local available_parsers = require('nvim-treesitter').get_available()
    vim.api.nvim_create_autocmd('FileType', {
        callback = function(args)
            local buf, filetype = args.buf, args.match

            local language = vim.treesitter.language.get_lang(filetype)
            if not language then return end

            local installed_parsers = require('nvim-treesitter').get_installed 'parsers'

            if vim.tbl_contains(installed_parsers, language) then
                -- Enable the parser if it is already installed
                treesitter_try_attach(buf, language)
            elseif vim.tbl_contains(available_parsers, language) then
                -- If a parser is available in `nvim-treesitter`, auto-install it and enable it after the installation is done
                require('nvim-treesitter').install(language):await(function() treesitter_try_attach(buf, language) end)
            else
                -- Try to enable treesitter features in case the parser exists but is not available from `nvim-treesitter`
                treesitter_try_attach(buf, language)
            end
        end,
    })
end

--- END TREESITTER }}}
