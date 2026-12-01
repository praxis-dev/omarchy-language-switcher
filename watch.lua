-- The half of the language switcher that lives inside Hyprland. The shell
-- cannot see a key being lifted, and Hyprland can, so the plugin loads this
-- file into Hyprland's Lua (hyprctl eval) when it starts and after every
-- config reload. Nothing in ~/.config is edited, and a reload removes it.
--
-- It binds no key and switches nothing. It keeps track of which keys are down,
-- answers the plugin's question "is the shortcut still held?", and tells the
-- plugin once when the first of those keys is lifted.

local S = language_switcher or { down = {}, last = 0, armed = false }
language_switcher = S

S.namespace = "omarchy-language-switcher"
S.lifted_command = "omarchy-shell -q praxis-dev.language-switcher lifted"
-- A switch whose keys are already up counts as made by the keyboard when a key
-- moved this many seconds ago or less. os.time() counts whole seconds.
S.recent_seconds = 1

function S.key(code, state)
  S.last = os.time()

  if state ~= 0 then
    S.down[code] = true
    return
  end

  S.down[code] = nil
  if S.armed then
    S.armed = false
    hl.exec_cmd(S.lifted_command)
  end
end

-- Asked by the plugin when a switch is about to open the list.
--   held    keys are down: the list stays until the first of them is lifted
--   lifted  the keys of the shortcut are already up: the list is not opened
--   idle    no key was involved (a click on the bar): the list closes by itself
function S.watch()
  if next(S.down) ~= nil then
    S.armed = true
    return "held"
  end
  if os.time() - S.last <= S.recent_seconds then
    return "lifted"
  end
  return "idle"
end

if not S.listening then
  S.listening = true

  -- Key events arrive as (keycode, _, state); state 0 is a release. The
  -- functions are looked up on each event, so loading this file again
  -- replaces them without adding a second listener.
  hl.on("input.keyboard.key", function(code, _, state)
    language_switcher.key(code, state)
  end)

  -- Hyprland fades layers in and out. The list must be there and gone at once.
  hl.layer_rule({ match = { namespace = "^" .. S.namespace .. "$" }, no_anim = true, animation = "none" })
end

return S
