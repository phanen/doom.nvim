# doom.nvim

https://github.com/user-attachments/assets/167ecf9e-0b93-4593-bd12-d14d1aa2fb08

```lua
{ 'phanen/doom.nvim', cmd = { 'DoomPlay' } }
```

## Architecture

```
view.paint()  30Hz uv_timer
  |
  |--> game.tick(state, level, sample_us, raw_keys, cols, rows)
  |      |--> clock advance (dt clamped to max_dt_us)
  |      |--> event reset + latch rearm + raw_keys -> events
  |      |--> dead/won early return (restart)
  |      |--> pause toggle + early return
  |      |--> player_motion, pickup, door, weapon, enemies, status
  |      |
  |      +--> return clock.tick
  |
  |--> raycast.render(state, level) -> fgs: integer[][]
  |      |--> per-column DDA -> distance, material, hit_side
  |      |--> walls: base/accent texture, distance attenuation,
  |      |           side shading, emissive
  |      |--> sky: gradient    floor: depth-faded + checkerboard
  |      |--> sprite projection (far-first painter's algorithm)
  |      |--> weapon body / barrel / grips / crosshair / muzzle flash
  |      +--> status tint: dead/won/paused/damage flash (tint_all)
  |
  |--> raycast.hud_lines(state) -> 3 strings
  |
  |--> render.apply(buf, ns, fgs, hud_lines)
         |--> upper-half-block chars (2 pixels per cell, fg+bg)
         |--> RLE extmark runs: DoomPx_{fg}_{bg} hl groups
         +--> HUD strip (3 rows)
```

## Development

```bash
make test
make format-check
make emmylua-check
```

## Credits

* https://github.com/petergpt/doomql

## License

MIT.
