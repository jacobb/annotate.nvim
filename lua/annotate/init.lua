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
