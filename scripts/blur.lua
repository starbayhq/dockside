-- Blur behind the dock: Hyprland runs this when the dock starts, when its look
-- changes and after a reload, which drops the rules.
--
-- Omarchy turns Hyprland's blur off when neither its own dock nor its bar is
-- see-through. Then this turns on the glass that Omarchy uses for them, and puts
-- back what was there once the dock is gone or its blur is off. Blur that is on
-- already stays as the user set it. Omarchy's glass does nothing where the
-- session renders on the CPU.
local blur, ignore, xray, owner = ...

local KEYS = { "enabled", "size", "passes", "new_optimizations", "xray", "contrast", "brightness", "noise", "vibrancy",
  "vibrancy_darkness", "popups" }

local mine = _G.dockside_blur or {}
_G.dockside_blur = mine
mine.owner = owner

local function restore()
  if not mine.before then return end
  hl.config({ decoration = { blur = mine.before } })
  mine.before = nil
end

if not blur then
  restore()
elseif not mine.before and not hl.get_config("decoration.blur.enabled") then
  local before = {}
  for _, key in ipairs(KEYS) do before[key] = hl.get_config("decoration.blur." .. key) end
  mine.before = before
  pcall(function() require("default.hypr.glass")() end)
end

local look = table.concat({ tostring(blur), tostring(ignore), tostring(xray) }, ":")
if mine.look ~= look then
  if mine.rule then mine.rule:set_enabled(false) end
  mine.rule = hl.layer_rule({ match = { namespace = "^dockside(-overlay)?$" }, blur = blur, blur_popups = blur, ignore_alpha = ignore })
  if mine.xray then
    mine.xray:set_enabled(xray)
  elseif xray then
    mine.xray = hl.layer_rule({ match = { namespace = "^dockside$" }, xray = true })
  end
  mine.look = look
end

-- Kept here, as the dock's own files can be gone by the time it is removed. A
-- shell that reloads can have a new dock before the old one has left.
function mine.leave(who)
  if who ~= mine.owner then return end
  restore()
  if mine.rule then mine.rule:set_enabled(false) end
  if mine.xray then mine.xray:set_enabled(false) end
  _G.dockside_blur = nil
end

return hl.dsp.no_op()
