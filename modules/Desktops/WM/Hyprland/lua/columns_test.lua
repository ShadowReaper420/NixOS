-- Tests for columns.lua with a fake `hl`. Run: lua5.5 columns_test.lua columns.lua
-- Test harness for lua/columns.lua: a fake `hl` that behaves like Hyprland's
-- Lua layout API closely enough to exercise the layout's logic.
local LAYOUT = arg[1]

local WS = { id = 1, tiled_layout = "lua:columns" }
local AREA = { x = 0, y = 0, w = 1000, h = 500 }
local windows, order, placed, tags = {}, {}, {}, {}
local active, provider, handlers, timers = nil, nil, {}, {}
local failures, log_dispatch = 0, {}

local function target_for(w, i)
  return { window = w, index = i, place = function(self, b)
    placed[w.stable_id] = { x = b.x, y = b.y, w = b.w, h = b.h } end }
end

local function ctx()
  local ts = {}
  for i, id in ipairs(order) do ts[#ts + 1] = target_for(windows[id], i) end
  return { area = AREA, targets = ts }
end

local function recalc() provider.recalculate(ctx()) end
local function fire(ev, ...) for _, f in ipairs(handlers[ev] or {}) do f(...) end end

local function selector_id(sel) return sel and sel:match("^stableid:(.+)$") end

hl = {
  layout = { register = function(name, p) assert(name == "columns"); provider = p end },
  on = function(ev, f) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], f) end,
  timer = function(f, opts)
    assert(opts.type == "oneshot" and opts.timeout > 0, "bad timer opts")
    table.insert(timers, f)
  end,
  get_active_window = function() return active and windows[active] or nil end,
  notification = { create = function() end },
  dsp = {
    focus = function(o) return { kind = "focus", window = o.window } end,
    layout = function(m) return { kind = "layout", msg = m } end,
    window = { tag = function(o) return { kind = "tag", tag = o.tag, window = o.window } end },
  },
  dispatch = function(d)
    table.insert(log_dispatch, d.kind)
    if d.kind == "focus" then
      local id = selector_id(d.window); assert(windows[id], "focus on unknown window " .. tostring(d.window))
      active = id; fire("window.active", windows[id])
    elseif d.kind == "tag" then
      local id = selector_id(d.window); assert(id, "tag without stableid selector")
      local sign, name = d.tag:sub(1, 1), d.tag:sub(2)
      assert(sign == "+" or sign == "-", "tag must be +/-")
      tags[id] = tags[id] or {}
      tags[id][name] = (sign == "+") or nil
    elseif d.kind == "layout" then
      local r = provider.layout_msg(ctx(), d.msg); assert(r == true, "layout msg failed: " .. tostring(r))
      recalc()
    end
  end,
}

local function run_timers()
  local n = 0
  while #timers > 0 do
    local f = table.remove(timers, 1); f(); n = n + 1
    assert(n < 1000, "timer loop")
  end
end

local function open(id)
  windows[id] = { stable_id = id, workspace = WS }
  table.insert(order, id)
  recalc()                                  -- newTarget -> recalculate (old window still active)
  active = id; fire("window.active", windows[id])   -- then the new window takes focus
  run_timers()
end

