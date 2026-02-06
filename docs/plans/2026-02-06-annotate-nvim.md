# annotate.nvim Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Build a neovim plugin for annotating arbitrary source code lines/ranges with gutter signs and markdown export.

**Architecture:** Four Lua modules (store, signs, ui, export) wired together by init.lua. Data persisted as JSON in project root. No external dependencies; optional fzf-lua integration.

**Tech Stack:** Lua, Neovim API (signs, floating windows, autocmds, extmarks), JSON via vim.json

---

### Task 1: Store module — data model and JSON persistence

**Files:**
- Create: `lua/annotate/store.lua`

**Step 1: Write store.lua**

```lua
local M = {}

local annotations = {}
local config = {
  storage_file = ".annotations.json",
}

function M.setup(opts)
  config = vim.tbl_extend("force", config, opts or {})
end

local function project_root()
  return vim.fn.getcwd()
end

local function storage_path()
  return project_root() .. "/" .. config.storage_file
end

function M.load()
  local path = storage_path()
  local stat = vim.uv.fs_stat(path)
  if not stat then
    annotations = {}
    return
  end
  local file = io.open(path, "r")
  if not file then
    annotations = {}
    return
  end
  local content = file:read("*a")
  file:close()
  local ok, data = pcall(vim.json.decode, content)
  if ok and type(data) == "table" then
    annotations = data
  else
    annotations = {}
  end
end

function M.save()
  local path = storage_path()
  local encoded = vim.json.encode(annotations)
  local file = io.open(path, "w")
  if not file then
    vim.notify("annotate.nvim: could not write " .. path, vim.log.levels.ERROR)
    return
  end
  file:write(encoded)
  file:close()
end

function M.add(annotation)
  annotation.created_at = annotation.created_at or os.date("%Y-%m-%dT%H:%M:%S")
  table.insert(annotations, annotation)
  M.save()
end

function M.get(file, line)
  for _, a in ipairs(annotations) do
    if a.file == file and line >= a.start_line and line <= a.end_line then
      return a
    end
  end
  return nil
end

function M.delete(file, line)
  for i, a in ipairs(annotations) do
    if a.file == file and line >= a.start_line and line <= a.end_line then
      table.remove(annotations, i)
      M.save()
      return true
    end
  end
  return false
end

function M.update(file, line, new_text)
  local a = M.get(file, line)
  if a then
    a.text = new_text
    M.save()
    return true
  end
  return false
end

function M.all()
  return annotations
end

function M.for_file(file)
  local result = {}
  for _, a in ipairs(annotations) do
    if a.file == file then
      table.insert(result, a)
    end
  end
  return result
end

return M
```

**Step 2: Smoke-test in nvim**

Run: `:lua require("annotate.store").load(); print(vim.inspect(require("annotate.store").all()))`
Expected: Empty table `{}`

**Step 3: Commit**

```bash
git add lua/annotate/store.lua
git commit -m "feat: add store module with JSON persistence"
```

---

### Task 2: Signs module — gutter indicators

**Files:**
- Create: `lua/annotate/signs.lua`

**Step 1: Write signs.lua**

```lua
local M = {}

local store = require("annotate.store")

local config = {
  sign = "●",
  sign_hl = "DiagnosticInfo",
}

local sign_group = "annotate_nvim"
local sign_name = "AnnotateMark"

function M.setup(opts)
  config = vim.tbl_extend("force", config, opts or {})
  vim.fn.sign_define(sign_name, {
    text = config.sign,
    texthl = config.sign_hl,
  })
end

function M.refresh(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  vim.fn.sign_unplace(sign_group, { buffer = bufnr })

  local file = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(bufnr), ":.")
  if file == "" then
    return
  end

  local file_annotations = store.for_file(file)
  for _, a in ipairs(file_annotations) do
    for line = a.start_line, a.end_line do
      vim.fn.sign_place(0, sign_group, sign_name, bufnr, { lnum = line })
    end
  end
end

function M.refresh_all()
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(bufnr) and vim.bo[bufnr].buflisted then
      M.refresh(bufnr)
    end
  end
end

return M
```

**Step 2: Commit**

