---@class doom.raycast
local M = {}

local SIN = math.sin
local COS = math.cos
local ABS = math.abs
local FLOOR = math.floor
local MIN = math.min
local MAX = math.max
local TAN = math.tan

-- DDA raycasting (Lodev algorithm)
local RAY_EPS = 1e-12
local RAY_INF = 1e30
local NEAR_CLIP = 0.001

local PROJ_MIN_DIST = 0.05

local DOOR_OPEN_FRAC = 0.82

-- procedural wall texture periods
local WALL_STRIPE = 16
local WALL_ROW = 9
local WALL_ROW_SCALE = 18

-- sprite projection
local SPRITE_NEAR = 0.08
local SPRITE_CULL = 1.15

-- lighting
local MIN_ATTEN = 0.14
local SIDE_FADE = 0.72

-- sky gradient
local SKY_R, SKY_G, SKY_B = 5, 7, 15
local SKY_DR, SKY_DG, SKY_DB = 10, 12, 20

-- floor gradient + checker
local FLOOR_R, FLOOR_G, FLOOR_B = 12, 15, 20
local FLOOR_DR, FLOOR_DG, FLOOR_DB = 42, 46, 53
local CHECKER_DEPTH = 0.50
local CHECKER_DARK = 0.72

-- weapon (fractions of screen height)
local GUN_TOP = 0.65
local GUN_BARREL_INNER = 0.68
local GUN_BARREL_OUTER = 0.80
local GUN_STOCK_TOP = 0.86

-- muzzle flash ellipse: center at (0, FLASH_CY*h), semi-axes^2
local FLASH_Y_MIN = 0.56
local FLASH_Y_MAX = 0.78
local FLASH_CY = 0.70
local FLASH_RX2 = 16.0
local FLASH_RY2 = 49.0

-- crosshair arm length
local XH_LO, XH_HI = 3, 4

local function pack_rgb(r, g, b) return r * 65536 + g * 256 + b end

local function clamp8(v) return MIN(255, MAX(0, FLOOR(v))) end

local function unpack_rgb(v) return FLOOR(v / 65536), FLOOR(v / 256) % 256, v % 256 end

---@param state table
---@return integer width
---@return integer height
---@return number fov
---@return number proj_plane
local function config(state)
  local fov = state.settings.horizontal_fov
  local width = state.settings.screen_width
  local proj_plane = width / (2.0 * TAN(fov / 2.0))
  return width, state.settings.screen_height, fov, proj_plane
end

local function door_passes(doors, ix, iy)
  if not doors then return false end
  for _, d in pairs(doors) do
    if d.x == ix and d.y == iy and d.open_fraction >= DOOR_OPEN_FRAC then return true end
  end
  return false
end

local function cell_solid(level, doors, ix, iy)
  local row = level.map[iy]
  if not row or not row[ix] then return false end
  if row[ix] == 0 then return false end
  if door_passes(doors, ix, iy) then return false end
  return true
end

---@param level table
---@param doors table
---@param ox number
---@param oy number
---@param ray_x number
---@param ray_y number
---@param max_depth number
---@param max_steps integer
---@return number distance
---@return integer hit_side (-1 = open, 0 = x, 1 = y)
---@return integer material
function M.cast(level, doors, ox, oy, ray_x, ray_y, max_depth, max_steps)
  local map_x = FLOOR(ox)
  local map_y = FLOOR(oy)
  local delta_x = ABS(ray_x) < RAY_EPS and RAY_INF or ABS(1.0 / ray_x)
  local delta_y = ABS(ray_y) < RAY_EPS and RAY_INF or ABS(1.0 / ray_y)
  local step_x = ray_x < 0 and -1 or 1
  local step_y = ray_y < 0 and -1 or 1
  local side_x = (ray_x < 0) and ((ox - FLOOR(ox)) * delta_x) or ((FLOOR(ox) + 1.0 - ox) * delta_x)
  local side_y = (ray_y < 0) and ((oy - FLOOR(oy)) * delta_y) or ((FLOOR(oy) + 1.0 - oy) * delta_y)
  local hit_side = -1
  for _ = 1, max_steps do
    if side_x < side_y then
      side_x = side_x + delta_x
      map_x = map_x + step_x
      hit_side = 0
    else
      side_y = side_y + delta_y
      map_y = map_y + step_y
      hit_side = 1
    end
    if cell_solid(level, doors, map_x, map_y) then break end
  end
  local distance, material
  if hit_side == -1 then
    distance = max_depth
    material = 0
  else
    distance = hit_side == 0 and MAX(NEAR_CLIP, side_x - delta_x)
      or MAX(NEAR_CLIP, side_y - delta_y)
    material = level.map[map_y][map_x] or 0
  end
  return distance, hit_side, material
