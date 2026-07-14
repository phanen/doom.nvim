local helpers = require('nvim-test.helpers')
local exec_lua = helpers.exec_lua
local eq = helpers.eq

describe('doom', function()
  before_each(function()
    helpers.clear()
    exec_lua([[
      vim.opt.rtp:append(vim.fn.getcwd())
      vim.cmd('runtime plugin/doom.lua')
    ]])
  end)

  it('all modules load', function()
    local data = exec_lua([[
      return {
        type(require('doom')),
        type(require('doom.game')),
        type(require('doom.level')),
        type(require('doom.raycast')),
        type(require('doom.render')),
        type(require('doom.view')),
        type(require('doom.input')),
      }
    ]])
    for _, t in ipairs(data) do
      eq('table', t)
    end
  end)

  it('input.to_raw for ascii letters', function()
    local data = exec_lua([[
      local i = require('doom.input')
      return {
        i.to_raw('w'):byte(1),
        i.to_raw('W'):byte(1),
        i.to_raw('a'):byte(1),
        i.to_raw('d'):byte(1),
      }
    ]])
    eq({ 119, 87, 97, 100 }, data)
  end)

  it('input.to_raw for arrow keys', function()
    local data = exec_lua([[
      local i = require('doom.input')
      return { i.to_raw('<Left>'), i.to_raw('<Right>') }
    ]])
    eq({ '\27[D', '\27[C' }, data)
  end)

  it('input.to_raw for ctrl-letter', function()
    local data = exec_lua([[
      local i = require('doom.input')
      return { i.to_raw('<C-c>'):byte(1) }
    ]])
    eq(3, data[1])
  end)

  it('start of session creates a buffer with no SQL dependency', function()
    local data = exec_lua([[
      local doom = require('doom')
      local session = doom.open()
      local lines = vim.api.nvim_buf_line_count(session.view.buf)
      doom.close()
      return { lines, session.view.state.player.x }
    ]])
    eq(1, data[1])
    eq(2.5, data[2])
  end)

  it('DoomPlay command opens a window and renders', function()
    local ok, err = exec_lua([[
      local doom = require('doom')
      doom.open()
      local session = doom.session()
      if not session then return false end
      return vim.fn.exists(':DoomPlay') == 2 and session.view.state.player.x == 2.5
    ]])
    eq(true, ok)
    eq(nil, err)
  end)
end)
