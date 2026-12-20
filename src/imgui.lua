---@meta _
---@diagnostic disable

rom.gui.add_imgui(function()
    if rom.ImGui.Begin("BanManager") then
        drawMenu()
        rom.ImGui.End()
    end
end)

rom.gui.add_to_menu_bar(function()
    if rom.ImGui.BeginMenu("Configure") then
        drawMenu()
        rom.ImGui.EndMenu()
    end
end)

function drawMenu()
    refreshDisplayNamesIfLanguageChanged()

    if ProfilesFileUnreadable then
        drawProfilesFileError()
        return
    end

    local warnings = banListWarnings()
    if #warnings > 0 then
        rom.ImGui.PushStyleColor(rom.ImGuiCol.Text, 1, 0.2, 0.2, 1)
        for _, warning in ipairs(warnings) do
            rom.ImGui.TextWrapped(warning)
        end
        rom.ImGui.PopStyleColor()
        rom.ImGui.Spacing()
    end

    local profileLoaded = LoadedProfile ~= nil and Save[LoadedProfile] ~= nil
    local label = "Profile: " .. (profileLoaded and LoadedProfile or "none")
    local buttons = {}
    if profileLoaded then
        table.insert(buttons, { Text = "Unload", Action = unloadProfile })
        if loadedProfileChanged() then
            table.insert(buttons, { Text = "Save Changes?", Action = updateLoadedProfile })
        end
    else
        table.insert(buttons, { Text = "Save?", Action = saveDefaultProfile })
    end

    local style = rom.ImGui.GetStyle()
    local labelX = rom.ImGui.GetCursorPosX() + rom.ImGui.GetContentRegionAvail() - rom.ImGui.CalcTextSize(label) - 1
    local buttonsWidth = 0
    for _, button in ipairs(buttons) do
        buttonsWidth = buttonsWidth + rom.ImGui.CalcTextSize(button.Text) + 2 * style.FramePadding.x + style.ItemSpacing.x
    end
    rom.ImGui.SetCursorPosX(labelX - buttonsWidth)
    local clicked = nil
    for _, button in ipairs(buttons) do
        if rom.ImGui.Button(button.Text .. "##profileLine") then
            clicked = button.Action
        end
        rom.ImGui.SameLine()
    end
    boldText(label, labelX)
    if clicked ~= nil then
        clicked()
    end

    local loadOnRunStart, toggled = rom.ImGui.Checkbox("Load this ban list when starting a run", config.LoadOnRunStart ~= false)
    if toggled then
        config.LoadOnRunStart = loadOnRunStart
    end
    rom.ImGui.Spacing()

    -- Sections: Primary Gods (the god pool, open), Other Gods (Hermes, story gods and NPCs), Daedalus Hammer
    -- and Chaos. Gods in a section are sorted by display name.
    local groups = { pool = {}, other = {}, hammer = {}, chaos = {} }
    for key, data in pairs(Gods) do
        table.insert(groups[data.Group] or groups.other, key)
    end
    local godKeys = {}
    for _, groupName in ipairs({ "pool", "other", "hammer", "chaos" }) do
        table.sort(groups[groupName], function(a, b) return Gods[a].Name < Gods[b].Name end)
        for _, key in ipairs(groups[groupName]) do table.insert(godKeys, key) end
    end

    drawGodSection("Primary Gods", "pool", groups.pool, true)
    drawGodSection("Other Gods", "other", groups.other)
    drawGodSection(game.GetDisplayName({ Text = "WeaponUpgrade" }), "hammer", groups.hammer, nil, groups.hammer[1])
    drawGodSection(game.GetDisplayName({ Text = "NPC_Chaos_01" }), "chaos", groups.chaos, nil, groups.chaos[1])
    rom.ImGui.Spacing()
    local reset = rom.ImGui.Button("Reset All Bans")
    if reset then
        resetAllBans()
    end
    if hasRunBans() then
        rom.ImGui.SameLine()
        if rom.ImGui.Button("Remove Run Bans") then
            removeAllRunBans()
        end
    end

    rom.ImGui.Spacing()

    if rememberedHeader("Create or Update Profiles", "createProfile") then
        rom.ImGui.TextWrapped("Create a new profile, or load an existing profile to update it here.")
        text, selected = rom.ImGui.InputText("Name##saveName", SaveName, 50)
        if selected then SaveName = text end
        text, selected = rom.ImGui.InputTextMultiline("Description##saveDesc", SaveDesc, 500, 0, 75)
        if selected then SaveDesc = text end

        local saveButtonText = "Create"
        if Save[SaveName] ~= nil then saveButtonText = "Update" end
        saveButtonText = saveButtonText .. " Profile: " .. SaveName .. "##save"
        local save = rom.ImGui.Button(saveButtonText)


        if save then
            -- until inputs work, hard-code the save name
            saveLoadout(SaveName, SaveDesc)
        end
    end

    if Save ~= nil then
        rom.ImGui.Spacing()

        local saveKeys = {}
        for key in pairs(Save) do
            table.insert(saveKeys, tostring(key))
        end
        table.sort(saveKeys)

        rom.ImGui.Text("Saved Profiles")
        local saveCount = 0
        for _, name in pairs(saveKeys) do
            saveCount = saveCount + 1
            local indent = 38
            if rom.ImGui.CollapsingHeader(tostring(name)) then
                rom.ImGui.TextWrapped(Save[name].Description)
                rom.ImGui.Indent(indent)
                local banCount, allowCount = getBanCounts(name)
                local banned = getBanSet(Save[name])
                local bannedGods = getGodBanSet(Save[name])
                drawProfileGodBans(godKeys, bannedGods)
                rom.ImGui.PushStyleColor(rom.ImGuiCol.Header, 0.09, 0, 0, 1)
                rom.ImGui.PushStyleColor(rom.ImGuiCol.HeaderHovered, 0.18, 0, 0, 1)
                rom.ImGui.PushStyleColor(rom.ImGuiCol.HeaderActive, 0.33, 0, 0, 1)
                if rom.ImGui.CollapsingHeader(boonCountText(banCount) .. " banned###ban" .. tostring(name)) then
                    rom.ImGui.Indent(indent)
                    drawProfileBoonList(godKeys, banned, bannedGods, true)
                    rom.ImGui.Unindent(indent)
                end
                rom.ImGui.PopStyleColor(3)

                rom.ImGui.PushStyleColor(rom.ImGuiCol.Header, 0, 0, 0.09, 1)
                rom.ImGui.PushStyleColor(rom.ImGuiCol.HeaderHovered, 0, 0, 0.18, 1)
                rom.ImGui.PushStyleColor(rom.ImGuiCol.HeaderActive, 0, 0, 0.33, 1)
                if rom.ImGui.CollapsingHeader(boonCountText(allowCount) .. " allowed###allow" .. tostring(name)) then
                    rom.ImGui.Indent(indent)
                    drawProfileBoonList(godKeys, banned, bannedGods, false)
                    rom.ImGui.Unindent(indent)
                end

                rom.ImGui.Unindent(indent)
                rom.ImGui.PopStyleColor(3)

                rom.ImGui.Spacing()

                local load = rom.ImGui.Button("Load " .. name)

                if load then
                    loadLoadout(name)
                end

                rom.ImGui.SameLine()

                x, y = rom.ImGui.GetContentRegionAvail()
                rom.ImGui.SetCursorPosX(rom.ImGui.GetCursorPosX() + x - 60)
                rom.ImGui.PushStyleColor(rom.ImGuiCol.Button, 0.35, 0, 0, 1)
                rom.ImGui.PushStyleColor(rom.ImGuiCol.ButtonHovered, 0.45, 0, 0, 1)
                rom.ImGui.PushStyleColor(rom.ImGuiCol.ButtonActive, 0.65, 0, 0, 1)
                local delete = rom.ImGui.Button("Delete", 60, 0)
                rom.ImGui.PopStyleColor(3)

                if delete then
                    deleteLoadout(name)
                end
            end
            rom.ImGui.Spacing()
        end
        if saveCount == 0 then
            rom.ImGui.Text("No saved profiles. Try creating one!")
        end
    end
