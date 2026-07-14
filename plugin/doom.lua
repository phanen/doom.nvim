local doom = require('doom')

vim.api.nvim_create_user_command(
  'DoomPlay',
  function(args) doom.play(args.bang ~= nil) end,
  { bang = true, desc = 'Open the doom buffer and start the render loop' }
)

vim.api.nvim_create_user_command(
  'DoomPause',
  function() doom.pause() end,
  { desc = 'Pause the doom render loop' }
)

vim.api.nvim_create_user_command(
  'DoomReset',
  function() doom.reset() end,
  { desc = 'Reset doom gameplay to initial spawn' }
)

vim.api.nvim_create_user_command(
  'DoomClose',
  function() doom.close() end,
  { desc = 'Close the doom buffer and stop the render loop' }
)
