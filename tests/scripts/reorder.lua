-- scripts/reorder.lua against a small stand-in for Hyprland and Omarchy, with
-- the layout files in a real folder (XDG_STATE_HOME).
local state = assert(os.getenv("XDG_STATE_HOME")) .. "/omarchy/"
local run = assert(loadfile("scripts/reorder.lua"))
local said
print = function(text) said = said .. text .. "\n" end

local spaces, windows, layouts, event, refuse

local function open(id, display)
  spaces[id] = { id = id, monitor = { name = display or "DP-1" } }
  return spaces[id]
end
hl = {
  get_windows = function() return windows end,
  get_monitor = function(name) return name == "DP-1" and { name = name } or nil end,
  get_workspace = function(id) return spaces[id] end,
  get_config = function() return "dwindle" end,
  dsp = {
    no_op = function() return {} end,
    event = function(text) return { event = text } end,
    workspace = { change_id = function(spec) return spec end },
  },
  dispatch = function(what)
    if what.event then event = what.event return end
    local from, to = tonumber(what.workspace), what.id
    if not from or refuse == from then return end
    assert(spaces[from] and not spaces[to])
    spaces[from], spaces[to] = nil, spaces[from]
    spaces[to].id = to
  end,
}

local function path(id) return state .. "workspace-layouts/" .. id .. ".lua" end
local function saved(id)
  local file = io.open(path(id))
  if not file then return nil end
  local text = file:read("a")
  file:close()
  return text
end
local function save(id, mode)
  local file = assert(io.open(path(id), "w"))
  file:write('o.workspace_mode({ workspace = "' .. id .. '", mode = "' .. mode .. '" })\n')
  file:close()
end

-- Workspaces 1, 2 and 4 are open, and 4 scrolls.
local one, two, four
local function fresh()
  spaces, windows, layouts, event, refuse = {}, {}, {}, nil, nil
  for id = 1, 20 do os.remove(path(id)) end
  os.remove(state .. "monitors/workspaces-merged")
  o = { workspace_mode = function(spec) layouts[tonumber(spec.workspace)] = spec.mode end }
  one, two, four = open(1), open(2), open(4)
  save(4, "scrolling")
end
local function move(ids, display)
  event, said = nil, ""
  run(ids, "token", display or "DP-1")
  assert(event == "dockside token ok" or event == "dockside token failed", event)
  return event == "dockside token ok"
end
local function untouched()
  assert(one.id == 1 and two.id == 2 and four.id == 4)
  for id in pairs(spaces) do assert(id < 5, "a workspace is left on " .. id) end
  assert(saved(4):find('"4", mode = "scrolling"') and not saved(1) and not saved(3))
end

-- 4 takes number 1, the others step aside, its layout goes along.
fresh()
assert(move({ 4, 3, 2, 1 }))
assert(four.id == 1 and one.id == 2 and two.id == 3 and not spaces[4])
assert(saved(1) == 'o.workspace_mode({ workspace = "1", mode = "scrolling" })\n' and not saved(4))
assert(layouts[1] == "scrolling" and layouts[4] == "dwindle" and layouts[2] == nil)
-- And back.
assert(move({ 1, 2, 3, 4 }))
assert(layouts[4] == "scrolling" and layouts[1] == "dwindle")
untouched()

-- An empty workspace moves too, by its number alone.
assert(move({ 3, 2, 1 }))
assert(not spaces[1] and one.id == 2 and two.id == 3)

-- The spare number skips the ones in use.
fresh()
local far = open(100)
assert(move({ 2, 1 }))
assert(far.id == 100 and two.id == 1 and one.id == 2 and not spaces[101])

-- Hyprland refuses one step, or Omarchy a layout: all goes back.
for _, id in ipairs({ 1, 2, 4 }) do
  fresh()
  refuse = id
  assert(not move({ 4, 3, 2, 1 }))
  refuse = nil
  untouched()
end
for _, answer in ipairs({ "throws", "refuses" }) do
  fresh()
  o.workspace_mode = function(spec)
    if spec.workspace == "4" and spec.mode == "dwindle" then return answer == "throws" and error("no") end
    layouts[tonumber(spec.workspace)] = spec.mode
  end
  assert(not move({ 4, 3, 2, 1 }))
  assert(layouts[1] ~= "scrolling" and layouts[4] ~= "dwindle")
  untouched()
end

-- A layout that can't be read is not taken for one that isn't there: nothing
-- moves. Root can read any file, but not a folder.
local function shell(command) return assert(io.popen(command)):read("a") end
local function unreadable(id, make)
  fresh()
  save(id, "floating")
  shell(make:gsub("FILE", '"' .. path(id) .. '"'))
  assert(not move({ 4, 3, 2, 1 }))
  assert(one.id == 1 and two.id == 2 and four.id == 4 and next(layouts) == nil)
  assert(saved(4):find('"4", mode = "scrolling"'))