```bash
git add lua/annotate/signs.lua
git commit -m "feat: add signs module for gutter indicators"
```

---

### Task 3: UI module — floating window for annotation input

**Files:**
- Create: `lua/annotate/ui.lua`

**Step 1: Write ui.lua**

```lua
local M = {}

function M.open_float(opts, callback)
  opts = opts or {}
  local initial_text = opts.text or ""

  local width = math.floor(vim.o.columns * 0.6)
  local height = 8
  local row = math.floor((vim.o.lines - height) / 2)
  local col = math.floor((vim.o.columns - width) / 2)

  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].buftype = "nofile"
  vim.bo[buf].filetype = "markdown"

  if initial_text ~= "" then
    local lines = vim.split(initial_text, "\n")
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  end

  local title = opts.title or "Annotation"
  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = row,
    col = col,
    style = "minimal",
    border = "rounded",
    title = " " .. title .. " ",
    title_pos = "center",
  })

  vim.wo[win].wrap = true
  vim.wo[win].linebreak = true
  vim.cmd("startinsert")

  local function save()
    local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
    local text = table.concat(lines, "\n")
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    vim.api.nvim_win_close(win, true)
    if text ~= "" then
      callback(text)
    end
  end

  local function cancel()
    vim.api.nvim_win_close(win, true)
  end

  vim.keymap.set("n", "q", cancel, { buffer = buf, nowait = true })
  vim.keymap.set("n", "<Esc>", cancel, { buffer = buf, nowait = true })
  vim.keymap.set({ "n", "i" }, "<C-s>", save, { buffer = buf, nowait = true })

  vim.api.nvim_create_autocmd("BufWriteCmd", {
    buffer = buf,
    callback = function()
      save()
    end,
  })
end

return M
```

**Step 2: Commit**

```bash
git add lua/annotate/ui.lua
git commit -m "feat: add UI module with floating window"
```

---

### Task 4: Export module — markdown generation

**Files:**
- Create: `lua/annotate/export.lua`

**Step 1: Write export.lua**

```lua
local M = {}

local store = require("annotate.store")

local config = {
  export_file = "annotations.md",
}

function M.setup(opts)
  config = vim.tbl_extend("force", config, opts or {})
end

local function read_lines(filepath, start_line, end_line)
  local full_path = vim.fn.getcwd() .. "/" .. filepath
  local file = io.open(full_path, "r")
  if not file then
    return nil
  end
  local lines = {}
  local i = 0
  for line in file:lines() do
    i = i + 1
    if i >= start_line and i <= end_line then
      table.insert(lines, line)
    end
    if i > end_line then
      break
    end
  end
  file:close()
  return lines
end

local function filetype_for_ext(filepath)
  local ext = filepath:match("%.([^%.]+)$")
  if not ext then
    return ""
  end
  local map = {
    lua = "lua", py = "python", js = "javascript", ts = "typescript",
    tsx = "tsx", jsx = "jsx", rs = "rust", go = "go", rb = "ruby",
    sh = "bash", bash = "bash", zsh = "zsh", yml = "yaml", yaml = "yaml",
    toml = "toml", json = "json", html = "html", css = "css",
    md = "markdown", sql = "sql", c = "c", cpp = "cpp", h = "c",
    java = "java", kt = "kotlin", swift = "swift",
  }
  return map[ext] or ext
end

function M.export(path)
  path = path or (vim.fn.getcwd() .. "/" .. config.export_file)

  local all = store.all()
  if #all == 0 then
    vim.notify("annotate.nvim: no annotations to export", vim.log.levels.WARN)
    return
  end

  local by_file = {}
  local file_order = {}
  for _, a in ipairs(all) do
    if not by_file[a.file] then
      by_file[a.file] = {}
      table.insert(file_order, a.file)
    end
    table.insert(by_file[a.file], a)
  end

  local output = { "# Code Annotations", "" }

  for _, filepath in ipairs(file_order) do
    table.insert(output, "## " .. filepath)
    table.insert(output, "")

    local file_annotations = by_file[filepath]
    table.sort(file_annotations, function(a, b)
      return a.start_line < b.start_line
    end)

    local ft = filetype_for_ext(filepath)

    for _, a in ipairs(file_annotations) do
      if a.start_line == a.end_line then
        table.insert(output, "### Line " .. a.start_line)
      else
        table.insert(output, "### Lines " .. a.start_line .. "-" .. a.end_line)
      end
      table.insert(output, "")

      local code_lines = read_lines(filepath, a.start_line, a.end_line)
      if code_lines and #code_lines > 0 then
        table.insert(output, "```" .. ft)
        for _, line in ipairs(code_lines) do
          table.insert(output, line)
        end
        table.insert(output, "```")
        table.insert(output, "")
      end

      for comment_line in a.text:gmatch("[^\n]+") do
        table.insert(output, "> " .. comment_line)
      end
      table.insert(output, "")
    end
  end

  local file = io.open(path, "w")
  if not file then
    vim.notify("annotate.nvim: could not write " .. path, vim.log.levels.ERROR)
    return
  end
  file:write(table.concat(output, "\n"))
  file:close()
  vim.notify("annotate.nvim: exported to " .. path)
