---@class doom.game.state
---@field settings table
---@field clock table
---@field terminal table
---@field player table
---@field spawn table
---@field status table
---@field materials table
---@field map table
---@field doors table
---@field entities table
---@field weapon { ready_at_us: integer, muzzle_until_us: integer }
---@field events table
---@field latches table

---@class doom.game
local M = {}

local SIN = math.sin
local COS = math.cos
local SQRT = math.sqrt
local ATAN2 = math.atan2
local MIN = math.min
local MAX = math.max
local FLOOR = math.floor

local function make_doors(level)
  local doors = {}
  for _, d in ipairs(level.doors) do
    doors[d.id] =
      { id = d.id, x = d.x, y = d.y, open_fraction = d.open_fraction, locked = d.locked }
  end
  return doors
end

local function make_entities(level)
  local entities = {}
  for _, s in ipairs(level.entity_spawns) do
    local id, type_id, x, y = s[1], s[2], s[3], s[4]
    local t = level.entity_types[type_id]
    entities[id] = {
      id = id,
      type_id = type_id,
      x = x,
      y = y,
      angle = 0.0,
      health = t.hp,
      state = 'idle',
      next_attack_us = 0,
      active = true,
    }
  end
  return entities
end

---@return doom.game.state
function M.new_state(level)
  return {
    settings = {
      screen_width = 80,
      screen_height = 60,
      horizontal_fov = 1.1519173063162575,
      max_depth = 18.0,
      max_ray_steps = 48,
      move_speed = 2.25,
      turn_speed = 1.95,
      max_dt_us = 80000,
      edge_rearm_us = 600000,
    },
    clock = { tick = 0, sample_us = 0, now_us = 0, dt_us = 0 },
    terminal = { columns = 80, rows = 33 },
    player = {
      x = level.spawn.x,
      y = level.spawn.y,
      angle = level.spawn.angle,
      health = level.spawn.health,
      max_health = level.spawn.health,
      ammo = level.spawn.ammo,
      has_token = false,
      damage_flash = 0.0,
    },
    spawn = {
      x = level.spawn.x,
      y = level.spawn.y,
      angle = level.spawn.angle,
      health = level.spawn.health,
      ammo = level.spawn.ammo,
    },
    status = { state = 'running', message = 'FIND THE INDEX TOKEN', score = 0 },
    materials = level.materials,
    map = level.map,
    doors = make_doors(level),
    entities = make_entities(level),
    weapon = { ready_at_us = 0, muzzle_until_us = 0 },
    events = {
      forward = 0.0,
      backward = 0.0,
      strafe_left = 0.0,
      strafe_right = 0.0,
      turn_left = 0.0,
      turn_right = 0.0,
      fire_pressed = 0,
      interact_pressed = 0,
      restart_pressed = 0,
      pause_pressed = 0,
    },
    latches = {
      interact = { armed = true, last_event_us = 0 },
      restart = { armed = true, last_event_us = 0 },
      pause = { armed = true, last_event_us = 0 },
    },
  }
end

local RAW_BINDINGS = {
  ['w'] = 'forward',
  ['W'] = 'forward',
  ['s'] = 'backward',
  ['S'] = 'backward',
  ['a'] = 'strafe_left',
  ['A'] = 'strafe_left',
  ['d'] = 'strafe_right',
  ['D'] = 'strafe_right',
  ['j'] = 'turn_left',
  ['J'] = 'turn_left',
  ['l'] = 'turn_right',
  ['L'] = 'turn_right',
  ['\27[D'] = 'turn_left',
  ['\27[C'] = 'turn_right',
  ['\27[A'] = 'turn_left',
  ['\27[B'] = 'turn_right',
  [' '] = 'fire',
  ['e'] = 'interact',
  ['E'] = 'interact',
  ['r'] = 'restart',
  ['R'] = 'restart',
  ['p'] = 'pause',
  ['P'] = 'pause',
}

local LATCH_ACTIONS = {
  interact = 'interact_pressed',
  restart = 'restart_pressed',
  pause = 'pause_pressed',
}

local function door_open_at(doors, ix, iy)
  if not doors then return false end
  for _, d in pairs(doors) do
    if d.x == ix and d.y == iy and d.open_fraction >= 0.82 then return true end
  end
  return false
end

local function wall_blocked(level, ax, ay, bx, by, doors)
  local ix, iy = FLOOR(ax), FLOOR(ay)
  local jx, jy = FLOOR(bx), FLOOR(by)
  if ix == jx and iy == jy then return false end
  for _, c in ipairs({ { ix, iy }, { jx, jy } }) do
    local cx, cy = c[1], c[2]
    local row = level.map[cy]
    if row and row[cx] and row[cx] ~= 0 and not door_open_at(doors, cx, cy) then return true end
  end
  return false
end

local function try_move_player(state, level, dx, dy)
  local p = state.player
  local nx, ny = p.x + dx, p.y + dy
  if not wall_blocked(level, p.x, p.y, nx, p.y, state.doors) then p.x = nx end
  if not wall_blocked(level, p.x, p.y, p.x, ny, state.doors) then p.y = ny end
end

