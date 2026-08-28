local frame = CreateFrame("Frame")
local completedQuests = {}
local hasSynced = false

frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("QUEST_QUERY_COMPLETE")

frame:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_LOGIN" then
        ZQT_IgnoreList = ZQT_IgnoreList or {}
        print("[ZoneQuestTracker] Logging in... Requesting server sync.")
        QueryQuestsCompleted()
        
    elseif event == "QUEST_QUERY_COMPLETE" then
        if not hasSynced then
            GetQuestsCompleted(completedQuests)
            hasSynced = true
            print("[ZoneQuestTracker] Server synced successfully.")
            self:UnregisterEvent("QUEST_QUERY_COMPLETE")
        end
    end
end)

-- ==========================================
-- MAP PIN ENGINE
-- ==========================================
local activePins = {}

local function ClearMapPins()
    for _, pin in ipairs(activePins) do
        pin:Hide()
    end
    activePins = {}
end

local function RenderMapPins()
    ClearMapPins()
    
    if not WorldMapDetailFrame:IsVisible() then return end
    
    local currentContinent = GetCurrentMapContinent()
    local currentZoneIndex = GetCurrentMapZone()
    
    if currentZoneIndex <= 0 then return end
    
    local mapZones = {GetMapZones(currentContinent)}
    local viewedZoneName = mapZones[currentZoneIndex]
    if not viewedZoneName then return end
    
    local zoneData = AscensionQuestDB[viewedZoneName]
    if not zoneData then return end
    
    local mapWidth = WorldMapDetailFrame:GetWidth()
    local mapHeight = WorldMapDetailFrame:GetHeight()
    
    local playerLevel = UnitLevel("player")
    local playerFactionString = UnitFactionGroup("player") 
    local playerFactionID = (playerFactionString == "Alliance") and 1 or 2
    
    for questID, coords in pairs(zoneData) do
        if not completedQuests[questID] and not ZQT_IgnoreList[questID] and type(coords) == "table" then
            local x = coords[1]
            local y = coords[2]
            local reqLevel = coords[3] or 1
            local side = coords[4] or 3
            local giverName = coords[5] or "Unknown"
            
            local factionMatch = (side == 3) or (side == playerFactionID)
            local levelMatch = (playerLevel >= reqLevel)
            
            if factionMatch and levelMatch then
                local pin = CreateFrame("Button", nil, WorldMapDetailFrame)
                pin:SetSize(14, 14)
                
                local texture = pin:CreateTexture(nil, "OVERLAY")
                texture:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
                texture:SetAllPoints(pin)
                
                local xOffset = mapWidth * (x / 100)
                local yOffset = -mapHeight * (y / 100)
                
                pin:SetPoint("CENTER", WorldMapDetailFrame, "TOPLEFT", xOffset, yOffset)
                pin:SetFrameLevel(WorldMapDetailFrame:GetFrameLevel() + 5)
                
                pin:SetScript("OnEnter", function(self)
                    self.isHovered = true
                    self.lastShiftState = IsShiftKeyDown()
                    
                    local function DrawTooltip()
                        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                        if IsShiftKeyDown() then
                            GameTooltip:SetHyperlink("quest:"..questID..":70")
                        else
                            GameTooltip:SetText("Available Quest", 1, 0.82, 0)
                            GameTooltip:AddLine(giverName, 1, 1, 1)
                            GameTooltip:AddLine("Quest ID: " .. questID, 0.5, 0.5, 0.5)
                            GameTooltip:AddLine("Req Level: " .. reqLevel, 0.5, 0.5, 0.5)
                            GameTooltip:AddLine("<Left-Click for Quest Details>", 0.1, 1, 0.1) -- Added Left-Click Instruction
                            GameTooltip:AddLine("Right-Click to Ignore", 1, 0.2, 0.2)
                            GameTooltip:AddLine("<Hold Shift for Objective>", 0.4, 0.78, 1)
                        end
                        GameTooltip:Show()
                    end
                    
                    DrawTooltip()
                    
                    self:SetScript("OnUpdate", function(self)
                        local currentShiftState = IsShiftKeyDown()
                        if currentShiftState ~= self.lastShiftState then
                            self.lastShiftState = currentShiftState
                            DrawTooltip()
                        end
                    end)
                end)
                
                pin:SetScript("OnLeave", function(self)
                    self.isHovered = false
                    self:SetScript("OnUpdate", nil)
                    GameTooltip:Hide()
                end)
                
                -- UPGRADE: Register for both Left and Right clicks
                pin:RegisterForClicks("LeftButtonUp", "RightButtonUp")
                pin:SetScript("OnClick", function(self, button)
                    if button == "RightButton" then
                        ZQT_IgnoreList[questID] = true
                        print("[ZoneQuestTracker] Ignored Quest ID: " .. questID)
                        RenderMapPins()
                    elseif button == "LeftButton" then
                        -- Simulates clicking the quest hyperlink in the chat frame
                        SetItemRef("quest:"..questID..":70", "\124Hquest:"..questID..":70\124h[Quest]\124h", "LeftButton")
                    end
                end)
                
                pin:Show()
                table.insert(activePins, pin)
            end
        end
    end
end

local mapHookFrame = CreateFrame("Frame", nil, WorldMapFrame)
mapHookFrame:RegisterEvent("WORLD_MAP_UPDATE")
mapHookFrame:SetScript("OnEvent", function()
    if WorldMapFrame:IsVisible() then
        RenderMapPins()
    end
end)

-- ==========================================
-- CHAT SCANNER ENGINE
-- ==========================================
local function ScanCurrentZone()
    local currentZoneName = GetRealZoneText() 
    local zoneQuests = AscensionQuestDB[currentZoneName]
    
    if not zoneQuests then
        print("[ZoneQuestTracker] No database entry for Zone: " .. tostring(currentZoneName))
        return
    end

    local playerLevel = UnitLevel("player")
    local playerFactionString = UnitFactionGroup("player") 
    local playerFactionID = (playerFactionString == "Alliance") and 1 or 2

    local missingCount = 0
    print("[ZoneQuestTracker] Missing quests for " .. currentZoneName .. ":")
    
    for questID, coords in pairs(zoneQuests) do
        if not completedQuests[questID] and not ZQT_IgnoreList[questID] and type(coords) == "table" then
            local reqLevel = coords[3] or 1
            local side = coords[4] or 3
            local giverName = coords[5] or "Unknown"
            
            local factionMatch = (side == 3) or (side == playerFactionID)
            local levelMatch = (playerLevel >= reqLevel)
            
            if factionMatch and levelMatch then
                print(" - \124cffffff00\124Hquest:"..questID..":70\124h[Quest: "..questID.."]\124h\124r from " .. tostring(giverName))
                missingCount = missingCount + 1
            end
        end
    end
    
    if missingCount == 0 then
        print("[ZoneQuestTracker] You have completed all tracked quests in this zone!")
    end
end

SLASH_ZQT1 = "/zqt"
SlashCmdList["ZQT"] = function(msg)
    if msg == "scan" then
        ScanCurrentZone()
    elseif msg == "reset" then
        ZQT_IgnoreList = {}
        print("[ZoneQuestTracker] Ignore list cleared.")
        if WorldMapFrame:IsVisible() then RenderMapPins() end
    else
        print("[ZoneQuestTracker] Commands:")
        print("  /zqt scan  - Check missing quests in chat")
        print("  /zqt reset - Clear all ignored quests")
    end
end