end

local function project_sprites(level, state)
  local width, height, fov, proj_plane = config(state)
  local p = state.player
  local dir_x, dir_y = COS(p.angle), SIN(p.angle)
  local tan_half = TAN(fov / 2.0)
  local samples = {}
  for _, e in pairs(state.entities) do
    if e.active then
      local t = level.entity_types[e.type_id]
      local dx, dy = e.x - p.x, e.y - p.y
      local depth = dx * dir_x + dy * dir_y
      if depth > SPRITE_NEAR and depth < state.settings.max_depth then
        local lateral = -dx * dir_y + dy * dir_x
        local ratio = lateral / depth / tan_half
        if ABS(ratio) < SPRITE_CULL then
          local size = proj_plane * t.scale / MAX(PROJ_MIN_DIST, depth)
          samples[#samples + 1] = {
            entity = e,
            type = t,
            depth = depth,
            size = size,
            center_x = width / 2.0 * (1.0 + ratio),
            center_y = height / 2.0,
          }
        end
      end
    end
  end
  table.sort(samples, function(a, b)
    if a.depth == b.depth then return a.entity.id < b.entity.id end
    return a.depth > b.depth
  end)
  return samples
end

local function sample_sprite(sprite, sx, sy)
  if sx < 0 or sy < 0 or sx >= sprite.width or sy >= sprite.height then return nil end
  for _, p in ipairs(sprite.pixels) do
    if p.x == sx and p.y == sy then return p.r, p.g, p.b end
  end
end

local function light_surface(r, g, b, distance, max_depth, emissive, side)
  local att = MAX(MIN_ATTEN, 1.0 - distance / max_depth)
  if side == 1 then att = att * SIDE_FADE end
  att = att + emissive
  -- quantize to 8 bands (VGA palette look)
  local q = FLOOR(att * 8.0 + 0.5) / 8.0
  return clamp8(r * q), clamp8(g * q), clamp8(b * q)
end

