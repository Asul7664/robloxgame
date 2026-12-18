-- Pure server rules. Daily missions are automatic and independent of NPC contracts.
local Pass = {}
local rewards = {
    Free = {50, 75, 100, 125, 150, 175, 200, 225, 250, 350},
    Premium = {100, 150, 200, 250, 300, 350, 400, 450, 500, 700},
}
local daily = {Free = 40, Premium = 80}
local step = 100
local maxXP = #rewards.Free * step
local function integer(n, limit)
    if type(n) ~= "number" or n ~= n then return 0 end
    return math.clamp(math.floor(n), 0, limit)
end
local function period(now)
    local day = math.floor(now / 86400)
    local date = os.date("!*t", math.floor(now))
    local months = {31,28,31,30,31,30,31,31,30,31,30,31}
    local year = date.year
    if year%4 == 0 and (year%100 ~= 0 or year%400 == 0) then months[2] = 29 end
    return string.format("%04d-%02d", year, date.month), day, (day + months[date.month] - date.day + 1)*86400
end
function Pass.Clean(raw, config, now)
    local key, day = period(now)
    if type(raw) ~= "table" or raw.Key ~= key then raw = {} end
    local xp = integer(raw.XP, maxXP)
    local tier = math.floor(xp/step)
    local today = raw.Day == day and raw or {}
    local state = {
        Key=key, Day=day, XP=xp, Free=integer(raw.Free,tier), Premium=integer(raw.Premium,tier),
        DailyFree=today.DailyFree == true, DailyPremium=today.DailyPremium == true,
        Catches=integer(today.Catches,5), Rare=today.Rare == true, Species={},
    }
    if type(today.Species) == "table" then
        for _, fish in ipairs(config.Fish) do
            if today.Species[fish.Id] == true then state.Species[fish.Id] = true end
        end
    end
    return state
end
local function ensure(data, config, now)
    if not data.Season or data.Season.Day ~= math.floor(now/86400) then
        data.Season = Pass.Clean(data.Season,config,now)
    end
    return data.Season
end
local function missions(s)
    local different = 0
    for _ in pairs(s.Species) do different += 1 end
    local target = 3 + s.Day%3
    return {
        {Title="Land "..target.." catches", Progress=math.min(target,s.Catches), Goal=target, XP=30},
        {Title="Catch 2 different species", Progress=math.min(2,different), Goal=2, XP=30},
        {Title="Catch an uncommon or better", Progress=s.Rare and 1 or 0, Goal=1, XP=20},
    }
end
-- Called exactly once when the server reserves a won catch, alongside Quests.RecordCatch.
function Pass.Record(data, config, record, now)
    local fish = config.ById[record.Species]
    if not fish then return end
    local s = ensure(data,config,now)
    local before = missions(s)
    s.Catches = math.min(5,s.Catches+1)
    s.Species[fish.Id] = true
    s.Rare = s.Rare or fish.Rarity >= 2
    local earned = 5
    for i, task in ipairs(missions(s)) do
        if task.Progress == task.Goal and before[i].Progress < task.Goal then earned += task.XP end
    end
    s.XP = math.min(maxXP, s.XP + earned)
end

-- Completing a catalog once qualifies permanently, even across new species and seasons.
function Pass.Collection(data,config)
    local count, total = 0, #config.Fish
    for _, fish in ipairs(config.Fish) do
        if data.Bestiary[fish.Id] == true then count += 1 end
    end
    if total > 0 and count == total then data.SahurQualified = true end
    return count, total, data.SahurQualified == true
end
local function claimAmount(s,track)
    local amount = s["Daily"..track] and 0 or daily[track]
    local xp = track == "Free" and not s.DailyFree and 20 or 0
    local tier = math.floor(math.min(maxXP,s.XP+xp)/step)
    for i = s[track]+1, tier do amount += rewards[track][i] end
    return amount, tier, xp
end
function Pass.Claim(data, config, now, track, expectedDay, premium)
    local s = ensure(data,config,now)
    if expectedDay ~= s.Day or not rewards[track] or (track == "Premium" and not premium) then return 0 end
    local amount, tier, xp = claimAmount(s,track)
    if amount == 0 then return 0 end
    -- TesterAccess pins its disposable wallet to the cap. Still exercise XP and cursors.
    if not data.TestMode and data.Coins + amount > 1000000000 then return 0, "Full" end
    -- No yields between checking the cursor and crediting the profile.
    s[track] = tier
    s["Daily"..track] = true
    s.XP = math.min(maxXP, s.XP+xp)
    if not data.TestMode then data.Coins += amount end
    return amount
end
function Pass.Snapshot(data, config, now)
    local s = ensure(data,config,now)
    local _, _, ends = period(now)
    local caught,total,qualified = Pass.Collection(data,config)
    local result = {Key=s.Key, Day=s.Day, ResetAt=(s.Day+1)*86400, EndsAt=ends,
        XP=s.XP, Step=step, Tier=math.floor(s.XP/step), Tasks=missions(s),
        Caught=caught, Total=total, Qualified=qualified}
    for track, tiers in pairs(rewards) do
        result[track] = {Tiers=table.clone(tiers), Claimed=s[track], Daily=daily[track],
            CheckedIn=s["Daily"..track], Available=claimAmount(s,track)}
    end
    return result
end
return Pass