end

return M
```

**Step 2: Commit**

```bash
git add lua/annotate/export.lua
git commit -m "feat: add export module for markdown generation"
```

---

### Task 5: Init module — setup, config, public API, keymaps

**Files:**
- Create: `lua/annotate/init.lua`

**Step 1: Write init.lua**

```lua
local M = {}

local store = require("annotate.store")
local signs = require("annotate.signs")
local ui = require("annotate.ui")
local export = require("annotate.export")

local defaults = {
  sign = "●",
  sign_hl = "DiagnosticInfo",
  storage_file = ".annotations.json",
  export_file = "annotations.md",
  keymaps = {
    add = "<leader>ca",
    edit = "<leader>ce",
    delete = "<leader>cd",
    list = "<leader>cl",
    export = "<leader>cx",
  },
}

local function relative_path(bufnr)
  return vim.fn.fnamemodify(vim.api.nvim_buf_get_name(bufnr or 0), ":.")
end

function M.add(start_line, end_line)
  local file = relative_path()
  ui.open_float({ title = "Add Annotation" }, function(text)
    store.add({
      file = file,
      start_line = start_line,
      end_line = end_line,
      text = text,
    })
    signs.refresh()
  end)
end

function M.edit()
  local file = relative_path()
  local line = vim.fn.line(".")
  local annotation = store.get(file, line)
  if not annotation then
    vim.notify("annotate.nvim: no annotation on this line", vim.log.levels.WARN)
    return
  end
  ui.open_float({ title = "Edit Annotation", text = annotation.text }, function(text)
    store.update(file, line, text)
    signs.refresh()
  end)
end

function M.delete()
  local file = relative_path()
  local line = vim.fn.line(".")
  if store.delete(file, line) then
    signs.refresh()
    vim.notify("annotate.nvim: annotation deleted")
  else
    vim.notify("annotate.nvim: no annotation on this line", vim.log.levels.WARN)
  end
end

function M.list()
  local all = store.all()
  if #all == 0 then
    vim.notify("annotate.nvim: no annotations", vim.log.levels.INFO)
    return
  end

  local has_fzf, fzf = pcall(require, "fzf-lua")
  if has_fzf then
    local entries = {}
    for _, a in ipairs(all) do
      local loc = a.file .. ":" .. a.start_line
      local preview = a.text:gsub("\n", " ")
      if #preview > 60 then
        preview = preview:sub(1, 57) .. "..."
      end
      table.insert(entries, loc .. ": " .. preview)
    end
    fzf.fzf_exec(entries, {
      actions = {
        ["default"] = function(selected)
          local entry = selected[1]
          local file, lnum = entry:match("^(.+):(%d+):")
          if file and lnum then
            vim.cmd("edit " .. file)
            vim.api.nvim_win_set_cursor(0, { tonumber(lnum), 0 })
          end
        end,
      },
      previewer = false,
      prompt = "Annotations> ",
    })
  else
    local items = {}
    for _, a in ipairs(all) do
      table.insert(items, {
        filename = vim.fn.getcwd() .. "/" .. a.file,
        lnum = a.start_line,
        col = 1,
        text = a.text:gsub("\n", " "),
      })
    end
    vim.fn.setqflist(items, "r")
    vim.cmd("copen")
  end
