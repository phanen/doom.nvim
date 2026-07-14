local helpers = require('nvim-test.helpers')
local exec_lua = helpers.exec_lua
local eq = helpers.eq

describe('doom.game', function()
  before_each(function()
    helpers.clear()
    exec_lua([[vim.opt.rtp:append(vim.fn.getcwd())]])
  end)

  it('initial state matches level spawn', function()
    local data = exec_lua([[
      local g = require('doom.game')
      local l = require('doom.level')
      local s = g.new_state(l)
      return {
        s.player.x, s.player.y, s.player.angle,
        s.player.health, s.player.max_health, s.player.ammo,
        s.status.state, s.status.message,
      }
    ]])
    eq(2.5, data[1])
    eq(3.5, data[2])
    eq(0, data[3])
    eq(100, data[4])
    eq(100, data[5])
    eq(32, data[6])
    eq('running', data[7])
    eq('FIND THE INDEX TOKEN', data[8])
  end)

  it('first tick advances clock', function()
    local data = exec_lua([[
      local g = require('doom.game')
      local l = require('doom.level')
      local s = g.new_state(l)
      g.tick(s, l, 1000000, {}, 80, 33)
      return { s.clock.tick, s.clock.sample_us, s.clock.now_us }
    ]])
    eq(1, data[1])
    eq(1000000, data[2])
    eq(1000000, data[3])
  end)

  it('dt is clamped to max_dt_us', function()
    local data = exec_lua([[
      local g = require('doom.game')
      local l = require('doom.level')
      local s = g.new_state(l)
      g.tick(s, l, 1000000, {}, 80, 33)
      g.tick(s, l, 9000000, {}, 80, 33)
      return s.clock.dt_us
    ]])
    eq(80000, data)
  end)

  it('w key moves player forward in facing direction', function()
    local data = exec_lua([[
      local g = require('doom.game')
      local l = require('doom.level')
      local s = g.new_state(l)
      g.tick(s, l, 1000000, {}, 80, 33)
      local before = { s.player.x, s.player.y }
      g.tick(s, l, 1500000, { 'w' }, 80, 33)
      return { before, { s.player.x, s.player.y } }
    ]])
    eq(true, data[2][1] > data[1][1])
    eq(data[1][2], data[2][2])
  end)

  it('wall stops player movement', function()
    local data = exec_lua([[
      local g = require('doom.game')
      local l = require('doom.level')
      local s = g.new_state(l)
      g.tick(s, l, 1000000, {}, 80, 33)
      for i = 1, 200 do
        g.tick(s, l, 1000000 + i * 50000, { 'w' }, 80, 33)
      end
      return s.player.x
    ]])
    eq(true, data < 11)
  end)

  it('space fires weapon and damages centre-line enemy', function()
    local data = exec_lua([[
      local g = require('doom.game')
      local l = require('doom.level')
      local s = g.new_state(l)
      for id, e in pairs(s.entities) do
        if l.entity_types[e.type_id].kind == 'pickup' then
          e.active = false
        end
      end
      for id = 2, 5 do
        if s.entities[id] then s.entities[id].active = false end
      end
      s.player.x = 8.0; s.player.y = 3.5; s.player.angle = 0; s.player.ammo = 32
      g.tick(s, l, 1000000, { ' ' }, 80, 33)
      return { s.player.ammo, s.entities[1].health }
    ]])
    eq(31, data[1])
    eq(24, data[2])
  end)

  it('lock waiter ranged attack lowers health', function()
    local data = exec_lua([[
      local g = require('doom.game')
      local l = require('doom.level')
      local s = g.new_state(l)
      s.player.x = 16.5; s.player.y = 7.3; s.player.angle = 0
      s.player.health = 100
      for i = 1, 30 do
        g.tick(s, l, 1000000 + i * 100000, {}, 80, 33)
      end
      return s.player.health
    ]])
    eq(true, data < 100)
  end)

  it('pickup increases player stat', function()
    local data = exec_lua([[
      local g = require('doom.game')
      local l = require('doom.level')
      local s = g.new_state(l)
      s.player.x = l.entity_spawns[7][3]
      s.player.y = l.entity_spawns[7][4]
      s.player.health = 50
      g.tick(s, l, 1000000, {}, 80, 33)
      return { s.player.health, s.entities[7].active }
    ]])
    eq(80, data[1])
    eq(false, data[2])
  end)

  it('door needs index token to open', function()
    local data = exec_lua([[
      local g = require('doom.game')
      local l = require('doom.level')
      local s = g.new_state(l)
      s.player.x = 11; s.player.y = 7.5
      s.player.has_token = false
      g.tick(s, l, 1000000, { 'e' }, 80, 33)
      local locked1 = s.doors[1].locked
      s.player.has_token = true
      g.tick(s, l, 2000000, { 'e' }, 80, 33)
      return { locked1, s.doors[1].open_fraction, s.status.message }
    ]])
    eq(true, data[1])
    eq(1, data[2])
    eq('INDEX ACCEPTED', data[3])
  end)

  it('reset returns dynamic state to spawn', function()
    local data = exec_lua([[
      local g = require('doom.game')
      local l = require('doom.level')
      local s = g.new_state(l)
      for i = 1, 5 do
        g.tick(s, l, 1000000 + i * 50000, { 'w' }, 80, 33)
      end
      g.reset(s, l)
      return {
        s.player.x, s.player.y, s.player.health, s.player.ammo,
        s.player.has_token, s.clock.tick, s.status.state,
      }
    ]])
    eq(2.5, data[1])
    eq(3.5, data[2])
    eq(100, data[3])
    eq(32, data[4])
    eq(false, data[5])
    eq(0, data[6])
    eq('running', data[7])
  end)

  it('pause toggles state', function()
    local data = exec_lua([[
      local g = require('doom.game')
      local l = require('doom.level')
      local s = g.new_state(l)
      local before_x = s.player.x
      g.tick(s, l, 1000000, { 'p' }, 80, 33)
      g.tick(s, l, 2000000, { 'w' }, 80, 33)
      g.tick(s, l, 3000000, { 'p' }, 80, 33)
      g.tick(s, l, 4000000, { 'w' }, 80, 33)
      return { s.status.state, s.player.x, before_x }
    ]])
    eq('running', data[1])
    eq(true, data[2] > data[3])
  end)

  it('player death sets status to dead', function()
    local data = exec_lua([[
      local g = require('doom.game')
      local l = require('doom.level')
      local s = g.new_state(l)
      s.player.x = 8.3; s.player.y = 3.5; s.player.angle = 0
      for i = 1, 200 do
        g.tick(s, l, 1000000 + i * 50000, {}, 80, 33)
      end
      return s.status.state
    ]])
    eq('dead', data)
  end)

  it('win condition requires boss alive check', function()
    local data = exec_lua([[
      local g = require('doom.game')
      local l = require('doom.level')
      local s = g.new_state(l)
      -- move player to exit
      s.player.x = l.exit_x + 0.5; s.player.y = l.exit_y + 0.5
      -- boss (id=5, type_id=3) still alive
      s.entities[5].active = true
      g.tick(s, l, 1000000, {}, 80, 33)
      local msg_with_boss = s.status.message
      -- kill all enemies
      for _, e in pairs(s.entities) do e.active = false end
      g.tick(s, l, 2000000, {}, 80, 33)
      return { msg_with_boss, s.status.state, s.status.message }
    ]])
    eq('DEFEAT THE DEADLOCK', data[1])
    eq('won', data[2])
    eq('COMMITTED', data[3])
  end)

  it('reset restores dead entities to active', function()
    local data = exec_lua([[
      local g = require('doom.game')
      local l = require('doom.level')
      local s = g.new_state(l)
      for _, e in pairs(s.entities) do e.active = false; e.health = 0 end
      g.reset(s, l)
      local any_inactive = false
      for _, e in pairs(s.entities) do
        if not e.active then any_inactive = true end
      end
      return { any_inactive, s.entities[5].health, s.entities[5].active }
    ]])
    eq(false, data[1])
    eq(120, data[2])
    eq(true, data[3])
  end)

  it('weapon cannot fire when ammo is depleted', function()
    local data = exec_lua([[
      local g = require('doom.game')
      local l = require('doom.level')
      local s = g.new_state(l)
      for id, e in pairs(s.entities) do
        if l.entity_types[e.type_id].kind == 'pickup' then e.active = false end
      end
      for id = 2, 5 do if s.entities[id] then s.entities[id].active = false end end
      s.player.x = 8.0; s.player.y = 3.5; s.player.angle = 0; s.player.ammo = 0
      g.tick(s, l, 1000000, { ' ' }, 80, 33)
      return {
        ammo = s.player.ammo,
        ready_at = s.weapon.ready_at_us,
        hp = s.entities[1].health,
      }
    ]])
    eq(0, data.ammo)
    eq(0, data.ready_at)
    eq(48, data.hp)
  end)

  it('killing an enemy awards score', function()
    local data = exec_lua([[
      local g = require('doom.game')
      local l = require('doom.level')
      local s = g.new_state(l)
      for id, e in pairs(s.entities) do
        if l.entity_types[e.type_id].kind == 'pickup' then e.active = false end
      end
      for id = 2, 8 do if s.entities[id] then s.entities[id].active = false end end
      s.player.x = 8.0; s.player.y = 3.5; s.player.angle = 0
      s.player.ammo = 32
      s.entities[1].health = 1
      local before_score = s.status.score
      g.tick(s, l, 1000000, { ' ' }, 80, 33)
      return {
        enemy_active = s.entities[1].active,
        score_diff = s.status.score - before_score,
        ammo = s.player.ammo,
      }
    ]])
    eq(false, data.enemy_active)
    eq(100, data.score_diff)
    eq(31, data.ammo)
  end)

  it('latch rearm prevents rapid pause toggle', function()
    local data = exec_lua([[
      local g = require('doom.game')
      local l = require('doom.level')
      local s = g.new_state(l)
      g.tick(s, l, 1000000, { 'p' }, 80, 33)
      local state_after_first = s.status.state
      g.tick(s, l, 1100000, { 'p' }, 80, 33)
      local state_before_rearm = s.status.state
      g.tick(s, l, 1700000, { 'p' }, 80, 33)
      local state_after_rearm = s.status.state
      return { state_after_first, state_before_rearm, state_after_rearm }
    ]])
    eq('paused', data[1])
    eq('paused', data[2])
    eq('running', data[3])
  end)

  it('enemy cannot deal damage through a solid wall', function()
    local data = exec_lua([[
      local g = require('doom.game')
      local l = require('doom.level')
      local s = g.new_state(l)
      -- player on left side of dividing wall (x=11)
      s.player.x = 9.5; s.player.y = 7.3
      -- lock waiter (id=3, ranged) on right side of wall
      s.entities[3].x = 12.5; s.entities[3].y = 7.3
      s.entities[3].active = true; s.entities[3].next_attack_us = 0
      local hp = s.player.health
      -- distance 3.0 <= attack_range 3.80, but wall blocks LOS.
      g.tick(s, l, 1000000, {}, 80, 33)
      return { damage = hp - s.player.health }
    ]])
    eq(0, data.damage)
  end)
end)