local function player_tick(state, level)
  local s = state.settings
  local p = state.player
  local dt = state.clock.dt_us / 1000000.0
  local e = state.events
  local axis_forward = e.forward - e.backward
  local axis_strafe = e.strafe_right - e.strafe_left
  local mag = (axis_forward == 0 and axis_strafe == 0) and 1.0
    or SQRT(axis_forward * axis_forward + axis_strafe * axis_strafe)
  local distance = s.move_speed * dt
  local dx = distance
    * (COS(p.angle) * axis_forward + COS(p.angle + 1.5707963267948966) * axis_strafe)
    / mag
  local dy = distance
    * (SIN(p.angle) * axis_forward + SIN(p.angle + 1.5707963267948966) * axis_strafe)
    / mag
  try_move_player(state, level, dx, dy)

  local turn = e.turn_right - e.turn_left
  p.angle = ATAN2(SIN(p.angle + turn * s.turn_speed * dt), COS(p.angle + turn * s.turn_speed * dt))

  p.damage_flash = MAX(0.0, p.damage_flash - dt / 0.22)
end

local function pickup_tick(state, level)
  local p = state.player
  local collected_score = 0
  for _, e in pairs(state.entities) do
    if e.active then
      local t = level.entity_types[e.type_id]
      if t.kind == 'pickup' then
        local dx = e.x - p.x
        local dy = e.y - p.y
        if dx * dx + dy * dy < 0.42 * 0.42 then
          if t.pickup_kind == 'health' then
            p.health = MIN(p.max_health, p.health + t.pickup_value)
          elseif t.pickup_kind == 'ammo' then
            p.ammo = p.ammo + t.pickup_value
          elseif t.pickup_kind == 'token' then
            p.has_token = true
          end
          collected_score = collected_score + t.score
          e.active = false
        end
      end
    end
  end
  if collected_score > 0 then state.status.score = state.status.score + collected_score end
end

local function door_tick(state, _level)
  if state.events.interact_pressed == 0 then return end
  for _, d in pairs(state.doors) do
    local cx = d.x + 0.5
    local cy = d.y + 0.5
    local p = state.player
    local dx = cx - p.x
    local dy = cy - p.y
    if dx * dx + dy * dy < 1.45 * 1.45 then
      if d.locked and p.has_token then
        d.locked = false
        d.open_fraction = 1.0
        state.status.message = 'INDEX ACCEPTED'
      elseif not d.locked then
        d.open_fraction = 1.0 - d.open_fraction
        state.status.message = d.open_fraction > 0.5 and 'GATE OPENED' or 'GATE CLOSED'
      else
        state.status.message = 'INDEX REQUIRED'
      end
    end
  end
end

local function clear_path(level, ax, ay, bx, by, doors)
  local dx = bx - ax
  local dy = by - ay
  local dist = SQRT(dx * dx + dy * dy)
  if dist < 0.01 then return true end
  local steps = MAX(1, FLOOR(dist / 0.2))
  for i = 1, steps do
    local t = i / steps
    local x = ax + dx * t
    local y = ay + dy * t
    local ix, iy = FLOOR(x), FLOOR(y)
    local row = level.map[iy]
    if row and row[ix] and row[ix] ~= 0 and not door_open_at(doors, ix, iy) then return false end
  end
  return true
end

local function enemy_step(level, e, dx, dy, doors)
  local nx = e.x + dx
  if not wall_blocked(level, e.x, e.y, nx, e.y, doors) then e.x = nx end
  if not wall_blocked(level, e.x, e.y, e.x, e.y + dy, doors) then e.y = e.y + dy end
end

local function enemies_tick(state, level)
  local p = state.player
  local now = state.clock.now_us
  for _, e in pairs(state.entities) do
    if e.active then
      local t = level.entity_types[e.type_id]
      if t.kind == 'enemy' then
        local dx = p.x - e.x
        local dy = p.y - e.y
        local dist = SQRT(dx * dx + dy * dy)
        if dist > 0.01 then
          local nx = dx / dist
          local ny = dy / dist
          local step = t.speed * state.clock.dt_us / 1000000.0
          enemy_step(level, e, nx * step, ny * step, state.doors)
        end
        if
          dist <= t.attack_range
          and now >= e.next_attack_us
          and clear_path(level, e.x, e.y, p.x, p.y, state.doors)
        then
          e.next_attack_us = now + t.attack_cooldown_us
          p.health = p.health - t.contact_damage
          p.damage_flash = 1.0
          state.status.message = t.is_boss and 'HIT BY DEADLOCK' or 'HIT'
        end
      end
    end
  end
end

