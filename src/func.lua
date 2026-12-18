---@meta _
---@diagnostic disable

function reconcileSavedData(savedActiveBoons)
    local reconciledData = {}
    local changes = {
        missingBoons = {},
        newBoons = {},
        missingGods = {},
        newGods = {}
    }
    
    -- Process each god in the current ActiveBoons structure
    for currentGodName, currentBoons in pairs(ActiveBoons) do
        reconciledData[currentGodName] = {}
        
        -- Check if this god exists in saved data
        local savedBoons = savedActiveBoons[currentGodName]
        if not savedBoons then
            -- New god not in saved data - default all boons to active (not banned)
            table.insert(changes.newGods, currentGodName)
            for boonKey, _ in pairs(currentBoons) do
                reconciledData[currentGodName][boonKey] = true
            end
        else
            -- God exists in saved data - reconcile boons
            for boonKey, _ in pairs(currentBoons) do
                if savedBoons[boonKey] ~= nil then
                    -- Boon exists in both - use saved value
                    reconciledData[currentGodName][boonKey] = savedBoons[boonKey]
                else
                    -- New boon not in saved data - default to active (not banned)
                    reconciledData[currentGodName][boonKey] = true
                    table.insert(changes.newBoons, boonKey)
                end
            end
            
            -- Check for boons that exist in saved data but not in current data
            for savedBoonKey, _ in pairs(savedBoons) do
                if currentBoons[savedBoonKey] == nil then
                    -- Boon no longer exists - log it but don't include in reconciled data
                    table.insert(changes.missingBoons, savedBoonKey)
                end
            end
        end
    end
    
    -- Check for gods that exist in saved data but not in current data
    for savedGodName, _ in pairs(savedActiveBoons) do
        if ActiveBoons[savedGodName] == nil then
            table.insert(changes.missingGods, savedGodName)
        end
    end
    
    return reconciledData, changes
end

