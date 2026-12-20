---@meta _
---@diagnostic disable

-- The Droppable Gods mod (zannc) adds these gods to the god pool. Each one gets a new loot key. The value is the key
-- of the same god from the field encounter, which this mod uses for the color.
local droppableGods = {
    ['zannc-Droppable_Gods-ArtemisUpgrade'] = 'ArtemisUpgrade',
    ['zannc-Droppable_Gods-AthenaUpgrade'] = 'AthenaUpgrade',
    ['zannc-Droppable_Gods-DionysusUpgrade'] = 'DionysusUpgrade',
}

local function displayName(textId)
    local name = game.GetDisplayName({ Text = textId }) or textId
    name = name:gsub("{[#!][^}]*}", ""):gsub("%s+", " ")
    return name
end


-- A rarity that a mod adds with GodsAPI (CreateCustomRarity), for example Wrath from Wrath of Olympus. A boon gets
-- the rarity through InheritFrom. Do not use RarityLevels for these boons: GodsAPI copies the inherited values in
-- on_all_mods_loaded, which can run before or after this mod reads the boons.
local function customRarity(trait)
    for _, parentName in ipairs(trait.InheritFrom or {}) do
        local parent = game.TraitData[parentName]
        if parent ~= nil and parent.CustomRarityColor ~= nil and type(parent.Name) == "string" then
            local c = parent.CustomRarityColor
            return {
                Label = "(" .. parent.Name:sub(1, 1):upper() .. ")",
                Color = { (c[1] or 255) / 255, (c[2] or 255) / 255, (c[3] or 255) / 255 },
            }
        end
    end
    return nil
end

-- The value of a trait field, from the trait or from a trait in its InheritFrom list. The game copies inherited
-- values when it loads, but for boons that mods add, GodsAPI copies them in on_all_mods_loaded. That can run after
-- this mod reads the boons, for example for the Duos of Venti (InheritFrom SynergyTrait).
local function traitValue(trait, field, seen)
    if trait[field] ~= nil then return trait[field] end
    seen = seen or {}
    if seen[trait] then return nil end
    seen[trait] = true
    for _, parentName in ipairs(trait.InheritFrom or {}) do
        local parent = game.TraitData[parentName]
        if parent ~= nil then
            local value = traitValue(parent, field, seen)
            if value ~= nil then return value end
        end
    end
    return nil
end

local function addBoon(godKey, boonKey, color)
    local boon = { Key = boonKey, Color = color, Name = displayName(boonKey) }
    local trait = game.TraitData[boonKey]
    if trait ~= nil then
        -- writeBoonRarity shows the custom rarity label in place of the other labels.
        boon.CustomRarity = customRarity(trait)
        local rarityLevels = traitValue(trait, "RarityLevels")
        if traitValue(trait, "IsDuoBoon") then
            boon.Duo = true
        elseif traitValue(trait, "IsElementalTrait") then
            boon.Elemental = true
        elseif rarityLevels ~= nil and rarityLevels.Legendary ~= nil then
            boon.Legendary = true
        end
    end

    BoonData[boonKey] = boon
    table.insert(BoonData[godKey], boon)
    return boon
end


function setGodNames(god)
    if god.FixedName ~= nil then
        god.Name = god.FixedName
        god.ProfileName = displayName(god.NameTextId) .. " " .. god.FixedName
    else
        god.Name = displayName(god.NameTextId)
        god.ProfileName = god.Name
    end
end

