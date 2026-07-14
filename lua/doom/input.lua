---@class doom.input
local M = {}

---@param lhs string vim internal key notation
---@return string raw byte sequence that game.RAW_BINDINGS matches against
function M.to_raw(lhs)
  if #lhs == 0 then return '' end
  if #lhs == 1 then
    local b = vim.fn.char2nr(lhs)
    if b then return string.char(b) end
    return lhs
  end
  if lhs == '<Left>' then return '\27[D' end
  if lhs == '<Right>' then return '\27[C' end
  if lhs == '<Up>' then return '\27[A' end
  if lhs == '<Down>' then return '\27[B' end
  if lhs == '<Esc>' then return '\27' end
  if lhs == '<Space>' then return ' ' end
  if lhs == '<Tab>' then return '\t' end
  if lhs == '<CR>' then return '\r' end
  if lhs == '<NL>' then return '\n' end
  if lhs == '<BS>' then return '\x7f' end
  local mods, name = lhs:match('^<([ACMS]?)-(.+)>$')
  if mods and name and #name == 1 then
    local ctrl = 0
    for m in mods:gmatch('.') do
      if m == 'C' then ctrl = 0x40 end
    end
    local upper = name:upper()
    local b = math.floor(vim.fn.char2nr(upper))
    if b and b >= 0x40 and b <= 0x7E then
      local ctrl_byte = b - ctrl
      if ctrl_byte >= 0 and ctrl_byte <= 0x1F then return string.char(ctrl_byte) end
    end
  end
  return lhs
end

---@param buf integer
---@param cb fun(raw: string)
function M.bind_buffer_keys(buf, cb)
  local opts = { buffer = buf, nowait = true, silent = true, replace_keycodes = false }
  local keys = {
    'w',
    'W',
    'a',
    'A',
    's',
    'S',
    'd',
    'D',
    'j',
    'J',
    'l',
    'L',
    'e',
    'E',
    'r',
    'R',
    'p',
    'P',
    '<Left>',
    '<Right>',
    '<Up>',
    '<Down>',
    '<Space>',
    '<CR>',
    '<Tab>',
    '<BS>',
    '<Esc>',
    '<C-c>',
  }
  for _, k in ipairs(keys) do
    local lhs = k
    vim.keymap.set('n', lhs, function() cb(M.to_raw(lhs)) end, opts)
  end
end

return M
