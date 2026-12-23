-- Emoji in chat. WoW's chat font has no emoji, so a typed 👍 shows as nothing. Whisper Messenger draws 18 of them
-- (its :code: form, e.g. :thumbsup:) as Twemoji pictures in its own window only. This draws the same 18, typed
-- either way, as pictures in every chat window and on the Guild Chat page, for anyone with Perpetua, whether or
-- not they (or the sender) have Whisper Messenger. Only what's shown changes: the message sent is untouched.
--
-- Media/emoji.tga is our own sheet of the same Twemoji 72x72 graphics (Twemoji 17.0.3, jdecked/twemoji at
-- b6b55fef, CC BY 4.0; see Media/emoji-LICENSE.txt), 6 to a row in 80px cells at (4, 4), in the order below.
local _, ns = ...

local TEXTURE = "Interface\\AddOns\\Perpetua\\Media\\emoji"
local W, H, CELL, PAD, ICON, COLS = 512, 256, 80, 4, 72, 6

-- Whisper Messenger's keys, in its order, with the character each stands for (UTF-8 bytes).
local EMOJI = {
  { "heart", "\226\157\164" }, -- U+2764 ❤
  { "thumbsup", "\240\159\145\141" }, -- U+1F44D 👍
  { "laugh", "\240\159\152\130" }, -- U+1F602 😂
  { "smile", "\240\159\152\138" }, -- U+1F60A 😊
  { "wink", "\240\159\152\137" }, -- U+1F609 😉
  { "clap", "\240\159\145\143" }, -- U+1F44F 👏
  { "party", "\240\159\142\137" }, -- U+1F389 🎉
  { "fire", "\240\159\148\165" }, -- U+1F525 🔥
  { "gg", "\240\159\164\157" }, -- U+1F91D 🤝
  { "wow", "\240\159\152\174" }, -- U+1F62E 😮
  { "sad", "\240\159\152\162" }, -- U+1F622 😢
  { "cry", "\240\159\152\173" }, -- U+1F62D 😭
  { "angry", "\240\159\152\160" }, -- U+1F620 😠
  { "thinking", "\240\159\164\148" }, -- U+1F914 🤔
  { "eyes", "\240\159\145\128" }, -- U+1F440 👀
  { "question", "\226\157\147" }, -- U+2753 ❓
  { "pray", "\240\159\153\143" }, -- U+1F64F 🙏
  { "skull", "\240\159\146\128" }, -- U+1F480 💀
}

local byKey, byChar = {}, {}
for i, e in ipairs(EMOJI) do
  local x, y = ((i - 1) % COLS) * CELL + PAD, math.floor((i - 1) / COLS) * CELL + PAD
  -- Height 0 = the line's font height, so the picture follows the chat font size.
  local markup = string.format("|T%s:0:0:0:0:%d:%d:%d:%d:%d:%d|t", TEXTURE, W, H, x, x + ICON, y, y + ICON)
  byKey[e[1]] = markup
  byChar[e[2]] = markup
end
ns.EMOJI_KEYS = byKey -- for tests

-- Variation selector 16 (❤️ is U+2764 U+FE0F) and skin tones (👍🏽) follow the character; the picture has neither,
-- and the font can't draw them on their own either, so they go.
local VS16 = "\239\184\143"
local TONE = "\240\159\143[\187-\191]"

local function swapPlain(s)
  s = s:gsub(VS16, ""):gsub(TONE, "")
  s = s:gsub("\240\159[\128-\191][\128-\191]", byChar):gsub("\226\157[\128-\191]", byChar)
  return (s:gsub(":([%a%d_]+):", function(k) return byKey[k] end))
end

-- Text with no emoji comes back as is (same string), and links (|H...|h[...]|h) are never touched.
function ns.emoji(s)
  if type(s) ~= "string" or (issecretvalue and issecretvalue(s)) then return s end
  if not (s:find("[\226\239\240]") or s:find(":[%a%d_]+:")) then return s end
  local out, pos = {}, 1
  while true do
    local a, b = s:find("|H.-|h.-|h", pos)
    if not a then break end
    out[#out + 1] = swapPlain(s:sub(pos, a - 1))
    out[#out + 1] = s:sub(a, b)
    pos = b + 1
  end
  out[#out + 1] = swapPlain(s:sub(pos))
  return table.concat(out)
end

-- ---------- every chat window ----------

local EVENTS = {
  "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_EMOTE", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER",
  "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING",
  "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM",
  "CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM", "CHAT_MSG_CHANNEL", "CHAT_MSG_COMMUNITIES_CHANNEL",
  "CHAT_MSG_AFK", "CHAT_MSG_DND",
}

local function filter(_, _, msg, ...)
  if issecretvalue and issecretvalue(msg) then return false end -- may be shown, not compared
  local shown = ns.emoji(msg)
  if shown ~= msg then return false, shown, ... end
  return false
end

-- Registered at PLAYER_LOGIN through pcall, failures kept: registering at file load through a silent try() never
-- took effect on this client (2.9.0).
ns.emojiFilterErrors = {}
local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function(self)
  self:UnregisterEvent("PLAYER_LOGIN")
  local add = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
  if type(add) ~= "function" then ns.emojiFilterErrors[#ns.emojiFilterErrors + 1] = "no AddMessageEventFilter"; return end
  for _, event in ipairs(EVENTS) do
    local ok, err = pcall(add, event, filter)
    if not ok then ns.emojiFilterErrors[#ns.emojiFilterErrors + 1] = event .. ": " .. tostring(err) end
  end
end)
