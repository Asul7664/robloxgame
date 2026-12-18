-- Server-resolved settings, migrated from the v6 place. No hidden success roll.
local Balance = {}
function Balance.Resolve(config, fish, rod)
    local tuning = {}
    for k, v in pairs(config.Reeling) do tuning[k] = v end
    local width = rod.Width
    local family = (config.SpeciesFights or {})[fish.Id]
    local quality = rod.Quality or 1
    local overrides = family and (family[quality] or family.Default)
    if overrides then
        for k, v in pairs(overrides) do
            if k == "Width" then width = v else tuning[k] = v end
        end
    end
    return {Width=width, Resilience=rod.Resilience, Difficulty=fish.Difficulty,
        Pattern=fish.Pattern, Behavior=fish.Behavior, Tuning=tuning, Quality=quality}
end
return Balance
