local helpers = require('nvim-test.helpers')
local exec_lua = helpers.exec_lua
local eq = helpers.eq

local FORBIDDEN_WORDS = {
  'forward',
  'backward',
  'strafe_left',
  'strafe_right',
  'turn_left',
  'turn_right',
  'fire_pressed',
  'interact_pressed',
  'restart_pressed',
  'pause_pressed',
  'player_radius',
  'move_speed',
  'turn_speed',
  'sprite_scale',
  'weapon_state',
  'muzzle_until',
  'boss',
  'deadlock',
  'orphan',
  'lock_waiter',
  'token',
  'ammo',
  'health',
  'pickup_kind',
  'is_boss',
  'has_token',
  'damage_flash',
}

local ALLOWED_IN = {
  input = true,
  level = true,
  raycast = true,
  game = true,
}

local function scan_lua()
  local results = exec_lua([[
    local findings = {}
    local function walk(path)
      if vim.fn.isdirectory(path) == 1 then
        for _, name in ipairs(vim.fn.readdir(path)) do
          walk(path .. '/' .. name)
        end
      elseif path:match('%.lua$') then
        local rel = path:match('/lua/(.+)$')
        if rel then
          local module = rel:gsub('%.lua$', ''):gsub('/', '.')
          local f = io.open(path, 'r')
          if f then
            local content = f:read('*a')
            f:close()
            for line in (content .. '\n'):gmatch('([^\n]*)\n') do
              findings[#findings + 1] = module .. '\0' .. line
            end
          end
        end
      end
    end
    walk(vim.fn.getcwd() .. '/lua')
    return findings
  ]])
  return results
end

---@param body string
---@param word string
---@return boolean
local function contains_word(body, word)
  local lower = body:lower()
  local pat = '[^%w]' .. word:lower() .. '[^%w]'
  if lower:find(pat) then return true end
  if lower:sub(1, #word + 1) == word:lower() .. ' ' then return true end
  local tail = lower:sub(-#word - 1)
  if tail == ' ' .. word:lower() then return true end
  return false
end

describe('doom.purity', function()
  before_each(function()
    helpers.clear()
    exec_lua([[vim.opt.rtp:append(vim.fn.getcwd())]])
  end)

  it('engine modules reference only level, not game state actions', function()
    local findings = scan_lua()
    local hits = {}
    for _, entry in ipairs(findings) do
      local sep = entry:find('\0')
      if sep then
        local module = entry:sub(1, sep - 1)
        local line = entry:sub(sep + 1)
        local mod_name = module:match('%.(%w+)$') or module
        if not ALLOWED_IN[mod_name] then
          for _, word in ipairs(FORBIDDEN_WORDS) do
            if contains_word(line, word) then
              hits[#hits + 1] = module .. ': ' .. line:gsub('^%s+', '')
            end
          end
        end
      end
    end
    eq({}, hits)
  end)

  it('input module is the only consumer of key syntax', function()
    local findings = scan_lua()
    local hits = {}
    for _, entry in ipairs(findings) do
      local sep = entry:find('\0')
      if sep then
        local module = entry:sub(1, sep - 1)
        local mod_name = module:match('%.(%w+)$') or module
        if
          mod_name ~= 'input'
          and (entry:find('<Left>') or entry:find('<Right>') or entry:find('<C-c>'))
        then
          local line = entry:sub(sep + 1)
          hits[#hits + 1] = module .. ': ' .. line:gsub('^%s+', '')
        end
      end
    end
    eq({}, hits)
  end)
end)
