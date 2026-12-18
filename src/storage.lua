---@meta _
---@diagnostic disable

-- r2modman deletes most of the mod's plugins_data folder on update or uninstall, but never touches config.
local dataFolder = rom.paths.config()
ProfilesFileName = _PLUGIN.guid .. "-profiles.toml"
local profilesFile = rom.path.combine(dataFolder, ProfilesFileName)
ProfilesFilePath = profilesFile
ProfilesFolder = dataFolder
local tempFile = profilesFile .. ".tmp"
local backupFile = profilesFile .. ".bak"

ProfilesFileUnreadable = false
ProfilesFileError = nil

-- A TOML syntax error comes back as { reason, begin = { line, column }, end = { line, column } }.
local function errorText(err)
    if type(err) == "table" then
        local text = tostring(err.reason)
        if type(err.begin) == "table" and err.begin.line ~= nil then
            text = "line " .. tostring(err.begin.line) .. ", column " .. tostring(err.begin.column) .. ": " .. text
        end
        return text
    end
    return tostring(err)
end

local function decode(path)
    local ok, data = pcall(rom.toml.decodeFromFile, path)
    if ok and type(data) == "table" then
        return data
    end
    return nil, errorText(data)
end

-- The game save has ActiveBoons = { <god> = { <boon> = true or false } }. Only the boon keys are used,
-- because the god keys are display names in the language that was active when the profile was saved.
local function profileFromSave(profile)
    local banned = {}
    local seen = {}
    for _, boons in pairs(profile.ActiveBoons or {}) do
        for key, active in pairs(boons) do
            if active == false and not seen[key] then
                seen[key] = true
                table.insert(banned, key)
            end
        end
    end
    table.sort(banned)
    return { Description = tostring(profile.Description or ""), Banned = banned }
end

function sortedKeys(set)
    local keys = {}
    for key in pairs(set) do
        table.insert(keys, key)
    end
    table.sort(keys)
    return keys
end

function writeProfilesFile()
    if ProfilesFileUnreadable then return false end

    local current = {}
    local currentBanned = sortedKeys(CurrentBans)
    if #currentBanned > 0 then
        current.Banned = currentBanned
    end
    local currentBannedGods = sortedKeys(BannedGods)
    if #currentBannedGods > 0 then
        current.BannedGods = currentBannedGods
    end
    if LoadedProfile ~= nil then
        current.Profile = LoadedProfile
    end

    local out = {}
    for name, profile in pairs(Save) do
        -- An empty Lua table is written as a TOML table, not as an empty list, so leave it out.
        out[name] = { Description = profile.Description }
        if #profile.Banned > 0 then
            out[name].Banned = profile.Banned
        end
        if profile.BannedGods ~= nil and #profile.BannedGods > 0 then
            out[name].BannedGods = profile.BannedGods
        end
    end

    -- Write a new file and check it, then swap it in, so a crash never leaves a half-written file.
    rom.path.create_directory(dataFolder)
    local ok, err = pcall(rom.toml.encodeToFile, { Current = current, Profiles = out }, { file = tempFile, overwrite = true })
    if ok and decode(tempFile) == nil then
        ok, err = false, "the new file cannot be read back"
    end
    if ok then
        if rom.path.exists(profilesFile) then
            os.remove(backupFile)
            ok, err = os.rename(profilesFile, backupFile)
        end
        if ok then
            ok, err = os.rename(tempFile, profilesFile)
        end
    end
    if not ok then
        print("BanManager: cannot write " .. profilesFile .. ": " .. tostring(err))
    end
    return ok == true
end

