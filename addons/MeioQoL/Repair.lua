-- Repair at vendors: guild funds first when the rank may and the guild can pay the whole bill,
-- then (Auto repair on) your own gold. FlareUI gets first chance at the own-gold part.
-- The hook sees manual repairs and other addons even while the server still shows a bill.
local _, ns = ...

local OPENING = 2 -- seconds a late bill is waited for: later sales are not ours to spend
local visit, repairRequested

hooksecurefunc("RepairAllItems", function() repairRequested = true end)

-- what this character may take from the guild bank for repairs
local function GuildFunds()
    local allowed, bank = GetGuildBankWithdrawMoney(), GetGuildBankMoney()
    if allowed == -1 then return bank or 0 end -- guild leader
    return math.min(allowed or 0, bank or 0)
end

-- FlareUI's repair runs on the same MERCHANT_SHOW and still reads the old cost (durability
-- comes back from the server later), so it would pay nothing yet print a second repair. Its
-- autoRepair is held off for this one event and put back on the next frame.
local function HoldFlareRepair()
    local t = ns.FlareTweaks()
    if not (t and t.autoRepair) then return end
    t.autoRepair = false
    C_Timer.After(0, function() t.autoRepair = true end)
end

local function GuildPays(cost, wanted)
    if not wanted or not (CanGuildBankRepair and CanGuildBankRepair()) then
        return false
    end
    if GuildFunds() < cost then return false end
    RepairAllItems(true)
    ns.guildPaidRepair = true
    HoldFlareRepair()
    ns.Say("repaired from guild funds for " .. ns.Money(cost))
    return true
end

-- your gold, less a restock this visit the server may not have taken yet
local function Gold()
    local money, r = GetMoney(), ns.restocked
    return r and money == r.money and money - r.spent or money
end

-- Return true when the visit is settled, even if the player chose to skip repair.
local function TryRepair(deferred)
    if repairRequested then return true end
    if IsShiftKeyDown() then
        visit.skipped = true
        return true
    end
    if not CanMerchantRepair() then return end
    local cost, canRepair = GetRepairAllCost()
    if not (canRepair and cost and cost > 0) then return end
    if GuildPays(cost, ns.db.guildRepair) or not ns.db.repair then return true end
    local flare = ns.FlareOwns("repair")
    if flare and not deferred then return end
    -- standing in for FlareUI: its own guild funds choice holds
    if flare and GuildPays(cost, ns.FlareTweaks().repairGuild) then return true end
    -- restocking left you the reserve before this bill was known: don't break it now
    if ns.restocked and Gold() - cost < ns.db.reserve * 10000 then
        if deferred and GetTime() >= visit.opened + 1.4 then
            ns.Say("not repaired (" .. ns.Money(cost) .. "): after restocking that would go "
                .. "below your " .. ns.Money(ns.db.reserve * 10000) .. " reserve")
            return true
        end
        return
    end
    if GetMoney() < cost then
        -- FlareUI may still be selling junk. Let the delayed checks see the proceeds.
        if flare then return end
        ns.Say("not enough gold to repair (" .. ns.Money(cost) .. ")")
        return true
    end
    RepairAllItems()
    ns.Say("repaired for " .. ns.Money(cost))
    return true
end

-- Wait for FlareUI's opening handler before using personal gold. The bill can
-- arrive later still, either on MERCHANT_UPDATE or without another event.
local function CheckBill()
    if visit and not visit.done and GetTime() <= visit.opened + OPENING then
        visit.done = TryRepair(visit.deferred)
    end
end

local function Repair(merchantShow)
    local first = not visit
    visit = visit or { opened = GetTime() }
    local current = visit
    CheckBill()
    if current.done then return end

    local function Recheck()
        if visit ~= current or current.done then return end
        current.deferred = true
        CheckBill()
    end
    -- FlareUI runs synchronously on MERCHANT_SHOW. If it made no request,
    -- a quick visit can still repair before the longer checks for a late bill.
    if merchantShow and not current.deferred and not current.queued then
        current.queued = true
        C_Timer.After(0, Recheck)
    end
    if first then
        C_Timer.After(0.5, Recheck)
        C_Timer.After(1.5, Recheck)
    end
end

local function Close()
    visit, repairRequested, ns.guildPaidRepair, ns.restocked = nil, nil, nil, nil
end

-- Read the current bill. A hook only proves someone asked for a repair.
local function BillStatus()
    if not visit then return "no vendor open" end
    if not CanMerchantRepair() then return "this vendor cannot repair" end
    if visit.skipped then return "skipped this visit because Shift was held" end
    local cost, canRepair = GetRepairAllCost()
    if not cost then return "waiting for the repair bill" end
    if cost == 0 then return "no repair bill" end
    local bill = ns.Money(cost)
    if repairRequested then return "repair requested, " .. bill .. " still due" end
    if not canRepair then return "Repair All unavailable for " .. bill end
    if not ns.db.repair then return bill .. " due, personal repairs off" end
    if GetMoney() < cost then return "not enough gold for " .. bill end
    return bill .. " due, no repair requested"
end

function ns.RepairStatus()
    ns.Say(BillStatus() .. ". Auto repair " .. (ns.db.repair and ns.ON or ns.OFF)
        .. ", guild repair " .. (ns.db.guildRepair and ns.ON or ns.OFF)
        .. ", FlareUI repair " .. (ns.FlareOwns("repair") and ns.ON or ns.OFF))
end

ns.On("MERCHANT_SHOW", function() Repair(true) end)
ns.On("UPDATE_INVENTORY_DURABILITY", CheckBill)
ns.On("MERCHANT_UPDATE", CheckBill)
ns.On("MERCHANT_CLOSED", Close)
ns.On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(kind)
    if Enum.PlayerInteractionType and kind == Enum.PlayerInteractionType.Merchant then
        Repair()
    end
end)
ns.On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(kind)
    if Enum.PlayerInteractionType and kind == Enum.PlayerInteractionType.Merchant then
        Close()
    end
end)
