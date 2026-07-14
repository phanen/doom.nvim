---@class doom.level.material
---@field name string
---@field base integer[]
---@field accent integer[]
---@field emissive number

---@class doom.level.entity_type
---@field kind string
---@field sprite integer
---@field scale number
---@field radius number
---@field hp integer
---@field speed number
---@field contact_damage integer
---@field attack_range number
---@field attack_cooldown_us integer
---@field score integer
---@field is_boss boolean
---@field ranged boolean
---@field ranged_damage integer
---@field pickup_kind string
---@field pickup_value integer

---@class doom.level
---@field materials doom.level.material[]
---@field map integer[][]
---@field doors table
---@field entity_types doom.level.entity_type[]
---@field entity_spawns number[][]
---@field sprites table
---@field spawn table
---@field weapon table
---@field exit_x integer
---@field exit_y integer
local M = {}

M.materials = {
  { name = 'catalog stone', base = { 72, 78, 92 }, accent = { 29, 34, 45 }, emissive = 0.0 },
  {
    name = 'warning bulkhead',
    base = { 142, 35, 32 },
    accent = { 62, 9, 13 },
    emissive = 0.08,
  },
  { name = 'index gate', base = { 184, 111, 24 }, accent = { 55, 24, 8 }, emissive = 0.12 },
  { name = 'commit portal', base = { 24, 162, 174 }, accent = { 6, 52, 61 }, emissive = 0.35 },
}

local MAP_RAW = [[
########################
#..........#...........#
#..##......#......##...#
#..........#...........#
#.....##...#..##.......#
#..........#...........#
#..###.....#.....###...#
#..........#...........#
#..........D...........#
#..........#...........#
#...##.....#..##.......#
#..........#...........#
#..###.....#.....###...#
#..........#...........#
#......##..#...##......#
#..........#...........#
#..........#.........X.#
########################
]]

local function parse_map(raw)
  local grid = {}
  local exit_y, exit_x
  local y = -1
  for line in (raw .. '\n'):gmatch('([^\n]+)\n') do
    y = y + 1
    local row = {}
    for x = 1, #line do
      local ch = line:sub(x, x)
      if ch == '#' then
        row[x - 1] = 1
      elseif ch == 'D' then
        row[x - 1] = 3
      elseif ch == 'X' then
        row[x - 1] = 4
        exit_y = y
        exit_x = x - 1
      else
        row[x - 1] = 0
      end
    end
    grid[y] = row
  end
  return grid, exit_x, exit_y
end

local grid, exit_x, exit_y = parse_map(MAP_RAW)
M.map = grid
M.exit_x = exit_x
M.exit_y = exit_y

M.doors = {
  { id = 1, x = 11, y = 8, open_fraction = 0, locked = true },
}

M.entity_types = {
  {
    kind = 'enemy',
    sprite = 1,
    scale = 0.82,
    radius = 0.24,
    hp = 48,
    speed = 0.72,
    contact_damage = 8,
    attack_range = 0.72,
    attack_cooldown_us = 700000,
    score = 100,
    is_boss = false,
    ranged = false,
    ranged_damage = 0,
    pickup_kind = '',
    pickup_value = 0,
  },
  {
    kind = 'enemy',
    sprite = 2,
    scale = 0.86,
    radius = 0.24,
    hp = 58,
    speed = 0.58,
    contact_damage = 11,
    attack_range = 3.80,
    attack_cooldown_us = 1100000,
    score = 150,
    is_boss = false,
    ranged = true,
    ranged_damage = 8,
    pickup_kind = '',
    pickup_value = 0,
  },
  {
    kind = 'enemy',
    sprite = 3,
    scale = 1.15,
    radius = 0.34,
    hp = 120,
    speed = 0.66,
    contact_damage = 16,
    attack_range = 0.86,
    attack_cooldown_us = 650000,
    score = 500,
    is_boss = true,
    ranged = false,
    ranged_damage = 0,
    pickup_kind = '',
    pickup_value = 0,
  },
  {
    kind = 'pickup',
    sprite = 4,
    scale = 0.42,
    radius = 0.18,
    hp = 0,
    speed = 0,
    contact_damage = 0,
    attack_range = 0,
    attack_cooldown_us = 0,
    score = 50,
    is_boss = false,
    ranged = false,
    ranged_damage = 0,
    pickup_kind = 'token',
    pickup_value = 1,
  },
  {
    kind = 'pickup',
    sprite = 5,
    scale = 0.40,
    radius = 0.18,
    hp = 0,
    speed = 0,
    contact_damage = 0,
    attack_range = 0,
    attack_cooldown_us = 0,
    score = 25,
    is_boss = false,
    ranged = false,
    ranged_damage = 0,
    pickup_kind = 'health',
    pickup_value = 30,
  },
  {
    kind = 'pickup',
    sprite = 6,
    scale = 0.40,
    radius = 0.18,
    hp = 0,
    speed = 0,
    contact_damage = 0,
    attack_range = 0,
    attack_cooldown_us = 0,
    score = 25,
    is_boss = false,
    ranged = false,
    ranged_damage = 0,
    pickup_kind = 'ammo',
    pickup_value = 12,
  },
}

