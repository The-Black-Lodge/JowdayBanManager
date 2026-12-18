---@meta _
---@diagnostic disable

local function addBoon(godKey, boonKey, color)
    local boon = { Key = boonKey, Color = color, Name = game.GetDisplayName({ Text = boonKey }) }
    local trait = game.TraitData[boonKey]
    if trait ~= nil then
        if trait.IsDuoBoon then
            boon.Duo = true
        elseif trait.IsElementalTrait then
            boon.Elemental = true
        elseif trait.RarityLevels ~= nil and trait.RarityLevels.Legendary ~= nil then
            boon.Legendary = true
        end
    end

    BoonData[boonKey] = boon
    table.insert(BoonData[godKey], boon)
    return boon
end

local function addGod(godKey, nameTextId, boonLists)
    local color = getColor(godKey)
    GodData[godKey] = { Color = color }
    BoonData[godKey] = {}
    local boons = {}
    for _, list in ipairs(boonLists) do
        for _, boonKey in pairs(list) do
            table.insert(boons, addBoon(godKey, boonKey, color))
        end
    end
    local lootData = game.LootData[godKey]
    local bannable = lootData ~= nil and lootData.GodLoot == true and not lootData.DebugOnly
    Gods[godKey] = { Name = game.GetDisplayName({ Text = nameTextId }), NameTextId = nameTextId, Boons = boons, Bannable = bannable }
end

function refreshDisplayNamesIfLanguageChanged()
    local language = game.GetLanguage({})
    if language == NamesLanguage then return end
    NamesLanguage = language
    for _, god in pairs(Gods) do
        god.Name = game.GetDisplayName({ Text = god.NameTextId })
        for _, boon in ipairs(god.Boons) do
            boon.Name = game.GetDisplayName({ Text = boon.Key })
        end
    end
end

function populateBoons()
    -- main gods + hermes
    for upgradeName, upgradeData in pairs(game.LootData) do
        if
            (upgradeData.GodLoot == true and
                upgradeData.PriorityUpgrades ~= nil and
                upgradeData.Traits ~= nil) or
            upgradeName == 'HermesUpgrade'
        then
            addGod(upgradeName, upgradeName, { upgradeData.PriorityUpgrades, upgradeData.Traits })
        end
    end

    addGod('ArtemisUpgrade', 'ArtemisUpgrade', { game.UnitSetData.NPC_Artemis.NPC_Artemis_Field_01.Traits })
    addGod('HadesUpgrade', 'NPC_Hades_01', { game.UnitSetData.NPC_Hades.NPC_Hades_Field_01.Traits })
    addGod('AthenaUpgrade', 'NPC_Athena_01', { game.UnitSetData.NPC_Athena.NPC_Athena_01.Traits })
    addGod('DionysusUpgrade', 'NPC_Dionysus_01', { game.UnitSetData.NPC_Dionysus.NPC_Dionysus_01.Traits })

    NamesLanguage = game.GetLanguage({})
end

-- A boon can be in the ban list and also banned by the Vow of Forsaking. The run keeps the keys that the vow
-- banned while this mod was on, so that removing the boon from the list does not also remove the vow ban.
local function runVowBans()
    return game.CurrentRun.BanManagerVowBans
end

function recordVowBan(key)
    game.CurrentRun.BanManagerVowBans = game.CurrentRun.BanManagerVowBans or {}
    game.CurrentRun.BanManagerVowBans[key] = true
end

-- A ban in the current run that does not come from the ban list: from the Vow of Forsaking (also while this mod
-- was off) or from an earlier ban list. The game does not record why a boon is banned.
function isRunBan(key)
    if game.CurrentHubRoom ~= nil or game.CurrentRun == nil then return false end
    if game.CurrentRun.BannedTraits[key] ~= true then return false end
    local vows = runVowBans()
    return not CurrentBans[key] or (vows ~= nil and vows[key] == true)
