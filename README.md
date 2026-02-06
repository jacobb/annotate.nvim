# annotate.nvim

Annotate lines and ranges of code, then export your notes as markdown. Think GitHub PR review comments, but for any file in your project.

## Installation

**lazy.nvim**

```lua
{
  "your-username/annotate.nvim",
  opts = {},
}
```

**mini.deps**

```lua
MiniDeps.add("your-username/annotate.nvim")
require("annotate").setup()
```

## Configuration

All options with their defaults:

```lua
require("annotate").setup({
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
})
```

## Usage

| Keymap | Mode | Action |
|---|---|---|
| `<leader>ca` | n / v | Add annotation to current line or visual selection |
| `<leader>ce` | n | Edit annotation on current line |
| `<leader>cd` | n | Delete annotation on current line |
| `<leader>cl` | n | List all annotations |
| `<leader>cx` | n | Export annotations to markdown |

The `:AnnotateExport [path]` command is also available.

Inside the annotation floating window, `<C-s>` or `:w` saves and `q` or `<Esc>` cancels.

## Export format

Annotations are grouped by file with code snippets and language-aware fencing:

~~~markdown
# Code Annotations

## src/auth/login.ts

### Lines 42-45
```typescript
const token = generateToken(user)
```
> Should wrap this in try/catch.
~~~

## Optional dependencies

- [fzf-lua](https://github.com/ibhagwan/fzf-lua) &mdash; used for the annotation list if available, otherwise falls back to the quickfix list.