end

function M.export(path)
  export.export(path)
end

function M.setup(opts)
  opts = vim.tbl_deep_extend("force", defaults, opts or {})

  store.setup({ storage_file = opts.storage_file })
  signs.setup({ sign = opts.sign, sign_hl = opts.sign_hl })
  export.setup({ export_file = opts.export_file })

  store.load()

  local km = opts.keymaps
  vim.keymap.set("n", km.add, function()
    local line = vim.fn.line(".")
    M.add(line, line)
  end, { desc = "Add annotation" })

  vim.keymap.set("v", km.add, function()
    local start_line = vim.fn.line("v")
    local end_line = vim.fn.line(".")
    if start_line > end_line then
      start_line, end_line = end_line, start_line
    end
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "n", false)
    M.add(start_line, end_line)
  end, { desc = "Add annotation (range)" })

  vim.keymap.set("n", km.edit, M.edit, { desc = "Edit annotation" })
  vim.keymap.set("n", km.delete, M.delete, { desc = "Delete annotation" })
  vim.keymap.set("n", km.list, M.list, { desc = "List annotations" })
  vim.keymap.set("n", km.export, function() M.export() end, { desc = "Export annotations" })

  vim.api.nvim_create_autocmd("BufRead", {
    group = vim.api.nvim_create_augroup("annotate_nvim", { clear = true }),
    callback = function(ev)
      signs.refresh(ev.buf)
    end,
  })

  signs.refresh_all()
end

return M
```

**Step 2: Commit**

```bash
git add lua/annotate/init.lua
git commit -m "feat: add init module with setup, keymaps, and public API"
```

---

### Task 6: Plugin loader and autocmd registration

**Files:**
- Create: `plugin/annotate.lua`

**Step 1: Write plugin/annotate.lua**

```lua
vim.api.nvim_create_user_command("AnnotateExport", function(cmd)
  local path = cmd.args ~= "" and cmd.args or nil
  require("annotate").export(path)
end, {
  nargs = "?",
  complete = "file",
  desc = "Export annotations to markdown",
})
```

**Step 2: Commit**

```bash
git add plugin/annotate.lua
git commit -m "feat: add plugin loader with AnnotateExport command"
```

---

### Task 7: Register plugin in lazy.nvim config

**Files:**
- Modify: `~/.config/nvim/lua/plugins/core.lua`

**Step 1: Add annotate.nvim entry to the plugin list**

Add this entry to the return table in `~/.config/nvim/lua/plugins/core.lua`:

```lua
{
  dir = "~/src/annotate.nvim",
  opts = {},
  lazy = false,
},
```

**Step 2: Commit (in nvim config repo if applicable)**

This is the user's nvim config — commit at their discretion.

---

### Task 8: Manual end-to-end test

**Step 1: Reload nvim and test the full workflow**

1. Open any project file
2. Press `<leader>ca` on a line — floating window should open
3. Type a comment, press `<C-s>` — window closes, gutter sign appears
4. Visually select a range, press `<leader>ca` — annotate the range
5. Press `<leader>ce` on annotated line — edit window opens with existing text
6. Press `<leader>cd` on annotated line — sign disappears
7. Press `<leader>cl` — fzf-lua picker shows annotations
8. Run `:AnnotateExport` — check `annotations.md` for correct output
9. Close and reopen nvim — annotations persist, signs reappear

**Step 2: Commit any fixes discovered during testing**

---

### Task 9: Init git repo

**Files:**
- Create: `~/src/annotate.nvim/.gitignore`

**Step 1: Initialize repo and create .gitignore**

```bash
cd ~/src/annotate.nvim
git init
```

`.gitignore` contents:
```
.annotations.json
annotations.md
```

**Step 2: Initial commit with all files**

```bash
git add -A
git commit -m "feat: initial annotate.nvim plugin"
```

Note: Since this is a fresh repo, Tasks 1-8 commits are described for logical separation but will likely be done as part of the implementation flow after the git init in this task. **Execute this task first**, then do Tasks 1-8 as individual commits on top.

---

### Task 10: Tests — store and export modules with mini.test

**Files:**
- Create: `tests/test_store.lua`
- Create: `tests/test_export.lua`
- Create: `tests/init.lua` (test harness bootstrap)

**Step 1: Write test harness bootstrap**

`tests/init.lua` — sets up mini.test and makes the plugin available:

```lua
-- Bootstrap mini.nvim for testing
local mini_path = vim.fn.stdpath("data") .. "/site/pack/deps/start/mini.nvim"
if not vim.uv.fs_stat(mini_path) then
  vim.fn.system({ "git", "clone", "--depth=1", "https://github.com/echasnovski/mini.nvim", mini_path })
