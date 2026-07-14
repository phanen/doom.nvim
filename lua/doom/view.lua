---@class doom.view.state
---@field buf integer
---@field win integer?
---@field ns integer
---@field state table
---@field level table
---@field keys string[]
---@field timer userdata?
---@field closed boolean

---@class doom.view
local M = {}

local game = require('doom.game')
local level = require('doom.level')
local raycast = require('doom.raycast')
local render = require('doom.render')

---@param state doom.view.state
---@return integer cols
---@return integer rows
local function measure(state)
  if state.win and vim.api.nvim_win_is_valid(state.win) then
    return vim.api.nvim_win_get_width(state.win), vim.api.nvim_win_get_height(state.win)
  end
  return vim.o.columns, vim.o.lines
end

---@param state doom.view.state
local function paint(state)
  local cols, rows = measure(state)
  if cols < 40 or rows < 8 then return end
  game.tick(state.state, state.level, math.floor(vim.uv.hrtime() / 1000), state.keys, cols, rows)
  state.keys = {}
  local fgs = raycast.render(state.state, state.level)
  local hud = raycast.hud_lines(state.state)
  render.apply(state.buf, state.ns, fgs, hud)
end

---@param state doom.view.state
local function schedule_tick(state)
  if state.timer and not state.timer:is_closing() then state.timer:close() end
  state.timer = vim.uv.new_timer()
  if state.timer then
    state.timer:start(
      0,
      math.floor(1000 / 30),
      vim.schedule_wrap(function()
        if state.closed then return end
        paint(state)
      end)
    )
  end
end

---@param state doom.view.state
local function setup_buffer(state)
  local bufopts = {
    buftype = 'nofile',
    bufhidden = 'wipe',
    swapfile = false,
    filetype = 'doom',
  }
  for k, v in pairs(bufopts) do
    vim.api.nvim_set_option_value(k, v, { buf = state.buf })
  end
end

---@param win integer
local function setup_window(win)
  vim.wo[win].wrap = false
  vim.wo[win].number = false
  vim.wo[win].relativenumber = false
  vim.wo[win].signcolumn = 'no'
  vim.wo[win].cursorline = false
  vim.wo[win].list = false
  vim.wo[win].winfixbuf = true
  -- The doom raycaster fills the buffer it produces. Cells outside that
  -- buffer (rows below the rendered area) should blend with the terminal
  -- background so the user does not see a gray rectangle next to the picture.
  vim.api.nvim_set_hl(0, 'DoomNormal', { fg = 'NONE', bg = 'NONE' })
  vim.api.nvim_set_hl(0, 'DoomEndOfBuffer', { fg = 'NONE', bg = 'NONE' })
  vim.wo[win].winhighlight = 'Normal:DoomNormal,EndOfBuffer:DoomEndOfBuffer'
end

---@return doom.view.state
function M.create()
  local buf = vim.api.nvim_create_buf(false, true)
  local ns = vim.api.nvim_create_namespace('doom-render')
  ---@type doom.view.state
  local state = {
    buf = buf,
    win = nil,
    ns = ns,
    state = game.new_state(level),
    level = level,
    keys = {},
    timer = nil,
    closed = false,
  }
  setup_buffer(state)
  return state
end

---@param state doom.view.state
---@param enter? boolean
function M.open_window(state, enter)
  if state.win and vim.api.nvim_win_is_valid(state.win) then
    if enter then vim.api.nvim_set_current_win(state.win) end
    return
  end
  vim.cmd('tabnew')
  state.win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(state.win, state.buf)
  setup_window(state.win)
  -- Reserve rows for the tabline/cmdline. The doom renderer is
  -- responsible for the HUD, so the window itself stays full width
  -- here; paint() narrows the buffer to whatever fits in the window.
  vim.cmd('stopinsert')
  ---@diagnostic disable-next-line: deprecated
  vim.api.nvim_win_set_height(state.win, vim.o.lines - vim.go.cmdheight - 1)
  ---@diagnostic disable-next-line: deprecated
  vim.api.nvim_win_set_width(state.win, vim.o.columns)
  vim.cmd('startinsert!')
  if not enter then vim.cmd('stopinsert') end
end

---@param state doom.view.state
function M.start(state)
  state.closed = false
  paint(state)
  schedule_tick(state)
end

---@param state doom.view.state
function M.stop(state)
  state.closed = true
  if state.timer and not state.timer:is_closing() then
    state.timer:close()
    state.timer = nil
  end
end

---@param state doom.view.state
function M.close(state)
  M.stop(state)
  if state.win and vim.api.nvim_win_is_valid(state.win) then
    vim.api.nvim_win_close(state.win, true)
  end
  state.win = nil
end

---@param state doom.view.state
function M.repaint(state) paint(state) end

return M
