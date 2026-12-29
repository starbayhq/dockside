-- Moves a workspace to another number: Hyprland runs this whole file at once, so
-- nothing can change the focus or open a workspace in between.
--
-- ids: the workspaces from the one dragged to the one whose number it takes.
-- Every other one moves a step toward the free number. Their windows stay where
-- they are, and their layouts go with them. The answer is a "dockside" event.
local ids, token, monitor = ...

local state = os.getenv("XDG_STATE_HOME")
if not state or state == "" then state = os.getenv("HOME") .. "/.local/state" end
state = state .. "/omarchy/"

local ABSENT = 2 -- ENOENT

-- Nil only if there is no such file. One that can't be read stops the move
-- before anything has changed.
local function read(path)
  local file, problem, code = io.open(path, "rb")
  if not file then
    assert(code == ABSENT, problem)
    return nil
  end
  local text, trouble = file:read("a")
  file:close()
  return assert(text, trouble)
end

local function remove(path)
  local ok, problem, code = os.remove(path)
  assert(ok or code == ABSENT, problem)
end

local function layoutFile(id) return state .. "workspace-layouts/" .. id .. ".lua" end

-- The new layouts are all written next to the old ones before anything changes,
-- and the old ones only step aside until it is done. So from then on files only
-- change names, back and forth, which works on a full disk too.
local NEW, OLD = ".dockside", ".dockside-old"
local staged, aside = {}, {}

local function stage(path, text)
  -- Whatever has this name is left over, or a link to a file of someone else's.
  remove(path .. NEW)
  local file = assert(io.open(path .. NEW, "wb"))
  staged[path] = true
  local ok, problem = file:write(text)
  local closed, trouble = file:close()
  assert(ok and closed, problem or trouble)
end

local function setLayout(id, mode)
  assert(o.workspace_mode({ workspace = tostring(id), mode = mode }) ~= false)
end

-- The number each one gets.
local target = {}
local undo = {}

local function check()
  local slots = o and o.workspaces and o.workspaces.slots or 10
  assert(#ids >= 2 and #ids <= slots and hl.dsp.workspace.change_id)
  -- Compare with the dock where the drag began. All but one of the
  -- numbers can be empty, and that one can be on a different display.
  assert(monitor and hl.get_monitor(monitor), "Display is gone")
  for i, id in ipairs(ids) do
    assert(math.type(id) == "integer" and id > 0 and id <= 99 and not target[id])
    assert((id - 1) // slots == (ids[1] - 1) // slots, "Another display's workspace")
    target[id] = ids[i - 1] or ids[#ids]
    local ws = hl.get_workspace(id)
    if ws then
      assert(not ws.special and ws.monitor)
      assert(ws.monitor.name == monitor, "Workspaces are on different displays")
    end
  end
  -- Omarchy goes by the old numbers to bring back minimized windows, and
  -- workspaces lent by a display that is unplugged.
  for _, window in ipairs(hl.get_windows()) do
    if window.workspace and window.workspace.name == "special:minimized" then
      for _, tag in ipairs(window.tags or {}) do
        local from = tag:match("^omarchy%-minimized%-from%-(%d+)%*?$")
        assert(not target[tonumber(from)], "Workspace has minimized windows")
      end
    end
  end
  for line in (read(state .. "monitors/workspaces-merged") or ""):gmatch("[^\n]+") do
    local id, origin = line:match("^(%d+)\t(%d+)\t")
    assert(id and not target[tonumber(id)] and not target[tonumber(origin)], "Workspace is borrowed")
  end
end

local function renumber(from, to)
  local ws = hl.get_workspace(from)
  if not ws then return end -- An empty workspace is not there for Hyprland.
  assert(not hl.get_workspace(to))
  hl.dispatch(hl.dsp.workspace.change_id({ workspace = tostring(from), id = to }))
  assert(ws.id == to, "Could not renumber workspace " .. from)
end

local function move(from, to)
  renumber(from, to)
  table.insert(undo, function() renumber(to, from) end)
end

-- What is there makes room for the staged file, or for none.
local function swap(path, exists)
  if exists then
    assert(os.rename(path, path .. OLD))
    aside[path] = true
  end
  table.insert(undo, function()
    if exists then assert(os.rename(path .. OLD, path)) aside[path] = nil else remove(path) end
  end)
  if staged[path] then
    assert(os.rename(path .. NEW, path))
    staged[path] = nil
  end
end

local function reorder()
  check()

  local default = (read(layoutFile("default")) or ""):match('default = "(%a+)"') or hl.get_config("general.layout")
  local files, modes = {}, {}
  for _, id in ipairs(ids) do
    files[id] = read(layoutFile(id))
    modes[id] = files[id] and assert(files[id]:match('mode = "(%a+)"'), "Unknown layout file") or default
  end
  for from, to in pairs(target) do
    if files[from] and files[from] ~= files[to] then
      stage(layoutFile(to), (files[from]:gsub('workspace = "%d+"', 'workspace = "' .. to .. '"')))
    end
  end

  local spare = 100
  while hl.get_workspace(spare) do
    spare = spare + 1
    assert(spare < 1024)
  end
  move(ids[1], spare)
  for i = 2, #ids do move(ids[i], ids[i - 1]) end
  move(spare, ids[#ids])

  for from, to in pairs(target) do
    if files[from] ~= files[to] then swap(layoutFile(to), files[to] ~= nil) end
    if modes[from] ~= modes[to] then
      table.insert(undo, function() setLayout(to, modes[to]) end)
      setLayout(to, modes[from])
    end
  end
end

local ok, problem = pcall(reorder)
if not ok then
  print("[dockside] Could not reorder workspaces: " .. tostring(problem))
  for i = #undo, 1, -1 do
    local back, trouble = pcall(undo[i])
    if not back then print("[dockside] Could not put everything back: " .. tostring(trouble)) end
  end
end
for path in pairs(staged) do os.remove(path .. NEW) end
if ok then
  for path in pairs(aside) do os.remove(path .. OLD) end
end
hl.dispatch(hl.dsp.event("dockside " .. token .. (ok and " ok" or " failed")))
return hl.dsp.no_op()