function logReconciliationChanges(changes, profileName)
    if #changes.missingBoons > 0 or #changes.newBoons > 0 or #changes.missingGods > 0 or #changes.newGods > 0 then
        print("BanManager: Reconciled profile '" .. profileName .. "'")
        
        if #changes.missingBoons > 0 then
            print("  - Removed " .. #changes.missingBoons .. " boons that no longer exist:")
            for _, boon in ipairs(changes.missingBoons) do
                print("    * " .. boon)
            end
        end
        
        if #changes.newBoons > 0 then
            print("  - Added " .. #changes.newBoons .. " new boons (defaulted to active):")
            for _, boon in ipairs(changes.newBoons) do
                print("    * " .. boon)
            end
        end
        
        if #changes.missingGods > 0 then
            print("  - Removed " .. #changes.missingGods .. " gods that no longer exist:")
            for _, god in ipairs(changes.missingGods) do
                print("    * " .. god)
            end
        end
        
        if #changes.newGods > 0 then
            print("  - Added " .. #changes.newGods .. " new gods (defaulted to active):")
            for _, god in ipairs(changes.newGods) do
                print("    * " .. god)
            end
        end
    end
end

function validateAllSavedProfiles()
    if Save == nil then return end
    
    local totalChanges = 0
    local profilesWithChanges = {}
    
    for profileName, profileData in pairs(Save) do
        migrateProfileGodKeys(profileData)
        if profileData.ActiveBoons then
            local _, changes = reconcileSavedData(profileData.ActiveBoons)
            local hasChanges = #changes.missingBoons > 0 or #changes.newBoons > 0 or #changes.missingGods > 0 or #changes.newGods > 0
            
            if hasChanges then
                totalChanges = totalChanges + 1
                table.insert(profilesWithChanges, profileName)
            end
        end
    end
    
    if totalChanges > 0 then
        print("BanManager: Found " .. totalChanges .. " saved profile(s) that need reconciliation:")
        for _, profileName in ipairs(profilesWithChanges) do
            print("  - " .. profileName)
        end
        print("BanManager: Profiles will be automatically reconciled when loaded.")
    end
end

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

    ActiveBoons[godKey][boonKey] = true
    BoonData[boonKey] = boon
    table.insert(BoonData[godKey], boon)
    BoonGods[boonKey] = BoonGods[boonKey] or {}
    table.insert(BoonGods[boonKey], godKey)
    return boon
end

local function addGod(godKey, nameTextId, boonLists)
    local color = getColor(godKey)
    GodData[godKey] = { Color = color }
    BoonData[godKey] = {}
    ActiveBoons[godKey] = {}
    local boons = {}
    for _, list in ipairs(boonLists) do
        for _, boonKey in pairs(list) do
            table.insert(boons, addBoon(godKey, boonKey, color))
        end
    end
    Gods[godKey] = { Name = game.GetDisplayName({ Text = nameTextId }), NameTextId = nameTextId, Boons = boons }
end

-- Display names are read once in populateBoons. When the player changes the game language,
-- read them again so the menu shows the new language.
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

function migrateProfileGodKeys(profile)
    if profile == nil or profile.ActiveBoons == nil or next(Gods) == nil then return end

    local saved = profile.ActiveBoons
    local migrated = {}
    local moved = false
    local function merge(godKey, boonKey, active)
        migrated[godKey] = migrated[godKey] or {}
        if migrated[godKey][boonKey] == nil or active == false then
            migrated[godKey][boonKey] = active
        end
    end

    for godKey, boons in pairs(saved) do
        if Gods[godKey] ~= nil then
            for boonKey, active in pairs(boons) do
                merge(godKey, boonKey, active)
            end
        else
            for boonKey, active in pairs(boons) do
                local owners = BoonGods[boonKey]
                if owners ~= nil then
                    moved = true
                    for _, owner in ipairs(owners) do
                        merge(owner, boonKey, active)
                    end
                else
                    merge(godKey, boonKey, active)
                end
            end
        end
    end

    if moved then
        profile.ActiveBoons = migrated
    end
end

function processBans()
    for godName, boons in pairs(ActiveBoons) do
        for boon, active in pairs(boons) do
            if game.CurrentRun.BannedTraits[boon] then
                ActiveBoons[godName][boon] = false
            end
        end
    end
end

function resetBan(godName)
    for key, _ in pairs(ActiveBoons[godName]) do
        game.CurrentRun.BannedTraits[key] = nil
        ActiveBoons[godName][key] = true
    end
end

function resetAllBans()
    game.CurrentRun.BannedTraits = {}
    for godName, vals in pairs(ActiveBoons) do
        for key, _ in pairs(vals) do
            ActiveBoons[godName][key] = true
        end
    end
end

function saveLoadout(name, description)
    local save = {
        Description = description or "",
        ActiveBoons = game.DeepCopyTable(ActiveBoons)
    }

    Save[tostring(name)] = save
    game.SaveCheckpoint({ DevSaveName = game.CreateDevSaveName(game.CurrentRun) })

    SaveName = "Name"
    SaveDesc = "My bans"
end

function loadLoadout(name)
    migrateProfileGodKeys(Save[name])

    -- Reconcile saved data with current boon structure
    local reconciledData, changes = reconcileSavedData(Save[name].ActiveBoons)
    
    -- Log any changes that were made during reconciliation
    logReconciliationChanges(changes, name)
    
    -- Use reconciled data instead of raw saved data
    ActiveBoons = reconciledData
    
    -- Apply bans to the game
    game.CurrentRun.BannedTraits = {}
    for godName, vals in pairs(ActiveBoons) do
        for key, active in pairs(vals) do
            if active == false then
                game.CurrentRun.BannedTraits[key] = true
            end
        end
    end

    game.SaveCheckpoint({ DevSaveName = game.CreateDevSaveName(game.CurrentRun) })

    SaveName = name
    SaveDesc = Save[name].Description
end

function deleteLoadout(name)
    Save[name] = nil
    game.SaveCheckpoint({ DevSaveName = game.CreateDevSaveName(game.CurrentRun) })
end

function getBanCounts(name, godKeys)
    migrateProfileGodKeys(Save[name])
    local boonList = Save[name].ActiveBoons
    local banCount = 0
    local allowCount = 0
    local seenDuoAllow = {}
    local seenDuoBan = {}
    for k, v in pairs(BoonData) do
        if v.Duo then
            seenDuoAllow[k] = false
            seenDuoBan[k] = false
        end
    end
    for _, godKey in pairs(godKeys) do
        for boon, active in pairs(boonList[godKey] or {}) do
            if active == true and (seenDuoAllow[boon] == nil or seenDuoAllow[boon] == false) then
                allowCount = allowCount + 1
                seenDuoAllow[boon] = true
            end
            if active == false and (seenDuoBan[boon] == nil or seenDuoBan[boon] == false) then
                banCount = banCount + 1
                seenDuoBan[boon] = true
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