function readProfilesFile()
    Save = {}
    CurrentBans = {}
    BannedGods = {}
    CurrentListInFile = false
    LoadedProfile = nil
    ProfilesFileUnreadable = false
    ProfilesFileError = nil

    local path = profilesFile
    if not rom.path.exists(profilesFile) then
        -- A crash between the two renames in writeProfilesFile leaves only the temporary file and the backup.
        path = nil
        for _, candidate in ipairs({ tempFile, backupFile }) do
            if rom.path.exists(candidate) and decode(candidate) ~= nil then
                path = candidate
                print("BanManager: " .. profilesFile .. " is missing, using " .. candidate)
                break
            end
        end
        if path == nil then return end
    end

    local data, err = decode(path)
    if data == nil then
        -- Do not overwrite a file with a typo from a hand edit.
        ProfilesFileUnreadable = true
        ProfilesFileError = err
        print("BanManager: cannot read " .. path .. ", ban list and profile changes will not be saved: " .. tostring(err))
        return
    end

    if data.Current ~= nil then
        CurrentListInFile = true
        for _, key in ipairs(data.Current.Banned or {}) do
            CurrentBans[key] = true
        end
        for _, godKey in ipairs(data.Current.BannedGods or {}) do
            BannedGods[godKey] = true
        end
    end
    for name, profile in pairs(data.Profiles or {}) do
        Save[tostring(name)] = {
            Description = tostring(profile.Description or ""),
            Banned = profile.Banned or {},
            BannedGods = profile.BannedGods or {},
        }
    end
    if data.Current ~= nil and Save[data.Current.Profile] ~= nil then
        LoadedProfile = data.Current.Profile
    end
    if path ~= profilesFile then
        writeProfilesFile()
    end
end

-- Move the unreadable file to <file>.broken (or .broken1, .broken2, ...) and start a new, empty file.
function fixProfilesFile()
    local brokenFile = profilesFile .. ".broken"
    local number = 0
    while rom.path.exists(brokenFile) do
        number = number + 1
        brokenFile = profilesFile .. ".broken" .. number
    end
    local ok, err = os.rename(profilesFile, brokenFile)
    if not ok then
        local message = "Could not move the file to " .. brokenFile .. ": " .. tostring(err)
        ProfilesFileError = (ProfilesFileError or "") .. "\n" .. message
        print("BanManager: " .. message)
        return
    end
    print("BanManager: moved the unreadable file to " .. brokenFile)

    Save = {}
    CurrentBans = {}
    BannedGods = {}
    LoadedProfile = nil
    CurrentListInFile = true
    ProfilesFileUnreadable = false
    ProfilesFileError = nil
    writeProfilesFile()
end

-- Profiles used to be in the game save. Copy them one time per save slot.
-- The old data stays in the save, so a downgrade still finds it.
function importProfilesFromSave()
    if ProfilesFileUnreadable then return end

    local old = modutil.mod.Mod.Data[_PLUGIN.guid]
    if old == nil or old.MovedToProfilesFile then return end

    local imported = 0
    for name, profile in pairs(old) do
        if type(profile) == "table" then
            if Save[name] == nil then
                Save[name] = profileFromSave(profile)
                imported = imported + 1
            else
                print("BanManager: profile '" .. tostring(name) .. "' from the save not imported, the profiles file already has one with that name")
            end
        end
    end

    old.MovedToProfilesFile = true
    if imported > 0 then
        print("BanManager: imported " .. imported .. " profile(s) from the save")
        writeProfilesFile()
    end
end

-- Up to 0.2.1 the ban list was only in CurrentRun.BannedTraits. Copy it one time, so the menu shows what the run uses.
function importCurrentBansFromRun()
    if ProfilesFileUnreadable or CurrentListInFile then return end
    local run = game.CurrentRun
    if run == nil or run.BannedTraits == nil then return end
    CurrentListInFile = true
    local count = 0
    for key, banned in pairs(run.BannedTraits) do
        if banned then
            CurrentBans[key] = true
            count = count + 1
        end
    end
    if count > 0 then
        print("BanManager: copied " .. count .. " ban(s) from the current run to the ban list")
    end
    writeProfilesFile()
end

-- Which menu headers are open. A separate file, because each write of the profiles file replaces its backup,
-- and a header click must not do that. If this file cannot be read, the headers start in their default state.
local uiFile = rom.path.combine(dataFolder, _PLUGIN.guid .. "-ui.toml")

function readUiFile()
    OpenHeaders = {}
    if not rom.path.exists(uiFile) then return end
    local data, err = decode(uiFile)
    if data == nil then
        print("BanManager: cannot read " .. uiFile .. ", headers start in their default state: " .. tostring(err))
        return
    end
    for id, open in pairs(data.OpenHeaders or {}) do
        if type(open) == "boolean" then
            OpenHeaders[tostring(id)] = open
        end
    end
end

function writeUiFile()
    rom.path.create_directory(dataFolder)
    local ok, err = pcall(rom.toml.encodeToFile, { OpenHeaders = OpenHeaders }, { file = uiFile, overwrite = true })
    if not ok then
        print("BanManager: cannot write " .. uiFile .. ": " .. tostring(err))
    end
end