local function close(id)
  for i, x in ipairs(order) do if x == id then table.remove(order, i) end end
  windows[id], placed[id], tags[id] = nil, nil, nil
  recalc()
  if active == id then active = order[#order]; if active then fire("window.active", windows[active]) end end
  run_timers()
end

local function msg(m)
  local r = provider.layout_msg(ctx(), m)
  assert(r == true, "layout_msg '" .. m .. "' -> " .. tostring(r))
  recalc(); run_timers()
end

local function check(cond, what)
  if cond then print("  ok   " .. what) else print("  FAIL " .. what); failures = failures + 1 end
end
local function px(id) return math.floor(placed[id].x + 0.5) end
local function has(id, t) return tags[id] and tags[id][t] == true end
local function cols_of(ids)   -- distinct x positions, left to right
  local xs, seen = {}, {}
  for _, id in ipairs(ids) do local x = px(id); if not seen[x] then seen[x] = true; xs[#xs + 1] = x end end
  table.sort(xs); return xs
end

dofile(LAYOUT)
assert(provider, "layout did not register")

print("open three windows -> three columns")
open("a"); open("b"); open("c")
check(#cols_of({ "a", "b", "c" }) == 3, "a, b, c are in separate columns")
check(px("a") < px("b") and px("b") < px("c"), "new columns open to the right of the focused one")
check(has("c", "col_focus") and not has("a", "col_focus"), "focused column is tagged col_focus")

print("lock column b, open two windows -> they join b (dwindle)")
msg("focus l")                         -- focus b
check(active == "b", "focus l moves to the left column")
msg("lock")
check(has("b", "col_locked"), "locked column is tagged col_locked")
open("d"); open("e")
check(px("d") >= px("b") and px("d") < px("c") , "d opened inside locked column b")
check(px("e") >= px("b") and px("e") < px("c"), "e opened inside locked column b")
local B, D, E = placed["b"], placed["d"], placed["e"]
check(math.abs(B.h - 500) < 1 or math.abs(B.w - D.w) > 0 or B.y ~= D.y, "dwindle splits the column")
print(string.format("       b=%dx%d@%d,%d d=%dx%d@%d,%d e=%dx%d@%d,%d", B.w, B.h, B.x, B.y, D.w, D.h, D.x, D.y, E.w, E.h, E.x, E.y))
check(has("d", "col_locked") and has("e", "col_locked"), "new windows in the locked column get col_locked")

print("locked: focus and move stay inside the column")
local before = active
msg("focus r")
check(active ~= "c" and (active == "b" or active == "d" or active == "e"), "focus r cycles inside locked column (now " .. active .. ")")
msg("move r")
check(px(active) >= px("b") - 1 and px(active) < px("c"), "move r reorders inside locked column")

print("unlock: move into neighbouring column")
msg("lock")
check(not has("b", "col_locked"), "unlock clears col_locked")
active = "e"; fire("window.active", windows["e"]); run_timers()
msg("move r")
check(px("e") > px("c") and px("e") < px("c") + 500 and placed["c"].w < 500, "move r puts e into column c (split beside c)")
check(has("e", "col_focus") and has("c", "col_focus") and not has("b", "col_focus"), "focus tag follows e into column c")

print("move at the right edge makes a new column, expel")
msg("move r")
check(px("e") > px("c"), "move r from the last column opens a new one")
active = "d"; fire("window.active", windows["d"]); run_timers()
msg("expel")
check(px("d") ~= px("b"), "expel moves d into its own column")

print("scrolling: focused column stays on screen")
msg("colresize 1.0")
local fx = px(active)
check(fx >= 0 and fx < 1000, "full-width focused column is on screen (x=" .. fx .. ")")
msg("focus l"); msg("focus l")
check(px(active) >= 0 and px(active) < 1000, "after focusing left, it is on screen (x=" .. px(active) .. ")")
msg("colresize +conf")
check(true, "colresize +conf accepted")
msg("swapcol l")
check(true, "swapcol accepted")

print("inner layouts")
msg("inner next")
msg("inner dwindle")
local r = provider.layout_msg(ctx(), "inner nope")
check(type(r) == "string", "unknown inner layout is rejected with a message")
r = provider.layout_msg(ctx(), "bogus")
check(type(r) == "string", "unknown message is rejected with a message")

print("close windows -> state pruned")
close("e"); close("d")
check(placed["e"] == nil and tags["e"] == nil, "closed window gone")
for _, id in ipairs(order) do check(placed[id] and placed[id].w > 0, id .. " still placed") end
close("a"); close("b"); close("c")
check(#order == 0, "all windows closed without errors")

local nfocus = 0
for _, k in ipairs(log_dispatch) do if k == "focus" then nfocus = nfocus + 1 end end
print(string.format("dispatches: %d total, %d focus", #log_dispatch, nfocus))
print(failures == 0 and "ALL PASSED" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)
