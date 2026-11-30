-- Mute thunder: the crack every world buff cast plays (town criers recast them in the
-- capitals; Forever's lightning strikes from the sky use the same files) and the lightning
-- storm weather's periodic cracks; the storm's rain loop stays. File IDs from the client's
-- SoundKitEntry (world buff visual kit 3612, SoundKit 342634), named by the community
-- listfile: sound/spells/storm/10.0_magic_storm_impact_electrifiedthunderhardattacklarge_01-10
-- and sound/ambience/weather/fx_weather_80_lightningstorm_periodic_01-06.
local _, ns = ...

local FILES = {
    4543538, 4543541, 4543546, 4543551, 4543555, 4543559, 4543563, 4543566, 4543570, 4543576,
    2182425, 2182424, 2182423, 2182422, 2182420,
}

local function Set(mute)
    for _, id in ipairs(FILES) do
        if mute then MuteSoundFile(id) else UnmuteSoundFile(id) end
    end
end

-- MuteSoundFile doesn't outlast the session: muted again at every login
ns.On("PLAYER_LOGIN", function()
    if ns.Active("muteThunder") then Set(true) end
end)

function ns.Apply.muteThunder()
    Set(ns.Active("muteThunder"))
end