local function addGod(godKey, nameTextId, boonLists, args)
    args = args or {}
    local color = getColor(godKey)
    GodData[godKey] = { Color = color }
    BoonData[godKey] = {}
    local curses = {}
    for _, key in ipairs(args.Curses or {}) do curses[key] = true end
    local boons = {}
    -- A boon can be in a list more than one time. GodsAPI uses one table for PriorityUpgrades and WeaponUpgrades
    -- when a mod gives WeaponUpgrades, and then adds each weapon boon to the two (for example Venti).
    local added = {}
    for _, list in ipairs(boonLists) do
        for _, boonKey in pairs(list) do
            if not added[boonKey] then
                added[boonKey] = true
                local boon = addBoon(godKey, boonKey, color)
                if args.NoRarityMarks then
                    boon.Duo, boon.Legendary, boon.Elemental, boon.CustomRarity = nil, nil, nil, nil
                end
                boon.Curse = curses[boonKey]
                boon.Base = args.Base and args.Base[boonKey]
                table.insert(boons, boon)
            end
        end
    end
    local lootData = game.LootData[godKey]
    -- Droppable Gods can set DebugOnly on a god for one run (its RandomOneGod option), so do not use DebugOnly for it.
    local bannable = lootData ~= nil and lootData.GodLoot == true
        and (not lootData.DebugOnly or droppableGods[godKey] ~= nil)
    local god = {
        NameTextId = nameTextId,
        Boons = boons,
        Bannable = bannable,
        Group = args.Group or (bannable and "pool" or "other"),
        Npc = args.Npc,
        FixedName = args.Name,
        DefaultOpen = args.DefaultOpen,
    }
    setGodNames(god)
    Gods[godKey] = god
end

function refreshDisplayNamesIfLanguageChanged()
    local language = game.GetLanguage({})
    if language == NamesLanguage then return end
    NamesLanguage = language
    for _, god in pairs(Gods) do
        setGodNames(god)
        for _, boon in ipairs(god.Boons) do
            boon.Name = displayName(boon.Key)
        end
    end
end

local hammerWeapons = {
    { Prefix = "Staff", Weapon = "WeaponStaffSwing" },
    { Prefix = "Dagger", Weapon = "WeaponDagger" },
    { Prefix = "Axe", Weapon = "WeaponAxe" },
    { Prefix = "Torch", Weapon = "WeaponTorch" },
    { Prefix = "Lob", Weapon = "WeaponLob" },
    { Prefix = "Suit", Weapon = "WeaponSuit" },
}