end

local function removeListBanFromRun(key)
    local vows = runVowBans()
    if vows == nil or not vows[key] then
        game.CurrentRun.BannedTraits[key] = nil
    end
end

function setBan(key, banned)
    if banned then
        if isRunBan(key) then recordVowBan(key) end
        CurrentBans[key] = true
        game.CurrentRun.BannedTraits[key] = true
    else
        CurrentBans[key] = nil
        removeListBanFromRun(key)
    end
    writeProfilesFile()
end

local function setRunGodBan(godKey, banned)
    if game.CurrentRun == nil then return end
    if banned then
        game.CurrentRun.BanManagerBannedGods = game.CurrentRun.BanManagerBannedGods or {}
        game.CurrentRun.BanManagerBannedGods[godKey] = true
    elseif game.CurrentRun.BanManagerBannedGods ~= nil then
        game.CurrentRun.BanManagerBannedGods[godKey] = nil
    end
end

local function setRunGodBans(bannedGods)
    if game.CurrentRun == nil then return end
    game.CurrentRun.BanManagerBannedGods = {}
    for godKey in pairs(bannedGods) do
        game.CurrentRun.BanManagerBannedGods[godKey] = true
    end
end

function allGodsBanned()
    local anyBannable = false
    for godKey, god in pairs(Gods) do
        if god.Bannable then
            if not BannedGods[godKey] then return false end
            anyBannable = true
        end
    end
    return anyBannable
end

function setGodBan(godKey, banned)
    BannedGods[godKey] = banned or nil
    setRunGodBan(godKey, banned)
    writeProfilesFile()
end

-- thank you zerp :hoy:
function removeBannedGods(lootNames, allowEmpty)
    local run = game.CurrentRun
    local banned = run ~= nil and run.BanManagerBannedGods or nil
    if banned == nil or next(banned) == nil or lootNames == nil then return lootNames end

    local metThisRun = {}
    for _, lootName in pairs(game.GetInteractedGodsThisRun()) do
        metThisRun[lootName] = true
    end

    local output = {}
    for _, lootName in pairs(lootNames) do
        if not banned[lootName] or metThisRun[lootName] then
            table.insert(output, lootName)
        end
    end
    if next(output) == nil and not allowEmpty then return lootNames end
    return output
end

function resetBan(godKey)
    for _, boon in ipairs(Gods[godKey].Boons) do
        if CurrentBans[boon.Key] then
            CurrentBans[boon.Key] = nil
            removeListBanFromRun(boon.Key)
        end
    end
    BannedGods[godKey] = nil
    setRunGodBan(godKey, false)
    writeProfilesFile()
end

local function removeListBansFromRun()
    for key in pairs(CurrentBans) do
        removeListBanFromRun(key)
    end
end

function resetAllBans()
    removeListBansFromRun()
    CurrentBans = {}
    BannedGods = {}
    setRunGodBans(BannedGods)
    writeProfilesFile()
end

function removeRunBan(key)
    local vows = runVowBans()
    if vows ~= nil then vows[key] = nil end
    if not CurrentBans[key] then
        game.CurrentRun.BannedTraits[key] = nil
    end
end

function hasRunBans()
    if game.CurrentRun == nil then return false end
    for key in pairs(game.CurrentRun.BannedTraits) do
        if isRunBan(key) then return true end
    end
    return false
end

function removeAllRunBans()
    for key in pairs(game.CurrentRun.BannedTraits) do
        if isRunBan(key) then
            removeRunBan(key)
        end
    end
end

function applyBansToNewRun()
    if config.LoadOnRunStart == false then return end
    for key in pairs(CurrentBans) do
        game.CurrentRun.BannedTraits[key] = true
    end
    setRunGodBans(BannedGods)
end

function isKnownBoon(key)
    local boon = BoonData[key]
    return boon ~= nil and boon.Key == key
end