end

function boonCountText(count)
    if count == 1 then return "1 boon" end
    return count .. " boons"
end

function drawProfileGodBans(godKeys, bannedGods)
    local first = true
    for _, godKey in ipairs(godKeys) do
        if Gods[godKey].Bannable and bannedGods[godKey] then
            if first then
                rom.ImGui.Text("Banned gods:")
                first = false
            end
            local godColor = GodData[godKey].Color
            rom.ImGui.Bullet()
            rom.ImGui.TextColored(godColor[1], godColor[2], godColor[3], 1, Gods[godKey].ProfileName)
        end
    end
    if not first then rom.ImGui.Spacing() end
end

-- One list in a saved profile: the banned boons (showBanned) or the allowed boons, under their god.
-- A god is shown only if it has boons in the list, or if the god itself is banned.
function drawProfileBoonList(godKeys, banned, bannedGods, showBanned)
    for _, godKey in ipairs(godKeys) do
        local godBanned = showBanned and Gods[godKey].Bannable and bannedGods[godKey]
        local boons = {}
        for _, boon in ipairs(BoonData[godKey]) do
            if (banned[boon.Key] == true) == showBanned then
                table.insert(boons, boon)
            end
        end
        if #boons > 0 or godBanned then
            local godColor = GodData[godKey].Color
            rom.ImGui.TextColored(godColor[1], godColor[2], godColor[3], 1, Gods[godKey].ProfileName)
            if godBanned then
                rom.ImGui.SameLine()
                rom.ImGui.TextColored(0.75, 0, 0, 1, '(BANNED)')
            end
            for _, boon in ipairs(boons) do
                rom.ImGui.BulletText(boon.Name)
                writeBoonRarity(boon)
            end
        end
    end