M.entity_spawns = {
  { 1, 1, 8.3, 3.5, 0.0 },
  { 2, 1, 5.5, 11.5, 0.0 },
  { 3, 2, 16.5, 7.3, 0.0 },
  { 4, 1, 19.3, 13.5, 0.0 },
  { 5, 3, 20.2, 15.2, 0.0 },
  { 6, 4, 8.5, 13.5, 0.0 },
  { 7, 5, 3.2, 10.5, 0.0 },
  { 8, 6, 6.8, 5.2, 0.0 },
}

M.spawn = { x = 2.5, y = 3.5, angle = 0.0, health = 100, ammo = 32 }

M.weapon = { damage = 24, range = 14.0, cooldown_us = 260000 }

local SPRITE_COLORS = {
  R = { 224, 45, 42 },
  C = { 36, 205, 225 },
  Y = { 255, 190, 45 },
  G = { 48, 226, 91 },
  B = { 55, 105, 235 },
  W = { 236, 241, 247 },
  K = { 18, 12, 22 },
}

local function compact_sprite(rows)
  local pixels = {}
  for _, row in ipairs(rows) do
    local line = row[1]
    local y = row[2]
    for x = 1, #line do
      local ch = line:sub(x, x)
      if ch ~= '.' then
        local color = SPRITE_COLORS[ch]
        if color then
          pixels[#pixels + 1] = { x = x - 1, y = y, r = color[1], g = color[2], b = color[3] }
        end
      end
    end
  end
  return pixels
end

M.sprites = {
  {
    name = 'orphan',
    width = 9,
    height = 12,
    pixels = compact_sprite({
      { '...RRR...', 0 },
      { '..RRRRR..', 1 },
      { '.RWWRWWR.', 2 },
      { '.RRRRRRR.', 3 },
      { '..RKKKR..', 4 },
      { '.RRRRRRR.', 5 },
      { 'RR.RRR.RR', 6 },
      { 'R..RRR..R', 7 },
      { '...RRR...', 8 },
      { '..RR.RR..', 9 },
      { '.RR...RR.', 10 },
      { 'RR.....RR', 11 },
    }),
  },
  {
    name = 'lock waiter',
    width = 9,
    height = 12,
    pixels = compact_sprite({
      { '...CCC...', 0 },
      { '..CCCCC..', 1 },
      { '.CYYCYYC.', 2 },
      { '.CCCCCCC.', 3 },
      { '..CKKKC..', 4 },
      { '.CCBBBCC.', 5 },
      { 'CC.CCC.CC', 6 },
      { 'C..CCC..C', 7 },
      { '...CCC...', 8 },
      { '..CC.CC..', 9 },
      { '.CC...CC.', 10 },
      { 'CC.....CC', 11 },
    }),
  },
  {
    name = 'deadlock',
    width = 13,
    height = 14,
    pixels = compact_sprite({
      { '....RRRRR....', 0 },
      { '..RRRRRRRRR..', 1 },
      { '.RRRYYYYYRRR.', 2 },
      { 'RRYYRRRRRYYRR', 3 },
      { 'RRRRRKKKRRRRR', 4 },
      { '.RRRRRRRRRRR.', 5 },
      { 'RRR.RRRRR.RRR', 6 },
      { 'RR..RRRRR..RR', 7 },
      { 'R...RRRRR...R', 8 },
      { '....RRRRR....', 9 },
      { '...RRR.RRR...', 10 },
      { '..RRR...RRR..', 11 },
      { '.RRR.....RRR.', 12 },
      { 'RRR.......RRR', 13 },
    }),
  },
  {
    name = 'index token',
    width = 7,
    height = 7,
    pixels = compact_sprite({
      { '..YYY..', 0 },
      { '.YCCCY.', 1 },
      { 'YCCYCCY', 2 },
      { 'YCCYCCY', 3 },
      { 'YCCYCCY', 4 },
      { '.YCCCY.', 5 },
      { '..YYY..', 6 },
    }),
  },
  {
    name = 'health tuple',
    width = 7,
    height = 7,
    pixels = compact_sprite({
      { '..GGG..', 0 },
      { '..GGG..', 1 },
      { 'GGGGGGG', 2 },
      { 'GGGGGGG', 3 },
      { '..GGG..', 4 },
      { '..GGG..', 5 },
      { '..GGG..', 6 },
    }),
  },
  {
    name = 'ammo page',
    width = 7,
    height = 7,
    pixels = compact_sprite({
      { '.BBBBB.', 0 },
      { 'BWWWWWB', 1 },
      { 'BWBWBWB', 2 },
      { 'BWWWWWB', 3 },
      { 'BWBWBWB', 4 },
      { 'BWWWWWB', 5 },
      { '.BBBBB.', 6 },
    }),
  },
}

return M