function getBanSet(profile)
    local banned = {}
    for _, key in ipairs(profile.Banned) do
        banned[key] = true
    end
    return banned
end

function getGodBanSet(profile)
    local banned = {}
    for _, godKey in ipairs(profile.BannedGods or {}) do
        banned[godKey] = true
    end
    return banned
end

function saveLoadout(name, description)
    name = tostring(name)
    Save[name] = { Description = description or "", Banned = sortedKeys(CurrentBans), BannedGods = sortedKeys(BannedGods) }
    LoadedProfile = name
    writeProfilesFile()

    SaveName = "Name"
    SaveDesc = "My bans"
end

function updateLoadedProfile()
    Save[LoadedProfile].Banned = sortedKeys(CurrentBans)
    Save[LoadedProfile].BannedGods = sortedKeys(BannedGods)
    writeProfilesFile()
end

function unloadProfile()
    LoadedProfile = nil
    writeProfilesFile()
end

function saveDefaultProfile()
    local name = "default"
    local number = 0
    while Save[name] ~= nil do
        number = number + 1
        name = "default" .. number
    end
    Save[name] = { Description = "", Banned = sortedKeys(CurrentBans), BannedGods = sortedKeys(BannedGods) }
    LoadedProfile = name
    writeProfilesFile()
end

function loadLoadout(name)
    removeListBansFromRun()
    CurrentBans = getBanSet(Save[name])
    for key in pairs(CurrentBans) do
        game.CurrentRun.BannedTraits[key] = true
    end
    BannedGods = getGodBanSet(Save[name])
    setRunGodBans(BannedGods)
    LoadedProfile = name
    writeProfilesFile()

    SaveName = name
    SaveDesc = Save[name].Description
end

function deleteLoadout(name)
    Save[name] = nil
    if LoadedProfile == name then LoadedProfile = nil end
    writeProfilesFile()
end

function loadedProfileChanged()
    local profile = Save[LoadedProfile]
    local banned = getBanSet(profile)
    for key in pairs(CurrentBans) do
        if not banned[key] then return true end
    end
    for key in pairs(banned) do
        if not CurrentBans[key] then return true end
    end
    local bannedGods = getGodBanSet(profile)
    for godKey in pairs(BannedGods) do
        if not bannedGods[godKey] then return true end
    end
    for godKey in pairs(bannedGods) do
        if not BannedGods[godKey] then return true end
    end
    return false
end

function getBanCounts(name)
    local banned = getBanSet(Save[name])
    local banCount = 0
    local allowCount = 0
    for key, boon in pairs(BoonData) do
        if boon.Key == key then
            if banned[key] then
                banCount = banCount + 1
            else
                allowCount = allowCount + 1
            end
        end
    end
    return banCount, allowCount
end

-- this is just so it'll match with the colors i picked for dps meter
local godColors = {
    AphroditeUpgrade = 'AphroditeDamage',
    ApolloUpgrade = 'ApolloDamageLight',
    AresUpgrade = 'AresDamageLight',
    AthenaUpgrade = 'AthenaDamageLight',
    DemeterUpgrade = 'DemeterDamage',
    DionysusUpgrade = 'DionysusDamage',
    HeraUpgrade = 'HeraDamage',
    HestiaUpgrade = 'HestiaDamageLight',
    HephaestusUpgrade = 'HephaestusDamage',
    PoseidonUpgrade = 'PoseidonDamage',
    ZeusUpgrade = 'ZeusDamageLight',
    HermesUpgrade = 'HermesVoice',
    ArtemisUpgrade = 'ArtemisDamage',
    HadesUpgrade = 'HadesVoice',
}

function getColor(godKey)
    local inGameColor = game.Color[godColors[godKey]] or game.Color.Black
    return {
        inGameColor[1] / 255,
        inGameColor[2] / 255,
        inGameColor[3] / 255,
        inGameColor[4] / 255,
    }
end