local function render_walls_and_floor(
  fgs,
  width,
  height,
  fov,
  proj_plane,
  state,
  level,
  depth_per_col
)
  local p = state.player
  local dir_x, dir_y = COS(p.angle), SIN(p.angle)
  local tan_half = TAN(fov / 2.0)
  local plane_x, plane_y = -dir_y * tan_half, dir_x * tan_half
  local max_depth = state.settings.max_depth

  for col = 0, width - 1 do
    local camera_x = 2.0 * (col + 0.5) / width - 1.0
    local ray_x = dir_x + plane_x * camera_x
    local ray_y = dir_y + plane_y * camera_x
    local distance, hit_side, material =
      M.cast(level, state.doors, p.x, p.y, ray_x, ray_y, max_depth, state.settings.max_ray_steps)
    depth_per_col[col] = distance

    local wall_height = proj_plane / MAX(PROJ_MIN_DIST, distance)
    local wall_top = (height - wall_height) / 2.0
    local wall_bottom = (height + wall_height) / 2.0
    local hit_x = p.x + ray_x * distance
    local hit_y = p.y + ray_y * distance
    local texture_u = hit_side == 0 and (hit_y - FLOOR(hit_y)) or (hit_x - FLOOR(hit_x))

    for y = 0, height - 1 do
      local fg_r, fg_g, fg_b
      local is_wall = (material > 0) and (y >= wall_top) and (y <= wall_bottom)
      if is_wall then
        local mat = level.materials[material]
        local stripe_mod = FLOOR(texture_u * WALL_STRIPE) % 8
        local row_mod = FLOOR((y - wall_top) / MAX(wall_height, 0.01) * WALL_ROW_SCALE) % WALL_ROW
        if stripe_mod == 0 or row_mod == 0 then
          fg_r, fg_g, fg_b = mat.accent[1], mat.accent[2], mat.accent[3]
        else
          fg_r, fg_g, fg_b = mat.base[1], mat.base[2], mat.base[3]
        end
        fg_r, fg_g, fg_b =
          light_surface(fg_r, fg_g, fg_b, distance, max_depth, mat.emissive, hit_side)
      elseif y < height / 2 then
        fg_r = FLOOR(SKY_R + SKY_DR * y / height)
        fg_g = FLOOR(SKY_G + SKY_DG * y / height)
        fg_b = FLOOR(SKY_B + SKY_DB * y / height)
      else
        local depth_y = height * CHECKER_DEPTH / MAX(0.5, (y - height / 2.0))
        local falloff = MAX(0.0, MIN(1.0, depth_y / max_depth))
        fg_r = FLOOR(FLOOR_R + FLOOR_DR * (1.0 - falloff))
        fg_g = FLOOR(FLOOR_G + FLOOR_DG * (1.0 - falloff))
        fg_b = FLOOR(FLOOR_B + FLOOR_DB * (1.0 - falloff))
        local fx = FLOOR(p.x + depth_y * ray_x)
        local fy = FLOOR(p.y + depth_y * ray_y)
        if ((fx + fy) % 2 == 0) and falloff < 0.5 then
          fg_r = FLOOR(fg_r * CHECKER_DARK)
          fg_g = FLOOR(fg_g * CHECKER_DARK)
          fg_b = FLOOR(fg_b * CHECKER_DARK)
        end
      end
      fgs[y + 1][col + 1] = pack_rgb(fg_r, fg_g, fg_b)
    end
  end
end

local function render_sprites(fgs, width, height, state, level, depth_per_col)
  local samples = project_sprites(level, state)
  for _, s in ipairs(samples) do
    local sprite = level.sprites[s.type.sprite]
    local half = s.size / 2.0
    local x0 = FLOOR(s.center_x - half)
    local x1 = FLOOR(s.center_x + half)
    local y0 = FLOOR(s.center_y - half)
    local y1 = FLOOR(s.center_y + half)
    for px = x0, x1 do
      if px >= 0 and px < width then
        local depth_at_px = depth_per_col[px + 1]
        if depth_at_px and s.depth < depth_at_px then
          for py = y0, y1 do
            if py >= 0 and py < height then
              local sx = FLOOR((px - (s.center_x - half)) * sprite.width / s.size)
              local sy = FLOOR((py - (s.center_y - half)) * sprite.height / s.size)
              local r, g, b = sample_sprite(sprite, sx, sy)
              if r then fgs[py + 1][px + 1] = pack_rgb(r, g, b) end
            end
          end
        end
      end
    end
  end
end

