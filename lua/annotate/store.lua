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