end

function drawProfilesFileError()
    local style = rom.ImGui.GetStyle()
    local lines = {
        "Can't read config!",
        "Click Fix to make a backup and create a fresh config file.",
    }

    -- A child window needs a height, so measure the wrapped text.
    local wrapWidth = rom.ImGui.GetContentRegionAvail() - 2 * style.WindowPadding.x
    local height = 2 * style.WindowPadding.y + rom.ImGui.GetFrameHeight() + #lines * style.ItemSpacing.y + 2
    for _, text in ipairs(lines) do
        local _, textHeight = rom.ImGui.CalcTextSize(text, false, wrapWidth)
        height = height + textHeight
    end

    rom.ImGui.PushStyleColor(rom.ImGuiCol.ChildBg, 0.3, 0, 0, 1)
    rom.ImGui.PushStyleColor(rom.ImGuiCol.Border, 0.6, 0, 0, 1)
    rom.ImGui.BeginChild("##profilesFileError", 0, height, true, rom.ImGuiWindowFlags.NoScrollbar)
    for _, text in ipairs(lines) do
        rom.ImGui.TextWrapped(text)
    end
    local fixWidth = rom.ImGui.CalcTextSize("Fix") + 2 * style.FramePadding.x
    rom.ImGui.SetCursorPosX(rom.ImGui.GetCursorPosX() + rom.ImGui.GetContentRegionAvail() - fixWidth)
    local fix = rom.ImGui.Button("Fix##profilesFileError")
    rom.ImGui.EndChild()
    rom.ImGui.PopStyleColor(2)

    if rom.ImGui.CollapsingHeader("Error details##profilesFileError") then
        rom.ImGui.Text("Your config is here:")
        rom.ImGui.TextWrapped(ProfilesFilePath)
        if rom.ImGui.Button("Copy Path##profilesFileError") then
            rom.ImGui.SetClipboardText(ProfilesFolder)
        end
        rom.ImGui.Spacing()
        rom.ImGui.Spacing()
        boldText("Errors", rom.ImGui.GetCursorPosX())
        rom.ImGui.TextWrapped(ProfilesFileError or "Unknown error.")
    end

    if fix then
        fixProfilesFile()
    end
