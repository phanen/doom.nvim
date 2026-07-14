---@class doom.render
local M = {}

-- '\xe2\x96\x80' (UPPER HALF BLOCK) is 3 bytes in UTF-8.
-- nvim_buf_set_extmark uses BYTE offsets, not character indices.
local UPPER_HALF_BLOCK_BYTES = 3

---@type table<string, boolean>
local hl_cache = {}

---@param r integer
---@param g integer
---@param b integer
---@return integer
local function rgb_packed(r, g, b) return r * 65536 + g * 256 + b end

---@param packed integer
---@return string
local function hex(packed)
  return string.format(
    '%02x%02x%02x',
    math.floor(packed / 65536) % 256,
    math.floor(packed / 256) % 256,
    packed % 256
  )
end

---@param fgi integer?
---@param bgi integer?
---@return string
local function hl_name(fgi, bgi)
  local fn = fgi < 0 and 'n' or string.format('%05d', fgi)
  local bn = bgi < 0 and 'n' or string.format('%06d', bgi)
  return 'DoomPx_' .. fn .. '_' .. bn
end

---@param fgi integer?
---@param bgi integer?
---@return string
local function ensure_hl(fgi, bgi)
  local fa = fgi or -1
  local ba = bgi or -1
  local name = hl_name(fa, ba)
  if not hl_cache[name] then
    local spec = {}
    if fa >= 0 then spec.fg = '#' .. hex(fa) end
    if ba >= 0 then spec.bg = '#' .. hex(ba) end
    vim.api.nvim_set_hl(0, name, spec)
    hl_cache[name] = true
  end
  return name
end

local HUD_BG = { rgb_packed(10, 14, 22), rgb_packed(18, 9, 13), rgb_packed(6, 8, 13) }
local HUD_FG = { rgb_packed(232, 238, 245), rgb_packed(255, 190, 74), rgb_packed(116, 199, 214) }

function M.reset_hl_cache() hl_cache = {} end

---@param buf integer
---@param ns integer
---@param width integer
---@param height integer
local function ensure_buffer(buf, ns, width, height)
  local cur = vim.api.nvim_buf_line_count(buf)
  if cur < height then
    local pad = {}
    for i = cur + 1, height do
      pad[i - cur] = string.rep(' ', width)
    end
    vim.api.nvim_buf_set_lines(buf, cur, cur, false, pad)
  elseif cur > height then
    vim.api.nvim_buf_set_lines(buf, height, cur, false, {})
  end
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
end

---@param buf integer
---@param y integer
---@param text string
local function write_line(buf, y, text) vim.api.nvim_buf_set_lines(buf, y, y + 1, false, { text }) end

---@param buf integer
---@param ns integer
---@param y integer
---@param fgi integer
---@param bgi integer
---@param start integer
---@param stop integer
local function paint_cell_run(buf, ns, y, fgi, bgi, start, stop)
  if stop <= start then return end
  local name = ensure_hl(fgi, bgi)
  vim.api.nvim_buf_set_extmark(buf, ns, y, start, {
    hl_group = name,
    end_col = stop,
  })
end

---@param buf integer
---@param ns integer
---@param fgs integer[][]
---@param hud_lines string[]
function M.apply(buf, ns, fgs, hud_lines)
  local height = #fgs
  local width = #fgs[1]
  local line_byte_len = width * UPPER_HALF_BLOCK_BYTES
  local terminal_rows = math.floor(height / 2) + 3
  ensure_buffer(buf, ns, width, terminal_rows)
  for y = 0, math.floor(height / 2) - 1 do
    local parts = {}
    for x = 0, width - 1 do
      parts[x + 1] = '\xe2\x96\x80'
    end
    write_line(buf, y, table.concat(parts))
  end
  -- Each cell packs fg (top pixel) and bg (bottom pixel) into a single
  -- hl_group extmark so the bottom-half color is per-cell, not whole-line.
  for y = 0, math.floor(height / 2) - 1 do
    local frow = fgs[y * 2 + 1] or {}
    local frow_bottom = fgs[y * 2 + 2] or {}
    local run_start = 0
    local run_fg = -1
    local run_bg = -1
    for x = 0, width - 1 do
      local fg_pixel = frow[x + 1] or -1
      local bg_pixel = frow_bottom[x + 1] or -1
      if fg_pixel ~= run_fg or bg_pixel ~= run_bg then
        if run_fg ~= -1 or run_bg ~= -1 then
          paint_cell_run(
            buf,
            ns,
            y,
            run_fg,
            run_bg,
            run_start * UPPER_HALF_BLOCK_BYTES,
            x * UPPER_HALF_BLOCK_BYTES
          )
        end
        run_fg = fg_pixel
        run_bg = bg_pixel
        run_start = x
      end
    end
    paint_cell_run(buf, ns, y, run_fg, run_bg, run_start * UPPER_HALF_BLOCK_BYTES, line_byte_len)
  end
  local hud_y0 = math.floor(height / 2)
  for i = 1, 3 do
    local line = hud_lines[i] or ''
    if #line > width then line = line:sub(1, width) end
    local padded = line .. string.rep(' ', width - #line)
    write_line(buf, hud_y0 + i - 1, padded)
    local bg_packed = assert(HUD_BG[i])
    local fg_packed = assert(HUD_FG[i])
    paint_cell_run(buf, ns, hud_y0 + i - 1, fg_packed, bg_packed, 0, #line)
    paint_cell_run(buf, ns, hud_y0 + i - 1, bg_packed, bg_packed, #line, width)
  end
end

return M
