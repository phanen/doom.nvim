---@class doom.session
---@field view doom.view.state

---@class doom
local M = {}

local game = require('doom.game')
local input = require('doom.input')
local view = require('doom.view')

---@type doom.session?
local active = nil

---@return doom.session
function M.open()
  if active then return active end
  if vim.o.termguicolors ~= true then pcall(function() vim.o.termguicolors = true end) end
  active = { view = view.create() }
  input.bind_buffer_keys(active.view.buf, function(raw)
    if not active then return end
    active.view.keys[#active.view.keys + 1] = raw
  end)
  return active
end

---@return doom.session?
function M.session() return active end

---@param enter? boolean
function M.play(enter)
  if not active then M.open() end
  if active then
    view.open_window(active.view, enter)
    view.start(active.view)
  end
end

function M.pause()
  if active then view.stop(active.view) end
end

function M.repaint()
  if active then view.repaint(active.view) end
end

function M.reset()
  if active then
    game.reset(active.view.state, active.view.level)
    M.repaint()
  end
end

function M.close()
  if active then
    view.close(active.view)
    active = nil
  end
end

---@param raw string
---@return integer tick
function M.feed(raw)
  if not active then error('doom is not open; call doom.open() first') end
  game.tick(active.view.state, active.view.level, math.floor(vim.uv.hrtime() / 1000), { raw })
  M.repaint()
  return active.view.state.clock.tick
end

function M.setup() M.open() end

return M