local function render_overlay(fgs, width, height, state)
  local now = state.clock.now_us
  local cx, cy = width / 2, height / 2
  local gun_top = height * GUN_TOP
  local gun_inner = height * GUN_BARREL_INNER
  local gun_outer = height * GUN_BARREL_OUTER
  local gun_stock = height * GUN_STOCK_TOP
  local flash_y_min = height * FLASH_Y_MIN
  local flash_y_max = height * FLASH_Y_MAX
  local flash_cy = height * FLASH_CY
  local is_firing = now < state.weapon.muzzle_until_us

  for x = 0, width - 1 do
    local dx = x - cx
    local dx2 = dx * dx
    local abs_dx = FLOOR(ABS(dx))
    local xi = x + 1
    for y = 0, height - 1 do
      local dy = y - cy
      local abs_dy = FLOOR(ABS(dy))
      -- gun barrel body (trapezoidal taper)
      if y >= gun_top and abs_dx <= 2.0 + (y - gun_top) * 0.20 then
        fgs[y + 1][xi] = pack_rgb(
          FLOOR(38 + 36 * (y / height)),
          FLOOR(53 + 42 * (y / height)),
          FLOOR(72 + 44 * (y / height))
        )
      end
      -- barrel bore
      if y >= gun_inner and y <= gun_outer and abs_dx <= 2.5 then
        fgs[y + 1][xi] = pack_rgb(16, 20, 28)
      end
      -- stock
      if y >= gun_stock and abs_dx >= 10 and abs_dx <= 18 then
        fgs[y + 1][xi] = pack_rgb(126, 43, 38)
      end
      -- muzzle flash (elliptical mask)
      if
        is_firing
        and y >= flash_y_min
        and y <= flash_y_max
        and (dx2 / FLASH_RX2 + (y - flash_cy) * (y - flash_cy) / FLASH_RY2) < 1.0
      then
        fgs[y + 1][xi] = pack_rgb(255, 190, 42)
      end
      -- crosshair
      if
        (abs_dx == 0 and abs_dy >= XH_LO and abs_dy <= XH_HI)
        or (abs_dy == 0 and abs_dx >= XH_LO and abs_dx <= XH_HI)
      then
        fgs[y + 1][xi] = pack_rgb(232, 240, 248)
      end
    end
  end
end

local function apply_tint(fgs, width, height, state)
  local function tint_all(r_fn, g_fn, b_fn)
    for y = 0, height - 1 do
      local row = fgs[y + 1]
      for x = 0, width - 1 do
        local r, g, b = unpack_rgb(row[x + 1])
        row[x + 1] = pack_rgb(r_fn(r), g_fn(g), b_fn(b))
      end
    end
  end

  local st = state.status.state
  if st == 'dead' then
    tint_all(
      function(r) return FLOOR(r * 0.45 + 105) end,
      function(g) return FLOOR(g * 0.25) end,
      function(b) return FLOOR(b * 0.25) end
    )
  elseif st == 'won' then
    tint_all(
      function(r) return FLOOR(r * 0.55) end,
      function(g) return FLOOR(g * 0.72 + 48) end,
      function(b) return FLOOR(b * 0.72 + 58) end
    )
  elseif st == 'paused' then
    tint_all(
      function(r) return FLOOR(r * 0.42) end,
      function(g) return FLOOR(g * 0.42) end,
      function(b) return FLOOR(b * 0.50) end
    )
  else
    local flash = state.player.damage_flash
    if flash > 0 then
      tint_all(
        function(r) return FLOOR(r * (1.0 - flash * 0.35) + 105 * flash) end,
        function(g) return FLOOR(g * (1.0 - flash * 0.65)) end,
        function(b) return FLOOR(b * (1.0 - flash * 0.65)) end
      )
    end
  end
end

---@param state table
---@param level table
---@return integer[][] fgs
function M.render(state, level)
  local width, height, fov, proj_plane = config(state)
  local fgs = {}
  for _ = 0, height - 1 do
    local row = {}
    for _ = 0, width - 1 do
      row[#row + 1] = 0
    end
    fgs[#fgs + 1] = row
  end

  local depth_per_col = {}
  render_walls_and_floor(fgs, width, height, fov, proj_plane, state, level, depth_per_col)
  render_sprites(fgs, width, height, state, level, depth_per_col)
  render_overlay(fgs, width, height, state)
  apply_tint(fgs, width, height, state)
  return fgs
end

---@param state table
---@return string[]
function M.hud_lines(state)
  local p = state.player
  local st = state.status
  local line1 = string.format(
    ' HP %03d/%03d   AMMO %03d   SCORE %05d   INDEX %s   TICK %07d ',
    p.health,
    p.max_health,
    p.ammo,
    st.score,
    p.has_token and 'ONLINE' or 'MISSING',
    state.clock.tick
  )
  local line2 = string.format(' %s', st.message)
  local line3 = ' WASD MOVE  J/L OR ARROWS TURN  SPACE FIRE  E USE  P PAUSE  CTRL-C EXIT '
  return { line1, line2, line3 }
end

return M
