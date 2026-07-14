-- Regression test for the right-side white-margin bug.
--
-- nvim_buf_set_extmark uses BYTE offsets. The half-block char used
-- in the picture area is 3 bytes in UTF-8, so extmarks in the
-- picture rows must reach cols*3 bytes. The HUD is ASCII (1 byte
-- per char), so HUD rows must reach cols bytes.
--
-- With lines=60, cmdheight=1, tabline=1: window height = 58.
-- usable_rows = 58 - 3 = 55.  screen_height = 110.
-- Picture rows: 0..54 (55 rows), HUD rows: 55..57 (3 rows).
-- Total buffer rows: floor(110/2) + 3 = 58.
local helpers = require('nvim-test.helpers')
local Screen = require('nvim-test.screen')

describe('doom render e2e', function()
  before_each(function()
    helpers.clear()
    helpers.exec_lua([[vim.opt.rtp:append(vim.fn.getcwd())]])
  end)

  it('covers the full 342-col screen on every doom row', function()
    local screen = Screen.new(342, 58)
    screen:attach()

    helpers.exec_lua(function()
      vim.o.columns = 342
      vim.o.lines = 60
      vim.o.termguicolors = true
      vim.go.cmdheight = 1
      local doom = require('doom')
      doom.setup()
      doom.play()
      vim.cmd('tabnext 2')
      vim.cmd('wincmd p')
      vim.wait(200)
    end)

    for _ = 1, 3 do
      helpers.exec_lua('vim.cmd("redraw!")')
      helpers.sleep(50)
    end

    local coverage = helpers.exec_lua(function()
      local view = assert(require('doom').session()).view
      local buf, ns = view.buf, view.ns
      local cols = 342
      local pic_byte_width = cols * 3
      local bad = {}
      for r = 0, 57 do
        local mr = vim.api.nvim_buf_get_extmarks(buf, ns, { r, 0 }, { r, -1 }, { details = true })
        local max_end = 0
        for _, m in ipairs(mr) do
          if m[4] and m[4].end_col then max_end = math.max(max_end, m[4].end_col) end
        end
        local required = r < 55 and pic_byte_width or cols
        if max_end < required then bad[#bad + 1] = { r, max_end, required } end
      end
      return bad
    end)

    helpers.eq({}, coverage)
  end)
end)