end

-- A collapsing header that keeps its open state in the UI file. The saved state is set on every frame, so the
-- BanManager window and the menu bar menu show the same state. A click changes the state, and it is saved.
-- id: a fixed id, also when the label changes (counts, language).
function rememberedHeader(label, id, defaultOpen)
    local state = OpenHeaders[id]
    if state == nil then state = defaultOpen == true end
    rom.ImGui.SetNextItemOpen(state, rom.ImGuiCond.Always)
    local open = rom.ImGui.CollapsingHeader(label .. "###" .. id)
    if open ~= state then
        OpenHeaders[id] = open
        writeUiFile()
    end
    return open
end

-- A top-level section that holds god headers. colorKey: use that god's color for the section header.
function drawGodSection(label, id, keys, defaultOpen, colorKey)
    if #keys == 0 then return end
    local color = colorKey and GodData[colorKey].Color
    if color then
        rom.ImGui.PushStyleColor(rom.ImGuiCol.Header, color[1], color[2], color[3], 0.2)
        rom.ImGui.PushStyleColor(rom.ImGuiCol.HeaderHovered, color[1], color[2], color[3], 0.5)
        rom.ImGui.PushStyleColor(rom.ImGuiCol.HeaderActive, color[1], color[2], color[3], 0.7)
    end
    local open = rememberedHeader(label, "section_" .. id, defaultOpen)
    if color then rom.ImGui.PopStyleColor(3) end
    if open then
        rom.ImGui.Indent()
        for _, key in ipairs(keys) do
            drawGod(key)
        end
        rom.ImGui.Unindent()
    end
end

function drawBoonRow(key, info)
    local isActive = not CurrentBans[info.Key]
    if not isActive then rom.ImGui.PushStyleColor(rom.ImGuiCol.Text, 0.75, 0, 0, 1) end
    local value, checked = rom.ImGui.Checkbox(info.Name, isActive)
    writeBoonRarity(info)
    if not isActive then rom.ImGui.PopStyleColor() end
    if checked then
        setBan(info.Key, not value)
    end
    if isRunBan(info.Key) then
        rom.ImGui.SameLine()
        rom.ImGui.TextColored(0.75, 0, 0, 1, '(Run)')
        rom.ImGui.SameLine()
        local x = rom.ImGui.GetContentRegionAvail()
        local width = rom.ImGui.CalcTextSize("Remove") + rom.ImGui.GetFontSize()
        rom.ImGui.SetCursorPosX(rom.ImGui.GetCursorPosX() + x - width)
        if rom.ImGui.Button("Remove###runBan" .. key .. info.Key, width, 0) then
            removeRunBan(info.Key)
        end
    end
end