end
vim.opt.rtp:prepend(mini_path)

-- Add plugin to rtp
local plugin_root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":h:h")
vim.opt.rtp:prepend(plugin_root)

require("mini.test").setup()
```

**Step 2: Write store tests**

`tests/test_store.lua`:

```lua
local new_set = MiniTest.new_set
local expect = MiniTest.expect

local T = new_set()

local store = require("annotate.store")

-- Use a temp dir for each test to avoid pollution
local tmpdir

T["setup"] = new_set({
  hooks = {
    pre_case = function()
      tmpdir = vim.fn.tempname()
      vim.fn.mkdir(tmpdir, "p")
      vim.cmd("cd " .. tmpdir)
      store.setup({ storage_file = ".annotations.json" })
      store.load()
    end,
    post_case = function()
      vim.fn.delete(tmpdir, "rf")
    end,
  },
})

T["setup"]["load returns empty when no file exists"] = function()
  expect.equality(store.all(), {})
end

T["setup"]["add creates annotation and persists"] = function()
  store.add({ file = "foo.lua", start_line = 1, end_line = 1, text = "test note" })
  local all = store.all()
  expect.equality(#all, 1)
  expect.equality(all[1].file, "foo.lua")
  expect.equality(all[1].text, "test note")
  expect.equality(all[1].start_line, 1)

  -- Verify JSON file was written
  local stat = vim.uv.fs_stat(tmpdir .. "/.annotations.json")
  expect.no_equality(stat, nil)
end

T["setup"]["get finds annotation by file and line"] = function()
  store.add({ file = "foo.lua", start_line = 5, end_line = 10, text = "range note" })
  local a = store.get("foo.lua", 7)
  expect.no_equality(a, nil)
  expect.equality(a.text, "range note")
end

T["setup"]["get returns nil for wrong file"] = function()
  store.add({ file = "foo.lua", start_line = 1, end_line = 1, text = "note" })
  expect.equality(store.get("bar.lua", 1), nil)
end

T["setup"]["get returns nil for line outside range"] = function()
  store.add({ file = "foo.lua", start_line = 5, end_line = 10, text = "note" })
  expect.equality(store.get("foo.lua", 4), nil)
  expect.equality(store.get("foo.lua", 11), nil)
end

T["setup"]["delete removes annotation"] = function()
  store.add({ file = "foo.lua", start_line = 1, end_line = 1, text = "note" })
  expect.equality(store.delete("foo.lua", 1), true)
  expect.equality(#store.all(), 0)
end

T["setup"]["delete returns false when nothing to delete"] = function()
  expect.equality(store.delete("foo.lua", 1), false)
end

T["setup"]["update changes text"] = function()
  store.add({ file = "foo.lua", start_line = 1, end_line = 1, text = "old" })
  store.update("foo.lua", 1, "new")
  expect.equality(store.get("foo.lua", 1).text, "new")
end

T["setup"]["for_file filters correctly"] = function()
  store.add({ file = "a.lua", start_line = 1, end_line = 1, text = "one" })
  store.add({ file = "b.lua", start_line = 1, end_line = 1, text = "two" })
  store.add({ file = "a.lua", start_line = 5, end_line = 5, text = "three" })
  expect.equality(#store.for_file("a.lua"), 2)
  expect.equality(#store.for_file("b.lua"), 1)
  expect.equality(#store.for_file("c.lua"), 0)
end

T["setup"]["load restores from JSON"] = function()
  store.add({ file = "foo.lua", start_line = 1, end_line = 1, text = "persisted" })
  -- Reload from disk
  store.load()
  local all = store.all()
  expect.equality(#all, 1)
  expect.equality(all[1].text, "persisted")
end

return T
```

**Step 3: Write export tests**

`tests/test_export.lua`:

```lua
local new_set = MiniTest.new_set
local expect = MiniTest.expect

local T = new_set()

local store = require("annotate.store")
local export = require("annotate.export")

local tmpdir

T["export"] = new_set({
  hooks = {
    pre_case = function()
      tmpdir = vim.fn.tempname()
      vim.fn.mkdir(tmpdir, "p")
      vim.cmd("cd " .. tmpdir)
      store.setup({ storage_file = ".annotations.json" })
      export.setup({ export_file = "annotations.md" })
      store.load()
    end,
    post_case = function()
      vim.fn.delete(tmpdir, "rf")
    end,
  },
})

T["export"]["generates markdown with code snippets"] = function()
  -- Create a source file to annotate
  local f = io.open(tmpdir .. "/test.lua", "w")
  f:write("local x = 1\nlocal y = 2\nlocal z = 3\n")
  f:close()

  store.add({ file = "test.lua", start_line = 2, end_line = 2, text = "Why is this hardcoded?" })

  local out_path = tmpdir .. "/annotations.md"
  export.export(out_path)

  local file = io.open(out_path, "r")
  expect.no_equality(file, nil)
  local content = file:read("*a")
  file:close()

  -- Check structure
  expect.no_equality(content:find("## test.lua"), nil)
  expect.no_equality(content:find("### Line 2"), nil)
  expect.no_equality(content:find("local y = 2"), nil)
  expect.no_equality(content:find("> Why is this hardcoded?"), nil)
end

T["export"]["handles range annotations"] = function()
  local f = io.open(tmpdir .. "/app.py", "w")
  f:write("def foo():\n    pass\n    return None\n")
  f:close()

  store.add({ file = "app.py", start_line = 1, end_line = 3, text = "This whole function is suspect" })

  local out_path = tmpdir .. "/annotations.md"
  export.export(out_path)

  local file = io.open(out_path, "r")
  local content = file:read("*a")
  file:close()

  expect.no_equality(content:find("### Lines 1%-3"), nil)
  expect.no_equality(content:find("def foo"), nil)
  expect.no_equality(content:find("return None"), nil)
end

T["export"]["groups annotations by file"] = function()
  local f1 = io.open(tmpdir .. "/a.lua", "w")
  f1:write("line1\n")
  f1:close()
  local f2 = io.open(tmpdir .. "/b.lua", "w")
  f2:write("line1\n")
  f2:close()

  store.add({ file = "a.lua", start_line = 1, end_line = 1, text = "note a" })
  store.add({ file = "b.lua", start_line = 1, end_line = 1, text = "note b" })

  local out_path = tmpdir .. "/annotations.md"
  export.export(out_path)

  local file = io.open(out_path, "r")
  local content = file:read("*a")
  file:close()

  expect.no_equality(content:find("## a.lua"), nil)
  expect.no_equality(content:find("## b.lua"), nil)
end

T["export"]["multiline comment text gets blockquoted"] = function()
  local f = io.open(tmpdir .. "/x.lua", "w")
  f:write("code\n")
  f:close()

  store.add({ file = "x.lua", start_line = 1, end_line = 1, text = "line one\nline two" })

  local out_path = tmpdir .. "/annotations.md"
  export.export(out_path)

  local file = io.open(out_path, "r")
  local content = file:read("*a")
  file:close()

  expect.no_equality(content:find("> line one"), nil)
  expect.no_equality(content:find("> line two"), nil)
end

return T
```

**Step 4: Run the tests**

```bash
cd ~/src/annotate.nvim
nvim --headless -u tests/init.lua -c "lua MiniTest.run_file('tests/test_store.lua')"
nvim --headless -u tests/init.lua -c "lua MiniTest.run_file('tests/test_export.lua')"
```

Expected: All tests pass.

**Step 5: Commit**

```bash
git add tests/
git commit -m "test: add store and export tests with mini.test"
```