local function addHammers()
    local hammerLoot = game.LootData.WeaponUpgrade
    if hammerLoot == nil or hammerLoot.Traits == nil then return end
    local lists = {}
    local other = {}
    for _, traitName in ipairs(hammerLoot.Traits) do
        local found = false
        for _, weapon in ipairs(hammerWeapons) do
            if traitName:sub(1, #weapon.Prefix) == weapon.Prefix then
                lists[weapon.Weapon] = lists[weapon.Weapon] or {}
                table.insert(lists[weapon.Weapon], traitName)
                found = true
                break
            end
        end
        if not found then table.insert(other, traitName) end
    end
    for _, weapon in ipairs(hammerWeapons) do
        if lists[weapon.Weapon] ~= nil then
            addGod('WeaponUpgrade_' .. weapon.Weapon, weapon.Weapon, { lists[weapon.Weapon] },
                { Group = "hammer", NoRarityMarks = true })
        end
    end
    if #other > 0 then
        addGod('WeaponUpgrade', 'WeaponUpgrade', { other }, { Group = "hammer", NoRarityMarks = true })
    end
end

function baseChaosTraitsFirst(traitNames)
    local base, legacy, baseSet = {}, {}, {}
    for _, traitName in ipairs(traitNames) do
        local traitData = game.TraitData[traitName]
        local inherits = traitData ~= nil and traitData.InheritFrom or {}
        local isLegacy = false
        for _, parent in ipairs(inherits) do
            if parent == "ChaosLegacyTrait" then isLegacy = true end
        end
        if isLegacy then
            table.insert(legacy, traitName)
        else
            table.insert(base, traitName)
            baseSet[traitName] = true
        end
    end
    for _, traitName in ipairs(legacy) do
        table.insert(base, traitName)
    end
    return base, baseSet
end

-- The gods that give boons in a field encounter, not from the god pool.
local encounterGods = {
    { Key = 'ArtemisUpgrade', NameTextId = 'ArtemisUpgrade', Unit = { 'NPC_Artemis', 'NPC_Artemis_Field_01' } },
    { Key = 'HadesUpgrade', NameTextId = 'NPC_Hades_01', Unit = { 'NPC_Hades', 'NPC_Hades_Field_01' } },
    { Key = 'AthenaUpgrade', NameTextId = 'NPC_Athena_01', Unit = { 'NPC_Athena', 'NPC_Athena_01' } },
    { Key = 'DionysusUpgrade', NameTextId = 'NPC_Dionysus_01', Unit = { 'NPC_Dionysus', 'NPC_Dionysus_01' } },
}

local function encounterGodFor(droppableKey)
    for _, encounter in ipairs(encounterGods) do
        if encounter.Key == droppableGods[droppableKey] then return encounter end
    end
    return nil
end

-- True if every boon of the encounter god is also in the list of the god from the pool that has that key.
-- Droppable Gods gives the god in the pool the same boons as the encounter, unless its splitTraits option is on.
local function poolGodHasAllBoons(poolKey, encounterTraits)
    local god = Gods[poolKey]
    if god == nil then return false end
    local inPool = {}
    for _, boon in ipairs(god.Boons) do inPool[boon.Key] = true end
    for _, traitName in pairs(encounterTraits) do
        if not inPool[traitName] then return false end
    end
    return true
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
            local encounter = encounterGodFor(upgradeName)
            local nameTextId = encounter and encounter.NameTextId or upgradeName
            addGod(upgradeName, nameTextId, { upgradeData.PriorityUpgrades, upgradeData.Traits })
        end
    end

    -- If Droppable Gods put a god in the pool with all of its boons, show only that god, not the encounter god too.
    -- A boon ban applies to the two versions, because they use the same boon.
    local poolKeyFor = {}
    for droppableKey, encounterKey in pairs(droppableGods) do
        if Gods[droppableKey] ~= nil then poolKeyFor[encounterKey] = droppableKey end
    end
    for _, encounter in ipairs(encounterGods) do
        local traits = game.UnitSetData[encounter.Unit[1]][encounter.Unit[2]].Traits
        local poolKey = poolKeyFor[encounter.Key]
        if poolKey == nil or not poolGodHasAllBoons(poolKey, traits) then
            addGod(encounter.Key, encounter.NameTextId, { traits })
        end
    end

    for setName in pairs(NpcChoiceFunctions) do
        local unitSet = game.UnitSetData[setName]
        local npc = unitSet and unitSet[setName .. '_01']
        if npc ~= nil and npc.Traits ~= nil then
            addGod(setName, setName .. '_01', { npc.Traits }, { Npc = true, NoRarityMarks = true })
        end
    end

    local chaos = game.LootData.TrialUpgrade
    if chaos ~= nil and chaos.PermanentTraits ~= nil and chaos.TemporaryTraits ~= nil then
        local boons, baseBoons = baseChaosTraitsFirst(chaos.PermanentTraits)
        local curses, baseCurses = baseChaosTraitsFirst(chaos.TemporaryTraits)
        addGod('TrialUpgrade_Boons', 'NPC_Chaos_01', { boons },
            { Group = "chaos", Name = "Boons", DefaultOpen = true, NoRarityMarks = true, Base = baseBoons })
        addGod('TrialUpgrade_Curses', 'NPC_Chaos_01', { curses },
            { Group = "chaos", Name = "Curses", DefaultOpen = true, NoRarityMarks = true, Curses = curses, Base = baseCurses })
    end

    addHammers()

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

function removeBannedNpcOptions(source, args)
    local run = game.CurrentRun
    if args == nil or args.UpgradeOptions == nil or run == nil or run.BannedTraits == nil then return args end

    local kept = {}
    local removed = false
    local anyOfferable = false
    for _, option in ipairs(args.UpgradeOptions) do
        if run.BannedTraits[option.ItemName] then
            removed = true
        else
            table.insert(kept, option)
            if option.GameStateRequirements == nil or game.IsGameStateEligible(source, option.GameStateRequirements) then
                anyOfferable = true
            end
        end
    end
    if not removed or not anyOfferable then return args end

    local copy = game.ShallowCopyTable(args)
    copy.UpgradeOptions = kept
    return copy
end

function liftChaosCurseBansIfAllBanned(upgradeChoiceData)
    local run = game.CurrentRun
    local curses = upgradeChoiceData and upgradeChoiceData.TemporaryTraits
    if run == nil or run.BannedTraits == nil or curses == nil then return nil end
    if next(game.GetEligibleTransformingTrait(curses)) ~= nil then return nil end

    local lifted = {}
    for _, traitName in pairs(curses) do
        if run.BannedTraits[traitName] then
            run.BannedTraits[traitName] = nil
            table.insert(lifted, traitName)
        end
    end
    if #lifted > 0 then
        print("BanManager: no valid Chaos curse is available, so " .. #lifted .. " curse ban(s) are temporarily lifted")
    end
    return lifted
end

function noBaseChaosAllowed(godKey)
    local god = Gods[godKey]
    if god == nil then return false end
    local anyAllowed = false
    for _, boon in ipairs(god.Boons) do
        if not CurrentBans[boon.Key] then
            if boon.Base then return false end
            anyAllowed = true
        end
    end
    return anyAllowed
end

function restoreChaosCurseBans(lifted)
    if lifted == nil or game.CurrentRun == nil then return end
    for _, traitName in ipairs(lifted) do
        game.CurrentRun.BannedTraits[traitName] = true
    end
end

function banListWarnings()
    local warnings = {}
    if allGodsBanned() then
        table.insert(warnings, "Banning all gods has no effect. Unban at least one!")
    end
    local keys = {}
    for key in pairs(Gods) do table.insert(keys, key) end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local god = Gods[key]
        local allBanned, allCursesBanned, anyCurse = #god.Boons > 0, true, false
        for _, boon in ipairs(god.Boons) do
            if not CurrentBans[boon.Key] then
                allBanned = false
                if boon.Curse then allCursesBanned = false end
            end
            if boon.Curse then anyCurse = true end
        end
        if god.Npc and allBanned then
            table.insert(warnings, "Banning all of " .. god.Name .. "'s options has no effect. Unban at least one!")
        elseif anyCurse and allCursesBanned then
            table.insert(warnings, "Banning all " .. god.ProfileName .. " has no effect. Unban at least one!")
        end
    end
    if noBaseChaosAllowed("TrialUpgrade_Boons") then
        table.insert(warnings, "Select at least one (Base) Chaos boon, or expect weird behavior.")
    end
    if noBaseChaosAllowed("TrialUpgrade_Curses") then
        table.insert(warnings, "Select at least one (Base) Chaos curse, or expect weird behavior.")
    end
    return warnings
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
    resetAllBans()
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
    NPC_Arachne = 'ArachneVoice',
    NPC_Circe = 'CirceVoice',
    NPC_Echo = 'EchoVoice',
    NPC_Icarus = 'IcarusVoice',
    NPC_Medea = 'MedeaVoice',
    NPC_Narcissus = 'NarcissusVoice',
    TrialUpgrade_Boons = 'ChaosVoice',
    TrialUpgrade_Curses = 'ChaosVoice',
}

function getColor(godKey)
    local inGameColor = game.Color[godColors[droppableGods[godKey] or godKey]]
    if inGameColor == nil and godKey:sub(1, #'WeaponUpgrade') == 'WeaponUpgrade' and game.LootData.WeaponUpgrade ~= nil then
        inGameColor = game.LootData.WeaponUpgrade.BoonGetColor
    end
    -- A god that a mod adds with GodsAPI (for example Venti) has no entry in godColors. Use the color of its boon drop.
    local lootData = game.LootData[godKey]
    if inGameColor == nil and lootData ~= nil and type(lootData.LootColor) == "table" then
        inGameColor = lootData.LootColor
    end
    inGameColor = inGameColor or game.Color.Black
    return {
        (inGameColor[1] or 0) / 255,
        (inGameColor[2] or 0) / 255,
        (inGameColor[3] or 0) / 255,
        (inGameColor[4] or 255) / 255,
    }
end
