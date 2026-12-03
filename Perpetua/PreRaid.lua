-- Gear lists: players with a list in PreRaidData.lua (generated, pre-raid BiS per spec) see in an item's tooltip
-- whose list it's on and where, and a Need/Greed roll frame for one gets a gold line under the item name.
-- Everyone else sees nothing new (players are matched by first name, any of their characters).
--
-- Blizzard's roll frames (GroupLootFrame1-4) only get a font string of ours on top, set from OnShow post-hooks:
-- nothing of theirs is moved or replaced.
local _, ns = ...
local try = ns.try

local GOLD = "d4af37"
local DIAMOND = "|TInterface\\AddOns\\Perpetua\\Media\\diamond:11:11:0:0:32:32:0:32:0:32:212:175:55|t"

local me -- { first = "Name", class = "PALADIN" }, or false when this player has no list
local function self()
  if me == nil then
    local first = UnitName("player")
    local _, class = UnitClass("player")
    me = false
    for _, l in ipairs(ns.PRERAID and ns.PRERAID.lists or {}) do
      for _, n in ipairs(l.names) do
        if n == first then me = { first = first, class = class } end
      end
    end
  end
  return me
end

local function mine(l)
  local m = self()
  if not m or m.class ~= l.class then return false end
  for _, n in ipairs(l.names) do if n == m.first then return true end end
  return false
end

-- Where an item (by link) is on the lists: { { list, slot, r, of, mine }, ... }, the player's own first.
-- A random-suffix item counts only as the suffix on the list ("of the Tiger", not "of the Owl").
function ns.preRaidFor(link)
  local id = ns.itemIdFrom(link)
  local entries = id and ns.PRERAID and ns.PRERAID.items[id]
  if not entries or not self() or ns.locked() then return nil end
  local name
  local out = {}
  for _, e in ipairs(entries) do
    local ok = true
    if e.name then
      -- The link carries the full name, suffix included, even before the item is cached.
      name = name or link:match("|h%[(.-)%]|h") or try(C_Item and C_Item.GetItemInfo or GetItemInfo, link)
      ok = name == e.name
    end
    if ok then
      local l = ns.PRERAID.lists[e.l]
      out[#out + 1] = { list = l, slot = e.slot, r = e.r, of = e.of, mine = mine(l) }
    end
  end
  if #out == 0 then return nil end
  table.sort(out, function(a, b)
    if a.mine ~= b.mine then return a.mine end
    return a.r < b.r
  end)
  return out
end

local function who(x)
  if x.mine then return "You" end
  return "|cff" .. ns.classColor(x.list.class) .. x.list.who .. "|r"
end

-- ---------- tooltips ----------
local function onItemTooltip(tip)
  if tip ~= GameTooltip and tip ~= ItemRefTooltip then return end
  local _, link = try(tip.GetItem, tip)
  local found = link and ns.preRaidFor(link)
  if not found then return end
  tip:AddLine(" ")
  tip:AddLine(DIAMOND .. " |cff" .. GOLD .. "On pre-raid BiS list|r")
  for _, x in ipairs(found) do
    tip:AddDoubleLine("   " .. who(x) .. " |cffa3acc9(" .. x.list.spec .. ")|r",
      x.slot .. "  #" .. x.r .. " of " .. x.of, 1, 1, 1, x.r == 1 and 0.83 or 0.94, x.r == 1 and 0.69 or 0.9, x.r == 1 and 0.22 or 0.78)
  end
  tip:Show() -- resize to the new lines
end

local function hookTooltips()
  local hooked = false
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    hooked = pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tip) pcall(onItemTooltip, tip) end)
  end
  if not hooked then
    for _, tip in ipairs({ GameTooltip, ItemRefTooltip }) do
      if tip then tip:HookScript("OnTooltipSetItem", function(t) pcall(onItemTooltip, t) end) end
    end
  end
end

-- ---------- roll frames ----------
-- "Your pre-raid BiS · Main Hand #1" in gold, or who else it's for ("BiS: Name #2, Name #1") in grey, in the
-- empty strip between the item name and the timer bar.
local function rollText(found)
  if found[1].mine then
    return DIAMOND .. " |cff" .. GOLD .. "Your pre-raid BiS · #" .. found[1].r .. " " .. found[1].slot .. "|r"
  end
  local parts = {}
  for i, x in ipairs(found) do
    if i <= 3 then parts[#parts + 1] = who(x) .. " #" .. x.r end
  end
  return DIAMOND .. " |cffa3acc9BiS:|r " .. table.concat(parts, ", ")
end

local function updateRoll(frame)
  local link = frame.rollID and try(GetLootRollItemLink, frame.rollID)
  local found = link and ns.preRaidFor(link)
  if not found then
    if frame.perpetuaBiS then frame.perpetuaBiS:Hide() end
    return
  end
  local fs = frame.perpetuaBiS
  if not fs then
    fs = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", frame.Name or frame, frame.Name and "BOTTOMLEFT" or "TOPLEFT", 0, frame.Name and 1 or -46)
    fs:SetWidth(175)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    frame.perpetuaBiS = fs
  end
  fs:SetText(rollText(found))
  fs:Show()
end

local function hookRolls()
  for i = 1, 4 do
    local f = _G["GroupLootFrame" .. i]
    if f and f.HookScript then
      f:HookScript("OnShow", function(frame) pcall(updateRoll, frame) end)
      f:HookScript("OnHide", function(frame) if frame.perpetuaBiS then frame.perpetuaBiS:Hide() end end)
    end
  end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
  if not ns.PRERAID then return end
  pcall(hookTooltips)
  pcall(hookRolls)
end)

ns.preRaidForTest = { tooltip = onItemTooltip, rollText = rollText, updateRoll = updateRoll, reset = function() me = nil end }
