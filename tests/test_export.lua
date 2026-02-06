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