local function weapon_tick(state, level)
  if state.events.fire_pressed == 0 then return end
  local now = state.clock.now_us
  if now < state.weapon.ready_at_us then return end
  if state.player.ammo <= 0 then return end
  state.player.ammo = state.player.ammo - 1
  state.weapon.ready_at_us = now + level.weapon.cooldown_us
  state.weapon.muzzle_until_us = now + 80000

  local p = state.player
  local max_dist = level.weapon.range
  local steps = 200
  local hit = nil
  for i = 1, steps do
    local t = i / steps * max_dist
    local x = p.x + COS(p.angle) * t
    local y = p.y + SIN(p.angle) * t
    local ix, iy = FLOOR(x), FLOOR(y)
    local row = level.map[iy]
    if row and row[ix] and row[ix] ~= 0 and not door_open_at(state.doors, ix, iy) then break end
    for eid, ent in pairs(state.entities) do
      if ent.active and level.entity_types[ent.type_id].kind == 'enemy' then
        local ex = ent.x - x
        local ey = ent.y - y
        local r = level.entity_types[ent.type_id].radius + 0.15
        if ex * ex + ey * ey < r * r then
          hit = { id = eid, dist = t }
          break
        end
      end
    end
    if hit then break end
  end
  if hit then
    local ent = state.entities[hit.id]
    ent.health = ent.health - level.weapon.damage
    if ent.health <= 0 then
      ent.active = false
      state.status.score = state.status.score + level.entity_types[ent.type_id].score
    end
  end
end

local function status_tick(state, level)
  if state.player.health <= 0 then
    state.status.state = 'dead'
    state.status.message = 'TRANSACTION ABORTED'
  elseif state.status.state == 'running' and level.exit_x and level.exit_y then
    local row = state.map[level.exit_y]
    if row and row[level.exit_x] == 4 then
      local ex = (level.exit_x + 0.5) - state.player.x
      local ey = (level.exit_y + 0.5) - state.player.y
      if ex * ex + ey * ey < 0.42 * 0.42 then
        local boss_alive = false
        for _, e in pairs(state.entities) do
          if e.active and level.entity_types[e.type_id].is_boss then
            boss_alive = true
            break
          end
        end
        if not boss_alive then
          state.status.state = 'won'
          state.status.message = 'COMMITTED'
        else
          state.status.message = 'DEFEAT THE DEADLOCK'
        end
      end
    end
  end
end

local function reset_state(state, level)
  state.clock =
    { tick = 0, sample_us = state.clock.sample_us, now_us = state.clock.now_us, dt_us = 0 }
  state.player = {
    x = level.spawn.x,
    y = level.spawn.y,
    angle = level.spawn.angle,
    health = level.spawn.health,
    max_health = level.spawn.health,
    ammo = level.spawn.ammo,
    has_token = false,
    damage_flash = 0.0,
  }
  state.status = { state = 'running', message = 'FIND THE INDEX TOKEN', score = 0 }
  state.weapon = { ready_at_us = 0, muzzle_until_us = 0 }
  state.doors = make_doors(level)
  state.entities = make_entities(level)
  state.latches = {
    interact = { armed = true, last_event_us = 0 },
    restart = { armed = true, last_event_us = 0 },
    pause = { armed = true, last_event_us = 0 },
  }
end

function M.reset(state, level) reset_state(state, level) end

---@param state doom.game.state
---@param level table
---@param sample_us integer
---@param raw_tokens? string[]
---@param cols? integer
---@param rows? integer
function M.tick(state, level, sample_us, raw_tokens, cols, rows)
  raw_tokens = raw_tokens or {}
  if cols and rows then
    state.terminal.columns = cols
    state.terminal.rows = rows
  end
  state.terminal.rows = MIN(120, MAX(8, state.terminal.rows))
  state.settings.screen_width = state.terminal.columns
  local usable_rows = MAX(8, state.terminal.rows - 3)
  state.settings.screen_height = MIN(120, MAX(8, 2 * usable_rows))

  state.clock.dt_us = MIN(state.settings.max_dt_us, MAX(0, sample_us - state.clock.sample_us))
  state.clock.now_us = sample_us
  state.clock.sample_us = sample_us
  state.clock.tick = state.clock.tick + 1

  -- derive events from raw tokens
  for k in pairs(state.events) do
    state.events[k] = 0
  end
  for _, latch in pairs(state.latches) do
    if not latch.armed then
      if state.clock.now_us - latch.last_event_us >= state.settings.edge_rearm_us then
        latch.armed = true
      end
    end
  end
  for _, tok in ipairs(raw_tokens) do
    local action = RAW_BINDINGS[tok]
    if action == 'fire' then
      state.events.fire_pressed = 1
    elseif action then
      if LATCH_ACTIONS[action] then
        if state.latches[action] and state.latches[action].armed then
          state.events[LATCH_ACTIONS[action]] = 1
          state.latches[action].armed = false
          state.latches[action].last_event_us = state.clock.now_us
        end
      else
        state.events[action] = 1.0
      end
    end
  end

  if state.status.state == 'dead' or state.status.state == 'won' then
    if state.events.restart_pressed == 1 then M.reset(state, level) end
    return state.clock.tick
  end

  if state.events.pause_pressed == 1 then
    if state.status.state == 'paused' then
      state.status.state = 'running'
    else
      state.status.state = 'paused'
      state.status.message = 'TRANSACTION PAUSED'
    end
  end

  if state.status.state == 'paused' then return state.clock.tick end

  player_tick(state, level)
  pickup_tick(state, level)
  door_tick(state, level)
  weapon_tick(state, level)
  enemies_tick(state, level)
  status_tick(state, level)
  return state.clock.tick
end

return M