function drawGod(key)
    local data = Gods[key]
    local godName = data.Name
    local numBoons = #data.Boons or 0
    local numTrue = 0
    local numRunBans = 0
    for _, boon in ipairs(data.Boons) do
        if not CurrentBans[boon.Key] then numTrue = numTrue + 1 end
        if isRunBan(boon.Key) then numRunBans = numRunBans + 1 end
    end
    local headerText = godName .. ' ' .. numTrue .. '/' .. numBoons
    local godBanned = data.Bannable and BannedGods[key] == true

    local color = GodData[key].Color
    if godBanned then
        rom.ImGui.PushStyleColor(rom.ImGuiCol.Header, 0, 0, 0, 1)
        rom.ImGui.PushStyleColor(rom.ImGuiCol.HeaderHovered, 0.12, 0.12, 0.12, 1)
        rom.ImGui.PushStyleColor(rom.ImGuiCol.HeaderActive, 0.2, 0.2, 0.2, 1)
    else
        rom.ImGui.PushStyleColor(rom.ImGuiCol.Header, color[1], color[2], color[3], 0.2)
        rom.ImGui.PushStyleColor(rom.ImGuiCol.HeaderHovered, color[1], color[2], color[3], 0.5)
        rom.ImGui.PushStyleColor(rom.ImGuiCol.HeaderActive, color[1], color[2], color[3], 0.7)
    end
    local headerX = rom.ImGui.GetCursorPosX()
    local open = rememberedHeader(headerText, key, data.DefaultOpen)
    rom.ImGui.PopStyleColor(3)
    local afterLabelX = headerX + rom.ImGui.GetFontSize() + 3 * rom.ImGui.GetStyle().FramePadding.x
        + rom.ImGui.CalcTextSize(headerText .. ' ')
    if numRunBans > 0 then
        local runText = '(' .. numRunBans .. ' Run)'
        rom.ImGui.SameLine(afterLabelX)
        rom.ImGui.TextColored(0.75, 0, 0, 1, runText)
        afterLabelX = afterLabelX + rom.ImGui.CalcTextSize(runText .. ' ')
    end
    if godBanned then
        rom.ImGui.SameLine(afterLabelX)
        rom.ImGui.TextColored(0.75, 0, 0, 1, '(BANNED)')
    end
    if open == true then
        if data.Bannable then
            drawGodBanCheckbox(key, godBanned)
        end
        for _, info in ipairs(data.Boons) do
            drawBoonRow(key, info)
        end
        rom.ImGui.PushStyleColor(rom.ImGuiCol.Button, color[1], color[2], color[3], 0.2)
        rom.ImGui.PushStyleColor(rom.ImGuiCol.ButtonHovered, color[1], color[2], color[3], 0.5)
        rom.ImGui.PushStyleColor(rom.ImGuiCol.ButtonActive, color[1], color[2], color[3], 0.7)
        local reset = rom.ImGui.Button("Reset " .. data.ProfileName .. "###reset" .. key)
        rom.ImGui.PopStyleColor(3)
        if reset then
            resetBan(key)
        end
    end
end

local godBanHelp = "Banned gods won't show up during a fresh run.\n\n"
    .. "Certain situations will not respect this setting:\n"
    .. "- Mid-run, already have a boon\n"
    .. "- Fresh save, when story is forcing a god's appearance\n"
    .. "- Keepsakes that force a god's appearance"

function drawGodBanCheckbox(godKey, godBanned)
    local value, toggled = rom.ImGui.Checkbox("Ban this god##banGod" .. godKey, godBanned)
    if toggled then
        setGodBan(godKey, value)
    end
    rom.ImGui.SameLine()
    rom.ImGui.TextDisabled("(?)")
    if rom.ImGui.IsItemHovered() then
        rom.ImGui.BeginTooltip()
        rom.ImGui.PushTextWrapPos(rom.ImGui.GetFontSize() * 25)
        rom.ImGui.TextUnformatted(godBanHelp)
        rom.ImGui.PopTextWrapPos()
        rom.ImGui.EndTooltip()
    end
    rom.ImGui.Separator()
end

-- No bold font is loaded, so draw the text two times, one pixel apart.
function boldText(text, x)
    rom.ImGui.SetCursorPosX(x)
    rom.ImGui.Text(text)
    rom.ImGui.SameLine(x + 1)
    rom.ImGui.Text(text)
end

function writeBoonRarity(info)
    if info.CustomRarity ~= nil then
        local c = info.CustomRarity.Color
        rom.ImGui.SameLine()
        rom.ImGui.TextColored(c[1], c[2], c[3], 1, info.CustomRarity.Label)
    elseif info.Duo ~= nil then
        rom.ImGui.SameLine()
        rom.ImGui.TextColored(0.82, 1, 0.38, 1, '(D)')
    elseif info.Legendary ~= nil then
        rom.ImGui.SameLine()
        rom.ImGui.TextColored(1, 0.56, 0, 1, '(L)')
    elseif info.Elemental ~= nil then
        rom.ImGui.SameLine()
        rom.ImGui.TextColored(1, 0.29, 1, 1, '(I)')
    elseif info.Base then
        rom.ImGui.SameLine()
        rom.ImGui.TextDisabled('(Base)')
    end
end
