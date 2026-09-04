--[[
    Copyright (C) 2024-2026 GurliGebis

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 3 of the License, or
    (at your option) any later version.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
    GNU General Public License for more details.

    You should have received a copy of the GNU General Public License along
    with this program; if not, write to the Free Software Foundation, Inc.,
    51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA.
]]

local addonName, _ = ...
local TravelersLogSearcher = LibStub("AceAddon-3.0"):GetAddon(addonName)
local SearchModule = TravelersLogSearcher:NewModule("SearchModule", "AceEvent-3.0")

local L = LibStub("AceLocale-3.0"):GetLocale(addonName)

local emptyTable = {}

local currentQuery = ""
local searchBox
local noResultsText
local searchInstalled = false

local function ActivityMatches(activity, query)
    if activity.activityName and string.find(activity.activityName:lower(), query, 1, true) then
        return true
    end

    if activity.description and string.find(activity.description:lower(), query, 1, true) then
        return true
    end

    if activity.eventName and string.find(activity.eventName:lower(), query, 1, true) then
        return true
    end

    if activity.tagNames then
        for _, tag in ipairs(activity.tagNames) do
            if string.find(tag:lower(), query, 1, true) then
                return true
            end
        end
    end

    if activity.conditions then
        for _, condition in ipairs(activity.conditions) do
            if condition.text and string.find(condition.text:lower(), query, 1, true) then
                return true
            end
        end
    end

    return false
end

local function FilterActivities(activities, query)
    if query == "" then
        return activities
    end

    local activityByID = {}
    local childrenOf = {}

    for _, activity in ipairs(activities) do
        activityByID[activity.ID] = activity

        local parentID = activity.supersedes
        if parentID and parentID ~= 0 then
            local children = childrenOf[parentID]
            if not children then
                children = {}
                childrenOf[parentID] = children
            end
            tinsert(children, activity)
        end
    end

    local kept = {}

    for _, activity in ipairs(activities) do
        if ActivityMatches(activity, query) then
            local current = activity
            while current do
                kept[current.ID] = true
                current = activityByID[current.supersedes]
            end
        end
    end

    local function KeepChildren(activityID)
        for _, child in ipairs(childrenOf[activityID] or emptyTable) do
            if not kept[child.ID] then
                kept[child.ID] = true
                KeepChildren(child.ID)
            end
        end
    end

    local keptIDs = {}
    for activityID in pairs(kept) do
        tinsert(keptIDs, activityID)
    end

    for _, activityID in ipairs(keptIDs) do
        KeepChildren(activityID)
    end

    local filtered = {}
    for _, activity in ipairs(activities) do
        if kept[activity.ID] then
            tinsert(filtered, activity)
        end
    end

    return filtered
end

local function OnSearchTextChanged(self)
    currentQuery = strtrim(self:GetText()):lower()

    TravelersLogSearcherDB = TravelersLogSearcherDB or {}
    TravelersLogSearcherDB.lastSearch = currentQuery

    EncounterJournal.MonthlyActivitiesFrame:UpdateActivities(ScrollBoxConstants.DiscardScrollPosition)
end

function SearchModule:InstallSearch()
    if searchInstalled then
        return
    end

    searchInstalled = true

    local monthlyActivitiesFrame = EncounterJournal.MonthlyActivitiesFrame
    local origSetActivities = monthlyActivitiesFrame.SetActivities

    monthlyActivitiesFrame.SetActivities = function(self, activities, retainScrollPosition)
        local filtered = FilterActivities(activities, currentQuery)

        if currentQuery ~= "" and #filtered == 0 then
            noResultsText:Show()
        else
            noResultsText:Hide()
        end

        origSetActivities(self, filtered, retainScrollPosition)
    end

    searchBox = CreateFrame("EditBox", addonName .. "SearchBox", monthlyActivitiesFrame, "SearchBoxTemplate")
    searchBox:SetFrameStrata("HIGH")
    searchBox:SetFrameLevel(searchBox:GetFrameLevel() + 50)
    searchBox:SetSize(220, 24)
    searchBox:SetPoint("TOP", EncounterJournal, "TOP", 20, -30)

    -- SearchBoxTemplate's own border/fill art is semi-transparent, which becomes
    -- distracting now that the box renders above the header artwork. Anchor a
    -- solid fill to the template's own Left/Right border pieces (not hardcoded
    -- frame offsets) so it tracks the visible border. It's inset slightly on
    -- every side since the border art has rounded corners and a little padding
    -- above its top edge, both of which are smaller than the pieces' full bounds.
    local SEARCH_BOX_BG_INSET_X, SEARCH_BOX_BG_INSET_Y = 3, 2

    local searchBoxBackground = searchBox:CreateTexture(nil, "BACKGROUND", nil, -8)
    searchBoxBackground:SetColorTexture(0, 0, 0, 0.85)
    searchBoxBackground:SetPoint("TOPLEFT", searchBox.Left, "TOPLEFT", SEARCH_BOX_BG_INSET_X, -SEARCH_BOX_BG_INSET_Y)
    searchBoxBackground:SetPoint("BOTTOMRIGHT", searchBox.Right, "BOTTOMRIGHT", -SEARCH_BOX_BG_INSET_X, SEARCH_BOX_BG_INSET_Y)

    local origOnTextChanged = searchBox:GetScript("OnTextChanged")
    searchBox:SetScript("OnTextChanged", function(self, ...)
        if origOnTextChanged then
            origOnTextChanged(self, ...)
        end

        OnSearchTextChanged(self)
    end)

    noResultsText = monthlyActivitiesFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    noResultsText:SetText(L["No activities match your search."])
    noResultsText:SetPoint("CENTER", monthlyActivitiesFrame.ScrollBox, "CENTER", 0, 0)
    noResultsText:Hide()

    TravelersLogSearcherDB = TravelersLogSearcherDB or {}
    if TravelersLogSearcherDB.lastSearch and TravelersLogSearcherDB.lastSearch ~= "" then
        searchBox:SetText(TravelersLogSearcherDB.lastSearch)
    end
end

function SearchModule:OnEnable()
    self:RegisterEvent("ADDON_LOADED", "OnEvent")
    self:RegisterEvent("PLAYER_LOGIN", "OnEvent")
end

function SearchModule:OnEvent(event, ...)
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent("PLAYER_LOGIN")

        if C_AddOns.IsAddOnLoaded("Blizzard_EncounterJournal") then
            self:InstallSearch()
        end
    elseif event == "ADDON_LOADED" then
        local loadedAddonName = ...
        if loadedAddonName == "Blizzard_EncounterJournal" then
            self:UnregisterEvent("ADDON_LOADED")

            if EncounterJournal and EncounterJournal.MonthlyActivitiesFrame then
                self:InstallSearch()
            end
        end
    end
end
