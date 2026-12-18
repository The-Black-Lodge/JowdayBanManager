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
        local run = base(prevRun, args)
        applyBansToNewRun()
        return run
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
