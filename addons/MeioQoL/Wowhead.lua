-- Wowhead links: Ctrl+Alt-click anything with a tooltip (item, spell, aura, NPC, object,
-- quest, achievement, currency, mount, toy) or a chat link for its Wowhead Forever page in a
-- box to copy. Addons can't open a browser and CopyToClipboard is Blizzard-only.
-- The tooltip is read on mouse down (a click can change it) and the box shown after mouse
-- up, once the clicked frame has acted: Meionomics and MeioBiSExtras show their own box on
-- some modified clicks, and Ctrl alone opens the dressing room for gear.
local _, ns = ...

local BASE = "https://www.wowhead.com/forever/"
local T = Enum and Enum.TooltipDataType or {}
local OTHER_POPUPS = { "MEIONOMICS_URL", "MEIOBISEXTRAS_WOWHEAD" }
local UNIT_KINDS = { Creature = true, Vehicle = true, Pet = true }

local function Pressed()
    return IsControlKeyDown() and IsAltKeyDown() and not IsShiftKeyDown()
end

local function Readable(v)
    return v ~= nil and not (issecretvalue and issecretvalue(v))
end

-- the 6th GUID field is the NPC or object entry: Creature-0-1-2-3-<entry>-<spawn>
local function Entry(guid, kinds)
    if not Readable(guid) then return end
    local kind, entry = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
    if kind and kinds[kind] then return tonumber(entry) end
end

local function MountSpell(mountID)
    if not (C_MountJournal and C_MountJournal.GetMountInfoByID) then return end
    return select(2, C_MountJournal.GetMountInfoByID(mountID))
end

-- tooltip data -> Wowhead page type and id
local function FromData(d)
    if not (d and Readable(d.type)) then return end
    local t, id = d.type, Readable(d.id) and d.id or nil
    if t == T.Item or t == T.Toy then return "item", id end
    if t == T.Spell or t == T.UnitAura or t == T.PetAction then return "spell", id end
    if t == T.Quest then return "quest", id end
    if t == T.Achievement then return "achievement", id end
    if t == T.Currency then return "currency", id end
    if t == T.Mount then return "spell", id and MountSpell(id) end
    if t == T.Unit then return "npc", Entry(d.guid, UNIT_KINDS) end
    if t == T.Object then return "object", Entry(d.guid, { GameObject = true }) end
end

local function FromLink(link)
    if not Readable(link) then return end
    local kind, id = link:match("^(%a+):(%d+)")
    if kind == "item" or kind == "spell" or kind == "quest" or kind == "achievement"
        or kind == "currency" then
        return kind, tonumber(id)
    end
    if kind == "enchant" then return "spell", tonumber(id) end
end

local function FromTooltip(tip)
    if not (tip and tip:IsShown() and tip.GetTooltipData) then return end
    local kind, id = FromData(tip:GetTooltipData())
    if not (kind and id) then return end
    local name = _G[tip:GetName() .. "TextLeft1"]
    name = name and name:GetText()
    return kind, id, Readable(name) and name or nil
end

local function MouseFocus()
    if GetMouseFoci then return GetMouseFoci()[1] end
    return GetMouseFocus and GetMouseFocus()
end

-- frames with no tooltip data but an id on them (quest log rows, some addon buttons)
local function FromFrame(f)
    for _ = 1, 3 do
        if not f then return end
        local quest = rawget(f, "questID")
        if not quest and rawget(f, "questLogIndex") and C_QuestLog and C_QuestLog.GetInfo then
            local info = C_QuestLog.GetInfo(f.questLogIndex)
            quest = info and not info.isHeader and info.questID
        end
        if Readable(quest) and quest ~= 0 then return "quest", quest end
        local spell, item = rawget(f, "spellID"), rawget(f, "itemID")
        if Readable(spell) and type(spell) == "number" then return "spell", spell end
        if Readable(item) and type(item) == "number" then return "item", item end
        f = f.GetParent and f:GetParent()
    end
end

