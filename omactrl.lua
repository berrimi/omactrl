-- OmaCtrl: Ctrl+N / Ctrl+P / Ctrl+M in Omarchy popups.
-- Loaded into Hyprland by Service.qml. Each load replaces the previous one, and
-- unload() removes every bind and event handler it added.
if _G.omactrl then
  -- 1.0.0 had no unload(), so it can only be switched off.
  if _G.omactrl.unload then _G.omactrl.unload() else _G.omactrl.stop(_G.omactrl.owner) end
end

local path = debug.getinfo(1, "S").source:sub(2)

local popups = {
  ["omarchy-menu"] = "list",
  ["omarchy-clipboard"] = "list",
  ["omarchy-keyboard-panel"] = "list", -- bar panels: Wi-Fi, Bluetooth, audio...
  ["omarchy-reminders"] = "list",
  ["omarchy-dock-apps"] = "grid",
  ["omarchy-emojis"] = "grid",
  ["omarchy-image-selector"] = "grid",
}
local sends = {
  list = { N = "Down", P = "Up", M = "Return" },
  grid = { N = "Right", P = "Left", M = "Return" },
}
local self = { owner = nil }
local open, binds, handlers = {}, {}, {} -- open: popups on screen, newest last

-- Same down/up split Omarchy uses to send keys to its own popups.
local function tap(letter)
  return function()
    local kind = popups[open[#open]]
    if not kind then return end
    local key = sends[kind][letter]
    hl.dispatch(hl.dsp.send_key_state({ mods = "", key = key, state = "down" }))
    hl.timer(function()
      hl.dispatch(hl.dsp.send_key_state({ mods = "", key = key, state = "up" }))
    end, { timeout = 50, type = "oneshot" })
  end
end

-- An unbind elsewhere expires a handle; using an expired one is unsafe.
local function alive(bind)
  return bind ~= nil and tostring(bind) ~= "HL.Keybind(expired)"
end

-- Binds are on only while a popup is open. hl.unbind() is never used, since it
-- would also remove your own Ctrl+N, P or M binds.
local function sync()
  local on = self.owner ~= nil and #open > 0
  for _, letter in ipairs({ "N", "P", "M" }) do
    if on and not alive(binds[letter]) then
      binds[letter] = hl.bind("CTRL + " .. letter, tap(letter))
    end
    if alive(binds[letter]) then binds[letter]:set_enabled(on) end
  end
end

function self.unload()
  self.owner = nil
  for _, bind in pairs(binds) do
    if alive(bind) then bind:remove() end
  end
  for _, handler in ipairs(handlers) do handler:remove() end
  open, binds, handlers = {}, {}, {}
  if _G.omactrl == self then _G.omactrl = nil end
end

handlers[1] = hl.on("layer.opened", function(layer)
  if not popups[layer.namespace] then return end
  -- The plugin may have been deleted while the shell was not there to say so.
  local file = io.open(path)
  if not file then
    -- Deferred: a handler should not remove itself while it is being called.
    hl.timer(self.unload, { timeout = 1, type = "oneshot" })
    return
  end
  file:close()
  open[#open + 1] = layer.namespace
  sync()
end)

handlers[2] = hl.on("layer.closed", function(layer)
  for i = #open, 1, -1 do
    if open[i] == layer.namespace then
      table.remove(open, i)
      sync()
      return
    end
  end
end)

function self.start(owner)
  self.owner = owner
  sync()
end

-- Called on disable and remove. Only the instance that started this copy may
-- unload it, so a late call from before a reload does nothing.
function self.stop(owner)
  if self.owner == owner then self.unload() end
end

_G.omactrl = self
