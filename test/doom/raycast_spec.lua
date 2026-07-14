local helpers = require('nvim-test.helpers')
local exec_lua = helpers.exec_lua
local eq = helpers.eq

describe('doom.raycast', function()
  before_each(function()
    helpers.clear()
    exec_lua([[vim.opt.rtp:append(vim.fn.getcwd())]])
  end)

  it('cast hits a wall in facing direction', function()
    local data = exec_lua([[
      local r = require('doom.raycast')
      local l = require('doom.level')
      local state = {
        settings = { horizontal_fov = 1.15, max_depth = 18.0, max_ray_steps = 48 },
        player = { x = 2.5, y = 3.5, angle = 0 },
        doors = {},
      }
      local dist, side, mat = r.cast(l, {}, 2.5, 3.5, 1.0, 0.0, 18.0, 48)
      return { dist, side, mat }
    ]])
    eq(true, data[1] < 10)
    eq(true, data[2] >= 0)
    eq(true, data[3] > 0)
  end)

  it('cast returns a finite distance and material', function()
    local data = exec_lua([[
      local r = require('doom.raycast')
      local l = require('doom.level')
      local dist, side, mat = r.cast(l, {}, 2.5, 3.5, 1.0, 0.0, 18.0, 48)
      return { dist, side, mat }
    ]])
    eq(true, type(data[1]) == 'number')
    eq(true, data[1] > 0)
  end)

  it('render produces width*height grid of fgs', function()
    local data = exec_lua([[
      local g = require('doom.game')
      local r = require('doom.raycast')
      local l = require('doom.level')
      local s = g.new_state(l)
      s.settings.screen_width = 80
      s.settings.screen_height = 60
      s.terminal = { columns = 80, rows = 33 }
      local fgs = r.render(s, l)
      return { #fgs, #fgs[1] }
    ]])
    eq(60, data[1])
    eq(80, data[2])
  end)

  it('render pixel y < height/2 is sky, y >= height/2 is floor', function()
    local data = exec_lua([[
      local g = require('doom.game')
      local r = require('doom.raycast')
      local l = require('doom.level')
      local s = g.new_state(l)
      s.settings.screen_width = 80
      s.settings.screen_height = 60
      s.terminal = { columns = 80, rows = 33 }
      local fgs = r.render(s, l)
      -- column 60 is open sky/floor; col 0 is close wall so unusable.
      return { fgs[1][60], fgs[60][60], fgs[30][60] }
    ]])
    eq(true, data[1] ~= data[3])
    eq(true, data[3] ~= data[2])
  end)

  it('hud lines include HP, AMMO, INDEX', function()
    local data = exec_lua([[
      local g = require('doom.game')
      local r = require('doom.raycast')
      local l = require('doom.level')
      local s = g.new_state(l)
      local lines = r.hud_lines(s)
      return { lines[1], lines[2], lines[3] }
    ]])
    eq(true, data[1]:find('HP') ~= nil)
    eq(true, data[1]:find('AMMO') ~= nil)
    eq(true, data[1]:find('INDEX MISSING') ~= nil)
    eq(true, data[3]:find('WASD') ~= nil)
    eq(true, data[3]:find('SPACE FIRE') ~= nil)
  end)
end)
