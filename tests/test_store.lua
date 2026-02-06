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