local function Target()
    if ItemRefTooltip and ItemRefTooltip:IsShown() and ItemRefTooltip:IsMouseOver() then
        local kind, id, name = FromTooltip(ItemRefTooltip)
        if kind then return kind, id, name end
    end
    local kind, id, name = FromTooltip(GameTooltip)
    if kind then return kind, id, name end
    return FromFrame(MouseFocus())
end

local function CopiedHook(box)
    if box.meioQoLHooked then return end
    box.meioQoLHooked = true
    box:HookScript("OnKeyDown", function(b, key)
        -- the whole link is what gets copied, whatever was selected
        if b.meioQoLURL and (key == "LCTRL" or key == "RCTRL" or IsControlKeyDown()) then
            b:HighlightText()
        end
        if not (b.meioQoLURL and key == "C" and IsControlKeyDown()) then return end
        ns.Say("copied to clipboard: " .. b.meioQoLURL)
        b.meioQoLURL = nil
        C_Timer.After(0, function() b:GetParent():Hide() end)
    end)
    box:HookScript("OnHide", function(b) b.meioQoLURL = nil end)
end

if StaticPopupDialogs then
    StaticPopupDialogs.MEIOQOL_WOWHEAD = {
        text = "Wowhead: %s\nCtrl+C to copy, Esc to close",
        button1 = CLOSE,
        hasEditBox = true,
        editBoxWidth = 320,
        OnShow = function(self, url)
            local box = self.editBox or (self.GetEditBox and self:GetEditBox())
            box:SetText(url)
            box:HighlightText()
            box:SetFocus()
            CopiedHook(box)
            box.meioQoLURL = url
        end,
        EditBoxOnTextChanged = function(box, url)
            if box:GetText() ~= url then box:SetText(url) box:HighlightText() end
        end,
        EditBoxOnEscapePressed = function(box) box:GetParent():Hide() end,
        EditBoxOnEnterPressed = function(box) box:GetParent():Hide() end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }
end

local function OtherPopup()
    for _, which in ipairs(OTHER_POPUPS) do
        if StaticPopup_Visible(which) then return true end
    end
end

local shownAt = 0
function ns.ShowWowhead(kind, id, name)
    if GetTime() - shownAt < 0.3 or OtherPopup() then return end
    shownAt = GetTime()
    name = name or (kind == "item" and C_Item.GetItemNameByID(id))
        or (kind == "spell" and C_Spell.GetSpellName(id)) or (kind .. " " .. id)
    StaticPopup_Show("MEIOQOL_WOWHEAD", name, nil, BASE .. kind .. "=" .. id)
end

local pending, dressUpBefore

-- the dressing room this click opened; closing a panel is blocked in combat
local function CloseDressUp()
    if DressUpFrame and DressUpFrame:IsShown() and not dressUpBefore
        and not InCombatLockdown() then
        HideUIPanel(DressUpFrame)
    end
end

ns.On("GLOBAL_MOUSE_DOWN", function()
    pending = nil
    if not (ns.db and ns.db.wowhead and Pressed()) then return end
    dressUpBefore = DressUpFrame and DressUpFrame:IsShown()
    local ok, kind, id, name = pcall(Target)
    if ok and kind and id then pending = { kind, id, name } end
end)

ns.On("GLOBAL_MOUSE_UP", function()
    local p = pending
    pending = nil
    if not p then return end
    C_Timer.After(0, function()
        CloseDressUp()
        ns.ShowWowhead(p[1], p[2], p[3])
    end)
end)

-- chat links show no tooltip under the mouse
if SetItemRef then
    hooksecurefunc("SetItemRef", function(link, text)
        if not (ns.db and ns.db.wowhead and Pressed()) then return end
        local kind, id = FromLink(link)
        if not kind then return end
        pending = nil
        local name = Readable(text) and text:match("|h%[(.-)%]|h")
        C_Timer.After(0, function()
            CloseDressUp()
            ns.ShowWowhead(kind, id, name)
        end)
    end)
end
