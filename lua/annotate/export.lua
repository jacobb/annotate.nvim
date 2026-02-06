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