end
unreadable(1, "rm FILE; mkdir FILE")
shell('rmdir "' .. path(1) .. '"')
if shell("id -u") ~= "0\n" then
  unreadable(1, "chmod 000 FILE")
  shell('chmod 600 "' .. path(1) .. '"')
  assert(saved(1):find("floating"))
end

-- What has the name of the new file is replaced, not written through.
fresh()
local other = state .. "other"
local mine = assert(io.open(other, "w"))
mine:write("mine")
mine:close()
shell('ln -s "' .. other .. '" "' .. path(1) .. '.dockside"')
assert(move({ 4, 3, 2, 1 }))
assert(saved(1):find("scrolling") and assert(io.open(other)):read("a") == "mine")
assert(shell('ls "' .. state .. 'workspace-layouts"') == "1.lua\n")

-- A full disk, from the first new file on or once everything moves: the layouts
-- stay what they were, as nothing has to be written to go back.
local function files() return shell('cd "' .. state .. 'workspace-layouts" && ls') end
local open_file = io.open
local function full()
  io.open = function(name, mode)
    local file, problem, code = open_file(name, mode)
    if not file or mode ~= "wb" then return file, problem, code end
    return { write = function() return file end, close = function() file:close() return nil, "No space left on device" end }
  end
end
for _, when in ipairs({ "from the start", "later" }) do
  fresh()
  save(2, "floating")
  if when == "later" then
    local calls = 0
    o.workspace_mode = function(spec)
      layouts[tonumber(spec.workspace)] = spec.mode
      full()
      calls = calls + 1
      if calls == 2 then error("no") end
    end
  else
    full()
  end
  assert(not move({ 4, 3, 2, 1 }))
  io.open = open_file
  untouched()
  assert(saved(2):find('"2", mode = "floating"') and files() == "2.lua\n4.lua\n", files())
  assert(not said:find("put everything back", 1, true))
end
-- One of the old layouts can't step aside.
fresh()
shell('mkdir -p "' .. path(4) .. '.dockside-old/full"')
assert(not move({ 4, 3, 2, 1 }))
untouched()
shell('rm -r "' .. path(4) .. '.dockside-old"')
assert(files() == "4.lua\n")

-- The new layout can't be saved: nothing moves. What doesn't go back is said.
fresh()
shell('mkdir -p "' .. path(1) .. '.dockside/full"')
assert(not move({ 4, 3, 2, 1 }))
untouched()
assert(said:find("Could not reorder workspaces", 1, true) and not said:find("put everything back", 1, true))
shell('rm -r "' .. path(1) .. '.dockside"')
fresh()
o.workspace_mode = function() refuse = 3 error("no") end
assert(not move({ 4, 3, 2, 1 }))
assert(said:find("Could not put everything back", 1, true))

-- Nothing to do with one number, twice the same, or no number at all.
fresh()
for _, ids in ipairs({ {}, { 1 }, { 1, 1 }, { 0, 1 }, { 1.5, 1 }, { 100, 99 }, { "1", "2" } }) do
  assert(not move(ids))
  untouched()
end
-- Another display's workspace: by its block of ten, or where it is now.
assert(not move({ 2, 11 }))
two.monitor.name = "DP-2"
assert(not move({ 2, 1 }))
-- 3 is empty. The only live workspace is visiting the other display.
assert(not move({ 2, 3 }))
two.monitor.name = "DP-1"
-- The display can disappear while the drag is in progress.
assert(not move({ 3, 5 }, "GONE"))
untouched()

-- A workspace lent by an unplugged display stays, and so does its origin.
os.execute('mkdir -p "' .. state .. 'monitors"')
for _, line in ipairs({ "2\t11\tHDMI", "11\t2\tHDMI", "3\t12\tHDMI", "nonsense" }) do
  local file = assert(io.open(state .. "monitors/workspaces-merged", "w"))
  file:write(line .. "\n")
  file:close()
  assert(not move({ 1, 2, 3 }))
  untouched()
end
local file = assert(io.open(state .. "monitors/workspaces-merged", "w"))
file:write("7\t19\tHDMI\n")
file:close()

-- Minimized windows remember their workspace by its number.
windows = { { workspace = { name = "special:minimized" }, tags = { "other", "omarchy-minimized-from-2" } } }
assert(not move({ 1, 2 }))
untouched()
windows[1].tags[2] = "omarchy-minimized-from-21"
assert(move({ 1, 2 }))
assert(one.id == 2 and two.id == 1)
