---@meta _
---@diagnostic disable

local mods = rom.mods

---@module 'SGG_Modding-ENVY-auto'
mods['SGG_Modding-ENVY'].auto()

rom = rom

_PLUGIN = PLUGIN

---@module 'SGG_Modding-Hades2GameDef-Globals'
game = rom.game

---@module 'SGG_Modding-ModUtil'
modutil = mods['SGG_Modding-ModUtil']

---@module 'SGG_Modding-Chalk'
chalk = mods["SGG_Modding-Chalk"]
---@module 'SGG_Modding-ReLoad'
reload = mods['SGG_Modding-ReLoad']

---@module 'config'
config = chalk.auto()
public.config = config

-- The NPCs whose offers come from a choice function in EventLogic.lua. Their Traits list is the same as the
-- UpgradeOptions in PresetEventArgs.<Name>Choices, which the choice function picks from.
-- Defined here, not in func.lua, because on_ready runs before on_reload imports func.lua.
NpcChoiceFunctions = {
    NPC_Arachne = "ArachneCostumeChoice",
    NPC_Circe = "CirceBlessingChoice",
    NPC_Echo = "EchoChoice",
    NPC_Icarus = "IcarusBenefitChoice",
    NPC_Medea = "MedeaCurseChoice",
    NPC_Narcissus = "NarcissusBenefitChoice",
}

local function on_ready()
    if config.enabled == false then return end

    Gods = {}
    GodData = {}
    BoonData = {}
    SaveName = "Name"
    SaveDesc = "My bans"

    game.OnAnyLoad {function()
        importProfilesFromSave()
        importCurrentBansFromRun()
    end}

    modutil.mod.Path.Wrap("StartNewRun", function(base, prevRun, args)
        BansPendingForNewRun = true
        local run = base(prevRun, args)
        if BansPendingForNewRun then
            BansPendingForNewRun = false
            applyBansToNewRun()
        end
        return run
    end)

    modutil.mod.Path.Wrap("InitializeRewardStores", function(base, run)
        local result = base(run)
        if BansPendingForNewRun then
            BansPendingForNewRun = false
            applyBansToNewRun()
        end
        return result
    end)

    modutil.mod.Path.Wrap("SetupRoomReward", function(base, ...)
        local previous = InSetupRoomReward
        InSetupRoomReward = true
        local result = base(...)
        InSetupRoomReward = previous
        return result
    end)

    modutil.mod.Path.Wrap("ChooseLoot", function(base, excludeLootNames, forceLootName)
        local previous = AllowEmptyGodList
        AllowEmptyGodList = InSetupRoomReward == true and excludeLootNames ~= nil and next(excludeLootNames) ~= nil
        local result = base(excludeLootNames, forceLootName)
        AllowEmptyGodList = previous
        return result
    end)

    modutil.mod.Path.Wrap("GetEligibleLootNames", function(base, excludeLootNames)
        return removeBannedGods(base(excludeLootNames), AllowEmptyGodList == true)
    end)

    for _, functionName in pairs(NpcChoiceFunctions) do
        modutil.mod.Path.Wrap(functionName, function(base, source, args, screen)
            return base(source, removeBannedNpcOptions(source, args), screen)
        end)
    end

    modutil.mod.Path.Wrap("SetTransformingTraitsOnLoot", function(base, lootData, upgradeChoiceData)
        local lifted = liftChaosCurseBansIfAllBanned(upgradeChoiceData)
        local result = base(lootData, upgradeChoiceData)
        restoreChaosCurseBans(lifted)
        return result
    end)

    modutil.mod.Path.Wrap("BanUnpickedBoonPresentation", function(base, screen, upgradeButton)
        recordVowBan(upgradeButton.Data.Name)
        return base(screen, upgradeButton)
    end)
end

local function on_reload()
    import 'storage.lua'
    import 'func.lua'
    import 'imgui.lua'
    readProfilesFile()
    readUiFile()
end

local loader = reload.auto_single()

modutil.once_loaded.game(function()
    loader.load(on_ready, on_reload)
end)

mods.on_all_mods_loaded(function()
	modutil.once_loaded.game(function()
		populateBoons()
	end)
end)

modutil.once_loaded.save(function()
    if config.enabled == false then return end

    importProfilesFromSave()
    importCurrentBansFromRun()
end)
