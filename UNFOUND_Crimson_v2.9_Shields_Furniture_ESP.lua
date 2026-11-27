--==============================================================
-- UNFOUND ESP | CRIMSON GUI  -  SHIELDS + FURNITURE RECOGNITION / STABILITY REVISION v2.9
-- Crimson interface + incremental LocalScript scanner
-- Preserves v2.7 streaming, location, preset, profile, and visual systems.
-- Adds Furniture/Shields/Unknown recognition, bounded expansion recovery,
-- class reference and refreshed project roadmap pages.
-- World visuals use native Roblox UI primitives and text, not bitmap textures.
--
--   F1       Black-hole close / reopen
--   MINUS    Minimize into a draggable squircle
--   Hooks    Hooks.Master / Hooks.Category / Hooks.Setting
--   API      shared.UnfoundGUI   (see "PUBLIC INTERFACE" at the bottom)
--   Metadata examples:
--     Model:SetAttribute("ShieldType", "Riot Shield")
--     Model:SetAttribute("FurnitureType", "Wardrobe")
--     CollectionService:AddTag(Model, "ESP_RiotShield")
--     CollectionService:AddTag(Model, "ESP_Wardrobe")
--==============================================================

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local TS = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")

--==============================================================
-- SINGLE INSTANCE (safe to re-run the script)
--==============================================================

if shared.UnfoundGUI and shared.UnfoundGUI.Destroy then
    pcall(shared.UnfoundGUI.Destroy)
end

do
    local old = PlayerGui:FindFirstChild("UnfoundCrimsonGUI")

    if old then
        old:Destroy()
    end
end

-- Only global signals (UserInputService / camera) are tracked here.
-- Everything else is destroyed together with the ScreenGui.
local Connections = {}

local function Connect(signal,callback)
    local connection = signal:Connect(callback)
    Connections[#Connections+1] = connection
    return connection
end

--==============================================================
-- THEME
--==============================================================

local T = {
    Background = Color3.fromRGB(10,11,15),
    Panel = Color3.fromRGB(15,17,22),
    Sidebar = Color3.fromRGB(12,14,19),
    Card = Color3.fromRGB(21,24,31),
    Hover = Color3.fromRGB(29,32,41),
    Border = Color3.fromRGB(44,47,57),

    Red = Color3.fromRGB(221,30,48),
    BrightRed = Color3.fromRGB(255,48,65),
    DarkRed = Color3.fromRGB(105,18,30),

    White = Color3.fromRGB(239,240,245),
    Muted = Color3.fromRGB(131,137,151),
    Dim = Color3.fromRGB(79,85,99),

    -- Additions used by the revised interface.
    Track = Color3.fromRGB(48,52,62),
    Knob = Color3.fromRGB(245,245,250),
    KnobOff = Color3.fromRGB(170,175,186),
    Amber = Color3.fromRGB(230,165,80),
    Green = Color3.fromRGB(50,215,115),
    Blue = Color3.fromRGB(80,150,255),
}

local BASE_W = 800
local BASE_H = 530
local HEADER_H = 54
local SIDEBAR_W = 178
local FOOTER_H = 30
local CORNER = 14
local MINI_SIZE = 62
local EDGE_MARGIN = 8

--==============================================================
-- PRESET STORAGE
-- Prefer executor file APIs when available; fall back to `shared` for the
-- current client session. A normal Roblox LocalScript has no file access.
--==============================================================

local PRESET_FILE = "Unfound_Crimson_Preset.json"

local function GetExecutorFunction(name)
    local environments = {}

    pcall(function()
        if type(getgenv) == "function" then
            local environment = getgenv()
            if environment then
                environments[#environments + 1] = environment
            end
        end
    end)

    pcall(function()
        if type(getfenv) == "function" then
            local environment = getfenv(0)
            if environment then
                environments[#environments + 1] = environment
            end
        end
    end)

    pcall(function()
        if _G then
            environments[#environments + 1] = _G
        end
    end)

    for _, environment in ipairs(environments) do
        local ok, value = pcall(function()
            return environment[name]
        end)
        if ok and type(value) == "function" then
            return value
        end
    end
    return nil
end

local function ReadPersistentPreset()
    local read = GetExecutorFunction("readfile")
    if not read then
        return nil, "File storage unavailable; session storage only."
    end

    local isfile = GetExecutorFunction("isfile")
    if isfile then
        local ok, exists = pcall(isfile, PRESET_FILE)
        if not ok or not exists then
            return nil, "No saved preset file found."
        end
    end

    local ok, contents = pcall(read, PRESET_FILE)
    if not ok or type(contents) ~= "string" or contents == "" then
        return nil, "Could not read the preset file."
    end

    local decodeOK, preset = pcall(function()
        return HttpService:JSONDecode(contents)
    end)
    if decodeOK and type(preset) == "table" then
        return preset, "Persistent preset found."
    end
    return nil, "Preset file is invalid JSON."
end

local function WritePersistentPreset(preset)
    local write = GetExecutorFunction("writefile")
    if not write then
        return false, "This environment has no writefile(); saved for this session only."
    end

    local encodeOK, contents = pcall(function()
        return HttpService:JSONEncode(preset)
    end)
    if not encodeOK then
        return false, "Could not encode the preset."
    end

    local writeOK, writeResult = pcall(write, PRESET_FILE, contents)
    if not writeOK or writeResult == false then
        return false, "File write failed: " .. tostring(writeResult)
    end
    return true, "Saved to " .. PRESET_FILE
end

local BootPreset, BootPresetStatus = ReadPersistentPreset()

--==============================================================
-- PREVIEW STATE
--==============================================================

local State = {
    Master = true,

    Categories = {
        Creatures = true,
        Weapons = false,
        Ammo = false,
        Armor = false,
        Shields = false,
        Drinks = false,
        Food = false,
        Medical = false,
        Resources = false,
        Upgrades = false,
        Flames = false,
        Beartraps = false,
        Barricades = false,
        Furniture = false,
        Pallets = false,
        Unknown = false,
    },

    Settings = {
        Names = true,
        Distance = true,
        AlwaysOnTop = true,
        IgnoreFurniture = true,
        LocationText = true,
        LocationMarkers = true,
        LocationXray = true,
        LocationDistance = true,
        LocationLabelSize = 17,
        LocationMaxDistance = 6000,

        -- Previously created lazily by the Entities page.
        HumanoidValidation = true,
        ExcludePlayers = true,

        -- New in this revision.
        MaxDistance = 2000,
        RefreshRate = 8,
        ReducedMotion = false,
        AutoLoadPreset = true,
        PerformanceProfile = "Medium",
        AdaptiveThrottle = true,
        StreamBurstGuard = true,

        -- Visual clarity and workload controls.
        OutlineOnly = false,
        ShowCategory = false,
        HealthBars = false,
        HealthPercentage = false,
        LabelSize = 13,
        LabelOffset = 27,
        FillOpacity = 16,
        MaxLabels = 120,
        MaxHighlights = 120,
        ScanBatchSize = 24,
        ScanDelayMs = 20,
        ScanBudgetMs = 2.5,
        UpdateBatchSize = 40,
    },
}

-- File persistence is supplied by executor file APIs when available. Without
-- those APIs, `shared` remains the fallback for this live client session.
do
    local saved = BootPreset or shared.UnfoundCrimsonPreset
    if type(saved) == "table" then
        shared.UnfoundCrimsonPreset = saved
        State.Settings.AutoLoadPreset = saved.AutoLoad ~= false

        if saved.AutoLoad ~= false then
            if type(saved.Master) == "boolean" then
                State.Master = saved.Master
            end

            if type(saved.Categories) == "table" then
                for name, current in pairs(State.Categories) do
                    local value = saved.Categories[name]
                    if type(value) == "boolean" then
                        State.Categories[name] = value
                    end
                end
                -- One-time compatibility for old presets: the retired Cabinets
                -- toggle maps to the new Furniture toggle, never to a live category.
                if saved.Categories.Furniture == nil and saved.Categories.Cabinets == true then
                    State.Categories.Furniture = true
                end
            end

            if type(saved.Settings) == "table" then
                for name, current in pairs(State.Settings) do
                    if name ~= "AutoLoadPreset" then
                        local value = saved.Settings[name]
                        if type(value) == type(current) then
                            State.Settings[name] = value
                        end
                    end
                end
            end

            State.Settings.MaxDistance = math.clamp(
                tonumber(State.Settings.MaxDistance) or 2000, 50, 5000
            )
            State.Settings.LocationMaxDistance = math.clamp(
                tonumber(State.Settings.LocationMaxDistance) or 6000, 250, 10000
            )
            State.Settings.LocationLabelSize = math.clamp(
                math.floor(tonumber(State.Settings.LocationLabelSize) or 17), 12, 22
            )
            State.Settings.RefreshRate = math.clamp(
                tonumber(State.Settings.RefreshRate) or 8, 1, 30
            )
            State.Settings.LabelSize = math.clamp(
                math.floor(tonumber(State.Settings.LabelSize) or 13), 10, 18
            )
            State.Settings.MaxLabels = math.clamp(
                math.floor(tonumber(State.Settings.MaxLabels) or 120), 30, 160
            )
            State.Settings.MaxHighlights = math.clamp(
                math.floor(tonumber(State.Settings.MaxHighlights) or 120), 20, 160
            )
            State.Settings.ScanBatchSize = math.clamp(
                math.floor(tonumber(State.Settings.ScanBatchSize) or 24), 10, 100
            )
            State.Settings.ScanBudgetMs = math.clamp(
                tonumber(State.Settings.ScanBudgetMs) or 2.5, 1, 8
            )
            State.Settings.ScanDelayMs = math.clamp(
                math.floor(tonumber(State.Settings.ScanDelayMs) or 20), 10, 150
            )
            State.Settings.UpdateBatchSize = math.clamp(
                math.floor(tonumber(State.Settings.UpdateBatchSize) or 40), 10, 80
            )
            State.Settings.LabelOffset = math.clamp(
                math.floor(tonumber(State.Settings.LabelOffset) or 27), 10, 50
            )
            State.Settings.FillOpacity = math.clamp(
                math.floor(tonumber(State.Settings.FillOpacity) or 16), 5, 35
            )
            local profile = State.Settings.PerformanceProfile
            if type(saved.Settings) == "table" and saved.Settings.PerformanceProfile == nil then
                -- Older saved presets did not include a named profile.
                State.Settings.PerformanceProfile = "Custom"
            elseif profile ~= "Light" and profile ~= "Medium" and profile ~= "High"
                and profile ~= "Extreme" and profile ~= "Custom" then
                State.Settings.PerformanceProfile = "Medium"
            end
        end
    end
end

-- Connect these callbacks to the ESP engine later.
local ApplyingPreset = false

local Hooks = {
    Master = function(value) end,
    Category = function(name,value) end,
    Setting = function(name,value) end,
}

-- Filled in at the bottom of the script and published as shared.UnfoundGUI.
local Interface = {
    State = State,
    Hooks = Hooks,
}

--==============================================================
-- REFERENCE DATABASE
--==============================================================

local Categories = {
    {"Creatures","◉",Color3.fromRGB(255,255,255),"Entity detection"},
    {"Weapons","⌁",Color3.fromRGB(235,38,55),"Weapons and melee"},
    {"Ammo","▤",Color3.fromRGB(55,195,255),"Ammunition"},
    {"Armor","⬡",Color3.fromRGB(245,190,45),"Protective gear"},
    {"Shields","◈",Color3.fromRGB(75,145,235),"Riot and defensive shields"},
    {"Drinks","◒",Color3.fromRGB(35,78,165),"Beverages"},
    {"Food","◈",Color3.fromRGB(168,112,68),"Consumables"},
    {"Medical","+ ",Color3.fromRGB(45,205,105),"Medical supplies"},
    {"Resources","◆",Color3.fromRGB(25,175,160),"Materials"},
    {"Upgrades","✧",Color3.fromRGB(165,95,245),"Equipment"},
    {"Flames","♨",Color3.fromRGB(255,170,55),"Fire"},
    {"Beartraps","⌑",Color3.fromRGB(240,82,45),"Traps"},
    {"Barricades","▥",Color3.fromRGB(145,153,166),"Defenses"},
    {"Furniture","▣",Color3.fromRGB(105,185,215),"Wardrobes, closets, lockers and storage furniture"},
    {"Pallets","▤",Color3.fromRGB(190,145,105),"Wooden and cargo pallets"},
    {"Unknown","?",Color3.fromRGB(165,165,180),"Marked but not yet classified objects"},
}

local Entities = {
    "Infected","Skinwalker","Watcher","Husk","Bacteria",
    "Unknown","Swarmling","Arachia","Broodmother","Worker","E-06",
}

local Events = {
    "Crimson Hours","Mutated Forms","Lights Out",
    "Extermination Order","Bloodhunt","Forehead Growth",
}

local Locations = {
    "Industrial Zone","Concrete Zone","Crooked Pillar Room",
    "House","House Inside","Ramps","Small Pillars",
    "Sparta Hole","Staircase","Stop Hole","The Holes",
    "The Middle","The Black Pillars","Windowed Room",
    "Parking Lot",
}

local CategoryColor = {}

for _,entry in ipairs(Categories) do
    CategoryColor[entry[1]] = entry[3]
end

--==============================================================
-- HELPERS
--==============================================================

local function New(class,parent,props)
    local object = Instance.new(class)

    for key,value in pairs(props or {}) do
        object[key] = value
    end

    object.Parent = parent
    return object
end

local function Corner(parent,radius)
    return New("UICorner",parent,{
        CornerRadius = UDim.new(0,radius)
    })
end

local function Stroke(parent,color,thickness,transparency)
    return New("UIStroke",parent,{
        Color = color,
        Thickness = thickness or 1,
        Transparency = transparency or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    })
end

local function Pad(parent,top,bottom,left,right)
    return New("UIPadding",parent,{
        PaddingTop = UDim.new(0,top),
        PaddingBottom = UDim.new(0,bottom),
        PaddingLeft = UDim.new(0,left),
        PaddingRight = UDim.new(0,right),
    })
end

-- Monotonic layout order: elements appear in the order they are created.
local layoutCounter = 0

local function Next()
    layoutCounter += 1
    return layoutCounter
end

local function IsPointerDown(input)
    return input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch
end

local function IsPointerMove(input)
    return input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch
end

--==============================================================
-- TWEEN REGISTRY
-- A new tween on a property cancels the running tween on that
-- same property, so hover / press / transition tweens never fight.
--==============================================================

local Active = setmetatable({},{__mode = "k"})

local function StopTweens(object)
    local slots = Active[object]

    if not slots then
        return
    end

    for property,tween in pairs(slots) do
        slots[property] = nil
        tween:Cancel()
    end
end

local function MakeTween(object,duration,style,properties,direction)
    local slots = Active[object]

    if not slots then
        slots = {}
        Active[object] = slots
    end

    for property in pairs(properties) do
        local running = slots[property]

        if running then
            slots[property] = nil
            running:Cancel()
        end
    end

    local tween = TS:Create(
        object,
        TweenInfo.new(
            duration,
            style or Enum.EasingStyle.Quart,
            direction or Enum.EasingDirection.Out
        ),
        properties
    )

    for property in pairs(properties) do
        slots[property] = tween
    end

    tween:Play()
    return tween
end

local function Text(parent,value,size,color,bold,wrap)
    return New("TextLabel",parent,{
        BackgroundTransparency = 1,
        Text = value,
        TextSize = size,
        TextColor3 = color,
        Font = bold and Enum.Font.GothamBold
            or Enum.Font.GothamMedium,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center,
        TextWrapped = wrap == true,
        TextTruncate = wrap and Enum.TextTruncate.None
            or Enum.TextTruncate.AtEnd,
    })
end

-- Hover / press feedback for a TextButton. The button must be anchored
-- at its centre so that the press scale shrinks around the middle.
local function Feel(face,normal,hover,onEnter,onLeave)
    local scale = New("UIScale",face,{
        Scale = 1,
    })

    face.MouseEnter:Connect(function()
        MakeTween(face,0.12,Enum.EasingStyle.Quad,{
            BackgroundColor3 = hover,
        })

        if onEnter then
            onEnter()
        end
    end)

    face.MouseLeave:Connect(function()
        MakeTween(face,0.14,Enum.EasingStyle.Quad,{
            BackgroundColor3 = normal,
        })

        MakeTween(scale,0.12,Enum.EasingStyle.Quad,{
            Scale = 1,
        })

        if onLeave then
            onLeave()
        end
    end)

    face.InputBegan:Connect(function(input)
        if IsPointerDown(input) then
            MakeTween(scale,0.07,Enum.EasingStyle.Quad,{
                Scale = 0.94,
            })
        end
    end)

    face.InputEnded:Connect(function(input)
        if IsPointerDown(input) then
            MakeTween(scale,0.2,Enum.EasingStyle.Back,{
                Scale = 1,
            })
        end
    end)

    return scale
end

--==============================================================
-- ICONS (drawn from primitives - no external assets needed)
--==============================================================

local IconShapes = {}

IconShapes.dashboard = function(P)
    P(0.29,0.29,0.38,0.38,{round = 0.22})
    P(0.71,0.29,0.38,0.38,{round = 0.22})
    P(0.29,0.71,0.38,0.38,{round = 0.22})
    P(0.71,0.71,0.38,0.38,{round = 0.22})
end

IconShapes.scanner = function(P)
    P(0.5,0.5,0.76,0.76,{hollow = true,round = 0.5})
    P(0.5,0.5,0.2,0.2,{round = 0.5})
    P(0.64,0.36,0.34,0.08,{rot = -45,round = 0.5})
end

IconShapes.entities = function(P)
    P(0.5,0.3,0.3,0.3,{round = 0.5})
    P(0.5,0.76,0.66,0.36,{round = 0.5})
end

IconShapes.events = function(P)
    P(0.5,0.5,0.78,0.78,{hollow = true,round = 0.5})
    P(0.5,0.35,0.09,0.3,{round = 0.5})
    P(0.62,0.5,0.28,0.09,{round = 0.5})
end

IconShapes.locations = function(P)
    P(0.5,0.4,0.52,0.52,{hollow = true,round = 0.5,thick = 1.8})
    P(0.5,0.4,0.16,0.16,{round = 0.5})
    P(0.5,0.74,0.2,0.2,{rot = 45,round = 0.1})
end

IconShapes.settings = function(P)
    P(0.5,0.22,0.84,0.08,{round = 0.5})
    P(0.5,0.5,0.84,0.08,{round = 0.5})
    P(0.5,0.78,0.84,0.08,{round = 0.5})
    P(0.7,0.22,0.26,0.26,{round = 0.5})
    P(0.3,0.5,0.26,0.26,{round = 0.5})
    P(0.62,0.78,0.26,0.26,{round = 0.5})
end

IconShapes.creatures = function(P)
    P(0.5,0.5,0.9,0.52,{hollow = true,round = 0.5})
    P(0.5,0.5,0.24,0.24,{round = 0.5})
end

IconShapes.weapons = function(P)
    P(0.57,0.43,0.74,0.12,{rot = -45,round = 0.5})
    P(0.38,0.62,0.34,0.1,{rot = 45,round = 0.5})
    P(0.26,0.74,0.13,0.13,{round = 0.5})
end

IconShapes.ammo = function(P)
    P(0.32,0.44,0.24,0.6,{round = 0.5})
    P(0.68,0.44,0.24,0.6,{round = 0.5})
    P(0.5,0.84,0.8,0.1,{round = 0.4})
end

IconShapes.armor = function(P)
    P(0.5,0.36,0.66,0.5,{round = 0.2})
    P(0.5,0.62,0.46,0.46,{rot = 45,round = 0.08})
end

IconShapes.drinks = function(P)
    P(0.42,0.5,0.46,0.66,{round = 0.14})
    P(0.76,0.48,0.24,0.32,{hollow = true,round = 0.5})
end

IconShapes.food = function(P)
    P(0.5,0.6,0.62,0.6,{round = 0.5})
    P(0.52,0.22,0.07,0.2,{rot = 15,round = 0.5})
    P(0.68,0.2,0.22,0.12,{rot = -20,round = 0.5})
end

IconShapes.medical = function(P)
    P(0.5,0.5,0.76,0.24,{round = 0.2})
    P(0.5,0.5,0.24,0.76,{round = 0.2})
end

IconShapes.resources = function(P)
    P(0.5,0.5,0.56,0.56,{hollow = true,rot = 45,round = 0.08})
    P(0.5,0.5,0.26,0.26,{rot = 45,round = 0.08})
end

IconShapes.upgrades = function(P)
    P(0.35,0.36,0.44,0.1,{rot = -45,round = 0.5})
    P(0.65,0.36,0.44,0.1,{rot = 45,round = 0.5})
    P(0.35,0.64,0.44,0.1,{rot = -45,round = 0.5})
    P(0.65,0.64,0.44,0.1,{rot = 45,round = 0.5})
end

IconShapes.flames = function(P)
    P(0.5,0.62,0.56,0.56,{round = 0.5})
    P(0.5,0.4,0.3,0.3,{rot = 45,round = 0.08})
end

IconShapes.beartraps = function(P)
    P(0.5,0.5,0.76,0.76,{hollow = true,round = 0.5})
    P(0.5,0.5,0.76,0.09,{round = 0.5})
    P(0.34,0.5,0.07,0.3,{round = 0.5})
    P(0.66,0.5,0.07,0.3,{round = 0.5})
end

IconShapes.barricades = function(P)
    P(0.22,0.5,0.14,0.78,{round = 0.2})
    P(0.5,0.5,0.14,0.78,{round = 0.2})
    P(0.78,0.5,0.14,0.78,{round = 0.2})
    P(0.5,0.34,0.92,0.1,{round = 0.3})
    P(0.5,0.68,0.92,0.1,{round = 0.3})
end

IconShapes.furniture = function(P)
    P(0.5,0.5,0.68,0.84,{hollow = true,round = 0.08,thick = 1.7})
    P(0.5,0.36,0.56,0.07,{round = 0.3})
    P(0.5,0.65,0.56,0.07,{round = 0.3})
    P(0.72,0.5,0.06,0.13,{round = 0.5})
end

IconShapes.shields = function(P)
    P(0.5,0.48,0.72,0.78,{hollow = true,round = 0.2,thick = 1.8})
    P(0.5,0.42,0.08,0.48,{round = 0.5})
    P(0.5,0.42,0.42,0.08,{round = 0.5})
end

IconShapes.unknown = function(P)
    P(0.5,0.5,0.72,0.72,{hollow = true,round = 0.5,thick = 1.8})
    P(0.5,0.38,0.08,0.3,{round = 0.5})
    P(0.5,0.68,0.09,0.09,{round = 0.5})
end

IconShapes.classes = function(P)
    P(0.5,0.5,0.72,0.72,{hollow = true,rot = 45,round = 0.08,thick = 1.8})
    P(0.5,0.5,0.28,0.28,{round = 0.08})
end

IconShapes.roadmap = function(P)
    P(0.22,0.5,0.1,0.68,{round = 0.4})
    P(0.5,0.5,0.1,0.68,{round = 0.4})
    P(0.78,0.5,0.1,0.68,{round = 0.4})
    P(0.36,0.28,0.3,0.08,{rot = 25,round = 0.5})
    P(0.64,0.72,0.3,0.08,{rot = 25,round = 0.5})
end

IconShapes.pallets = function(P)
    P(0.5,0.27,0.82,0.14,{round = 0.2})
    P(0.5,0.5,0.82,0.14,{round = 0.2})
    P(0.5,0.73,0.82,0.14,{round = 0.2})
    P(0.3,0.86,0.16,0.13,{round = 0.2})
    P(0.7,0.86,0.16,0.13,{round = 0.2})
end

IconShapes.minimize = function(P)
    P(0.5,0.5,0.72,0.12,{round = 0.5})
end

IconShapes.close = function(P)
    P(0.5,0.5,0.84,0.12,{rot = 45,round = 0.5})
    P(0.5,0.5,0.84,0.12,{rot = -45,round = 0.5})
end

IconShapes.chevron = function(P)
    P(0.34,0.5,0.5,0.12,{rot = 45,round = 0.5})
    P(0.66,0.5,0.5,0.12,{rot = -45,round = 0.5})
end

local function Icon(parent,kind,color,size)
    local holder = New("Frame",parent,{
        Name = "Icon",
        BackgroundTransparency = 1,
        Size = UDim2.fromOffset(size,size),
    })

    local parts = {}

    local function P(x,y,w,h,opt)
        opt = opt or {}

        local piece = New("Frame",holder,{
            AnchorPoint = Vector2.new(0.5,0.5),
            Position = UDim2.fromScale(x,y),
            Size = UDim2.fromScale(w,h),
            BackgroundColor3 = color,
            BackgroundTransparency = opt.hollow and 1 or 0,
            BorderSizePixel = 0,
            Rotation = opt.rot or 0,
        })

        if opt.round then
            New("UICorner",piece,{
                CornerRadius = UDim.new(opt.round,0),
            })
        end

        local outline

        if opt.hollow then
            outline = New("UIStroke",piece,{
                Color = color,
                Thickness = opt.thick or 1.5,
                ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
            })
        end

        parts[#parts+1] = {
            Piece = piece,
            Outline = outline,
        }
    end

    local build = IconShapes[kind]

    if build then
        build(P)
    end

    local api = {
        Frame = holder,
    }

    function api.SetColor(newColor,animate)
        for _,part in ipairs(parts) do
            local target = part.Outline or part.Piece
            local property = part.Outline and "Color" or "BackgroundColor3"

            if animate then
                MakeTween(target,0.16,Enum.EasingStyle.Quad,{
                    [property] = newColor,
                })
            else
                StopTweens(target)
                target[property] = newColor
            end
        end
    end

    return api
end

local function Logo(parent,size)
    local box = New("Frame",parent,{
        Name = "Logo",
        Size = UDim2.fromOffset(size,size),
        BackgroundColor3 = T.Red,
        BorderSizePixel = 0,
    })

    Corner(box,math.floor(size*0.3))
    Stroke(box,T.BrightRed,1,0.45)

    local letter = Text(box,"U",math.floor(size*0.56),Color3.new(1,1,1),true)
    letter.Size = UDim2.fromScale(1,1)
    letter.TextXAlignment = Enum.TextXAlignment.Center

    return box
end

--==============================================================
-- SCREEN GUI
--==============================================================

local GUI = New("ScreenGui",PlayerGui,{
    Name = "UnfoundCrimsonGUI",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    DisplayOrder = 100,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})

--==============================================================
-- SCREEN BOUNDS
--==============================================================

local function Viewport()
    local camera = Workspace.CurrentCamera
    local view = camera and camera.ViewportSize

    if not view or view.X < 200 or view.Y < 200 then
        return Vector2.new(1280,720)
    end

    return view
end

local function FitScale()
    local view = Viewport()

    return math.clamp(
        math.min(
            1,
            (view.X-24)/BASE_W,
            (view.Y-24)/BASE_H
        ),
        0.35,
        1
    )
end

local function ClampAxis(value,half,limit)
    local low = half+EDGE_MARGIN
    local high = limit-half-EDGE_MARGIN

    if low > high then
        return limit/2
    end

    return math.clamp(value,low,high)
end

local function ClampCenter(x,y,halfW,halfH)
    local view = Viewport()

    return ClampAxis(x,halfW,view.X),
        ClampAxis(y,halfH,view.Y)
end

--==============================================================
-- MAIN WINDOW SHELL
-- Main is centre-anchored so rotation and scaling pivot on the
-- middle of the window, which the black-hole effect relies on.
--==============================================================

local CornerList = {}
local Fades = {}

local function Ring(parent,color,thickness,transparency,radius,fade)
    local frame = New("Frame",parent,{
        Name = "Ring",
        Size = UDim2.fromScale(1,1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
    })

    local corner = Corner(frame,radius)
    local stroke = Stroke(frame,color,thickness,transparency)

    if fade then
        CornerList[#CornerList+1] = corner

        Fades[#Fades+1] = {
            Stroke = stroke,
            Base = transparency,
        }
    end

    return frame,stroke
end

local Main = New("Frame",GUI,{
    Name = "MainWindow",
    AnchorPoint = Vector2.new(0.5,0.5),
    Position = UDim2.fromOffset(640,360),
    Size = UDim2.fromOffset(BASE_W,BASE_H),
    BackgroundColor3 = T.Background,
    BorderSizePixel = 0,
    Visible = true,
})

local MainCorner = Corner(Main,CORNER)
CornerList[#CornerList+1] = MainCorner

local UIScale = New("UIScale",Main,{
    Scale = 1,
})

-- Soft shadow: stacked hollow strokes, so nothing covers the window.
Ring(Main,Color3.new(0,0,0),22,0.94,CORNER,true)
Ring(Main,Color3.new(0,0,0),14,0.9,CORNER,true)
Ring(Main,Color3.new(0,0,0),8,0.84,CORNER,true)

-- Crimson glow.
Ring(Main,T.Red,12,0.94,CORNER,true)
Ring(Main,T.Red,6,0.88,CORNER,true)
Ring(Main,T.Red,3,0.76,CORNER,true)

local Surface = New("CanvasGroup",Main,{
    Name = "Surface",
    Size = UDim2.fromScale(1,1),
    BackgroundTransparency = 1,
    GroupTransparency = 0,
})

CornerList[#CornerList+1] = Corner(Surface,CORNER)

-- Fixed-size layout root. It stays centred inside Surface, so when the
-- window narrows during the close animation the content is clipped
-- evenly from both sides instead of sliding out of one edge.
local Content = New("Frame",Surface,{
    Name = "Content",
    AnchorPoint = Vector2.new(0.5,0.5),
    Position = UDim2.fromScale(0.5,0.5),
    Size = UDim2.fromOffset(BASE_W,BASE_H),
    BackgroundTransparency = 1,
})

-- Crisp crimson edge, drawn above everything else.
Ring(Main,T.Red,1.5,0.1,CORNER,true)

local function SetCorners(radius,duration,style,direction)
    for _,corner in ipairs(CornerList) do
        if duration and duration > 0 then
            MakeTween(corner,duration,style,{
                CornerRadius = UDim.new(0,radius),
            },direction)
        else
            StopTweens(corner)
            corner.CornerRadius = UDim.new(0,radius)
        end
    end
end

local function FadeChrome(duration)
    for _,item in ipairs(Fades) do
        MakeTween(item.Stroke,duration,Enum.EasingStyle.Quad,{
            Transparency = 1,
        })
    end
end

local function ShowChrome(duration)
    for _,item in ipairs(Fades) do
        MakeTween(item.Stroke,duration,Enum.EasingStyle.Quad,{
            Transparency = item.Base,
        })
    end
end

local function HideChromeInstantly()
    for _,item in ipairs(Fades) do
        StopTweens(item.Stroke)
        item.Stroke.Transparency = 1
    end
end

local function ResetChrome()
    for _,item in ipairs(Fades) do
        StopTweens(item.Stroke)
        item.Stroke.Transparency = item.Base
    end
end

--==============================================================
-- WINDOW POSITION
--==============================================================

local WinCenter = Vector2.new(640,360)

local function WindowHalf(scale)
    return BASE_W*scale/2,BASE_H*scale/2
end

local function SetWindowCenter(x,y)
    local halfW,halfH = WindowHalf(UIScale.Scale)

    x,y = ClampCenter(x,y,halfW,halfH)

    WinCenter = Vector2.new(x,y)
    Main.Position = UDim2.fromOffset(x,y)
end

local function ResetMainVisuals()
    StopTweens(Main)
    StopTweens(UIScale)
    StopTweens(Surface)

    Main.Rotation = 0
    Main.Size = UDim2.fromOffset(BASE_W,BASE_H)

    UIScale.Scale = FitScale()
    Surface.GroupTransparency = 0

    SetCorners(CORNER)
    ResetChrome()
end

--==============================================================
-- SHARED COMPONENTS USED BY THE CHROME
--==============================================================

local function StatusPill(parent,width,height)
    local pill = New("Frame",parent,{
        Size = UDim2.fromOffset(width,height),
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
    })

    Corner(pill,math.floor(height/2))
    Stroke(pill,T.Border,1,0.35)

    local dot = New("Frame",pill,{
        AnchorPoint = Vector2.new(0,0.5),
        Position = UDim2.new(0,11,0.5,0),
        Size = UDim2.fromOffset(7,7),
        BackgroundColor3 = T.Amber,
        BorderSizePixel = 0,
    })

    Corner(dot,7)

    local label = Text(pill,"UI PREVIEW",10,T.Muted,true)
    label.Position = UDim2.fromOffset(25,0)
    label.Size = UDim2.new(1,-30,1,0)

    local api = {
        Frame = pill,
    }

    function api.Set(connected,value)
        label.Text = value

        MakeTween(dot,0.2,Enum.EasingStyle.Quad,{
            BackgroundColor3 = connected and T.Green or T.Amber,
        })

        MakeTween(label,0.2,Enum.EasingStyle.Quad,{
            TextColor3 = connected and T.White or T.Muted,
        })
    end

    return api
end

local function HeaderButton(parent,kind,rightOffset,hoverColor)
    local holder = New("Frame",parent,{
        AnchorPoint = Vector2.new(1,0.5),
        Position = UDim2.new(1,-rightOffset,0.5,0),
        Size = UDim2.fromOffset(30,30),
        BackgroundTransparency = 1,
    })

    local face = New("TextButton",holder,{
        AnchorPoint = Vector2.new(0.5,0.5),
        Position = UDim2.fromScale(0.5,0.5),
        Size = UDim2.fromScale(1,1),
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
    })

    Corner(face,8)
    Stroke(face,T.Border,1,0.45)

    local icon = Icon(face,kind,T.Muted,14)
    icon.Frame.AnchorPoint = Vector2.new(0.5,0.5)
    icon.Frame.Position = UDim2.fromScale(0.5,0.5)

    Feel(
        face,
        T.Card,
        hoverColor,
        function()
            icon.SetColor(T.White,true)
        end,
        function()
            icon.SetColor(T.Muted,true)
        end
    )

    return face
end

--==============================================================
-- HEADER
--==============================================================

local Header = New("Frame",Content,{
    Name = "Header",
    Size = UDim2.new(1,0,0,HEADER_H),
    BackgroundColor3 = T.Panel,
    BorderSizePixel = 0,
})

New("Frame",Header,{
    Position = UDim2.new(0,0,1,-1),
    Size = UDim2.new(1,0,0,1),
    BackgroundColor3 = T.Border,
    BorderSizePixel = 0,
})

local Brand = Logo(Header,32)
Brand.Position = UDim2.fromOffset(18,11)

local BrandTitle = Text(Header,"UNFOUND",15,T.White,true)
BrandTitle.Position = UDim2.fromOffset(60,9)
BrandTitle.Size = UDim2.fromOffset(150,20)

local BrandSubtitle = Text(
    Header,
    "ADVANCED ESP INTERFACE",
    10,
    T.Muted,
    false
)

BrandSubtitle.Position = UDim2.fromOffset(61,29)
BrandSubtitle.Size = UDim2.fromOffset(200,14)

-- Created after the brand labels so it sits on top of them.
local DragHandle = New("TextButton",Header,{
    Name = "DragHandle",
    Size = UDim2.new(1,-266,1,0),
    BackgroundTransparency = 1,
    Text = "",
    AutoButtonColor = false,
})

local HeaderPill = StatusPill(Header,118,24)
HeaderPill.Frame.AnchorPoint = Vector2.new(1,0.5)
HeaderPill.Frame.Position = UDim2.new(1,-136,0.5,0)

local KeyHint = New("Frame",Header,{
    AnchorPoint = Vector2.new(1,0.5),
    Position = UDim2.new(1,-88,0.5,0),
    Size = UDim2.fromOffset(40,24),
    BackgroundColor3 = T.Card,
    BorderSizePixel = 0,
})

Corner(KeyHint,6)
Stroke(KeyHint,T.Border,1,0.35)

local F1Label = Text(KeyHint,"F1",11,T.Muted,true)
F1Label.Size = UDim2.fromScale(1,1)
F1Label.TextXAlignment = Enum.TextXAlignment.Center

local Minimize = HeaderButton(Header,"minimize",50,T.Hover)
local Close = HeaderButton(Header,"close",14,Color3.fromRGB(88,26,36))

--==============================================================
-- SIDEBAR
--==============================================================

local Sidebar = New("Frame",Content,{
    Name = "Sidebar",
    Position = UDim2.fromOffset(0,HEADER_H),
    Size = UDim2.new(0,SIDEBAR_W,1,-HEADER_H),
    BackgroundColor3 = T.Sidebar,
    BorderSizePixel = 0,
})

New("Frame",Sidebar,{
    Position = UDim2.new(1,-1,0,0),
    Size = UDim2.new(0,1,1,0),
    BackgroundColor3 = T.Border,
    BorderSizePixel = 0,
})

local SidebarHeading = Text(Sidebar,"WORKSPACE",10,T.Dim,true)
SidebarHeading.Position = UDim2.fromOffset(20,14)
SidebarHeading.Size = UDim2.fromOffset(120,18)

local Navigation = {
    {"Dashboard","⌂"},
    {"Scanner","◎"},
    {"Entities","◉"},
    {"Events","◷"},
    {"Locations","⌖"},
    {"Utilities","⌁"},
    {"Classes","✦"},
    {"Roadmap","☷"},
    {"Settings","⚙"},
}

local Pages = {}
local NavButtons = {}

local NAV_TOP = 38
local NAV_STEP = 40
local NAV_H = 34

-- Sliding selection highlight with a faint crimson light.
local Highlight = New("Frame",Sidebar,{
    Name = "Highlight",
    Position = UDim2.fromOffset(10,NAV_TOP),
    Size = UDim2.new(1,-20,0,NAV_H),
    BackgroundColor3 = T.Hover,
    BorderSizePixel = 0,
    Visible = false,
})

Corner(Highlight,8)

local HighlightLight = New("Frame",Highlight,{
    Size = UDim2.fromScale(1,1),
    BackgroundColor3 = T.Red,
    BorderSizePixel = 0,
})

Corner(HighlightLight,8)

New("UIGradient",HighlightLight,{
    Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0,0.76),
        NumberSequenceKeypoint.new(1,1),
    }),
})

local HighlightBar = New("Frame",Highlight,{
    Position = UDim2.fromOffset(0,9),
    Size = UDim2.fromOffset(3,20),
    BackgroundColor3 = T.BrightRed,
    BorderSizePixel = 0,
})

Corner(HighlightBar,3)

--==============================================================
-- SIDEBAR FOOTER (status card)
--==============================================================

local SidebarFooter = New("Frame",Sidebar,{
    Position = UDim2.new(0,12,1,-62),
    Size = UDim2.new(1,-24,0,50),
    BackgroundColor3 = T.Card,
    BorderSizePixel = 0,
})

Corner(SidebarFooter,8)
Stroke(SidebarFooter,T.Border,1,0.5)

local FooterDot = New("Frame",SidebarFooter,{
    Position = UDim2.fromOffset(12,15),
    Size = UDim2.fromOffset(8,8),
    BackgroundColor3 = T.Amber,
    BorderSizePixel = 0,
})

Corner(FooterDot,8)

local FooterTitle = Text(SidebarFooter,"UNFOUND build 2.9",11,T.White,true)
FooterTitle.Position = UDim2.fromOffset(28,8)
FooterTitle.Size = UDim2.new(1,-34,0,16)

local FooterText = Text(SidebarFooter,"Scanner not connected",10,T.Muted,false)
FooterText.Position = UDim2.fromOffset(28,26)
FooterText.Size = UDim2.new(1,-34,0,15)

--==============================================================
-- FOOTER STRIP
--==============================================================

local FooterBar = New("Frame",Content,{
    Name = "FooterBar",
    Position = UDim2.new(0,SIDEBAR_W,1,-FOOTER_H),
    Size = UDim2.new(1,-SIDEBAR_W,0,FOOTER_H),
    BackgroundColor3 = T.Panel,
    BorderSizePixel = 0,
})

New("Frame",FooterBar,{
    Size = UDim2.new(1,0,0,1),
    BackgroundColor3 = T.Border,
    BorderSizePixel = 0,
})

local FooterHint = Text(
    FooterBar,
    "Drag the title bar to move the window. F1 hides or shows it.",
    11,
    T.Dim,
    false
)

FooterHint.Position = UDim2.fromOffset(18,0)
FooterHint.Size = UDim2.new(1,-230,1,0)

local FooterCount = Text(FooterBar,"0 of 16 categories on",11,T.Muted,true)
FooterCount.AnchorPoint = Vector2.new(1,0)
FooterCount.Position = UDim2.new(1,-16,0,0)
FooterCount.Size = UDim2.fromOffset(200,FOOTER_H)
FooterCount.TextXAlignment = Enum.TextXAlignment.Right

--==============================================================
-- PAGE HOLDER
--==============================================================

local PageHolder = New("Frame",Content,{
    Name = "PageHolder",
    Position = UDim2.fromOffset(SIDEBAR_W+18,HEADER_H+14),
    Size = UDim2.new(1,-(SIDEBAR_W+18+14),1,-(HEADER_H+14+FOOTER_H+8)),
    BackgroundTransparency = 1,
    ClipsDescendants = true,
})

for _,entry in ipairs(Navigation) do
    local name = entry[1]

    local group = New("CanvasGroup",PageHolder,{
        Name = name.."Group",
        Size = UDim2.fromScale(1,1),
        Position = UDim2.fromOffset(0,0),
        BackgroundTransparency = 1,
        GroupTransparency = 0,
        Visible = false,
    })

    local page = New("ScrollingFrame",group,{
        Name = name.."Page",
        Size = UDim2.fromScale(1,1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = T.Red,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(),
    })

    New("UIListLayout",page,{
        Padding = UDim.new(0,12),
        SortOrder = Enum.SortOrder.LayoutOrder,
    })

    Pad(page,2,16,0,8)

    Pages[name] = {
        Group = group,
        Scroll = page,
    }
end

--==============================================================
-- SHARED WINDOW STATE (declared early so components can use it)
--==============================================================

local busy = false
local minimized = false
local windowOpen = true

local BlackHoleClose
local BlackHoleOpen
local MinimizeWindow
local RestoreWindow
local CenterWindow
local RefreshOverview

-- One drag record shared by the window, the squircle and sliders.
-- A single InputChanged / InputEnded connection serves all of them.
local Drag = {
    Kind = nil,
    Input = nil,
    Start = Vector2.new(0,0),
    Origin = Vector2.new(0,0),
    Moved = false,
    Slider = nil,
    Scroll = nil,
}

local function BeginDrag(kind,input,origin)
    Drag.Kind = kind
    Drag.Input = input
    Drag.Start = Vector2.new(input.Position.X,input.Position.Y)
    Drag.Origin = origin or Vector2.new(0,0)
    Drag.Moved = false
end

local function EndDrag()
    if Drag.Slider then
        Drag.Slider.Release()
    end

    if Drag.Scroll then
        Drag.Scroll.ScrollingEnabled = true
    end

    Drag.Kind = nil
    Drag.Input = nil
    Drag.Slider = nil
    Drag.Scroll = nil
    Drag.Moved = false
end

--==============================================================
-- PAGE TRANSITION
--==============================================================

local currentPage = nil
local pageToken = 0

local function SelectPage(name,instant)
    if currentPage == name then
        return
    end

    pageToken += 1

    local token = pageToken
    local previous = currentPage
    local reduced = State.Settings.ReducedMotion
    local target = Pages[name]

    currentPage = name

    for pageName,page in pairs(Pages) do
        if pageName ~= name and pageName ~= previous then
            StopTweens(page.Group)
            page.Group.Visible = false
        end
    end

    if previous then
        local old = Pages[previous]

        MakeTween(old.Group,0.12,Enum.EasingStyle.Quad,{
            GroupTransparency = 1,
            Position = UDim2.fromOffset(reduced and 0 or -12,0),
        })

        task.delay(0.13,function()
            if pageToken == token then
                old.Group.Visible = false
            end
        end)
    end

    target.Scroll.CanvasPosition = Vector2.new(0,0)
    target.Group.Visible = true

    if instant then
        StopTweens(target.Group)
        target.Group.GroupTransparency = 0
        target.Group.Position = UDim2.fromOffset(0,0)
    else
        target.Group.Position = UDim2.fromOffset(reduced and 0 or 14,0)
        target.Group.GroupTransparency = 1

        MakeTween(target.Group,0.24,Enum.EasingStyle.Quart,{
            GroupTransparency = 0,
            Position = UDim2.fromOffset(0,0),
        })
    end

    for tabName,data in pairs(NavButtons) do
        local selected = tabName == name

        data.Selected = selected
        data.Icon.SetColor(selected and T.BrightRed or T.Muted,true)

        MakeTween(data.Label,0.16,Enum.EasingStyle.Quad,{
            TextColor3 = selected and T.White or T.Muted,
        })

        MakeTween(data.Button,0.12,Enum.EasingStyle.Quad,{
            BackgroundTransparency = 1,
        })
    end

    local goal = UDim2.fromOffset(
        10,
        NAV_TOP+(NavButtons[name].Index-1)*NAV_STEP
    )

    if instant or not Highlight.Visible then
        StopTweens(Highlight)
        Highlight.Position = goal
        Highlight.Visible = true
    else
        MakeTween(Highlight,0.3,Enum.EasingStyle.Quart,{
            Position = goal,
        })
    end

    if target.OnShow then
        target.OnShow()
    end
end

--==============================================================
-- NAVIGATION BUTTONS
--==============================================================

for index,entry in ipairs(Navigation) do
    local name = entry[1]

    local button = New("TextButton",Sidebar,{
        Name = name.."Button",
        Position = UDim2.fromOffset(10,NAV_TOP+(index-1)*NAV_STEP),
        Size = UDim2.new(1,-20,0,NAV_H),
        BackgroundColor3 = T.Hover,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
    })

    Corner(button,8)

    local icon = Icon(button,string.lower(name),T.Muted,16)
    icon.Frame.Position = UDim2.fromOffset(16,11)

    local label = Text(button,name,12,T.Muted,true)
    label.Position = UDim2.fromOffset(46,0)
    label.Size = UDim2.new(1,-52,1,0)

    local data = {
        Button = button,
        Icon = icon,
        Label = label,
        Index = index,
        Selected = false,
    }

    NavButtons[name] = data

    button.MouseEnter:Connect(function()
        if not data.Selected then
            MakeTween(button,0.12,Enum.EasingStyle.Quad,{
                BackgroundTransparency = 0.55,
            })

            MakeTween(label,0.12,Enum.EasingStyle.Quad,{
                TextColor3 = T.White,
            })
        end
    end)

    button.MouseLeave:Connect(function()
        if not data.Selected then
            MakeTween(button,0.14,Enum.EasingStyle.Quad,{
                BackgroundTransparency = 1,
            })

            MakeTween(label,0.14,Enum.EasingStyle.Quad,{
                TextColor3 = T.Muted,
            })
        end
    end)

    button.Activated:Connect(function()
        SelectPage(name)
    end)
end

--==============================================================
-- LAYOUT COMPONENTS
--==============================================================

local function PageHeader(parent,title,subtitle)
    local frame = New("Frame",parent,{
        Size = UDim2.new(1,0,0,48),
        BackgroundTransparency = 1,
        LayoutOrder = Next(),
    })

    local heading = Text(frame,title,19,T.White,true)
    heading.Size = UDim2.new(1,0,0,26)

    local sub = Text(frame,subtitle,12,T.Muted,false)
    sub.Position = UDim2.fromOffset(0,28)
    sub.Size = UDim2.new(1,0,0,18)

    return frame
end

local function Section(parent,title,subtitle)
    local frame = New("Frame",parent,{
        Name = (title:gsub("%W","")).."Section",
        Size = UDim2.new(1,0,0,0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = T.Panel,
        BorderSizePixel = 0,
        LayoutOrder = Next(),
    })

    Corner(frame,10)
    Stroke(frame,T.Border,1,0.35)
    Pad(frame,14,14,14,14)

    New("UIListLayout",frame,{
        Padding = UDim.new(0,10),
        SortOrder = Enum.SortOrder.LayoutOrder,
    })

    local head = New("Frame",frame,{
        Size = UDim2.new(1,0,0,subtitle and 40 or 20),
        BackgroundTransparency = 1,
        LayoutOrder = Next(),
    })

    local heading = Text(head,string.upper(title),12,T.White,true)
    heading.Size = UDim2.new(1,-190,0,20)

    local actions = New("Frame",head,{
        AnchorPoint = Vector2.new(1,0),
        Position = UDim2.new(1,0,0,-2),
        Size = UDim2.fromOffset(0,24),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundTransparency = 1,
    })

    New("UIListLayout",actions,{
        FillDirection = Enum.FillDirection.Horizontal,
        HorizontalAlignment = Enum.HorizontalAlignment.Right,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        Padding = UDim.new(0,6),
        SortOrder = Enum.SortOrder.LayoutOrder,
    })

    if subtitle then
        local description = Text(head,subtitle,11,T.Muted,false)
        description.Position = UDim2.fromOffset(0,22)
        description.Size = UDim2.new(1,0,0,16)
    end

    return frame,actions
end

local function Info(parent,value,height)
    local label = Text(parent,value,12,T.Muted,false,true)

    label.Size = UDim2.new(1,0,0,height or 0)
    label.LayoutOrder = Next()

    if not height then
        label.AutomaticSize = Enum.AutomaticSize.Y
    end

    return label
end

local function TileGrid(parent,columns,height,count)
    local rows = math.ceil(count/columns)
    local offsets = {[2] = -5,[3] = -6,[4] = -7}

    local grid = New("Frame",parent,{
        Size = UDim2.new(1,0,0,rows*height+(rows-1)*9),
        BackgroundTransparency = 1,
        LayoutOrder = Next(),
    })

    New("UIGridLayout",grid,{
        CellSize = UDim2.new(1/columns,offsets[columns],0,height),
        CellPadding = UDim2.fromOffset(9,9),
        SortOrder = Enum.SortOrder.LayoutOrder,
    })

    return grid
end

local function Chip(parent,value,color,width)
    local frame = New("Frame",parent,{
        Size = UDim2.fromOffset(width or 78,22),
        BackgroundColor3 = color,
        BackgroundTransparency = 0.86,
        BorderSizePixel = 0,
    })

    Corner(frame,6)

    local outline = Stroke(frame,color,1,0.6)

    local label = Text(frame,value,10,color,true)
    label.Size = UDim2.fromScale(1,1)
    label.TextXAlignment = Enum.TextXAlignment.Center

    local api = {
        Frame = frame,
    }

    function api.Set(newValue,newColor)
        label.Text = newValue

        if newColor then
            MakeTween(frame,0.2,Enum.EasingStyle.Quad,{
                BackgroundColor3 = newColor,
            })

            MakeTween(outline,0.2,Enum.EasingStyle.Quad,{
                Color = newColor,
            })

            MakeTween(label,0.2,Enum.EasingStyle.Quad,{
                TextColor3 = newColor,
            })
        end
    end

    return api
end

--==============================================================
-- BUTTON
--==============================================================

local function ActionButton(parent,value,width,height,primary,callback)
    local holder = New("Frame",parent,{
        Size = UDim2.fromOffset(width,height),
        BackgroundTransparency = 1,
        LayoutOrder = Next(),
    })

    local normal = primary and T.DarkRed or T.Card
    local hover = primary and Color3.fromRGB(140,24,40) or T.Hover

    local face = New("TextButton",holder,{
        AnchorPoint = Vector2.new(0.5,0.5),
        Position = UDim2.fromScale(0.5,0.5),
        Size = UDim2.fromScale(1,1),
        BackgroundColor3 = normal,
        BorderSizePixel = 0,
        Text = value,
        TextColor3 = T.White,
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        AutoButtonColor = false,
    })

    Corner(face,7)

    local outline = Stroke(
        face,
        primary and T.Red or T.Border,
        1,
        primary and 0.3 or 0.25
    )

    Feel(
        face,
        normal,
        hover,
        function()
            MakeTween(outline,0.12,Enum.EasingStyle.Quad,{
                Color = T.BrightRed,
            })
        end,
        function()
            MakeTween(outline,0.14,Enum.EasingStyle.Quad,{
                Color = primary and T.Red or T.Border,
            })
        end
    )

    face.Activated:Connect(callback)

    return holder,face
end

--==============================================================
-- SWITCH COMPONENT
--==============================================================

local function MakeSwitch(parent,position,anchor,initial,onColor,width,height)
    width = width or 40
    height = height or 22
    onColor = onColor or T.Red

    local knobSize = height-6
    local state = initial
    local pressed = false

    local track = New("Frame",parent,{
        AnchorPoint = anchor,
        Position = position,
        Size = UDim2.fromOffset(width,height),
        BackgroundColor3 = initial and onColor or T.Track,
        BorderSizePixel = 0,
    })

    Corner(track,height)

    local outline = Stroke(
        track,
        initial and T.BrightRed or T.Border,
        1,
        initial and 0.55 or 0.4
    )

    local knob = New("Frame",track,{
        Position = UDim2.fromOffset(
            initial and (width-knobSize-3) or 3,
            3
        ),
        Size = UDim2.fromOffset(knobSize,knobSize),
        BackgroundColor3 = initial and T.Knob or T.KnobOff,
        BorderSizePixel = 0,
    })

    Corner(knob,height)

    local function refresh()
        local knobWidth = pressed and (knobSize+4) or knobSize
        local x = state and (width-knobWidth-3) or 3

        MakeTween(track,0.2,Enum.EasingStyle.Quart,{
            BackgroundColor3 = state and onColor or T.Track,
        })

        MakeTween(outline,0.2,Enum.EasingStyle.Quart,{
            Color = state and T.BrightRed or T.Border,
            Transparency = state and 0.55 or 0.4,
        })

        MakeTween(knob,0.22,Enum.EasingStyle.Back,{
            Position = UDim2.fromOffset(x,3),
            Size = UDim2.fromOffset(knobWidth,knobSize),
            BackgroundColor3 = state and T.Knob or T.KnobOff,
        })
    end

    return {
        Track = track,

        Set = function(value)
            state = value
            refresh()
        end,

        Press = function(down)
            pressed = down
            refresh()
        end,
    }
end

local SwitchSetters = {}
local SliderSetters = {}
local PerformanceProfileChanged

local function Switch(parent,name,description,initial,callback,accent)
    local row = New("Frame",parent,{
        Size = UDim2.new(1,0,0,56),
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        LayoutOrder = Next(),
    })

    Corner(row,8)
    Stroke(row,T.Border,1,0.6)

    local title = Text(row,name,13,T.White,true)
    title.Position = UDim2.fromOffset(14,9)
    title.Size = UDim2.new(1,-96,0,18)

    local sub = Text(row,description or "",11,T.Muted,false)
    sub.Position = UDim2.fromOffset(14,29)
    sub.Size = UDim2.new(1,-96,0,16)

    local switch = MakeSwitch(
        row,
        UDim2.new(1,-16,0.5,0),
        Vector2.new(1,0.5),
        initial,
        accent
    )

    local hit = New("TextButton",row,{
        Size = UDim2.fromScale(1,1),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
    })

    local state = initial

    local function setState(value,fire)
        state = value
        switch.Set(state)

        if fire then
            callback(state)
        end
    end

    hit.Activated:Connect(function()
        setState(not state,true)
    end)

    hit.MouseEnter:Connect(function()
        MakeTween(row,0.12,Enum.EasingStyle.Quad,{
            BackgroundColor3 = T.Hover,
        })
    end)

    hit.MouseLeave:Connect(function()
        MakeTween(row,0.12,Enum.EasingStyle.Quad,{
            BackgroundColor3 = T.Card,
        })
    end)

    hit.InputBegan:Connect(function(input)
        if IsPointerDown(input) then
            switch.Press(true)
        end
    end)

    hit.InputEnded:Connect(function(input)
        if IsPointerDown(input) then
            switch.Press(false)
        end
    end)

    SwitchSetters[name] = setState
    return setState
end

--==============================================================
-- SLIDER COMPONENT
--==============================================================

local function Slider(parent,name,description,key,minValue,maxValue,step,formatter)
    local value = State.Settings[key]

    local row = New("Frame",parent,{
        Size = UDim2.new(1,0,0,70),
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        LayoutOrder = Next(),
    })

    Corner(row,8)
    Stroke(row,T.Border,1,0.6)

    local title = Text(row,name,13,T.White,true)
    title.Position = UDim2.fromOffset(14,9)
    title.Size = UDim2.new(1,-130,0,18)

    local sub = Text(row,description,11,T.Muted,false)
    sub.Position = UDim2.fromOffset(14,29)
    sub.Size = UDim2.new(1,-130,0,16)

    local readout = Text(row,formatter(value),13,T.BrightRed,true)
    readout.AnchorPoint = Vector2.new(1,0)
    readout.Position = UDim2.new(1,-14,0,9)
    readout.Size = UDim2.fromOffset(110,18)
    readout.TextXAlignment = Enum.TextXAlignment.Right

    local bar = New("Frame",row,{
        Position = UDim2.new(0,14,0,54),
        Size = UDim2.new(1,-28,0,6),
        BackgroundColor3 = T.Track,
        BorderSizePixel = 0,
    })

    Corner(bar,6)

    local fill = New("Frame",bar,{
        Size = UDim2.fromScale(0,1),
        BackgroundColor3 = T.Red,
        BorderSizePixel = 0,
    })

    Corner(fill,6)

    local knob = New("Frame",bar,{
        AnchorPoint = Vector2.new(0.5,0.5),
        Position = UDim2.fromScale(0,0.5),
        Size = UDim2.fromOffset(14,14),
        BackgroundColor3 = T.Knob,
        BorderSizePixel = 0,
    })

    Corner(knob,14)
    Stroke(knob,T.Red,2,0)

    local hit = New("TextButton",row,{
        Position = UDim2.new(0,6,0,42),
        Size = UDim2.new(1,-12,0,28),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
    })

    local function apply(v,animate)
        local fraction = (v-minValue)/(maxValue-minValue)

        if animate then
            MakeTween(fill,0.08,Enum.EasingStyle.Quad,{
                Size = UDim2.fromScale(fraction,1),
            })

            MakeTween(knob,0.08,Enum.EasingStyle.Quad,{
                Position = UDim2.fromScale(fraction,0.5),
            })
        else
            StopTweens(fill)
            StopTweens(knob)
            fill.Size = UDim2.fromScale(fraction,1)
            knob.Position = UDim2.fromScale(fraction,0.5)
        end

        readout.Text = formatter(v)
    end

    apply(value,false)

    local api = {}

    function api.Set(newValue,fire,animate)
        newValue = tonumber(newValue)
        if not newValue then
            return
        end
        newValue = math.floor(newValue/step+0.5)*step
        newValue = math.clamp(newValue,minValue,maxValue)

        if newValue ~= value then
            value = newValue
            State.Settings[key] = value
            apply(value,animate == true)
            if fire then
                State.Settings.PerformanceProfile = "Custom"
                if PerformanceProfileChanged then
                    PerformanceProfileChanged("Custom")
                end
                Hooks.Setting(key,value)
            end
        end
    end

    function api.FromPointer(x)
        local width = math.max(bar.AbsoluteSize.X,1)
        local fraction = math.clamp(
            (x-bar.AbsolutePosition.X)/width,
            0,
            1
        )

        local v = minValue+fraction*(maxValue-minValue)
        v = math.floor(v/step+0.5)*step
        v = math.clamp(v,minValue,maxValue)

        api.Set(v,true,true)
    end

    SliderSetters[key] = api.Set

    function api.Release()
        MakeTween(knob,0.16,Enum.EasingStyle.Quad,{
            Size = UDim2.fromOffset(14,14),
        })
    end

    hit.InputBegan:Connect(function(input)
        if not IsPointerDown(input) then
            return
        end

        BeginDrag("slider",input)
        Drag.Slider = api

        -- Stop the page from scrolling while the knob is held.
        local scroll = row:FindFirstAncestorOfClass("ScrollingFrame")

        if scroll then
            scroll.ScrollingEnabled = false
            Drag.Scroll = scroll
        end

        MakeTween(knob,0.14,Enum.EasingStyle.Back,{
            Size = UDim2.fromOffset(18,18),
        })

        api.FromPointer(input.Position.X)
    end)

    return api
end

--==============================================================
-- COUNTERS
--==============================================================

local function Counter(label,formatter)
    formatter = formatter or tostring

    local holder = New("NumberValue",GUI,{
        Name = "Counter",
        Value = 0,
    })

    label.Text = formatter(0)

    holder.Changed:Connect(function(v)
        label.Text = formatter(math.floor(v+0.5))
    end)

    return function(target,animate,from)
        if from then
            StopTweens(holder)
            holder.Value = from
        end

        if animate and not State.Settings.ReducedMotion then
            MakeTween(holder,0.8,Enum.EasingStyle.Quart,{
                Value = target,
            })
        else
            StopTweens(holder)
            holder.Value = target
        end
    end
end

local function StatTile(parent,caption,valueText,color)
    local tile = New("Frame",parent,{
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        LayoutOrder = Next(),
    })

    Corner(tile,8)
    Stroke(tile,T.Border,1,0.6)

    local value = Text(tile,valueText,22,color or T.BrightRed,true)
    value.Position = UDim2.fromOffset(14,8)
    value.Size = UDim2.new(1,-28,0,30)

    local label = Text(tile,caption,11,T.Muted,false)
    label.Position = UDim2.fromOffset(14,40)
    label.Size = UDim2.new(1,-28,0,16)

    return value
end

--==============================================================
-- CATEGORY CARD
--==============================================================

local CategorySetters = {}

local function CategoryCard(parent,entry)
    local name,glyph,color,description =
        entry[1],entry[2],entry[3],entry[4]

    local on = State.Categories[name]

    local row = New("Frame",parent,{
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        LayoutOrder = Next(),
    })

    Corner(row,8)

    local rowStroke = Stroke(row,on and color or T.Border,1,on and 0.35 or 0.6)

    local colorMark = New("Frame",row,{
        Position = UDim2.fromOffset(0,12),
        Size = UDim2.fromOffset(3,36),
        BackgroundColor3 = color,
        BackgroundTransparency = on and 0 or 0.65,
        BorderSizePixel = 0,
    })

    Corner(colorMark,3)

    local badge = New("Frame",row,{
        Position = UDim2.fromOffset(14,11),
        Size = UDim2.fromOffset(38,38),
        BackgroundColor3 = color,
        BackgroundTransparency = on and 0.78 or 0.9,
        BorderSizePixel = 0,
    })

    Corner(badge,9)

    local badgeStroke = Stroke(badge,color,1,on and 0.45 or 0.75)

    local icon = Icon(badge,string.lower(name),color,20)
    icon.Frame.AnchorPoint = Vector2.new(0.5,0.5)
    icon.Frame.Position = UDim2.fromScale(0.5,0.5)

    local label = Text(row,name,13,T.White,true)
    label.Position = UDim2.fromOffset(62,9)
    label.Size = UDim2.new(1,-128,0,20)

    local sub = Text(row,description,11,T.Muted,false)
    sub.Position = UDim2.fromOffset(62,31)
    sub.Size = UDim2.new(1,-128,0,16)

    local switch = MakeSwitch(
        row,
        UDim2.new(1,-14,0.5,0),
        Vector2.new(1,0.5),
        on,
        T.Red,
        38,
        21
    )

    local hit = New("TextButton",row,{
        Size = UDim2.fromScale(1,1),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
    })

    local function apply(value)
        switch.Set(value)

        MakeTween(rowStroke,0.18,Enum.EasingStyle.Quad,{
            Color = value and color or T.Border,
            Transparency = value and 0.35 or 0.6,
        })

        MakeTween(colorMark,0.18,Enum.EasingStyle.Quad,{
            BackgroundTransparency = value and 0 or 0.65,
        })

        MakeTween(badge,0.18,Enum.EasingStyle.Quad,{
            BackgroundTransparency = value and 0.78 or 0.9,
        })

        MakeTween(badgeStroke,0.18,Enum.EasingStyle.Quad,{
            Transparency = value and 0.45 or 0.75,
        })
    end

    local function setValue(value)
        if State.Categories[name] == value then
            return
        end

        State.Categories[name] = value
        apply(value)
        Hooks.Category(name,value)
        RefreshOverview(true)
    end

    CategorySetters[name] = setValue

    hit.Activated:Connect(function()
        setValue(not State.Categories[name])
    end)

    hit.MouseEnter:Connect(function()
        MakeTween(row,0.12,Enum.EasingStyle.Quad,{
            BackgroundColor3 = T.Hover,
        })
    end)

    hit.MouseLeave:Connect(function()
        MakeTween(row,0.12,Enum.EasingStyle.Quad,{
            BackgroundColor3 = T.Card,
        })
    end)

    hit.InputBegan:Connect(function(input)
        if IsPointerDown(input) then
            switch.Press(true)
        end
    end)

    hit.InputEnded:Connect(function(input)
        if IsPointerDown(input) then
            switch.Press(false)
        end
    end)
end

--==============================================================
-- DASHBOARD
--==============================================================

do
local Dashboard = Pages.Dashboard.Scroll

PageHeader(
    Dashboard,
    "Dashboard",
    "Interface status and the scanner connection."
)

local hero = New("Frame",Dashboard,{
    Size = UDim2.new(1,0,0,112),
    BackgroundColor3 = T.Panel,
    BorderSizePixel = 0,
    LayoutOrder = Next(),
})

Corner(hero,10)
Stroke(hero,T.Border,1,0.35)

local heroMark = New("Frame",hero,{
    Position = UDim2.fromOffset(0,18),
    Size = UDim2.fromOffset(3,76),
    BackgroundColor3 = T.Red,
    BorderSizePixel = 0,
})

Corner(heroMark,3)

local heroTitle = Text(hero,"ESP core connection",15,T.White,true)
heroTitle.Position = UDim2.fromOffset(24,16)
heroTitle.Size = UDim2.new(1,-130,0,22)

local heroDescription = Text(
    hero,
    "Waiting for scanner integration. The interface is in preview mode, so nothing is being scanned.",
    12,
    T.Muted,
    false,
    true
)

heroDescription.Position = UDim2.fromOffset(24,42)
heroDescription.Size = UDim2.new(1,-130,0,34)
heroDescription.TextYAlignment = Enum.TextYAlignment.Top

local heroPill = StatusPill(hero,150,24)
heroPill.Frame.Position = UDim2.fromOffset(24,78)
heroPill.Set(false,"NOT CONNECTED")

local heroBadge = New("Frame",hero,{
    AnchorPoint = Vector2.new(1,0.5),
    Position = UDim2.new(1,-24,0.5,0),
    Size = UDim2.fromOffset(60,60),
    BackgroundColor3 = T.Card,
    BorderSizePixel = 0,
})

Corner(heroBadge,15)
Stroke(heroBadge,T.Red,1,0.55)

local heroIcon = Icon(heroBadge,"scanner",T.BrightRed,30)
heroIcon.Frame.AnchorPoint = Vector2.new(0.5,0.5)
heroIcon.Frame.Position = UDim2.fromScale(0.5,0.5)

-- Overview ---------------------------------------------------

local overview = Section(
    Dashboard,
    "OVERVIEW",
    "Live state of the interface."
)

local overviewGrid = TileGrid(overview,3,64,3)

local ActiveValue = StatTile(overviewGrid,"Categories enabled","0 / 14",T.BrightRed)
local SetActiveCount = Counter(ActiveValue,function(n)
    return string.format("%d / %d",n,#Categories)
end)

local MasterValue = StatTile(overviewGrid,"Master ESP","ON",T.BrightRed)
local DetectionValue = StatTile(overviewGrid,"Detections this session","—",T.Dim)

-- Reference database -----------------------------------------

local reference = Section(
    Dashboard,
    "REFERENCE DATABASE",
    "Built-in lists the scanner will match against."
)

local referenceGrid = TileGrid(reference,4,64,4)
local ReferenceCounters = {}

for _,entry in ipairs({
    {#Categories,"ESP categories"},
    {#Entities,"Known entities"},
    {#Events,"Known events"},
    {#Locations,"Known locations"},
}) do
    local value = StatTile(referenceGrid,entry[2],"0",T.BrightRed)

    ReferenceCounters[#ReferenceCounters+1] = {
        Set = Counter(value),
        Target = entry[1],
    }
end

-- Recent detections ------------------------------------------

local recent,recentActions = Section(
    Dashboard,
    "RECENT DETECTIONS",
    "Newest first. Filled in by the scanner once connected."
)

local EmptyDetections = Info(
    recent,
    "No scanner connection yet. Detections will appear here as soon as the ESP engine reports them."
)

local DetectionRows = {}
local detectionOrder = 1000000
local detectionTotal = 0

local function UpdateDetectionEmpty()
    EmptyDetections.Visible = #DetectionRows == 0
end

function Interface.AddDetection(name,categoryName,distance)
    local color = CategoryColor[categoryName] or T.Muted
    local reduced = State.Settings.ReducedMotion

    detectionOrder -= 1

    local group = New("CanvasGroup",recent,{
        Size = UDim2.new(1,0,0,42),
        BackgroundTransparency = 1,
        GroupTransparency = reduced and 0 or 1,
        LayoutOrder = detectionOrder,
    })

    local body = New("Frame",group,{
        Position = UDim2.fromOffset(reduced and 0 or 26,0),
        Size = UDim2.fromScale(1,1),
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
    })

    Corner(body,8)

    local bar = New("Frame",body,{
        Position = UDim2.fromOffset(0,10),
        Size = UDim2.fromOffset(3,22),
        BackgroundColor3 = color,
        BorderSizePixel = 0,
    })

    Corner(bar,3)

    local nameLabel = Text(body,tostring(name),13,T.White,true)
    nameLabel.Position = UDim2.fromOffset(16,0)
    nameLabel.Size = UDim2.new(0.45,-16,1,0)

    local categoryLabel = Text(body,tostring(categoryName or ""),11,T.Muted,false)
    categoryLabel.Position = UDim2.new(0.45,0,0,0)
    categoryLabel.Size = UDim2.new(0.25,0,1,0)

    local distanceLabel = Text(
        body,
        distance and string.format("%d studs",math.floor(distance+0.5)) or "-",
        12,
        T.White,
        true
    )

    distanceLabel.AnchorPoint = Vector2.new(1,0)
    distanceLabel.Position = UDim2.new(1,-14,0,0)
    distanceLabel.Size = UDim2.new(0.28,0,1,0)
    distanceLabel.TextXAlignment = Enum.TextXAlignment.Right

    table.insert(DetectionRows,1,group)

    while #DetectionRows > 6 do
        local oldest = table.remove(DetectionRows)
        oldest:Destroy()
    end

    UpdateDetectionEmpty()

    detectionTotal += 1
    DetectionValue.Text = tostring(detectionTotal)
    DetectionValue.TextColor3 = T.BrightRed

    if not reduced then
        MakeTween(group,0.28,Enum.EasingStyle.Quad,{
            GroupTransparency = 0,
        })

        MakeTween(body,0.36,Enum.EasingStyle.Quart,{
            Position = UDim2.fromOffset(0,0),
        })
    end
end

function Interface.ClearDetections()
    for _,row in ipairs(DetectionRows) do
        row:Destroy()
    end

    table.clear(DetectionRows)
    UpdateDetectionEmpty()
end

ActionButton(recentActions,"Clear",64,24,false,function()
    Interface.ClearDetections()
end)

-- Overview refresh -------------------------------------------

local function CountActive()
    local count = 0

    for _,value in pairs(State.Categories) do
        if value then
            count += 1
        end
    end

    return count
end

RefreshOverview = function(animate)
    local count = CountActive()

    SetActiveCount(count,animate)

    MasterValue.Text = State.Master and "ON" or "OFF"
    MasterValue.TextColor3 = State.Master and T.BrightRed or T.Dim

    FooterCount.Text = string.format(
        "%d of %d categories on",
        count,
        #Categories
    )
end

Pages.Dashboard.OnShow = function()
    for _,item in ipairs(ReferenceCounters) do
        item.Set(item.Target,true,0)
    end

    RefreshOverview(false)
end

RefreshOverview(false)

-- Connection status shared by the header, hero card and sidebar.
local function SetCoreStatus(connected,value)
    HeaderPill.Set(connected,connected and "SCANNER LIVE" or "UI PREVIEW")
    heroPill.Set(connected,value or (connected and "CONNECTED" or "NOT CONNECTED"))

    MakeTween(FooterDot,0.2,Enum.EasingStyle.Quad,{
        BackgroundColor3 = connected and T.Green or T.Amber,
    })

    FooterText.Text = connected and "Scanner connected" or "Scanner not connected"

    heroDescription.Text = connected
        and "The ESP engine is attached and reporting through the interface hooks."
        or "Waiting for scanner integration. The interface is in preview mode, so nothing is being scanned."
end

Interface.SetConnectionStatus = SetCoreStatus

--==============================================================
-- SCANNER
--==============================================================

end -- page section scope
do

local Scanner = Pages.Scanner.Scroll

PageHeader(
    Scanner,
    "Scanner",
    "Choose what the ESP should highlight."
)

local CategoryGroup

local masterSection = Section(Scanner,"MASTER CONTROL")

Switch(
    masterSection,
    "Master ESP",
    "Turns the whole overlay on or off. Your category choices are kept.",
    State.Master,
    function(value)
        State.Master = value
        Hooks.Master(value)

        if CategoryGroup then
            MakeTween(CategoryGroup,0.25,Enum.EasingStyle.Quad,{
                GroupTransparency = value and 0 or 0.55,
            })
        end

        RefreshOverview(false)
    end,
    T.Red
)

local categorySection,categoryActions = Section(
    Scanner,
    "ESP CATEGORIES",
    "Each category has its own switch and highlight color."
)

local function SetAllCategories(value)
    for _,entry in ipairs(Categories) do
        CategorySetters[entry[1]](value)
    end
end

ActionButton(categoryActions,"Enable all",84,24,false,function()
    SetAllCategories(true)
end)

ActionButton(categoryActions,"Clear all",74,24,false,function()
    SetAllCategories(false)
end)

local categoryRows = math.ceil(#Categories/2)

CategoryGroup = New("CanvasGroup",categorySection,{
    Size = UDim2.new(1,0,0,categoryRows*60+(categoryRows-1)*9),
    BackgroundTransparency = 1,
    GroupTransparency = State.Master and 0 or 0.55,
    LayoutOrder = Next(),
})

local categoryGrid = New("Frame",CategoryGroup,{
    Size = UDim2.fromScale(1,1),
    BackgroundTransparency = 1,
})

New("UIGridLayout",categoryGrid,{
    CellSize = UDim2.new(0.5,-5,0,60),
    CellPadding = UDim2.fromOffset(9,9),
    SortOrder = Enum.SortOrder.LayoutOrder,
})

for _,entry in ipairs(Categories) do
    CategoryCard(categoryGrid,entry)
end

local colorSection = Section(
    Scanner,
    "COLOR SYSTEM",
    "Every category keeps its own assigned ESP color."
)

local colorRow = New("Frame",colorSection,{
    Size = UDim2.new(1,0,0,22),
    BackgroundTransparency = 1,
    LayoutOrder = Next(),
})

New("UIListLayout",colorRow,{
    FillDirection = Enum.FillDirection.Horizontal,
    VerticalAlignment = Enum.VerticalAlignment.Center,
    Padding = UDim.new(0,12),
    SortOrder = Enum.SortOrder.LayoutOrder,
})

for _,entry in ipairs(Categories) do
    local swatch = New("Frame",colorRow,{
        Size = UDim2.fromOffset(22,22),
        BackgroundColor3 = entry[3],
        BorderSizePixel = 0,
        LayoutOrder = Next(),
    })

    Corner(swatch,7)
    Stroke(swatch,T.Border,1,0.4)
end

--==============================================================
-- ENTITIES
--==============================================================

end -- page section scope
do

local EntitiesPage = Pages.Entities.Scroll
local EntityRows = {}

PageHeader(
    EntitiesPage,
    "Entities",
    "Known entity reference. Select a row for its recognition status."
)

local entitySection = Section(EntitiesPage,"KNOWN ENTITIES")

local function EntityRow(parent,name)
    local collapsedHeight = 44
    local expandedHeight = 100
    local expanded = false

    local row = New("Frame",parent,{
        Size = UDim2.new(1,0,0,collapsedHeight),
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        LayoutOrder = Next(),
    })

    Corner(row,8)
    Stroke(row,T.Border,1,0.6)

    local badge = New("Frame",row,{
        Position = UDim2.fromOffset(12,7),
        Size = UDim2.fromOffset(30,30),
        BackgroundColor3 = T.Hover,
        BorderSizePixel = 0,
    })

    Corner(badge,8)

    local letter = Text(badge,string.sub(name,1,1),14,T.BrightRed,true)
    letter.Size = UDim2.fromScale(1,1)
    letter.TextXAlignment = Enum.TextXAlignment.Center

    local label = Text(row,name,13,T.White,true)
    label.Position = UDim2.fromOffset(54,0)
    label.Size = UDim2.new(1,-190,0,collapsedHeight)

    local chip = Chip(row,"STANDBY",T.Muted,82)
    chip.Frame.AnchorPoint = Vector2.new(1,0)
    chip.Frame.Position = UDim2.new(1,-44,0,11)

    local chevron = Icon(row,"chevron",T.Muted,14)
    chevron.Frame.AnchorPoint = Vector2.new(0.5,0.5)
    chevron.Frame.Position = UDim2.new(1,-24,0,22)

    New("Frame",row,{
        Position = UDim2.fromOffset(14,collapsedHeight),
        Size = UDim2.new(1,-28,0,1),
        BackgroundColor3 = T.Border,
        BackgroundTransparency = 0.4,
        BorderSizePixel = 0,
    })

    local function detail(y,caption,value)
        local key = Text(row,caption,11,T.Muted,false)
        key.Position = UDim2.fromOffset(54,y)
        key.Size = UDim2.fromOffset(160,16)

        local val = Text(row,value,11,T.White,false)
        val.Position = UDim2.fromOffset(220,y)
        val.Size = UDim2.new(1,-234,0,16)

        return val
    end

    local statusValue = detail(54,"Recognition status","Waiting for scanner")
    detail(76,"Recognition methods","Names, metadata, tags and rig validation")

    local hit = New("TextButton",row,{
        Size = UDim2.new(1,0,0,collapsedHeight),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
    })

    hit.Activated:Connect(function()
        expanded = not expanded

        MakeTween(row,0.3,Enum.EasingStyle.Quart,{
            Size = UDim2.new(1,0,0,expanded and expandedHeight or collapsedHeight),
        })

        MakeTween(chevron.Frame,0.3,Enum.EasingStyle.Quart,{
            Rotation = expanded and 180 or 0,
        })

        chevron.SetColor(expanded and T.BrightRed or T.Muted,true)
    end)

    hit.MouseEnter:Connect(function()
        MakeTween(row,0.12,Enum.EasingStyle.Quad,{
            BackgroundColor3 = T.Hover,
        })
    end)

    hit.MouseLeave:Connect(function()
        MakeTween(row,0.12,Enum.EasingStyle.Quad,{
            BackgroundColor3 = T.Card,
        })
    end)

    EntityRows[name] = {
        Chip = chip,
        Status = statusValue,
    }
end

for _,name in ipairs(Entities) do
    EntityRow(entitySection,name)
end

function Interface.SetEntityStatus(name,value,color)
    local row = EntityRows[name]

    if row then
        row.Chip.Set(string.upper(value),color)
        row.Status.Text = value
    end
end

local entitySettings = Section(
    EntitiesPage,
    "RECOGNITION SETTINGS",
    "How the scanner decides what counts as a creature."
)

Switch(
    entitySettings,
    "Humanoid validation",
    "Detect non-player Humanoid rigs, including unnamed NPCs.",
    State.Settings.HumanoidValidation,
    function(value)
        State.Settings.HumanoidValidation = value
        Hooks.Setting("HumanoidValidation",value)
    end,
    T.Red
)

Switch(
    entitySettings,
    "Exclude player characters",
    "Avoid classifying player avatars as creatures.",
    State.Settings.ExcludePlayers,
    function(value)
        State.Settings.ExcludePlayers = value
        Hooks.Setting("ExcludePlayers",value)
    end,
    T.Red
)

--==============================================================
-- EVENTS
--==============================================================

end -- page section scope
do

local EventsPage = Pages.Events.Scroll

PageHeader(EventsPage,"Events","Unfound event reference.")

local eventSection = Section(EventsPage,"EVENT DATABASE")
local eventGrid = TileGrid(eventSection,2,52,#Events)

for _,name in ipairs(Events) do
    local card = New("Frame",eventGrid,{
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        LayoutOrder = Next(),
    })

    Corner(card,8)
    Stroke(card,T.Border,1,0.6)

    local badge = New("Frame",card,{
        Position = UDim2.fromOffset(12,10),
        Size = UDim2.fromOffset(32,32),
        BackgroundColor3 = T.Red,
        BackgroundTransparency = 0.86,
        BorderSizePixel = 0,
    })

    Corner(badge,8)
    Stroke(badge,T.Red,1,0.6)

    local icon = Icon(badge,"events",T.BrightRed,16)
    icon.Frame.AnchorPoint = Vector2.new(0.5,0.5)
    icon.Frame.Position = UDim2.fromScale(0.5,0.5)

    local label = Text(card,name,13,T.White,true)
    label.Position = UDim2.fromOffset(56,0)
    label.Size = UDim2.new(1,-66,1,0)
end

--==============================================================
-- CLASSES — separate reference page based on the uploaded v8 tracker.
--==============================================================

end -- page section scope
do

local ClassesPage = Pages.Classes.Scroll
PageHeader(ClassesPage,"Classes","Class tiers, perks, and progression reference.")

local classesIntro = Section(ClassesPage,"REFERENCE STATUS","Based on the uploaded UNFOUND class tracker v8.")
Info(classesIntro,"The reference lists 28 of 29 classes as documented. The Dreamer is listed, but its perk remains undiscovered. Prices marked estimated in the source remain estimates.",42)

local commonSection = Section(ClassesPage,"COMMON  /  49.9% TOTAL POOL")
Info(commonSection,[=[Quiet Walker — Silent Steps: footsteps are 10% quieter.
Athlete — Second Wind: stamina regenerates 10% faster.
Roll buyout: 90 CR each. Direct Shop: 300 CR (R$25).]=])

local uncommonSection = Section(ClassesPage,"UNCOMMON  /  28.0% TOTAL POOL")
Info(uncommonSection,[=[Technician — Quick Fix: terminal scans are 20% faster; repairs sometimes keep the circuit board.
Medic — Emergency Care: healing items work 15% better; one fewer slap to revive a teammate.
Twitch — Shake It Off: each jump fills the worm shake meter 50% more.
Barterer — Haggle: Merchant charges 10% less.
Nomad — Pack Up: Free Roam base beacon can be moved again after half the wait.]=])

local rareSection = Section(ClassesPage,"RARE  /  16.0% TOTAL POOL")
Info(rareSection,[=[Gunsmith — Steady Hands: reloads 15% faster; recoil climbs 15% less.
Lightbearer — High Beam: flashlight batteries last 30% longer; holding the beam on an Infected for 1 s staggers it.
Antibody — Thick Blood: worm infestation fills 30% slower.
Exterminator — Scorched: fire/explosives deal 20% more damage to worm swarms; burning worms burn 2 s longer.
Fortifier — Reinforced: Free Roam base beacon has 40% more HP.
Researcher — Entity Analyst: seeing an entity fills its Survival Index entry for the squad.
Hacker — Backdoor: old PCs are more often still logged in; one password hint per run.
Phantom — Ghost Steps: footsteps 18% quieter; quieter crouch-walking; stamina regenerates 5% faster.
Pack Mule — Heavy Duty: one extra backpack slot.]=])

local epicSection = Section(ClassesPage,"EPIC  /  5.0% TOTAL POOL")
Info(epicSection,[=[Decoy — Misdirection: thrown items are 50% louder; own noise builds 15% slower.
Nightwatch — Predator Sense: heartbeat plays while an entity is within 40 studs.
Engineer — Improviser: batteries, circuit boards, and glowsticks get one extra use.
Spotter — Marked: monsters aimed at with sights are outlined for the squad for 8 s.
Pathfinder — Long Haul: sprinting drains 20% less stamina; stamina regenerates 15% faster.]=])

local legendarySection = Section(ClassesPage,"LEGENDARY  /  1.0% TOTAL POOL")
Info(legendarySection,[=[Veteran — Been Here Before / Composure: sprinting drains 20% less stamina; fear effects wear off 25% faster.
Lifeline — Nobody Left Behind: revive teammates from twice as far; they return at 50% health.
Shadow — Dead Silence / Fade Away: footsteps 40% quieter; stamina regenerates 20% faster and drains 10% slower.
Berserker — Blood Rage: below 30% health, melee damage +30%; low health or a hurt leg never slow you.
The Unseen — Now You Don't See Me: after a slide, +50% speed for 3 s and invisible to monsters for 5 s (75 s cooldown).
Host — Symbiosis: death never bursts into worms; hidden swarms never ambush; MycoStim keeps worms off twice as long.]=])

local mythicalSection = Section(ClassesPage,"MYTHICAL  /  0.1% TOTAL POOL")
Info(mythicalSection,[=[The Last Survivor — Not Today / Super Strength: once per 30 min, a hit that would drop you to 5 HP leaves you at 5 with temporary invisibility, speed, stamina, and injured-sprint benefits; melee +25%, ranged +15% damage.
The Dreamer — perk/effect TBD in the uploaded tracker.]=])

--==============================================================
-- PROJECT ROADMAP — Smarter Scanner is the preliminary foundation.
--==============================================================

end -- page section scope
do

local RoadmapPage = Pages.Roadmap.Scroll
PageHeader(RoadmapPage,"Project Roadmap","Smarter Scanner foundation first, then the five original phases.")

local roadmapIntro = Section(RoadmapPage,"PROJECT ORDER","Preserve working systems and complete phases in sequence.")
Info(roadmapIntro,"PRELIMINARY FOUNDATION → PHASE 1 → PHASE 2 → PHASE 3 → PHASE 4 → PHASE 5. Completion is not assumed: each item must be verified in the intended Roblox experience before being marked done.",44)

local foundationSection = Section(RoadmapPage,"PRELIMINARY  /  SMARTER SCANNER FOUNDATION")
Info(foundationSection,[=[IN PROGRESS
• Remove Cabinets as a standalone category.
• Furniture is one toggle; recognize Wardrobe, Closet, Locker, Dresser, Drawers, Bookshelf, Shelves, Storage Rack, Armoire, Coat Rack, Trunk, and related types. Cabinet is not a target alias.
• Add Shields recognition, including Riot, Police, SWAT, Ballistic, Tactical, Combat, Tower, Portable, and generic Shield variants.
• Accept explicit subtype tags and metadata such as ESP_RiotShield, ESP_Wardrobe, ShieldType, and FurnitureType.
• Add opt-in Unknown Objects review based on tags, attributes, or unrecognized Tools.
• Preserve Pallets as an independent category.
• Keep uncertain matches reviewable rather than silently misclassifying them.]=])

local phase1Section = Section(RoadmapPage,"PHASE 1  /  STABILITY")
Info(phase1Section,[=[READY FOR TESTING
• Reproduce and measure streaming-burst lag.
• Verify queue caps, overflow recovery, watcher cleanup, and target removal/re-addition.
• Fix local distance/label/highlight flicker and missing labels.
• Verify duplicate tracking and classification churn.
• Test preset save, read, auto-load, invalid-file handling, and fallback.
• Do not claim recovery of instances Roblox has not replicated to the client.]=])

local phase2Section = Section(RoadmapPage,"PHASE 2  /  SCANNER INTELLIGENCE")
Info(phase2Section,[=[PENDING / PARTIAL
• Expand aliases, tags, attributes, hierarchy, and rig evidence.
• Add classification confidence and evidence display.
• Add a review workflow for unknown objects.
• Improve duplicate detection and category memory.]=])

local phase3Section = Section(RoadmapPage,"PHASE 3  /  VISUAL UPGRADES + CROWDED ESP")
Info(phase3Section,[=[PENDING
• 3D boxes, radar, and directional/off-screen markers.
• Avoid overlapping labels and group nearby objects.
• Use distance-based detail and nearest-object priority.
• Keep every selected category ON; distinguish tracked objects from visuals temporarily hidden by display limits.]=])

local phase4Section = Section(RoadmapPage,"PHASE 4  /  PERFORMANCE LABORATORY")
Info(phase4Section,[=[PENDING / PARTIAL
• Live scan rate, queue depth/overflow, active labels/highlights, and visual work.
• Adaptive workload controls, warnings, per-category budgets, and safe pause/resume.
• Tune Light / Medium / High / Extreme using actual device/game tests.]=])

local phase5Section = Section(RoadmapPage,"PHASE 5  /  CUSTOMIZATION")
Info(phase5Section,[=[PENDING / PARTIAL
• Multiple named presets and robust JSON import/export.
• Appearance/theme and per-category colors.
• Reset controls and backward-compatible preset versions.]=])

Info(Section(RoadmapPage,"WORKING RULES","How the project is maintained."),"Keep the Crimson GUI. Preserve existing working scanner features. Make incremental changes to the latest integrated source. Do not declare a fix complete until it has been tested in Roblox runtime.",48)

--==============================================================
-- LOCATIONS
--==============================================================

end -- page section scope
do

local LocationsPage = Pages.Locations.Scroll

PageHeader(
    LocationsPage,
    "Locations",
    "Independent blue location ESP with optional through-wall markers."
)

local locationControlSection = Section(
    LocationsPage,
    "LOCATION ESP CONTROLS",
    "These controls affect locations only, not item or creature ESP."
)

Switch(
    locationControlSection,
    "Location names",
    "Display the recognized area name above its location anchor.",
    State.Settings.LocationText,
    function(value)
        State.Settings.LocationText = value
        Hooks.Setting("LocationText", value)
    end,
    T.Blue
)

Switch(
    locationControlSection,
    "Location outlines",
    "Draw a blue outline around recognized location models.",
    State.Settings.LocationMarkers,
    function(value)
        State.Settings.LocationMarkers = value
        Hooks.Setting("LocationMarkers", value)
    end,
    T.Blue
)

Switch(
    locationControlSection,
    "Through-wall X-ray",
    "Keep location outlines and labels visible through walls.",
    State.Settings.LocationXray,
    function(value)
        State.Settings.LocationXray = value
        Hooks.Setting("LocationXray", value)
    end,
    T.Blue
)

Switch(
    locationControlSection,
    "Location distance",
    "Show how many studs away each recognized location is.",
    State.Settings.LocationDistance,
    function(value)
        State.Settings.LocationDistance = value
        Hooks.Setting("LocationDistance", value)
    end,
    T.Blue
)

Slider(
    locationControlSection,
    "Location draw distance",
    "Separate range from item and creature ESP; up to 10,000 studs.",
    "LocationMaxDistance",
    250,
    10000,
    250,
    function(v)
        return string.format("%d studs", v)
    end
)

Slider(
    locationControlSection,
    "Location label size",
    "Make area names larger than ordinary item labels.",
    "LocationLabelSize",
    12,
    22,
    1,
    function(v)
        return string.format("%d px", v)
    end
)

Info(
    locationControlSection,
    "Location markers use a blue, through-wall Highlight. Roblox streaming can still remove objects that are not currently replicated to your client.",
    42
)

local locationSection = Section(
    LocationsPage,
    "LOCATION DATABASE",
    "Recognized zones can have an always-on-top blue outline and beacon label."
)

local locationGrid = TileGrid(locationSection,3,40,#Locations)

for _,name in ipairs(Locations) do
    local chip = New("Frame",locationGrid,{
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        LayoutOrder = Next(),
    })

    Corner(chip,8)
    Stroke(chip,T.Border,1,0.6)

    local pin = Icon(chip,"locations",T.Blue,16)
    pin.Frame.AnchorPoint = Vector2.new(0,0.5)
    pin.Frame.Position = UDim2.new(0,12,0.5,0)

    local label = Text(chip,name,12,T.White,true)
    label.Position = UDim2.fromOffset(36,0)
    label.Size = UDim2.new(1,-44,1,0)
end

--==============================================================
-- SETTINGS
--==============================================================

end -- page section scope
do

local SettingsPage = Pages.Settings.Scroll

PageHeader(
    SettingsPage,
    "Settings",
    "Visual preferences, performance and interface behavior."
)

local visualSection = Section(
    SettingsPage,
    "ESP VISIBILITY",
    "What is drawn on screen."
)

Switch(
    visualSection,
    "Object name labels",
    "Display detected object names.",
    State.Settings.Names,
    function(value)
        State.Settings.Names = value
        Hooks.Setting("Names",value)
    end,
    T.Red
)

Switch(
    visualSection,
    "Distance labels",
    "Show distance beside object names.",
    State.Settings.Distance,
    function(value)
        State.Settings.Distance = value
        Hooks.Setting("Distance",value)
    end,
    T.Red
)

Switch(
    visualSection,
    "Highlight depth",
    "Always on top: highlights stay visible through walls.",
    State.Settings.AlwaysOnTop,
    function(value)
        State.Settings.AlwaysOnTop = value
        Hooks.Setting("AlwaysOnTop",value)
    end,
    T.Red
)

Switch(
    visualSection,
    "Outline-only highlights",
    "Remove the translucent fill and keep category-colored outlines.",
    State.Settings.OutlineOnly,
    function(value)
        State.Settings.OutlineOnly = value
        Hooks.Setting("OutlineOnly",value)
    end,
    T.Red
)

Switch(
    visualSection,
    "Show category in labels",
    "Prefix each label with its category for easier identification.",
    State.Settings.ShowCategory,
    function(value)
        State.Settings.ShowCategory = value
        Hooks.Setting("ShowCategory",value)
    end,
    T.Red
)

Switch(
    visualSection,
    "Creature health bars",
    "Show a small health bar when a detected creature has a Humanoid.",
    State.Settings.HealthBars,
    function(value)
        State.Settings.HealthBars = value
        Hooks.Setting("HealthBars",value)
    end,
    T.Red
)

Switch(
    visualSection,
    "Health percentage text",
    "Append the creature's current health percentage to its label.",
    State.Settings.HealthPercentage,
    function(value)
        State.Settings.HealthPercentage = value
        Hooks.Setting("HealthPercentage",value)
    end,
    T.Red
)

Slider(
    visualSection,
    "Label text size",
    "Adjust world-label readability without using low-resolution images.",
    "LabelSize",
    10,
    18,
    1,
    function(v)
        return string.format("%d px",v)
    end
)

Slider(
    visualSection,
    "Label height offset",
    "Raise or lower labels above detected objects.",
    "LabelOffset",
    10,
    50,
    5,
    function(v)
        return string.format("%.1f studs",v / 10)
    end
)

Slider(
    visualSection,
    "Highlight fill opacity",
    "Controls the fill strength; outline-only mode overrides this setting.",
    "FillOpacity",
    5,
    35,
    5,
    function(v)
        return string.format("%d%%",v)
    end
)

Slider(
    visualSection,
    "Maximum distance",
    "Objects farther than this are not drawn.",
    "MaxDistance",
    50,
    5000,
    50,
    function(v)
        return string.format("%d studs",v)
    end
)

local performanceSection = Section(
    SettingsPage,
    "PERFORMANCE",
    "Keep the scanner light on lower-end devices."
)

Switch(
    performanceSection,
    "Ignore furniture",
    "Avoid recognizing decorative props.",
    State.Settings.IgnoreFurniture,
    function(value)
        State.Settings.IgnoreFurniture = value
        Hooks.Setting("IgnoreFurniture",value)
    end,
    T.Red
)

Switch(
    performanceSection,
    "Adaptive performance throttle",
    "Automatically eases scanner work when its own visual-update cost rises.",
    State.Settings.AdaptiveThrottle,
    function(value)
        State.Settings.AdaptiveThrottle = value
        if not ApplyingPreset then
            State.Settings.PerformanceProfile = "Custom"
            if PerformanceProfileChanged then PerformanceProfileChanged("Custom") end
        end
        Hooks.Setting("AdaptiveThrottle",value)
    end,
    T.Red
)

Switch(
    performanceSection,
    "Stream burst guard",
    "Coalesces bursts of new streamed objects before starting the scan worker.",
    State.Settings.StreamBurstGuard,
    function(value)
        State.Settings.StreamBurstGuard = value
        if not ApplyingPreset then
            State.Settings.PerformanceProfile = "Custom"
            if PerformanceProfileChanged then PerformanceProfileChanged("Custom") end
        end
        Hooks.Setting("StreamBurstGuard",value)
    end,
    T.Red
)

Slider(
    performanceSection,
    "ESP refresh rate",
    "How often tracked ESP visuals update.",
    "RefreshRate",
    1,
    30,
    1,
    function(v)
        return string.format("%d per second",v)
    end
)

Slider(
    performanceSection,
    "Maximum world labels",
    "Raise this for more labels, or lower it to reduce UI workload.",
    "MaxLabels",
    30,
    160,
    10,
    function(v)
        return string.format("%d labels",v)
    end
)

Slider(
    performanceSection,
    "Maximum highlights",
    "Lower this to reduce the number of active 3D highlight effects.",
    "MaxHighlights",
    20,
    160,
    10,
    function(v)
        return string.format("%d",v)
    end
)

Slider(
    performanceSection,
    "Scan batch size",
    "How many new instances are classified per scan burst. Lower is smoother.",
    "ScanBatchSize",
    10,
    100,
    10,
    function(v)
        return string.format("%d objects",v)
    end
)

Slider(
    performanceSection,
    "Scan time budget",
    "Maximum classification work per burst before yielding back to Roblox.",
    "ScanBudgetMs",
    1,
    8,
    0.5,
    function(v)
        return string.format("%.1f ms", v)
    end
)

Slider(
    performanceSection,
    "Scan yield delay",
    "Pause between scan bursts. Higher values reduce short CPU spikes.",
    "ScanDelayMs",
    10,
    150,
    10,
    function(v)
        return string.format("%d ms",v)
    end
)

Slider(
    performanceSection,
    "Visual update batch",
    "Maximum targets updated per refresh tick; the scanner rotates through the full list.",
    "UpdateBatchSize",
    10,
    80,
    10,
    function(v)
        return string.format("%d objects",v)
    end
)

local profileSection = Section(
    SettingsPage,
    "PERFORMANCE PROFILES",
    "Choose a workload preset. You can still fine-tune every slider afterward."
)

local PerformanceProfiles = {
    Light = {
        MaxDistance = 1000, RefreshRate = 4, MaxLabels = 40, MaxHighlights = 40,
        ScanBatchSize = 10, ScanBudgetMs = 1.5, ScanDelayMs = 90, UpdateBatchSize = 10,
        AdaptiveThrottle = true, StreamBurstGuard = true,
    },
    Medium = {
        MaxDistance = 2000, RefreshRate = 7, MaxLabels = 70, MaxHighlights = 70,
        ScanBatchSize = 20, ScanBudgetMs = 2.5, ScanDelayMs = 50, UpdateBatchSize = 20,
        AdaptiveThrottle = true, StreamBurstGuard = true,
    },
    High = {
        MaxDistance = 3500, RefreshRate = 10, MaxLabels = 110, MaxHighlights = 110,
        ScanBatchSize = 40, ScanBudgetMs = 4, ScanDelayMs = 30, UpdateBatchSize = 40,
        AdaptiveThrottle = true, StreamBurstGuard = true,
    },
    Extreme = {
        MaxDistance = 5000, RefreshRate = 15, MaxLabels = 150, MaxHighlights = 150,
        ScanBatchSize = 70, ScanBudgetMs = 6, ScanDelayMs = 20, UpdateBatchSize = 70,
        AdaptiveThrottle = true, StreamBurstGuard = true,
    },
}

local profileGrid = TileGrid(profileSection,4,38,4)
local profileFaces = {}
local profileStatus = Info(profileSection,"Active profile: " .. tostring(State.Settings.PerformanceProfile),28)

local function RefreshPerformanceProfileUI(name)
    local selected = name or State.Settings.PerformanceProfile or "Custom"
    for profileName,face in pairs(profileFaces) do
        local active = profileName == selected
        face.BackgroundColor3 = active and T.DarkRed or T.Card
        face.TextColor3 = active and T.BrightRed or T.White
    end
    if profileStatus then
        profileStatus.Text = "Active profile: " .. tostring(selected)
            .. (selected == "Custom" and "  |  Manual settings" or "  |  Preset values loaded")
    end
end

PerformanceProfileChanged = RefreshPerformanceProfileUI

local function ApplyPerformanceProfile(name)
    local values = PerformanceProfiles[name]
    if not values then return end

    State.Settings.PerformanceProfile = name
    for key,value in pairs(values) do
        if key == "AdaptiveThrottle" then
            State.Settings.AdaptiveThrottle = value
            local setter = SwitchSetters["Adaptive performance throttle"]
            if setter then setter(value,false) end
        elseif key == "StreamBurstGuard" then
            State.Settings.StreamBurstGuard = value
            local setter = SwitchSetters["Stream burst guard"]
            if setter then setter(value,false) end
        elseif SliderSetters[key] then
            SliderSetters[key](value,false,false)
        else
            State.Settings[key] = value
        end
    end

    -- Apply effects after the full profile is written, so no hook sees a
    -- half-updated set of workload limits.
    for key,value in pairs(values) do
        Hooks.Setting(key,value)
    end

    RefreshPerformanceProfileUI(name)
end

for _,profileName in ipairs({"Light","Medium","High","Extreme"}) do
    local holder,face = ActionButton(profileGrid,profileName,86,30,false,function()
        ApplyPerformanceProfile(profileName)
    end)
    profileFaces[profileName] = face
end
RefreshPerformanceProfileUI(State.Settings.PerformanceProfile)

Info(
    profileSection,
    "Light favors smoothness. Medium balances discovery and visuals. High and Extreme increase range, refresh rate and simultaneous effects. Adaptive throttle can reduce scan work when visual updates become expensive."
)

Info(
    performanceSection,
    "Scanner performance controls are connected when the ESP engine attaches."
)

local behaviorSection = Section(
    SettingsPage,
    "INTERFACE",
    "How this window behaves."
)

Switch(
    behaviorSection,
    "Reduced motion",
    "Replace the black-hole and sliding effects with quick fades.",
    State.Settings.ReducedMotion,
    function(value)
        State.Settings.ReducedMotion = value
        Hooks.Setting("ReducedMotion",value)
    end,
    T.Red
)

local keyRow = New("Frame",behaviorSection,{
    Size = UDim2.new(1,0,0,56),
    BackgroundColor3 = T.Card,
    BorderSizePixel = 0,
    LayoutOrder = Next(),
})

Corner(keyRow,8)
Stroke(keyRow,T.Border,1,0.6)

local keyTitle = Text(keyRow,"Toggle key",13,T.White,true)
keyTitle.Position = UDim2.fromOffset(14,9)
keyTitle.Size = UDim2.new(1,-110,0,18)

local keySub = Text(keyRow,"Hides the window with the black-hole effect.",11,T.Muted,false)
keySub.Position = UDim2.fromOffset(14,29)
keySub.Size = UDim2.new(1,-110,0,16)

local keyChip = Chip(keyRow,"F1",T.White,46)
keyChip.Frame.AnchorPoint = Vector2.new(1,0.5)
keyChip.Frame.Position = UDim2.new(1,-16,0.5,0)

local resetRow = New("Frame",behaviorSection,{
    Size = UDim2.new(1,0,0,56),
    BackgroundColor3 = T.Card,
    BorderSizePixel = 0,
    LayoutOrder = Next(),
})

Corner(resetRow,8)
Stroke(resetRow,T.Border,1,0.6)

local resetTitle = Text(resetRow,"Window position",13,T.White,true)
resetTitle.Position = UDim2.fromOffset(14,9)
resetTitle.Size = UDim2.new(1,-130,0,18)

local resetSub = Text(resetRow,"Return the window to the middle of the screen.",11,T.Muted,false)
resetSub.Position = UDim2.fromOffset(14,29)
resetSub.Size = UDim2.new(1,-130,0,16)

local resetHolder = ActionButton(resetRow,"Center",84,28,true,function()
    if CenterWindow then
        CenterWindow(true)
    end
end)

resetHolder.AnchorPoint = Vector2.new(1,0.5)
resetHolder.Position = UDim2.new(1,-14,0.5,0)

local presetSection, presetActions = Section(
    SettingsPage,
    "PRESETS",
    "Save to an executor JSON file when supported, or keep a session-only copy."
)

Switch(
    presetSection,
    "Auto-load saved preset",
    "Restore the last preset at startup from file storage or the session fallback.",
    State.Settings.AutoLoadPreset,
    function(value)
        State.Settings.AutoLoadPreset = value
        local saved = shared.UnfoundCrimsonPreset
        if type(saved) == "table" then
            saved.AutoLoad = value
            WritePersistentPreset(saved)
        end
    end,
    T.Red
)

local presetStatus = Info(
    presetSection,
    type(shared.UnfoundCrimsonPreset) == "table"
        and (BootPreset and BootPresetStatus or "A session preset is available.")
        or BootPresetStatus,
    34
)

local function CapturePreset()
    local preset = {
        Version = 3,
        AutoLoad = State.Settings.AutoLoadPreset,
        Master = State.Master,
        Categories = {},
        Settings = {},
    }

    for name,value in pairs(State.Categories) do
        preset.Categories[name] = value
    end
    for name,value in pairs(State.Settings) do
        if name ~= "AutoLoadPreset" then
            preset.Settings[name] = value
        end
    end

    return preset
end

local function ApplyPreset(preset)
    if type(preset) ~= "table" then
        presetStatus.Text = "No valid session preset was found."
        return false
    end

    ApplyingPreset = true

    if type(preset.Master) == "boolean" then
        local setter = SwitchSetters["Master ESP"]
        if setter then
            setter(preset.Master,true)
        end
    end

    if type(preset.Categories) == "table" then
        for name,value in pairs(preset.Categories) do
            if State.Categories[name] ~= nil and type(value) == "boolean" then
                local setter = CategorySetters[name]
                if setter then
                    setter(value)
                end
            end
        end
    end

    local switchNames = {
        Names = "Object name labels",
        Distance = "Distance labels",
        AlwaysOnTop = "Highlight depth",
        IgnoreFurniture = "Ignore furniture",
        HumanoidValidation = "Humanoid validation",
        ExcludePlayers = "Exclude player characters",
        ReducedMotion = "Reduced motion",
        OutlineOnly = "Outline-only highlights",
        ShowCategory = "Show category in labels",
        HealthBars = "Creature health bars",
        HealthPercentage = "Health percentage text",
        LocationText = "Location names",
        LocationMarkers = "Location outlines",
        LocationXray = "Through-wall X-ray",
        LocationDistance = "Location distance",
        AdaptiveThrottle = "Adaptive performance throttle",
        StreamBurstGuard = "Stream burst guard",
    }

    if type(preset.Settings) == "table" then
        for key,value in pairs(preset.Settings) do
            local current = State.Settings[key]
            if current ~= nil and key ~= "AutoLoadPreset" and type(value) == type(current) then
                if switchNames[key] then
                    local setter = SwitchSetters[switchNames[key]]
                    if setter then
                        setter(value,true)
                    end
                elseif SliderSetters[key] then
                    SliderSetters[key](value,false,false)
                else
                    State.Settings[key] = value
                end
            end
        end
    end

    if type(preset.AutoLoad) == "boolean" then
        State.Settings.AutoLoadPreset = preset.AutoLoad
        local autoSetter = SwitchSetters["Auto-load saved preset"]
        if autoSetter then
            autoSetter(preset.AutoLoad,false)
        end
    end

    ApplyingPreset = false
    if not PerformanceProfiles[State.Settings.PerformanceProfile]
        and State.Settings.PerformanceProfile ~= "Custom" then
        State.Settings.PerformanceProfile = "Custom"
    end
    RefreshPerformanceProfileUI(State.Settings.PerformanceProfile)

    -- Apply the engine effects once after all UI state is synchronized.
    Hooks.Master(State.Master)
    for key,value in pairs(State.Settings) do
        if key ~= "AutoLoadPreset" then
            Hooks.Setting(key,value)
        end
    end

    presetStatus.Text = "Saved preset restored. Scanner settings are now synchronized."
    RefreshOverview(false)
    return true
end

ActionButton(presetActions,"Save preset",82,24,true,function()
    local preset = CapturePreset()
    shared.UnfoundCrimsonPreset = preset
    local saved, message = WritePersistentPreset(preset)
    presetStatus.Text = message .. " Auto-load is "
        .. (State.Settings.AutoLoadPreset and "ON." or "OFF.")
end)

ActionButton(presetActions,"Load file",78,24,false,function()
    local preset, message = ReadPersistentPreset()
    if preset then
        shared.UnfoundCrimsonPreset = preset
        presetStatus.Text = message
        ApplyPreset(preset)
    else
        presetStatus.Text = message .. " Trying session copy."
        ApplyPreset(shared.UnfoundCrimsonPreset)
    end
end)

ActionButton(presetActions,"Restore",70,24,false,function()
    ApplyPreset(shared.UnfoundCrimsonPreset)
end)

-- Utilities page: safe scanner controls and live diagnostics only.
end -- page section scope
do

local UtilitiesPage = Pages.Utilities.Scroll
PageHeader(
    UtilitiesPage,
    "Utilities",
    "Scanner maintenance and diagnostics."
)

local utilitySection, utilityActions = Section(
    UtilitiesPage,
    "SCANNER ACTIONS",
    "Manual controls for the detection engine."
)

local utilityStatus = Info(
    utilitySection,
    "Waiting for the scanner engine to attach...",
    36
)

ActionButton(utilityActions,"Rescan",76,24,true,function()
    if Interface.Rescan then
        Interface.Rescan()
        utilityStatus.Text = "Workspace rescan queued."
    else
        utilityStatus.Text = "Scanner is not attached yet."
    end
end)

ActionButton(utilityActions,"Clear feed",82,24,false,function()
    Interface.ClearDetections()
    utilityStatus.Text = "Recent detection feed cleared."
end)

local diagnosticsSection = Section(
    UtilitiesPage,
    "LIVE DIAGNOSTICS",
    "Current scanner resource usage."
)

local diagnosticsText = Info(
    diagnosticsSection,
    "Waiting for scanner statistics...",
    54
)

task.spawn(function()
    while GUI and GUI.Parent do
        if Interface.GetScannerStats then
            local ok,stats = pcall(Interface.GetScannerStats)
            if ok and type(stats) == "table" then
                diagnosticsText.Text = string.format(
                    "Tracked: %d   Queue: %d\nHighlights: %d / %d own + %d game   Labels: %d / %d\nScan: %.0f objects/s   Visual work: %.2f ms",
                    tonumber(stats.Tracked) or 0,
                    tonumber(stats.Queue) or 0,
                    tonumber(stats.Highlights) or 0,
                    tonumber(stats.MaxHighlights) or 120,
                    tonumber(stats.ExternalHighlights) or 0,
                    tonumber(stats.Labels) or 0,
                    tonumber(stats.MaxLabels) or 120,
                    tonumber(stats.ScanRate) or 0,
                    tonumber(stats.LastUpdateWorkMs) or 0
                )
            end
        end
        task.wait(2)
    end
end)

SelectPage("Dashboard",true)

--==============================================================
-- MINI SQUIRCLE
--==============================================================

end -- page-builder scope

local MiniButton = New("TextButton",GUI,{
    Name = "MiniSquircle",
    AnchorPoint = Vector2.new(0.5,0.5),
    Position = UDim2.fromOffset(70,70),
    Size = UDim2.fromOffset(MINI_SIZE,MINI_SIZE),
    BackgroundColor3 = T.Background,
    BorderSizePixel = 0,
    Text = "",
    AutoButtonColor = false,
    Visible = false,
    ZIndex = 950,
})

Corner(MiniButton,21)
Ring(MiniButton,T.Red,6,0.86,21,false)

local MiniStroke = Stroke(MiniButton,T.BrightRed,1.5,0)

local MiniLogo = Logo(MiniButton,30)
MiniLogo.AnchorPoint = Vector2.new(0.5,0.5)
MiniLogo.Position = UDim2.fromScale(0.5,0.5)

local MiniScale = New("UIScale",MiniButton,{
    Scale = 1,
})

MiniButton.MouseEnter:Connect(function()
    MakeTween(MiniScale,0.14,Enum.EasingStyle.Quad,{
        Scale = 1.07,
    })

    MakeTween(MiniStroke,0.14,Enum.EasingStyle.Quad,{
        Thickness = 2.2,
    })
end)

MiniButton.MouseLeave:Connect(function()
    MakeTween(MiniScale,0.16,Enum.EasingStyle.Quad,{
        Scale = 1,
    })

    MakeTween(MiniStroke,0.16,Enum.EasingStyle.Quad,{
        Thickness = 1.5,
    })
end)

local function ClampMini(x,y)
    local half = MINI_SIZE/2
    local view = Viewport()

    return ClampAxis(x,half,view.X),
        ClampAxis(y,half,view.Y)
end

local function SetMiniPosition(x,y)
    x,y = ClampMini(x,y)
    MiniButton.Position = UDim2.fromOffset(x,y)
end

--==============================================================
-- INITIAL POSITION
--==============================================================

UIScale.Scale = FitScale()

do
    local view = Viewport()
    SetWindowCenter(view.X/2,view.Y/2)
end

CenterWindow = function(animate)
    if busy or minimized or not windowOpen then
        return
    end

    local view = Viewport()
    local halfW,halfH = WindowHalf(UIScale.Scale)
    local x,y = ClampCenter(view.X/2,view.Y/2,halfW,halfH)

    WinCenter = Vector2.new(x,y)

    if animate and not State.Settings.ReducedMotion then
        MakeTween(Main,0.45,Enum.EasingStyle.Quart,{
            Position = UDim2.fromOffset(x,y),
        })
    else
        StopTweens(Main)
        Main.Position = UDim2.fromOffset(x,y)
    end
end

--==============================================================
-- VORTEX EFFECT
-- Nine curved blades (white, crimson and near-black) built from
-- nine ring strokes. Each ring passes through the vortex centre and
-- a gradient reveals one arc of it, giving a pinwheel. The blades
-- live in one CanvasGroup so a single tween fades or spins them all.
--==============================================================

local VORTEX_SIZE = 700
local Vortex = {}

do
    local middle = VORTEX_SIZE/2

    local root = New("Frame",GUI,{
        Name = "VortexEffect",
        AnchorPoint = Vector2.new(0.5,0.5),
        Position = UDim2.fromOffset(0,0),
        Size = UDim2.fromOffset(VORTEX_SIZE,VORTEX_SIZE),
        BackgroundTransparency = 1,
        Visible = false,
        ZIndex = 900,
    })

    local spin = New("CanvasGroup",root,{
        AnchorPoint = Vector2.new(0.5,0.5),
        Position = UDim2.fromScale(0.5,0.5),
        Size = UDim2.fromScale(1,1),
        BackgroundTransparency = 1,
        GroupTransparency = 1,
    })

    local spinScale = New("UIScale",spin,{
        Scale = 1,
    })

    local white = Color3.fromRGB(240,240,248)
    local pink = Color3.fromRGB(255,105,118)
    local dark = Color3.fromRGB(14,9,13)

    local blades = {
        {310,white,3},{260,pink,4},{330,dark,4},
        {280,white,3},{320,pink,4},{250,dark,4},
        {300,white,3},{270,pink,4},{340,dark,4},
    }

    for index,blade in ipairs(blades) do
        local diameter = blade[1]
        local degrees = (index-1)*40
        local phi = math.rad(degrees)

        local ring = New("Frame",spin,{
            AnchorPoint = Vector2.new(0.5,0.5),
            Position = UDim2.fromOffset(
                middle+math.cos(phi)*diameter/2,
                middle+math.sin(phi)*diameter/2
            ),
            Size = UDim2.fromOffset(diameter,diameter),
            BackgroundTransparency = 1,
            Rotation = degrees+250,
        })

        Corner(ring,diameter)

        local stroke = Stroke(ring,blade[2],blade[3],0.05)

        New("UIGradient",stroke,{
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0,1),
                NumberSequenceKeypoint.new(0.58,1),
                NumberSequenceKeypoint.new(0.74,0.45),
                NumberSequenceKeypoint.new(0.9,0.05),
                NumberSequenceKeypoint.new(1,0),
            }),
        })
    end

    local core = New("Frame",root,{
        AnchorPoint = Vector2.new(0.5,0.5),
        Position = UDim2.fromScale(0.5,0.5),
        Size = UDim2.fromOffset(0,0),
        BackgroundColor3 = Color3.fromRGB(2,2,5),
        BorderSizePixel = 0,
    })

    Corner(core,40)

    local coreStroke = Stroke(core,T.BrightRed,2,0)

    local token = 0

    function Vortex.Stop()
        token += 1

        StopTweens(spin)
        StopTweens(spinScale)
        StopTweens(core)

        root.Visible = false
        spin.GroupTransparency = 1
        core.Size = UDim2.fromOffset(0,0)
    end

    function Vortex.Play(position,mode)
        Vortex.Stop()

        local mine = token

        root.Position = UDim2.fromOffset(position.X,position.Y)
        root.Visible = true
        spin.Rotation = 0
        coreStroke.Transparency = 0

        if mode == "close" then
            spinScale.Scale = 0.2

            MakeTween(spin,0.14,Enum.EasingStyle.Quad,{
                GroupTransparency = 0,
            })

            MakeTween(spinScale,0.34,Enum.EasingStyle.Quint,{
                Scale = 1,
            })

            MakeTween(spin,0.95,Enum.EasingStyle.Linear,{
                Rotation = -420,
            })

            MakeTween(core,0.3,Enum.EasingStyle.Back,{
                Size = UDim2.fromOffset(26,26),
            })

            task.delay(0.42,function()
                if token ~= mine then
                    return
                end

                MakeTween(spinScale,0.5,Enum.EasingStyle.Quint,{
                    Scale = 0.03,
                },Enum.EasingDirection.In)

                MakeTween(spin,0.4,Enum.EasingStyle.Quad,{
                    GroupTransparency = 1,
                },Enum.EasingDirection.In)

                MakeTween(core,0.4,Enum.EasingStyle.Quint,{
                    Size = UDim2.fromOffset(0,0),
                },Enum.EasingDirection.In)
            end)
        else
            spinScale.Scale = 0.1
            spin.Rotation = 300

            MakeTween(spin,0.12,Enum.EasingStyle.Quad,{
                GroupTransparency = 0,
            })

            MakeTween(spinScale,0.4,Enum.EasingStyle.Quint,{
                Scale = 1,
            })

            MakeTween(spin,0.9,Enum.EasingStyle.Linear,{
                Rotation = 0,
            })

            MakeTween(core,0.22,Enum.EasingStyle.Back,{
                Size = UDim2.fromOffset(18,18),
            })

            task.delay(0.42,function()
                if token ~= mine then
                    return
                end

                MakeTween(spinScale,0.5,Enum.EasingStyle.Quad,{
                    Scale = 1.55,
                })

                MakeTween(spin,0.42,Enum.EasingStyle.Quad,{
                    GroupTransparency = 1,
                })

                MakeTween(core,0.3,Enum.EasingStyle.Quad,{
                    Size = UDim2.fromOffset(0,0),
                })
            end)
        end

        task.delay(1.05,function()
            if token == mine then
                root.Visible = false
            end
        end)
    end
end

--==============================================================
-- VIEWPORT REFRESH
--==============================================================

local function RefreshViewport()
    if busy then
        return
    end

    if minimized then
        SetMiniPosition(
            MiniButton.Position.X.Offset,
            MiniButton.Position.Y.Offset
        )
    else
        UIScale.Scale = FitScale()
        SetWindowCenter(WinCenter.X,WinCenter.Y)
    end
end

--==============================================================
-- BLACK HOLE CLOSE
--==============================================================

BlackHoleClose = function()
    if busy or not windowOpen or minimized then
        return
    end

    busy = true
    EndDrag()
    StopTweens(Main)

    local s = FitScale()
    local center = WinCenter

    UIScale.Scale = s

    if State.Settings.ReducedMotion then
        MakeTween(Surface,0.16,Enum.EasingStyle.Quad,{
            GroupTransparency = 1,
        })

        MakeTween(UIScale,0.16,Enum.EasingStyle.Quad,{
            Scale = s*0.94,
        })

        FadeChrome(0.16)
        task.wait(0.18)
    else
        -- Stage 1: compression. The edges close in toward the centre.
        MakeTween(Surface,0.26,Enum.EasingStyle.Quad,{
            GroupTransparency = 0.55,
        })

        MakeTween(Main,0.28,Enum.EasingStyle.Quart,{
            Size = UDim2.fromOffset(BASE_W*0.58,BASE_H*0.94),
            Rotation = -5,
        })

        task.delay(0.1,function()
            Vortex.Play(center,"close")
        end)

        task.wait(0.28)

        -- Stage 2: spaghettification. Tall, thin and twisting.
        MakeTween(Surface,0.18,Enum.EasingStyle.Quad,{
            GroupTransparency = 1,
        })

        MakeTween(Main,0.3,Enum.EasingStyle.Quint,{
            Size = UDim2.fromOffset(BASE_W*0.07,BASE_H*1.14),
            Rotation = -30,
        },Enum.EasingDirection.In)

        MakeTween(UIScale,0.3,Enum.EasingStyle.Quad,{
            Scale = s*0.82,
        },Enum.EasingDirection.In)

        SetCorners(30,0.3,Enum.EasingStyle.Quad)

        task.wait(0.3)

        -- Stage 3: singularity. Everything converges on one point.
        MakeTween(Main,0.3,Enum.EasingStyle.Exponential,{
            Size = UDim2.fromOffset(4,4),
            Rotation = 400,
        },Enum.EasingDirection.In)

        MakeTween(UIScale,0.3,Enum.EasingStyle.Quad,{
            Scale = s*0.5,
        },Enum.EasingDirection.In)

        FadeChrome(0.28)

        task.wait(0.3)
    end

    Main.Visible = false
    ResetMainVisuals()

    windowOpen = false
    busy = false

    RefreshViewport()
end

--==============================================================
-- BLACK HOLE OPEN
--==============================================================

BlackHoleOpen = function()
    if busy or windowOpen then
        return
    end

    busy = true
    EndDrag()

    local s = FitScale()
    local halfW,halfH = WindowHalf(s)
    local x,y = ClampCenter(WinCenter.X,WinCenter.Y,halfW,halfH)

    WinCenter = Vector2.new(x,y)

    ResetMainVisuals()
    HideChromeInstantly()

    Main.Position = UDim2.fromOffset(x,y)
    Surface.GroupTransparency = 1
    windowOpen = true

    if State.Settings.ReducedMotion then
        UIScale.Scale = s*0.94
        Main.Visible = true

        MakeTween(Surface,0.18,Enum.EasingStyle.Quad,{
            GroupTransparency = 0,
        })

        MakeTween(UIScale,0.2,Enum.EasingStyle.Quart,{
            Scale = s,
        })

        ShowChrome(0.2)
        task.wait(0.22)
    else
        Main.Size = UDim2.fromOffset(4,4)
        Main.Rotation = -400
        UIScale.Scale = s*0.5
        SetCorners(30)
        Main.Visible = true

        -- A small singularity appears and the blades unwind outward.
        Vortex.Play(WinCenter,"open")
        task.wait(0.2)

        -- Stretch out into a thin vertical line.
        MakeTween(Main,0.22,Enum.EasingStyle.Quint,{
            Size = UDim2.fromOffset(BASE_W*0.07,BASE_H*1.14),
            Rotation = -150,
        })

        MakeTween(UIScale,0.22,Enum.EasingStyle.Quart,{
            Scale = s*0.82,
        })

        ShowChrome(0.3)
        task.wait(0.22)

        -- Rebuild into the full window and settle.
        MakeTween(Main,0.52,Enum.EasingStyle.Quart,{
            Size = UDim2.fromOffset(BASE_W,BASE_H),
        })

        MakeTween(Main,0.58,Enum.EasingStyle.Back,{
            Rotation = 0,
        })

        MakeTween(UIScale,0.5,Enum.EasingStyle.Quart,{
            Scale = s,
        })

        SetCorners(CORNER,0.45,Enum.EasingStyle.Quart)

        task.delay(0.12,function()
            MakeTween(Surface,0.36,Enum.EasingStyle.Quad,{
                GroupTransparency = 0,
            })
        end)

        task.wait(0.6)
    end

    ResetMainVisuals()

    busy = false
    RefreshViewport()
end

--==============================================================
-- MINIMIZE TO SQUIRCLE
--==============================================================

MinimizeWindow = function()
    if busy or not windowOpen or minimized then
        return
    end

    busy = true
    minimized = true

    EndDrag()
    StopTweens(Main)

    local s = FitScale()
    local miniX,miniY = ClampMini(WinCenter.X,WinCenter.Y)
    local reduced = State.Settings.ReducedMotion

    UIScale.Scale = s

    MakeTween(Surface,0.16,Enum.EasingStyle.Quad,{
        GroupTransparency = 1,
    })

    SetCorners(21/s,0.32,Enum.EasingStyle.Quart)

    MakeTween(Main,0.34,Enum.EasingStyle.Quart,{
        Size = UDim2.fromOffset(MINI_SIZE/s,MINI_SIZE/s),
        Position = UDim2.fromOffset(miniX,miniY),
        Rotation = reduced and 0 or 90,
    })

    task.wait(0.36)

    Main.Visible = false
    ResetMainVisuals()

    MiniButton.Position = UDim2.fromOffset(miniX,miniY)
    MiniButton.Visible = true

    StopTweens(MiniScale)
    MiniScale.Scale = 0.88

    MakeTween(MiniScale,0.3,Enum.EasingStyle.Back,{
        Scale = 1,
    })

    busy = false
end

--==============================================================
-- RESTORE FROM SQUIRCLE
--==============================================================

RestoreWindow = function()
    if busy or not minimized then
        return
    end

    busy = true
    minimized = false

    EndDrag()

    local s = FitScale()
    local reduced = State.Settings.ReducedMotion
    local fromX = MiniButton.Position.X.Offset
    local fromY = MiniButton.Position.Y.Offset

    local halfW,halfH = WindowHalf(s)
    local x,y = ClampCenter(fromX,fromY,halfW,halfH)

    WinCenter = Vector2.new(x,y)

    ResetMainVisuals()

    Main.Size = UDim2.fromOffset(MINI_SIZE/s,MINI_SIZE/s)
    Main.Position = UDim2.fromOffset(fromX,fromY)
    Main.Rotation = reduced and 0 or -90
    Surface.GroupTransparency = 1

    SetCorners(21/s)

    Main.Visible = true
    MiniButton.Visible = false

    MakeTween(Main,0.5,Enum.EasingStyle.Quart,{
        Size = UDim2.fromOffset(BASE_W,BASE_H),
        Position = UDim2.fromOffset(x,y),
    })

    MakeTween(Main,0.52,Enum.EasingStyle.Back,{
        Rotation = 0,
    })

    SetCorners(CORNER,0.45,Enum.EasingStyle.Quart)

    task.delay(0.14,function()
        MakeTween(Surface,0.34,Enum.EasingStyle.Quad,{
            GroupTransparency = 0,
        })
    end)

    task.wait(0.54)

    ResetMainVisuals()

    busy = false
    RefreshViewport()
end

--==============================================================
-- DRAGGING (window, squircle and sliders)
--==============================================================

DragHandle.InputBegan:Connect(function(input)
    if not IsPointerDown(input) then
        return
    end

    if busy or not windowOpen or minimized then
        return
    end

    StopTweens(Main)
    BeginDrag("main",input,WinCenter)
end)

MiniButton.InputBegan:Connect(function(input)
    if not IsPointerDown(input) then
        return
    end

    if busy or not minimized then
        return
    end

    BeginDrag(
        "mini",
        input,
        Vector2.new(
            MiniButton.Position.X.Offset,
            MiniButton.Position.Y.Offset
        )
    )

    MakeTween(MiniScale,0.08,Enum.EasingStyle.Quad,{
        Scale = 0.94,
    })
end)

Connect(UIS.InputChanged,function(input)
    if not Drag.Kind or not IsPointerMove(input) then
        return
    end

    if input.UserInputType == Enum.UserInputType.Touch
        and input ~= Drag.Input then
        return
    end

    local pointer = Vector2.new(input.Position.X,input.Position.Y)

    if Drag.Kind == "slider" then
        if Drag.Slider then
            Drag.Slider.FromPointer(pointer.X)
        end

        return
    end

    local delta = pointer-Drag.Start

    if delta.Magnitude > 4 then
        Drag.Moved = true
    end

    if not Drag.Moved then
        return
    end

    if Drag.Kind == "main" then
        if windowOpen and not minimized and not busy then
            SetWindowCenter(
                Drag.Origin.X+delta.X,
                Drag.Origin.Y+delta.Y
            )
        end
    elseif Drag.Kind == "mini" then
        SetMiniPosition(
            Drag.Origin.X+delta.X,
            Drag.Origin.Y+delta.Y
        )
    end
end)

Connect(UIS.InputEnded,function(input)
    if not Drag.Kind then
        return
    end

    local isMouse = input.UserInputType == Enum.UserInputType.MouseButton1

    local isTouch = input.UserInputType == Enum.UserInputType.Touch
        and input == Drag.Input

    if not (isMouse or isTouch) then
        return
    end

    local kind = Drag.Kind
    local moved = Drag.Moved

    EndDrag()

    if kind == "mini" then
        MakeTween(MiniScale,0.18,Enum.EasingStyle.Back,{
            Scale = 1,
        })

        -- A press without movement is a click, not a drag.
        if not moved then
            RestoreWindow()
        end
    end
end)

--==============================================================
-- BUTTON CONNECTIONS
--==============================================================

Minimize.Activated:Connect(function()
    MinimizeWindow()
end)

Close.Activated:Connect(function()
    BlackHoleClose()
end)

--==============================================================
-- F1 VISIBILITY
--==============================================================

local function ToggleVisibility()
    if minimized then
        RestoreWindow()
    elseif windowOpen then
        BlackHoleClose()
    else
        BlackHoleOpen()
    end
end

Connect(UIS.InputBegan,function(input,processed)
    if processed then
        return
    end

    if input.KeyCode == Enum.KeyCode.F1 then
        ToggleVisibility()
    end
end)

--==============================================================
-- RESOLUTION CHANGE
--==============================================================

local cameraConnection

local function BindCamera(camera)
    if cameraConnection then
        cameraConnection:Disconnect()
        cameraConnection = nil
    end

    if camera then
        cameraConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(
            RefreshViewport
        )

        Connections[#Connections+1] = cameraConnection
    end
end

Connect(Workspace:GetPropertyChangedSignal("CurrentCamera"),function()
    BindCamera(Workspace.CurrentCamera)
    RefreshViewport()
end)

BindCamera(Workspace.CurrentCamera)

--==============================================================
-- PUBLIC INTERFACE
-- shared.UnfoundGUI exposes everything the ESP engine needs:
--   .State / .Hooks                  existing state and callbacks
--   .SetConnectionStatus(bool,text)  header, dashboard, sidebar
--   .AddDetection(name,category,distance)
--   .ClearDetections()
--   .SetEntityStatus(name,text,color)
--   .SetCategory(name,bool)          drive a category from code
--   .Open() / .Close() / .Toggle()
--   .Destroy()
--==============================================================

Interface.Toggle = ToggleVisibility

Interface.Open = function()
    if minimized then
        RestoreWindow()
    elseif not windowOpen then
        BlackHoleOpen()
    end
end

Interface.Close = function()
    if not minimized then
        BlackHoleClose()
    end
end

Interface.SetCategory = function(name,value)
    local setter = CategorySetters[name]

    if setter then
        setter(value)
    end
end

Interface.Destroy = function()
    for _,connection in ipairs(Connections) do
        connection:Disconnect()
    end

    table.clear(Connections)

    if GUI then
        GUI:Destroy()
    end

    if shared.UnfoundGUI == Interface then
        shared.UnfoundGUI = nil
    end
end

shared.UnfoundGUI = Interface

--==============================================================
-- STARTUP
--==============================================================

print("[UNFOUND GUI] Crimson interface loaded.")
print("[UNFOUND GUI] F1 = Black-hole close / reopen")
print("[UNFOUND GUI] Minimize = Squircle")
print("[UNFOUND GUI] Window and squircle dragging are screen-bounded.")
print("[UNFOUND GUI] Crimson interface initialized; scanner engine attaches below.")

--==============================================================
-- UNFOUND ESP ENGINE — CRIMSON GUI REFINED REVISION
-- Kept in its own function to stay below Luau's 200-local-per-function limit.
--==============================================================

local function AttachScannerEngine()
    local CollectionService = game:GetService("CollectionService")
    local Engine = {
        Stopped = false,
        Entries = {},
        EntryList = {},
        EntryIndex = setmetatable({}, {__mode = "k"}),
        VisualCursor = 1,
        EntityCounts = {},
        Queue = {},
        Head = 1,
        Tail = 0,
        ExpansionQueue = {},
        ExpansionHead = 1,
        ExpansionTail = 0,
        Queued = setmetatable({}, {__mode = "k"}),
        Scanned = setmetatable({}, {__mode = "k"}),
        CandidatePrefilter = setmetatable({}, {__mode = "k"}),
        Expanded = setmetatable({}, {__mode = "k"}),
        Watched = setmetatable({}, {__mode = "k"}),
        WatchConnections = setmetatable({}, {__mode = "k"}),
        ObjectValueTargets = setmetatable({}, {__mode = "k"}),
        DescendantEntries = setmetatable({}, {__mode = "k"}),
        RigCache = setmetatable({}, {__mode = "k"}),
        PlayerCharacters = setmetatable({}, {__mode = "k"}),
        Connections = {},
        QueueOverflowed = false,
        ScanRunning = false,
        OverflowRecoveryCount = 0,
        StartScheduled = false,
        ScannedCount = 0,
        Highlights = 0,
        ExternalHighlights = 0,
        ExternalHighlightSeen = setmetatable({}, {__mode = "k"}),
        ExternalHighlightScanReady = false,
        Labels = 0,
        ScanRate = 0,
        LastUpdateWorkMs = 0,
        EffectiveScanBatch = 0,
        EffectiveScanBudgetMs = 0,
        EffectiveScanDelayMs = 0,
        EffectiveUpdateBatch = 0,
    }

    local MAX_QUEUE = 50000
    local MAX_EXPANSION_JOBS = 12000
    local MAX_TOTAL_HIGHLIGHTS = 240 -- leaves headroom below Roblox's 255-client limit
    local HARD_MAX_LABELS = 160
    local HARD_MAX_HIGHLIGHTS = 160
    local LABEL_INTERVAL = 0.55
    local DISTANCE_HYSTERESIS_MIN = 15
    local DISTANCE_HYSTERESIS_MAX = 150

    local function GetCategoryMaxDistance(category)
        if category == "Locations" then
            return math.clamp(tonumber(State.Settings.LocationMaxDistance) or 6000, 250, 10000)
        end
        return math.clamp(tonumber(State.Settings.MaxDistance) or 2000, 50, 5000)
    end

    local function GetMaxLabels()
        return math.clamp(math.floor(tonumber(State.Settings.MaxLabels) or 120), 30, HARD_MAX_LABELS)
    end

    local function GetMaxHighlights()
        return math.clamp(math.floor(tonumber(State.Settings.MaxHighlights) or 120), 20, HARD_MAX_HIGHLIGHTS)
    end

    local function GetFillTransparency()
        if State.Settings.OutlineOnly then
            return 1
        end
        local opacity = math.clamp(tonumber(State.Settings.FillOpacity) or 16, 5, 35) / 100
        return 1 - opacity
    end

    --==========================================================
    -- UNFOUND ENTITY DATABASE
    --==========================================================

    local EntityAliases = {
        "Infected", "Skinwalker", "Watcher", "Husk", "Bacteria",
        "Unknown", "Swarmling", "Arachia", "Broodmother", "Worker", "E-06",
    }

    local KnownEntityNames = {}
    for _, name in ipairs(EntityAliases) do
        KnownEntityNames[name] = true
        Engine.EntityCounts[name] = 0
    end

    local NPCHints = {
        "NPC", "Enemy", "Monster", "Creature", "Hostile", "Mutant",
        "Zombie", "Infected", "Worker", "Guard", "Soldier", "Entity",
    }

    --==========================================================
    -- ITEM DATABASE — names are matched as whole phrases
    --==========================================================

    local ItemAliases = {
        Weapons = {
            "Baseball Bat", "Crowbar", "Glock 19", "GP X-Calibur", "Hatchet",
            "Hunting Knife", "Karambit", "Katana", "Knife", "M249",
            "M4 Carbine", "Mac-10", "Machete", "MP5", "Para Ordnance 1911",
            "Remington 870", "Velshot Y4K", "SIG SG 553", "Mer & Ker",
            "Flamethrower", "Weapon", "Gun", "Pistol", "Rifle", "Shotgun",
            "Revolver", "SMG", "Sniper", "Firearm", "Crossbow",
        },
        Ammo = {
            "Heavy Ammo", "Light Ammo", "Medium Ammo", "Shotgun Ammo", "Ammo",
            "Ammunition", "Bullet", "Bullets", "Cartridge", "Shell", "Magazine", "Mag",
        },
        Armor = {
            "Assault Helmet", "Combat Helmet", "Heavy Vest", "Helmet",
            "Plate Carrier", "Tactical Vest", "Armor", "Armour", "Vest",
            "Kevlar", "Chestplate",
        },
        Shields = {
            -- Specific variants are listed before the generic Shield alias.
            "Police Riot Shield", "SWAT Riot Shield", "Heavy Riot Shield",
            "Riot Shield", "Riot Shields", "RiotShield", "Riot_Shield",
            "Ballistic Riot Shield", "Ballistic Shield", "Ballistic Shields",
            "Portable Ballistic Shield", "Tactical Ballistic Shield",
            "Tactical Shield", "Tactical Shields", "Combat Shield",
            "Heavy Shield", "Police Shield", "SWAT Shield", "Security Shield",
            "Portable Shield", "Tower Shield", "Bulletproof Shield",
            "Protective Shield", "Defensive Shield", "Guard Shield",
            "Shield Tool", "Shield Item", "Shields", "Shield",
        },
        Drinks = {
            "Bottomless Canteen", "Coffee", "Milk", "Soda", "Water", "Drink",
            "Juice", "Cola", "Energy Drink",
        },
        Food = {
            "Apple", "Bread", "Cake", "Energy Bar", "Mysterious Nugget",
            "Orange", "Potato", "Food", "Ration", "Meal", "Meat",
            "Canned Food", "Beans", "Snack", "Sandwich", "Hot Dog",
        },
        Medical = {
            "Adrenaline", "Bandage", "Medkit", "Syringe", "Medical", "Medicine",
            "First Aid", "Gauze", "Painkiller", "Antibiotic",
        },
        Resources = {
            "Barbed Wire", "Battery", "Cart Axle", "Cart Handle", "Cart Wheel",
            "Circuit Board", "Fungal Sample", "Glowstick", "Spray Can", "Stick",
            "Supplies Caller", "Supply Box", "Wood Plank", "Scrap", "Component",
            "Fuel", "Wire", "Wood", "Metal", "Cloth",
        },
        Upgrades = {
            "Entity Detector", "Field Camera", "Handheld Radio", "Holo Sight",
            "Laser Sight", "Silencer", "Whistle", "Attachment", "Suppressor",
            "Scope", "Grip", "Modification",
        },
        Flames = {"Flame", "Fire", "Flames", "Burning", "Blaze", "Inferno"},
        Beartraps = {"Beartrap", "Bear Trap", "Trap"},
        Barricades = {"Barricade", "Barricades", "Blockade", "Barrier"},
        -- One Furniture toggle; labels retain each object's own Model/Tool name.
        -- Cabinets are intentionally not a target alias or a separate category.
        Furniture = {
            "Wooden Wardrobe", "Metal Wardrobe", "Clothing Wardrobe",
            "Wardrobe", "Wardrobes", "Double Wardrobe", "Open Wardrobe",
            "Closet", "Closets", "Storage Closet", "Utility Closet", "Clothes Closet",
            "Linen Closet", "Locker", "Lockers", "Storage Locker", "Supply Locker",
            "School Locker", "Metal Locker", "Dresser", "Chest of Drawers",
            "Drawer Unit", "Drawer", "Drawers", "Filing Drawer", "Desk Drawer",
            "Bookshelf", "Bookshelves", "Bookcase", "Bookcases", "Shelf", "Shelves",
            "Shelving Unit", "Storage Rack", "Wooden Rack", "Metal Rack",
            "Shoe Rack", "Garment Rack", "Coat Rack", "Hutch", "Armoire",
            "Cupboard", "Storage Unit", "Storage Chest", "Storage Trunk", "Trunk",
            "Footlocker", "Nightstand", "Bedside Table", "Vanity", "Side Table",
            "End Table", "Display Shelf", "Wall Shelf", "Pantry Shelf",
        },
        Pallets = {
            "Pallet", "Pallets", "Wooden Pallet", "Pallet Stack",
            "Stacked Pallets", "Cargo Pallet", "Supply Pallet",
        },
        Unknown = {},
    }

    local ItemOrder = {
        "Weapons", "Ammo", "Armor", "Shields", "Drinks", "Food", "Medical",
        "Resources", "Upgrades", "Flames", "Beartraps", "Barricades",
        "Furniture", "Pallets", "Unknown",
    }
    local ItemCategoryLookup = {}
    local ItemCategoryEnabledCount = 0
    for _, categoryName in ipairs(ItemOrder) do
        ItemCategoryLookup[categoryName] = true
        if State.Categories[categoryName] then
            ItemCategoryEnabledCount += 1
        end
    end

    -- Index aliases by first token so each candidate name only checks a small
    -- subset of the item database instead of comparing against every alias.
    local ItemAliasIndex = {}
    for categoryRank, categoryName in ipairs(ItemOrder) do
        for aliasRank, alias in ipairs(ItemAliases[categoryName]) do
            local normalized = string.lower(alias)
        normalized = normalized:gsub("(%a)(%d)", "%1 %2")
        normalized = normalized:gsub("(%d)(%a)", "%1 %2")
        normalized = normalized:gsub("[^%w]+", " ")
            local firstToken = normalized:match("^%s*([%w]+)")
            if firstToken then
                ItemAliasIndex[firstToken] = ItemAliasIndex[firstToken] or {}
                table.insert(ItemAliasIndex[firstToken], {
                    Category = categoryName,
                    Alias = alias,
                    CategoryRank = categoryRank,
                    AliasRank = aliasRank,
                })
            end
        end
    end

    --==========================================================
    -- TAGS AND ATTRIBUTES
    --==========================================================

    local TagMap = {
        ESP_Creature = "Creatures",
        DevESP_Creature = "Creatures",
        Creature = "Creatures",
        Monster = "Creatures",
        Enemy = "Creatures",
        ESP_Entity = "Creatures",
        ESP_Monster = "Creatures",
        ESP_NPC = "Creatures",
        DevESP_Enemy = "Creatures",
        ESP_Weapon = "Weapons",
        ESP_Ammo = "Ammo",
        ESP_Ammunition = "Ammo",
        ESP_Armor = "Armor",
        ESP_Shield = "Shields",
        ESP_Shields = "Shields",
        ESP_RiotShield = "Shields",
        ESP_PoliceRiotShield = "Shields",
        ESP_SWATRiotShield = "Shields",
        ESP_BallisticShield = "Shields",
        ESP_TacticalShield = "Shields",
        ESP_PoliceShield = "Shields",
        ESP_SWATShield = "Shields",
        ESP_ProtectiveShield = "Shields",
        ESP_DefensiveShield = "Shields",
        ESP_PortableShield = "Shields",
        ESP_TowerShield = "Shields",
        DevESP_Shield = "Shields",
        DevESP_RiotShield = "Shields",
        DevESP_BallisticShield = "Shields",
        DevESP_TacticalShield = "Shields",
        DevESP_PoliceShield = "Shields",
        DevESP_SWATShield = "Shields",
        Shield = "Shields",
        RiotShield = "Shields",
        Riot_Shield = "Shields",
        BallisticShield = "Shields",
        TacticalShield = "Shields",
        ESP_Wardrobe = "Furniture",
        ESP_Closet = "Furniture",
        ESP_Locker = "Furniture",
        ESP_Dresser = "Furniture",
        ESP_Drawer = "Furniture",
        ESP_Bookshelf = "Furniture",
        ESP_Bookcase = "Furniture",
        ESP_StorageRack = "Furniture",
        ESP_StorageCloset = "Furniture",
        ESP_StorageLocker = "Furniture",
        ESP_GarmentRack = "Furniture",
        ESP_ShoeRack = "Furniture",
        ESP_Armoire = "Furniture",
        ESP_Cupboard = "Furniture",
        DevESP_Wardrobe = "Furniture",
        DevESP_Closet = "Furniture",
        DevESP_Locker = "Furniture",
        DevESP_Dresser = "Furniture",
        DevESP_Bookshelf = "Furniture",
        ESP_Drink = "Drinks",
        ESP_Food = "Food",
        ESP_Medical = "Medical",
        ESP_Resource = "Resources",
        ESP_Upgrade = "Upgrades",
        ESP_Flame = "Flames",
        ESP_Beartrap = "Beartraps",
        ESP_Barricade = "Barricades",
        ESP_Furniture = "Furniture",
        DevESP_Furniture = "Furniture",
        Furniture = "Furniture",
        Wardrobe = "Furniture",
        Closet = "Furniture",
        Locker = "Furniture",
        ESP_Unknown = "Unknown",
        ESP_UnknownObject = "Unknown",
        DevESP_Unknown = "Unknown",
        ESP_Pallet = "Pallets",
        ESP_Pallets = "Pallets",
        DevESP_Pallet = "Pallets",
        Pallet = "Pallets",
        Pallets = "Pallets",
        ESP_Location = "Locations",
        DevESP_Location = "Locations",
    }

    local CategoryAttributes = {
        ScannerType = true, ESPType = true, Category = true, ItemType = true,
        ObjectType = true, EntityType = true, CreatureType = true, NPCType = true,
        ShieldType = true, DefenseType = true, FurnitureType = true, StorageType = true,
    }
    local CategoryAttributeOrder = {
        "ScannerType", "ESPType", "Category", "ItemType",
        "ObjectType", "EntityType", "CreatureType", "NPCType",
        "ShieldType", "DefenseType", "FurnitureType", "StorageType",
    }

    local AttributeCategoryMap = {
        creature = "Creatures", creatures = "Creatures", monster = "Creatures",
        enemy = "Creatures", npc = "Creatures",
        weapon = "Weapons", weapons = "Weapons", gun = "Weapons", firearm = "Weapons",
        ammo = "Ammo", ammunition = "Ammo",
        armor = "Armor", armour = "Armor",
        shield = "Shields", shields = "Shields", riotshield = "Shields",
        ballisticshield = "Shields", tacticalshield = "Shields",
        policeshield = "Shields", combatshield = "Shields",
        swatshield = "Shields", swatriotshield = "Shields",
        policeriotshield = "Shields", heavyriotshield = "Shields",
        securityshield = "Shields", protectiveshield = "Shields",
        defensiveshield = "Shields", guardshield = "Shields",
        towershield = "Shields", portableshield = "Shields",
        bulletproofshield = "Shields", heavyshield = "Shields",
        drink = "Drinks", drinks = "Drinks", food = "Food",
        medical = "Medical", medicine = "Medical",
        resource = "Resources", resources = "Resources",
        upgrade = "Upgrades", upgrades = "Upgrades",
        flame = "Flames", flames = "Flames", fire = "Flames",
        beartrap = "Beartraps", beartraps = "Beartraps", trap = "Beartraps",
        barricade = "Barricades", barricades = "Barricades",
        furniture = "Furniture", wardrobe = "Furniture", closet = "Furniture",
        locker = "Furniture", storagefurniture = "Furniture", dresser = "Furniture",
        drawer = "Furniture", bookshelf = "Furniture", bookcase = "Furniture",
        cupboard = "Furniture", storagerack = "Furniture", storageunit = "Furniture",
        armoire = "Furniture", hutch = "Furniture", coatrack = "Furniture",
        shoerack = "Furniture", garmentrack = "Furniture", nightstand = "Furniture",
        bedsidetable = "Furniture", vanity = "Furniture", storagetrunk = "Furniture",
        footlocker = "Furniture", wardrobes = "Furniture", closets = "Furniture",
        lockers = "Furniture", drawers = "Furniture", bookshelves = "Furniture",
        bookcases = "Furniture", shelves = "Furniture", shelvingunit = "Furniture",
        metalrack = "Furniture", woodenrack = "Furniture", endtable = "Furniture",
        sidetable = "Furniture",
        unknown = "Unknown", unknownobject = "Unknown", unidentified = "Unknown",
        pallet = "Pallets", pallets = "Pallets",
        woodenpallet = "Pallets", cargopallet = "Pallets",
        location = "Locations", locations = "Locations",
    }

    -- These values may live on the Model, a nested Folder, a Humanoid,
    -- an AnimationController, or a pickup's metadata object.
    local DisplayAttributes = {
        "DisplayName", "EntityName", "CreatureName", "EntityType", "ItemName",
        "LocationName", "NPCType", "CreatureType", "EnemyType",
        "ScannerType", "ESPType", "Category", "ItemType", "ObjectType",
        "ShieldType", "DefenseType", "FurnitureType", "StorageType",
        "ShieldName", "FurnitureName", "StorageName",
        "MonsterType", "MobType", "NPCName", "EnemyName", "MonsterName",
        "MobName", "CharacterName", "UnitName", "Archetype", "Variant",
        "ObjectName", "TypeName", "Entity", "Type",
    }

    local BooleanCreatureAttributes = {
        "IsNPC", "NPC", "IsEnemy", "IsHostile", "Hostile",
        "IsCreature", "IsMonster", "IsEntity", "IsMob",
        "IsEnemyNPC", "IsHostileNPC",
    }
    local BooleanCreatureAttributeLookup = {}
    for _, name in ipairs(BooleanCreatureAttributes) do
        BooleanCreatureAttributeLookup[name] = true
    end
    local DisplayAttributeLookup = {}
    for _, name in ipairs(DisplayAttributes) do
        DisplayAttributeLookup[name] = true
    end

    local RelevantAttributeLookup = {}
    for _, name in ipairs(DisplayAttributes) do
        RelevantAttributeLookup[name] = true
    end
    for _, name in ipairs(CategoryAttributeOrder) do
        RelevantAttributeLookup[name] = true
    end
    for _, name in ipairs(BooleanCreatureAttributes) do
        RelevantAttributeLookup[name] = true
    end
    RelevantAttributeLookup.IsLocation = true
    RelevantAttributeLookup.IsPickup = true
    RelevantAttributeLookup.IsCollectible = true
    RelevantAttributeLookup.IsInteractable = true
    RelevantAttributeLookup.UnknownObject = true
    RelevantAttributeLookup.ScannerUnknown = true
    RelevantAttributeLookup.ESPExclude = true
    RelevantAttributeLookup.DevESP_Exclude = true
    RelevantAttributeLookup.IgnoreESP = true

    --==========================================================
    -- EXCLUSIONS
    --==========================================================

    local FurnitureLookup = {}
    local RecognizedFurnitureLookup = {}
    local RecognizedPalletLookup = {}
    for _, name in ipairs({
        "Metal Door", "White Wooden Door", "Vent", "Dark Blue Couch", "Blue Couch",
        "Table", "Wooden Pallet", "Hutch", "Black Lounge Chair", "Crate",
        "Wooden Wardrobe", "Wooden Side Table", "Metal Wardrobe", "Blue Lounge Chair",
        "Wooden Rack", "Lockers", "Vault", "Lamp", "Corrugated Roof", "H-Beam",
        "Floodlight", "Wardrobe", "Closet", "Storage Closet", "Utility Closet",
        "Locker", "Storage Locker", "Supply Locker", "Dresser", "Drawer",
        "Bookshelf", "Bookcase", "Shelf", "Shelving Unit", "Storage Rack",
        "Armoire", "Cupboard", "Coat Rack", "Storage Unit", "Storage Chest",
        "Shoe Rack", "Garment Rack", "Nightstand", "Bedside Table", "Vanity",
        "Storage Trunk", "Footlocker", "Trunk", "Side Table", "End Table",
    }) do
        local key = string.lower(name):gsub("[^%w]+", " "):gsub("%s+", " ")
        key = key:gsub("^%s+", ""):gsub("%s+$", "")
        FurnitureLookup[key] = true
    end
    for _, alias in ipairs(ItemAliases.Furniture) do
        local key = string.lower(alias):gsub("[^%w]+", " "):gsub("%s+", " ")
        key = key:gsub("^%s+", ""):gsub("%s+$", "")
        RecognizedFurnitureLookup[key] = true
        FurnitureLookup[key] = true
    end
    for _, alias in ipairs(ItemAliases.Pallets) do
        local key = string.lower(alias):gsub("[^%w]+", " "):gsub("%s+", " ")
        key = key:gsub("^%s+", ""):gsub("%s+$", "")
        RecognizedPalletLookup[key] = true
        FurnitureLookup[key] = true
    end

    local GeometryLookup = {
        wall = true, walls = true, floor = true, floors = true,
        ceiling = true, ceilings = true, door = true, doors = true,
        vent = true, vents = true, window = true, windows = true,
        stair = true, stairs = true, staircase = true,
    }

    local DummyLookup = {
        ["dummy"] = true, ["mannequin"] = true, ["test rig"] = true,
        ["testrig"] = true, ["r6 rig"] = true, ["r15 rig"] = true,
        ["display rig"] = true, ["animation rig"] = true,
        ["player dummy"] = true, ["starter character"] = true,
        ["startercharacter"] = true,
    }

    --==========================================================
    -- CONNECTIONS
    --==========================================================

    local function Connect(signal, callback)
        if Engine.Stopped then
            return nil
        end
        local connection = signal:Connect(callback)
        table.insert(Engine.Connections, connection)
        return connection
    end

    local function ConnectWatched(instance, signal, callback)
        if Engine.Stopped or not instance then
            return nil
        end
        local connection = signal:Connect(callback)
        local list = Engine.WatchConnections[instance]
        if not list then
            list = {}
            Engine.WatchConnections[instance] = list
        end
        table.insert(list, connection)
        return connection
    end

    local function DisconnectWatched(instance)
        local list = Engine.WatchConnections[instance]
        if list then
            for _, connection in ipairs(list) do
                pcall(function()
                    connection:Disconnect()
                end)
            end
            Engine.WatchConnections[instance] = nil
        end
        Engine.Watched[instance] = nil
    end

    --==========================================================
    -- NAME HELPERS
    --==========================================================

    local function Normalize(value)
        local text = tostring(value or "")
        text = text:gsub("(%l)(%u)", "%1 %2")
        text = text:gsub("(%a)(%d)", "%1 %2")
        text = text:gsub("(%d)(%a)", "%1 %2")
        text = string.lower(text)
        text = text:gsub("[^%w]+", " ")
        text = text:gsub("%s+", " ")
        text = text:gsub("^%s+", "")
        text = text:gsub("%s+$", "")
        return text
    end

    local LocationLookup = {}
    for _, locationName in ipairs(Locations) do
        LocationLookup[Normalize(locationName)] = true
    end

    local function NameMatches(actual, alias)
        local name = Normalize(actual)
        local wanted = Normalize(alias)
        if name == "" or wanted == "" then
            return false
        end

        -- Whole-phrase matching avoids hits such as "mag" inside unrelated words.
        local paddedName = " " .. name .. " "
        local paddedWanted = " " .. wanted .. " "
        if string.find(paddedName, paddedWanted, 1, true) then
            return true
        end

        -- Handle compact variants such as E06 versus E-06.
        local compactName = name:gsub("%s+", "")
        local compactWanted = wanted:gsub("%s+", "")
        if compactName == compactWanted then
            return true
        end

        -- Roblox may append numeric clone/instance suffixes (for example Worker2).
        if compactName:sub(1, #compactWanted) == compactWanted then
            local suffix = compactName:sub(#compactWanted + 1)
            if suffix ~= "" and suffix:match("^%d+$") then
                return true
            end
        end

        return false
    end

    local function GetAncestors(instance)
        local list = {}
        local cursor = instance
        local depth = 0
        while cursor and cursor ~= Workspace and depth < 15 do
            table.insert(list, cursor)
            cursor = cursor.Parent
            depth += 1
        end
        return list
    end

    local function FindNearestModel(instance)
        local cursor = instance
        while cursor and cursor ~= Workspace do
            if cursor:IsA("Model") then
                return cursor
            end
            cursor = cursor.Parent
        end
        return nil
    end

    local function FindNearestTool(instance)
        local cursor = instance
        while cursor and cursor ~= Workspace do
            if cursor:IsA("Tool") then
                return cursor
            end
            cursor = cursor.Parent
        end
        return nil
    end

    local function IsSupportedNameNode(node, source)
        return node == source
            or node:IsA("Model")
            or node:IsA("Tool")
    end

    local function GetNameCandidates(instance)
        local results = {}
        local owners = {}

        local function add(value, owner)
            if typeof(value) == "string" and value ~= "" then
                table.insert(results, value)
                table.insert(owners, owner)
            end
        end

        for _, node in ipairs(GetAncestors(instance)) do
            if IsSupportedNameNode(node, instance) then
                add(node.Name, node)
            elseif node:IsA("Folder") then
                -- Folder names can carry a class label (for example a
                -- nested folder named Worker), but ordinary container names
                -- are intentionally ignored.
                local isEntityFolder = false
                for _, alias in ipairs(EntityAliases) do
                    if NameMatches(node.Name, alias) then
                        isEntityFolder = true
                        break
                    end
                end
                if not isEntityFolder then
                    for _, hint in ipairs(NPCHints) do
                        if NameMatches(node.Name, hint) then
                            isEntityFolder = true
                            break
                        end
                    end
                end
                if isEntityFolder then
                    add(node.Name, node)
                end
            end

            -- Only inspect metadata-bearing nodes. This avoids reading every
            -- possible attribute from accessories/parts/other ancestors.
            local metadataNode = node == instance
                or node:IsA("Model")
                or node:IsA("Tool")
                or node:IsA("Folder")
                or node:IsA("Humanoid")
                or node:IsA("AnimationController")

            if metadataNode then
                for _, attributeName in ipairs(DisplayAttributes) do
                    add(node:GetAttribute(attributeName), node)
                end
            end

            -- Humanoid.DisplayName is a property, not an attribute.
            if node:IsA("Humanoid") then
                add(node.DisplayName, node)
            end
        end

        if instance:IsA("StringValue") then
            add(instance.Value, instance)
        elseif instance:IsA("ObjectValue") and instance.Value then
            local referenced = instance.Value
            add(referenced.Name, referenced)
            if referenced:IsA("Model") or referenced:IsA("Tool") or referenced:IsA("Folder") then
                for _, attributeName in ipairs(DisplayAttributes) do
                    add(referenced:GetAttribute(attributeName), referenced)
                end
            end
        end

        return results, owners
    end

    local function FindAliasInCandidates(candidates, aliases, owners)
        for candidateIndex, candidate in ipairs(candidates) do
            for _, alias in ipairs(aliases) do
                if NameMatches(candidate, alias) then
                    return alias, owners and owners[candidateIndex] or nil
                end
            end
        end
        return nil, nil
    end

    local function FindAlias(instance, aliases)
        local candidates, owners = GetNameCandidates(instance)
        return FindAliasInCandidates(candidates, aliases, owners)
    end

    local function FindItemCategoryInCandidates(candidates)
        for _, candidate in ipairs(candidates) do
            local normalized = Normalize(candidate)
            local checked = {}
            for token in string.gmatch(normalized, "%S+") do
                local records = ItemAliasIndex[token]
                if records then
                    for _, record in ipairs(records) do
                        local key = record.Category .. ":" .. record.Alias
                        if not checked[key] then
                            checked[key] = true
                            if NameMatches(candidate, record.Alias) then
                                return record.Category, record.Alias
                            end
                        end
                    end
                end
            end
        end
        return nil, nil
    end

    --==========================================================
    -- PLAYER EXCLUSION
    --==========================================================

    local function IsPlayerRelated(instance)
        if not State.Settings.ExcludePlayers then
            return false
        end

        for _, node in ipairs(GetAncestors(instance)) do
            if Engine.PlayerCharacters[node] then
                return true
            end
            if node:IsA("Model") and Players:GetPlayerFromCharacter(node) then
                return true
            end
        end

        return false
    end

    -- Forward declaration: character callbacks may remove tracked targets.
    local RemoveTarget

    local function RemoveCharacterTargets(character)
        if not character then
            return
        end

        Engine.PlayerCharacters[character] = true

        local removal = {}
        for target in pairs(Engine.Entries) do
            if target == character or target:IsDescendantOf(character) then
                table.insert(removal, target)
            end
        end

        for _, target in ipairs(removal) do
            RemoveTarget(target)
        end
    end

    local function WatchPlayer(player)
        if player.Character then
            Engine.PlayerCharacters[player.Character] = true
        end

        Connect(player.CharacterAdded, function(character)
            RemoveCharacterTargets(character)
        end)

        Connect(player.CharacterRemoving, function(character)
            RemoveCharacterTargets(character)
        end)
    end

    for _, player in ipairs(Players:GetPlayers()) do
        WatchPlayer(player)
    end
    Connect(Players.PlayerAdded, WatchPlayer)

    --==========================================================
    -- EXCLUSION CHECKS
    -- Furniture matching is intentionally limited to the candidate
    -- and its nearest Model, not every ancestor room/container.
    --==========================================================

    local function IsDummyModel(model)
        if not model then
            return false
        end
        local normalized = Normalize(model.Name)
        if DummyLookup[normalized] then
            return true
        end
        for dummyName in pairs(DummyLookup) do
            if NameMatches(normalized, dummyName) then
                return true
            end
        end
        return false
    end

    local function IsExcluded(instance)
        for _, node in ipairs(GetAncestors(instance)) do
            if CollectionService:HasTag(node, "DevESP_Excluded") then
                return true
            end

            for attributeName, value in pairs(node:GetAttributes()) do
                if (attributeName == "ESPExclude"
                    or attributeName == "DevESP_Exclude"
                    or attributeName == "IgnoreESP")
                    and (value == true or (typeof(value) == "string" and string.lower(value) == "true")) then
                    return true
                end
            end
        end

        if State.Settings.IgnoreFurniture then
            local ownName = Normalize(instance.Name)
            local model = FindNearestModel(instance)
            local modelName = model and Normalize(model.Name) or ""
            local isFilteredFurniture = FurnitureLookup[ownName] or GeometryLookup[ownName]
                or FurnitureLookup[modelName] or GeometryLookup[modelName]

            if isFilteredFurniture then
                -- A recognized storage-furniture target is allowed through when
                -- Furniture ESP is enabled. General map furniture/geometry stays excluded.
                local recognizedStorage = State.Categories.Furniture == true
                    and (RecognizedFurnitureLookup[ownName] == true
                        or RecognizedFurnitureLookup[modelName] == true)
                local recognizedPallet = State.Categories.Pallets == true
                    and (RecognizedPalletLookup[ownName] == true
                        or RecognizedPalletLookup[modelName] == true)
                if not recognizedStorage and not recognizedPallet then
                    return true
                end
            end
        end

        return false
    end

    --==========================================================
    -- RIG CACHE
    -- Rig inspection is cached and invalidated on descendant changes.
    --==========================================================

    local function InvalidateRigCache(instance)
        for _, node in ipairs(GetAncestors(instance)) do
            if node:IsA("Model") then
                Engine.RigCache[node] = nil
            end
        end
    end

    local function GetRigInfo(model)
        if not model or not model:IsA("Model") then
            return nil
        end

        local cached = Engine.RigCache[model]
        if cached then
            return cached
        end

        -- Standard Roblox rigs keep Humanoid / AnimationController directly
        -- under their Model. Check that fast path first: GetDescendants() here
        -- used to allocate and walk the entire streamed model just to find one
        -- controller, creating a noticeable first-detection hitch.
        local humanoid = model:FindFirstChildOfClass("Humanoid")
        local animationController = model:FindFirstChildOfClass("AnimationController")

        -- Compatibility fallback for games that nest the controller in a
        -- Folder / Configuration / Accessory. Do not cross into nested Models,
        -- because their Humanoid belongs to that child rig instead.
        if not humanoid or not animationController then
            local stack = {}
            for _, child in ipairs(model:GetChildren()) do
                stack[#stack + 1] = child
            end
            local inspected = 0
            while #stack > 0 and (not humanoid or not animationController) and inspected < 256 do
                local node = stack[#stack]
                stack[#stack] = nil
                inspected += 1
                if node:IsA("Humanoid") then
                    humanoid = humanoid or node
                elseif node:IsA("AnimationController") then
                    animationController = animationController or node
                elseif not node:IsA("Model") and (node:IsA("Folder")
                    or node:IsA("Configuration") or node:IsA("Accessory") or node:IsA("Tool")) then
                    local ok, children = pcall(function()
                        return node:GetChildren()
                    end)
                    if ok then
                        for _, child in ipairs(children) do
                            stack[#stack + 1] = child
                        end
                    end
                end
            end
        end

        cached = {
            Humanoid = humanoid,
            AnimationController = animationController,
        }
        Engine.RigCache[model] = cached
        return cached
    end

    local function FindRigModel(instance)
        local fallback = FindNearestModel(instance)
        for _, node in ipairs(GetAncestors(instance)) do
            if node:IsA("Model") then
                local info = GetRigInfo(node)
                if info and (info.Humanoid or info.AnimationController) then
                    return node
                end
            end
        end
        return fallback
    end

    --==========================================================
    -- TAG / ATTRIBUTE DETECTION
    --==========================================================

    local function GetExplicitCategory(instance)
        for _, node in ipairs(GetAncestors(instance)) do
            -- GetTags is cheaper than testing every known tag on every ancestor.
            for _, tagName in ipairs(CollectionService:GetTags(node)) do
                local category = TagMap[tagName]
                if category and (category ~= "Locations" or node == instance) then
                    return category, node
                elseif tagName == "DevESP_Target" then
                    return "Creatures", node
                end
            end

            for attributeName, value in pairs(node:GetAttributes()) do
                if CategoryAttributes[attributeName] and value ~= nil then
                    local key = Normalize(value):gsub("%s+", "")
                    local category = AttributeCategoryMap[key]
                    if category and (category ~= "Locations" or node == instance) then
                        return category, node
                    end
                end
            end
        end
        return nil, nil
    end

    local function HasCreatureMarker(instance)
        -- Creature tags are already handled by GetExplicitCategory. This
        -- pass only checks boolean marker attributes to avoid a second tag scan.
        for _, node in ipairs(GetAncestors(instance)) do
            for attributeName, value in pairs(node:GetAttributes()) do
                if BooleanCreatureAttributeLookup[attributeName]
                    and (value == true or (typeof(value) == "string" and string.lower(value) == "true")) then
                    return true
                end
            end
        end
        return false
    end

    local function HasNPCHintCandidates(candidates)
        for _, candidate in ipairs(candidates) do
            for _, hint in ipairs(NPCHints) do
                if NameMatches(candidate, hint) then
                    return true
                end
            end
        end
        return false
    end

    local function HasUnknownObjectMarker(instance)
        -- Unknown is deliberately opt-in and marker-driven: random map geometry
        -- is not promoted into ESP just because its name is unfamiliar.
        for _, node in ipairs(GetAncestors(instance)) do
            for _, tagName in ipairs(CollectionService:GetTags(node)) do
                if tagName == "Pickup" or tagName == "Collectible"
                    or tagName == "Interactable" or tagName == "DevESP_Unknown"
                    or tagName == "ESP_Unknown" or tagName == "ESP_UnknownObject" then
                    return true
                end
            end

            for attributeName, value in pairs(node:GetAttributes()) do
                if (attributeName == "IsPickup" or attributeName == "IsCollectible"
                    or attributeName == "IsInteractable" or attributeName == "UnknownObject"
                    or attributeName == "ScannerUnknown")
                    and (value == true or (typeof(value) == "string"
                        and string.lower(value) == "true")) then
                    return true
                end
            end
        end

        -- A Tool with no known alias is reviewable as Unknown when enabled.
        return FindNearestTool(instance) ~= nil
    end

    --==========================================================
    -- GUI CATEGORY STATE
    -- Locations are controlled by the dedicated LocationText setting.
    --==========================================================

    local function CategoryEnabled(category)
        if category == "Locations" then
            return State.Settings.LocationText == true or State.Settings.LocationMarkers == true
        end
        return State.Categories[category] == true
    end

    --==========================================================
    -- LOCATION DETECTION
    --==========================================================

    local function FindLocationNode(instance)
        for _, node in ipairs(GetAncestors(instance)) do
            if CollectionService:HasTag(node, "DevESP_Location")
                or CollectionService:HasTag(node, "ESP_Location")
                or node:GetAttribute("IsLocation") == true then
                return node
            end

            -- Also recognize the room/area names already listed in the GUI.
            -- Only the named Model/Folder itself becomes a location target;
            -- its contained creatures and pickups remain independently scannable.
            if node == instance and (node:IsA("Model") or node:IsA("Folder"))
                and LocationLookup[Normalize(node.Name)] then
                return node
            end
        end
        return nil
    end

    --==========================================================
    -- PART / TARGET RESOLUTION
    --==========================================================

    local function ResolvePart(target)
        if not target or not target.Parent then
            return nil
        end

        if target:IsA("BasePart") then
            return target
        end

        if target:IsA("Tool") then
            local handle = target:FindFirstChild("Handle", true)
            if handle and handle:IsA("BasePart") then
                return handle
            end
            return target:FindFirstChildWhichIsA("BasePart", true)
        end

        if target:IsA("Model") then
            if target.PrimaryPart and target.PrimaryPart:IsA("BasePart") then
                return target.PrimaryPart
            end

            for _, partName in ipairs({
                "HumanoidRootPart", "RootPart", "Torso", "UpperTorso", "LowerTorso", "Head",
            }) do
                local part = target:FindFirstChild(partName, true)
                if part and part:IsA("BasePart") then
                    return part
                end
            end

            return target:FindFirstChildWhichIsA("BasePart", true)
        end

        return nil
    end

    local function ResolveTarget(instance, category, ownerNode, aliasEvidence, alias)
        if instance:IsA("ObjectValue") and instance.Value
            and instance.Value:IsDescendantOf(Workspace)
            and (instance.Value:IsA("Model") or instance.Value:IsA("BasePart") or instance.Value:IsA("Tool")) then
            return instance.Value
        end

        if category == "Locations" then
            if ownerNode and (ownerNode:IsA("Model") or ownerNode:IsA("BasePart")) then
                return ownerNode
            end

            local model = FindNearestModel(instance)
            if model then
                return model
            end

            if instance:IsA("BasePart") then
                return instance
            end

            if ownerNode then
                local ownerPart = ownerNode:FindFirstChildWhichIsA("BasePart", true)
                if ownerPart then
                    return ownerPart
                end
            end

            return instance:FindFirstChildWhichIsA("BasePart", true)
        end

        if category == "Creatures" then
            -- Prefer the Model whose own name/type supplied the recognized
            -- entity alias. This avoids creating duplicate ESPs for nested
            -- body-rig Models inside a Worker/Infected container Model.
            if aliasEvidence and alias then
                local exactModel = nil
                local partialModel = nil
                local normalizedAlias = Normalize(alias)
                local compactAlias = normalizedAlias:gsub("%s+", "")

                for _, node in ipairs(GetAncestors(aliasEvidence)) do
                    if node:IsA("Model") then
                        local exact = Normalize(node.Name) == normalizedAlias
                            or Normalize(node.Name):gsub("%s+", "") == compactAlias
                        local matches = exact or NameMatches(node.Name, alias)

                        if not matches then
                            for _, attributeName in ipairs(DisplayAttributes) do
                                local value = node:GetAttribute(attributeName)
                                if typeof(value) == "string" and NameMatches(value, alias) then
                                    matches = true
                                    exact = Normalize(value) == normalizedAlias
                                        or Normalize(value):gsub("%s+", "") == compactAlias
                                    break
                                end
                            end
                        end

                        if matches then
                            partialModel = partialModel or node
                            if exact then
                                exactModel = node
                            end
                        end
                    end
                end

                local namedModel = exactModel or partialModel
                if namedModel then
                    return namedModel
                end
            end

            local rig = FindRigModel(instance)
            if rig then
                return rig
            end

            local model = FindNearestModel(instance)
            if model then
                return model
            end

            if instance:IsA("BasePart") then
                return instance
            end

            return instance:FindFirstChildWhichIsA("BasePart", true)
        end

        local tool = FindNearestTool(instance)
        if tool then
            return tool
        end
        if instance:IsA("Tool") then
            return instance
        end

        local model = FindNearestModel(instance)
        if model then
            return model
        end
        if instance:IsA("BasePart") then
            return instance
        end

        return instance:FindFirstChildWhichIsA("BasePart", true)
    end

    --==========================================================
    -- NAME / DISPLAY HELPERS
    --==========================================================

    local function GetAttributeDisplayName(node)
        if not node then
            return nil
        end
        for _, attributeName in ipairs(DisplayAttributes) do
            local value = node:GetAttribute(attributeName)
            if typeof(value) == "string" and value ~= "" then
                return value
            end
        end
        return nil
    end

    local function GetDisplayName(target, source, alias, category)
        if category == "Creatures" and alias and alias ~= "Unknown" then
            return alias
        end

        for _, node in ipairs(GetAncestors(target)) do
            local value = GetAttributeDisplayName(node)
            if value then
                return value
            end
        end

        if source then
            for _, node in ipairs(GetAncestors(source)) do
                if node:IsA("Humanoid") and node.DisplayName ~= "" then
                    return node.DisplayName
                end
                local value = GetAttributeDisplayName(node)
                if value then
                    return value
                end
            end
        end

        local rig = source and FindRigModel(source) or FindRigModel(target)
        local rigInfo = rig and GetRigInfo(rig) or nil
        if rigInfo and rigInfo.Humanoid and rigInfo.Humanoid.DisplayName ~= "" then
            return rigInfo.Humanoid.DisplayName
        end

        if alias and alias ~= "Unknown" then
            return alias
        end

        if category == "Creatures" then
            return "Unknown Entity"
        end

        if target and target.Name then
            return target.Name
        end

        return source and source.Name or "Target"
    end

    --==========================================================
    -- MAIN CLASSIFIER
    --==========================================================

    local function Classify(instance)
        if not instance or not instance.Parent then
            return nil
        end
        if IsPlayerRelated(instance) or IsExcluded(instance) then
            return nil
        end

        if instance:IsA("ObjectValue") and instance.Value
            and (IsPlayerRelated(instance.Value) or IsExcluded(instance.Value)) then
            return nil
        end

        -- 1. Location tags/attributes.
        local locationNode = FindLocationNode(instance)
        -- A location tag on an area Model must not mask creatures/items inside
        -- that area. Only the tagged anchor itself is a location target.
        if locationNode == instance and CategoryEnabled("Locations") then
            return "Locations", ResolveTarget(instance, "Locations", locationNode), nil, instance
        end

        -- 2. Explicit category tags and category attributes.
        -- Explicit developer metadata still respects the user's category toggles.
        local explicit, ownerNode = GetExplicitCategory(instance)
        if explicit then
            if not CategoryEnabled(explicit) then
                return nil
            end
            local alias, aliasEvidence
            if explicit == "Creatures" then
                alias, aliasEvidence = FindAlias(instance, EntityAliases)
                alias = alias or "Unknown"
            end
            return explicit, ResolveTarget(instance, explicit, ownerNode, aliasEvidence, alias), alias, instance, aliasEvidence
        end

        local wantCreatures = State.Categories.Creatures == true
        local wantItems = ItemCategoryEnabledCount > 0
        if not wantCreatures and not wantItems then
            return nil
        end

        -- Build names once for the active name-based categories. Nested part
        -- names and owning Model names are both represented here.
        local candidates, candidateOwners = GetNameCandidates(instance)

        if wantCreatures then
            -- 3. Known UNFOUND entity aliases on the object or owning Model.
            local entityAlias, aliasEvidence = FindAliasInCandidates(
                candidates,
                EntityAliases,
                candidateOwners
            )
            if entityAlias then
                return "Creatures", ResolveTarget(instance, "Creatures", nil, aliasEvidence, entityAlias), entityAlias, instance, aliasEvidence
            end

            -- 4. Boolean attributes or creature CollectionService tags.
            if HasCreatureMarker(instance) then
                return "Creatures", ResolveTarget(instance, "Creatures"), "Unknown", instance
            end

            -- 5. Humanoid NPC detection. This deliberately includes unnamed rigs;
            -- common Studio dummies and player characters are excluded separately.
            if State.Settings.HumanoidValidation then
                local rig = FindRigModel(instance)
                if rig and not IsDummyModel(rig) then
                    local info = GetRigInfo(rig)
                    if info and info.Humanoid then
                        return "Creatures", rig, "Unknown", instance
                    end
                end
            end

            -- 6. Animated custom NPCs without Humanoids need an NPC hint or marker.
            local animatedRig = FindRigModel(instance)
            if animatedRig and not IsDummyModel(animatedRig) then
                local info = GetRigInfo(animatedRig)
                if info and info.AnimationController and HasNPCHintCandidates(candidates) then
                    return "Creatures", animatedRig, "Unknown", instance
                end
            end
        end

        -- 7. Item-name database is only evaluated when an item category is on.
        if wantItems then
            local itemCategory, itemAlias = FindItemCategoryInCandidates(candidates)
            if itemCategory then
                if State.Categories[itemCategory] then
                    return itemCategory, ResolveTarget(instance, itemCategory), itemAlias, instance
                end
                -- A known match with its own category switched OFF is not Unknown.
                -- Preserve strict category independence.
                return nil
            end
        end

        -- 8. Unknown Object review. Known categories always win above this point.
        if State.Categories.Unknown and HasUnknownObjectMarker(instance) then
            local tool = FindNearestTool(instance)
            local displayName = tool and tool.Name or instance.Name
            return "Unknown", ResolveTarget(instance, "Unknown"), displayName, instance
        end

        -- 9. Legacy fallback: unclassified Tools remain Resources when Unknown is off.
        if State.Categories.Resources then
            local tool = FindNearestTool(instance)
            if tool then
                return "Resources", tool, tool.Name, instance
            end
        end

        return nil
    end

    --==========================================================
    -- DISTANCE
    --==========================================================

    local function GetDistance(part)
        local camera = Workspace.CurrentCamera
        if not camera or not part or not part.Parent then
            return nil
        end
        return (camera.CFrame.Position - part.Position).Magnitude
    end

    --==========================================================
    -- GUI ENTITY STATUS
    --==========================================================

    local function UpdateEntityStatus(name, delta)
        if not KnownEntityNames[name] then
            return
        end

        Engine.EntityCounts[name] = math.max(0, (Engine.EntityCounts[name] or 0) + delta)
        local count = Engine.EntityCounts[name]

        local status = count > 0
            and (count == 1 and "DETECTED" or ("DETECTED x" .. tostring(count)))
            or "SEARCHING"

        pcall(function()
            Interface.SetEntityStatus(name, status, count > 0 and T.Green or T.Muted)
        end)
    end

    --==========================================================
    -- VISUAL CLEANUP
    --==========================================================

    local function RemoveVisuals(entry)
        if not entry then
            return
        end

        if entry.Highlight then
            entry.Highlight:Destroy()
            entry.Highlight = nil
            Engine.Highlights = math.max(0, Engine.Highlights - 1)
        end

        if entry.Billboard then
            entry.Billboard:Destroy()
            entry.Billboard = nil
            Engine.Labels = math.max(0, Engine.Labels - 1)
        end
    end

    local function RebuildEntryIndex(target, entry)
        for _, node in ipairs(entry.IndexedNodes or {}) do
            local targets = Engine.DescendantEntries[node]
            if targets then
                targets[target] = nil
                if next(targets) == nil then
                    Engine.DescendantEntries[node] = nil
                end
            end
        end

        local indexedNodes = {}
        local seenNodes = {}
        local function indexBranch(node)
            local depth = 0
            while node and node ~= Workspace and depth < 32 do
                if seenNodes[node] then
                    break
                end
                seenNodes[node] = true
                local targets = Engine.DescendantEntries[node]
                if not targets then
                    targets = setmetatable({}, {__mode = "k"})
                    Engine.DescendantEntries[node] = targets
                end
                targets[target] = true
                indexedNodes[#indexedNodes + 1] = node
                node = node.Parent
                depth += 1
            end
        end

        indexBranch(target)
        indexBranch(entry.Source)
        indexBranch(entry.AliasEvidence)
        indexBranch(entry.Part)
        entry.IndexedNodes = indexedNodes
    end

    local function RemoveEntryIndex(target, entry)
        for _, node in ipairs(entry.IndexedNodes or {}) do
            local targets = Engine.DescendantEntries[node]
            if targets then
                targets[target] = nil
                if next(targets) == nil then
                    Engine.DescendantEntries[node] = nil
                end
            end
        end
        entry.IndexedNodes = nil
    end

    RemoveTarget = function(target)
        local entry = Engine.Entries[target]
        if not entry then
            return
        end

        RemoveVisuals(entry)
        RemoveEntryIndex(target, entry)

        if entry.Category == "Creatures" and entry.EntityAlias then
            UpdateEntityStatus(entry.EntityAlias, -1)
        end

        Engine.Entries[target] = nil
        local index = Engine.EntryIndex[target]
        if index then
            local lastIndex = #Engine.EntryList
            local lastTarget = Engine.EntryList[lastIndex]
            Engine.EntryList[index] = lastTarget
            Engine.EntryList[lastIndex] = nil
            Engine.EntryIndex[target] = nil
            if lastTarget and lastTarget ~= target then
                Engine.EntryIndex[lastTarget] = index
            end
            if Engine.VisualCursor > #Engine.EntryList then
                Engine.VisualCursor = 1
            end
        end
    end

    local CategoryRemovalGeneration = {}
    local function RemoveCategoryTargets(categoryName)
        CategoryRemovalGeneration[categoryName] = (CategoryRemovalGeneration[categoryName] or 0) + 1
        local generation = CategoryRemovalGeneration[categoryName]
        local removal = {}
        for target, entry in pairs(Engine.Entries) do
            if entry.Category == categoryName then
                removal[#removal + 1] = target
            end
        end

        task.spawn(function()
            local processed = 0
            for _, target in ipairs(removal) do
                if Engine.Stopped or generation ~= CategoryRemovalGeneration[categoryName] then
                    return
                end
                local enabled = categoryName == "Locations"
                    and (State.Settings.LocationText == true or State.Settings.LocationMarkers == true)
                    or State.Categories[categoryName] == true
                local entry = Engine.Entries[target]
                if not enabled and entry and entry.Category == categoryName then
                    RemoveTarget(target)
                end
                processed += 1
                if processed % 100 == 0 then
                    task.wait()
                end
            end
        end)
    end

    --==========================================================
    -- HIGHLIGHT / LABEL CREATION
    --==========================================================

    local function GetCategoryColor(category)
        if category == "Locations" then
            return Color3.fromRGB(125, 220, 255)
        end
        return CategoryColor[category] or T.White
    end

    local function CreateHighlight(target, entry)
        if not Engine.ExternalHighlightScanReady then
            return nil
        end
        if Engine.Highlights >= GetMaxHighlights()
            or Engine.Highlights + Engine.ExternalHighlights >= MAX_TOTAL_HIGHLIGHTS then
            return nil
        end
        if entry.Category == "Locations" and not State.Settings.LocationMarkers then
            return nil
        end

        local adornee = (target:IsA("Model") or target:IsA("BasePart")) and target or entry.Part
        if not adornee then
            return nil
        end

        local color = GetCategoryColor(entry.Category)
        local highlight = Instance.new("Highlight")
        highlight.Name = "UnfoundESPHighlight"
        highlight.Adornee = adornee
        local throughWalls = entry.Category == "Locations"
            and State.Settings.LocationXray
            or entry.Category ~= "Locations" and State.Settings.AlwaysOnTop
        highlight.DepthMode = throughWalls
            and Enum.HighlightDepthMode.AlwaysOnTop
            or Enum.HighlightDepthMode.Occluded
        highlight.FillColor = color
        highlight.OutlineColor = color
        highlight.FillTransparency = entry.Category == "Creatures" and 1
            or entry.Category == "Locations" and 0.94
            or GetFillTransparency()
        highlight.OutlineTransparency = 0
        highlight.Parent = Workspace

        Engine.Highlights += 1
        return highlight
    end

    local function CreateBillboard(entry)
        if Engine.Labels >= GetMaxLabels() or not entry.Part then
            return nil
        end

        local color = GetCategoryColor(entry.Category)
        local isLocation = entry.Category == "Locations"
        local labelSize = isLocation
            and math.clamp(math.floor(tonumber(State.Settings.LocationLabelSize) or 17), 12, 22)
            or math.clamp(math.floor(tonumber(State.Settings.LabelSize) or 13), 10, 18)
        local labelWidth = isLocation
            and math.clamp(labelSize * 18, 250, 360)
            or math.clamp(labelSize * 17, 190, 300)
        local billboard = Instance.new("BillboardGui")
        billboard.Name = "UnfoundESPLabel"
        billboard.Adornee = entry.Part
        billboard.Size = UDim2.fromOffset(labelWidth, isLocation and 36 or 30)
        billboard.StudsOffset = Vector3.new(0, math.clamp(tonumber(State.Settings.LabelOffset) or 27, 10, 50) / 10, 0)
        billboard.AlwaysOnTop = entry.Category ~= "Locations" or State.Settings.LocationXray == true
        billboard.LightInfluence = 0
        billboard.MaxDistance = GetCategoryMaxDistance(entry.Category)

        local label = Instance.new("TextLabel")
        label.Name = "Text"
        label.Position = UDim2.fromOffset(4, 0)
        label.Size = UDim2.new(1, -8, 1, 0)
        label.BackgroundTransparency = isLocation and 0.12 or 1
        label.BackgroundColor3 = Color3.fromRGB(7, 34, 58)
        label.TextColor3 = color
        label.TextStrokeColor3 = Color3.new(0, 0, 0)
        label.TextStrokeTransparency = 0.12
        label.Font = Enum.Font.GothamBold
        if isLocation then
            local corner = Instance.new("UICorner")
            corner.CornerRadius = UDim.new(0, 7)
            corner.Parent = label
            local outline = Instance.new("UIStroke")
            outline.Color = Color3.fromRGB(65, 180, 245)
            outline.Thickness = 1
            outline.Transparency = 0.18
            outline.Parent = label
        end
        label.TextSize = labelSize
        label.TextWrapped = false
        label.TextTruncate = Enum.TextTruncate.AtEnd
        label.TextXAlignment = Enum.TextXAlignment.Center
        label.TextYAlignment = Enum.TextYAlignment.Center
        label.Text = entry.DisplayName
        label.Parent = billboard

        billboard.Parent = PlayerGui
        Engine.Labels += 1
        return billboard
    end

    local function EnsureHealthTrack(billboard)
        local existing = billboard:FindFirstChild("HealthTrack")
        if existing then
            return existing
        end

        local track = Instance.new("Frame")
        track.Name = "HealthTrack"
        track.Position = UDim2.new(0, 8, 1, -7)
        track.Size = UDim2.new(1, -16, 0, 4)
        track.BackgroundColor3 = Color3.fromRGB(20, 22, 27)
        track.BackgroundTransparency = 0.08
        track.BorderSizePixel = 0
        track.Parent = billboard

        local trackCorner = Instance.new("UICorner")
        trackCorner.CornerRadius = UDim.new(1, 0)
        trackCorner.Parent = track

        local fill = Instance.new("Frame")
        fill.Name = "Fill"
        fill.Size = UDim2.fromScale(1, 1)
        fill.BackgroundColor3 = T.Green
        fill.BorderSizePixel = 0
        fill.Parent = track

        local fillCorner = Instance.new("UICorner")
        fillCorner.CornerRadius = UDim.new(1, 0)
        fillCorner.Parent = fill
        return track
    end

    local function UpdateBillboard(entry, distance)
        local billboard = entry.Billboard
        if not billboard or not billboard.Parent then
            return
        end

        local label = billboard:FindFirstChild("Text")
        if not label then
            return
        end

        local text = entry.DisplayName
        if entry.Category == "Locations" then
            text = "LOCATION  •  " .. text
        elseif State.Settings.ShowCategory then
            text = string.upper(entry.Category) .. "  •  " .. text
        end

        local wantsDistance = entry.Category == "Locations"
            and State.Settings.LocationDistance
            or entry.Category ~= "Locations" and State.Settings.Distance
        if wantsDistance and distance then
            text ..= "  •  " .. tostring(math.floor(distance + 0.5)) .. " studs"
        end

        local isLocation = entry.Category == "Locations"
        local labelSize = isLocation
            and math.clamp(math.floor(tonumber(State.Settings.LocationLabelSize) or 17), 12, 22)
            or math.clamp(math.floor(tonumber(State.Settings.LabelSize) or 13), 10, 18)
        local isCreature = entry.Category == "Creatures"
        local wantsHealth = isCreature and (State.Settings.HealthBars or State.Settings.HealthPercentage)
        local healthTrack = billboard:FindFirstChild("HealthTrack")
        if State.Settings.HealthBars and isCreature then
            healthTrack = healthTrack or EnsureHealthTrack(billboard)
        elseif healthTrack then
            healthTrack:Destroy()
            healthTrack = nil
        end

        local hasHealth = false
        local healthFraction = nil
        if wantsHealth then
            -- GetRigInfo is cached per Model and invalidated by descendant changes.
            local rig = FindRigModel(entry.Source or entry.Target or entry.Part)
            local rigInfo = rig and GetRigInfo(rig) or nil
            local humanoid = rigInfo and rigInfo.Humanoid or nil
            if humanoid and humanoid.Parent then
                hasHealth = true
                local maximum = math.max(tonumber(humanoid.MaxHealth) or 0, 1)
                local health = math.clamp(tonumber(humanoid.Health) or 0, 0, maximum)
                healthFraction = health / maximum
                if healthTrack then
                    healthTrack.Visible = true
                    local fill = healthTrack:FindFirstChild("Fill")
                    if fill then
                        fill.Size = UDim2.fromScale(healthFraction, 1)
                        fill.BackgroundColor3 = Color3.fromRGB(235, 70, 78):Lerp(T.Green, healthFraction)
                    end
                end
            end
        end

        if healthTrack and not hasHealth then
            healthTrack.Visible = false
        end
        if State.Settings.HealthPercentage and healthFraction then
            text ..= string.format("  •  %d%% HP", math.floor(healthFraction * 100 + 0.5))
        end

        label.TextSize = labelSize
        label.Text = text
        label.TextColor3 = GetCategoryColor(entry.Category)
        label.Size = (State.Settings.HealthBars and hasHealth)
            and UDim2.new(1, -8, 0, 23)
            or UDim2.new(1, -8, 1, 0)
        local labelWidth = isLocation
            and math.clamp(labelSize * 18, 250, 360)
            or math.clamp(labelSize * 17, 190, 300)
        billboard.Size = UDim2.fromOffset(
            labelWidth,
            isLocation and 36 or (State.Settings.HealthBars and hasHealth) and 38 or 30
        )
    end

    --==========================================================
    -- REGISTRATION / ENTITY ALIAS UPGRADES
    --==========================================================

    local function RegisterTarget(target, category, alias, source, aliasEvidence)
        if Engine.Stopped or not State.Master or not target or not target.Parent then
            return
        end
        if not CategoryEnabled(category) then
            return
        end
        -- Keep a pending entry even if the model has not streamed its BaseParts yet.
        -- The visual updater retries ResolvePart without losing the classification.
        local part = ResolvePart(target)

        if category == "Creatures" and not KnownEntityNames[alias] then
            alias = "Unknown"
        end

        local entry = Engine.Entries[target]

        if entry then
            local oldCategory = entry.Category
            local oldPart = entry.Part
            local oldSource = entry.Source
            local oldAliasEvidence = entry.AliasEvidence

            if entry.Category ~= category then
                RemoveVisuals(entry)
                if entry.Category == "Creatures" and entry.EntityAlias then
                    UpdateEntityStatus(entry.EntityAlias, -1)
                end
                entry.Category = category
                entry.EntityAlias = nil
                entry.AliasEvidence = nil
                entry.AliasEvidenceInvalidated = false
            end

            if category == "Creatures" then
                local oldAlias = entry.EntityAlias
                local nextAlias = alias or "Unknown"
                local nextEvidence = aliasEvidence

                -- A generic Humanoid pass must never downgrade a target's
                -- known alias unless the original evidence node itself changed.
                if oldAlias and oldAlias ~= "Unknown"
                    and nextAlias == "Unknown"
                    and entry.AliasEvidence ~= source
                    and not entry.AliasEvidenceInvalidated then
                    nextAlias = oldAlias
                    nextEvidence = entry.AliasEvidence
                end

                if nextAlias ~= oldAlias then
                    if oldAlias then
                        UpdateEntityStatus(oldAlias, -1)
                    end
                    UpdateEntityStatus(nextAlias, 1)
                end

                entry.EntityAlias = nextAlias
                entry.AliasEvidence = nextEvidence
                entry.AliasEvidenceInvalidated = false
            end

            entry.Part = part
            entry.Source = source or entry.Source
            entry.DisplayName = GetDisplayName(
                target,
                source or entry.Source,
                entry.EntityAlias or alias,
                category
            )
            entry.LastClassified = os.clock()
            if oldCategory ~= entry.Category
                or oldPart ~= entry.Part
                or oldSource ~= entry.Source
                or oldAliasEvidence ~= entry.AliasEvidence then
                RebuildEntryIndex(target, entry)
            end
            return
        end

        local displayName = GetDisplayName(target, source, alias, category)

        entry = {
            Target = target,
            Category = category,
            EntityAlias = category == "Creatures" and alias or nil,
            AliasEvidence = category == "Creatures" and aliasEvidence or nil,
            AliasEvidenceInvalidated = false,
            DisplayName = displayName,
            Source = source,
            Part = part,
            Highlight = nil,
            Billboard = nil,
            LastLabelUpdate = 0,
            NextHighlightAttempt = 0,
            LastClassified = os.clock(),
            InRange = nil,
            DistanceSquared = nil,
            NextPartResolve = 0,
        }

        Engine.Entries[target] = entry
        Engine.EntryList[#Engine.EntryList + 1] = target
        Engine.EntryIndex[target] = #Engine.EntryList
        RebuildEntryIndex(target, entry)

        if category == "Creatures" then
            UpdateEntityStatus(alias, 1)
        end

        if category ~= "Locations" then
            pcall(function()
                Interface.AddDetection(displayName, category, GetDistance(part))
            end)
        end
    end

    --==========================================================
    -- CLASSIFICATION AND RE-EVALUATION
    --==========================================================

    local ReevaluateAncestors

    local function IsInterestingFolder(instance)
        if not instance:IsA("Folder") then
            return false
        end

        -- Inspect only the folder's own name. Ancestor names are evaluated
        -- separately when its children are classified.
        for _, alias in ipairs(EntityAliases) do
            if NameMatches(instance.Name, alias) then
                return true
            end
        end
        for _, hint in ipairs(NPCHints) do
            if NameMatches(instance.Name, hint) then
                return true
            end
        end
        if LocationLookup[Normalize(instance.Name)] then
            return true
        end

        for _, tagName in ipairs(CollectionService:GetTags(instance)) do
            if TagMap[tagName] or tagName == "DevESP_Target"
                or tagName == "DevESP_Excluded" or tagName == "Pickup"
                or tagName == "Collectible" or tagName == "Interactable" then
                return true
            end
        end

        for attributeName in pairs(instance:GetAttributes()) do
            if RelevantAttributeLookup[attributeName] then
                return true
            end
        end

        return false
    end

    local function IsInterestingNestedMetadata(instance)
        local isSupported = instance:IsA("ObjectValue")
            or instance:IsA("Attachment")
            or instance:IsA("Bone")
            or instance:IsA("Accessory")
            or instance:IsA("Configuration")

        if not isSupported then
            return false
        end

        -- Check only this node's own identity/metadata. Looking through its
        -- ancestors here would make every attachment inside a Worker model
        -- a separate queue candidate.
        for _, alias in ipairs(EntityAliases) do
            if NameMatches(instance.Name, alias) then
                return true
            end
        end
        for _, hint in ipairs(NPCHints) do
            if NameMatches(instance.Name, hint) then
                return true
            end
        end

        local attributes = instance:GetAttributes()
        for attributeName, value in pairs(attributes) do
            if RelevantAttributeLookup[attributeName] then
                return true
            end
            if DisplayAttributeLookup[attributeName] and typeof(value) == "string" then
                for _, alias in ipairs(EntityAliases) do
                    if NameMatches(value, alias) then
                        return true
                    end
                end
            end
        end

        for _, tagName in ipairs(CollectionService:GetTags(instance)) do
            if TagMap[tagName] or tagName == "DevESP_Target"
                or tagName == "DevESP_Excluded" or tagName == "Pickup"
                or tagName == "Collectible" or tagName == "Interactable" then
                return true
            end
        end

        if instance:IsA("ObjectValue") and instance.Value then
            if instance.Value:IsA("Model") or instance.Value:IsA("BasePart")
                or instance.Value:IsA("Tool") then
                return true
            end
        end

        return false
    end

    local function HasAliasOrItemCandidate(value)
        if typeof(value) ~= "string" or value == "" then
            return false
        end
        for _, alias in ipairs(EntityAliases) do
            if NameMatches(value, alias) then
                return true
            end
        end
        local normalized = Normalize(value)
        for token in string.gmatch(normalized, "%S+") do
            local records = ItemAliasIndex[token]
            if records then
                for _, record in ipairs(records) do
                    if NameMatches(value, record.Alias) then
                        return true
                    end
                end
            end
        end
        return false
    end

    local function IsCandidate(instance)
        if instance:IsA("Model") or instance:IsA("Tool")
            or instance:IsA("Humanoid") or instance:IsA("AnimationController")
            or instance:IsA("StringValue") or instance:IsA("ObjectValue") then
            return true
        end
        if instance:IsA("Folder") then
            return IsInterestingFolder(instance)
        end
        if instance:IsA("BasePart") then
            -- Most streamed models contain many decorative/body BaseParts.
            -- Their owning Model is already scanned, so inspect a Part directly
            -- only when it carries metadata/tags or a useful name. Avoid building
            -- a temporary candidates array for every ordinary limb/mesh.
            for _, tagName in ipairs(CollectionService:GetTags(instance)) do
                if TagMap[tagName] or tagName == "DevESP_Target"
                    or tagName == "DevESP_Excluded" then
                    return true
                end
            end
            for attributeName in pairs(instance:GetAttributes()) do
                if RelevantAttributeLookup[attributeName] then
                    return true
                end
            end

            if HasAliasOrItemCandidate(instance.Name) then
                return true
            end
            for _, attributeName in ipairs(DisplayAttributes) do
                if HasAliasOrItemCandidate(instance:GetAttribute(attributeName)) then
                    return true
                end
            end
            return false
        end
        return IsInterestingNestedMetadata(instance)
    end

    local function ConsiderInstance(instance, candidateKnown)
        if Engine.Stopped or not State.Master or not instance or not instance.Parent then
            return
        end

        if not candidateKnown and not IsCandidate(instance) then
            return
        end

        local category, target, alias, _, aliasEvidence = Classify(instance)
        local isObjectValue = instance:IsA("ObjectValue")
        local previousReferenceTarget = isObjectValue and Engine.ObjectValueTargets[instance] or nil

        -- An ObjectValue can be retargeted after it is created. If it was the
        -- last source for the old target, reclassify that target without the
        -- reference before moving the reference to its new target.
        if isObjectValue and previousReferenceTarget and previousReferenceTarget ~= target then
            local oldEntry = Engine.Entries[previousReferenceTarget]
            if oldEntry and oldEntry.Source == instance then
                local oldCategory, oldTarget, oldAlias, _, oldEvidence = Classify(previousReferenceTarget)
                if oldCategory and oldTarget and CategoryEnabled(oldCategory) then
                    if oldTarget ~= previousReferenceTarget then
                        RemoveTarget(previousReferenceTarget)
                    end
                    RegisterTarget(oldTarget, oldCategory, oldAlias, previousReferenceTarget, oldEvidence)
                else
                    RemoveTarget(previousReferenceTarget)
                end
            end
        end

        if isObjectValue then
            Engine.ObjectValueTargets[instance] = target
        end

        if category and target then
            if CategoryEnabled(category) then
                RegisterTarget(target, category, alias, instance, aliasEvidence)
            elseif Engine.Entries[target] then
                RemoveTarget(target)
            end
        else
            ReevaluateAncestors(instance)
        end
    end

    local function ReevaluateEntry(target)
        local entry = Engine.Entries[target]
        if not entry then
            return
        end

        local source = entry.Source
        if not source or not source.Parent then
            source = target
        end

        local category, newTarget, alias, _, aliasEvidence = Classify(source)
        if not category or not newTarget then
            if target.Parent and target:IsDescendantOf(Workspace) and CategoryEnabled(entry.Category) then
                entry.Source = target
                entry.Part = ResolvePart(target)
                entry.NextPartResolve = os.clock() + 0.25
                RebuildEntryIndex(target, entry)
                if not entry.Part then
                    entry.WantsLabel = false
                    RemoveVisuals(entry)
                end
                return
            end
            RemoveTarget(target)
            return
        end
        if not CategoryEnabled(category) then
            RemoveTarget(target)
            return
        end

        if newTarget ~= target then
            RemoveTarget(target)
            RegisterTarget(newTarget, category, alias, source, aliasEvidence)
        else
            RegisterTarget(target, category, alias, source, aliasEvidence)
        end
    end

    ReevaluateAncestors = function(instance)
        for _, node in ipairs(GetAncestors(instance)) do
            if Engine.Entries[node] then
                ReevaluateEntry(node)
            end
        end
    end

    local ReevaluateGeneration = 0
    local function ReevaluateAll()
        ReevaluateGeneration += 1
        local generation = ReevaluateGeneration
        local targets = {}
        for target in pairs(Engine.Entries) do
            targets[#targets + 1] = target
        end

        task.spawn(function()
            local processed = 0
            for _, target in ipairs(targets) do
                if Engine.Stopped or generation ~= ReevaluateGeneration then
                    return
                end
                if Engine.Entries[target] then
                    ReevaluateEntry(target)
                end
                processed += 1
                -- Yield in bounded chunks; do not block the UI thread on
                -- large maps when a global filter/validation option changes.
                if processed % 100 == 0 then
                    task.wait()
                end
            end
        end)
    end

    --==========================================================
    -- ATTRIBUTE / NAME WATCHERS
    --==========================================================

    local function HasRelevantAttributes(instance)
        for attributeName in pairs(instance:GetAttributes()) do
            if RelevantAttributeLookup[attributeName] then
                return true
            end
        end
        return false
    end

    local function IsRecognizedName(instance)
        -- For a BasePart watcher, inspect only its own name/attributes. Its
        -- owning Model already has its own Name/Attribute watchers.
        local candidates = {instance.Name}
        if instance:IsA("Humanoid") and instance.DisplayName ~= "" then
            table.insert(candidates, instance.DisplayName)
        end
        for _, attributeName in ipairs(DisplayAttributes) do
            local value = instance:GetAttribute(attributeName)
            if typeof(value) == "string" and value ~= "" then
                table.insert(candidates, value)
            end
        end

        if FindAliasInCandidates(candidates, EntityAliases) then
            return true
        end
        local category = FindItemCategoryInCandidates(candidates)
        return category ~= nil
    end

    local function WatchAttributes(instance)
        if Engine.Watched[instance] then
            return
        end

        local isModelOrTool = instance:IsA("Model") or instance:IsA("Tool")
        local isPart = instance:IsA("BasePart")
        local isStringValue = instance:IsA("StringValue")
        local isObjectValue = instance:IsA("ObjectValue")
        local isHumanoid = instance:IsA("Humanoid")
        local isAnimationController = instance:IsA("AnimationController")
        local isFolder = instance:IsA("Folder")
        local isInterestingFolder = IsInterestingFolder(instance)
        local isNestedMetadata = instance:IsA("Attachment")
            or instance:IsA("Bone")
            or instance:IsA("Accessory")
            or instance:IsA("Configuration")

        if not (isModelOrTool or isPart or isStringValue or isObjectValue
            or isHumanoid or isAnimationController or isFolder or isInterestingFolder or isNestedMetadata) then
            return
        end

        local hasRelevantAttributes = HasRelevantAttributes(instance)
        local watchAttributes = isModelOrTool or isHumanoid
            or isAnimationController or isFolder or isStringValue or isObjectValue
            or isInterestingFolder or hasRelevantAttributes
        local watchName = isModelOrTool
            or isFolder
            or isStringValue
            or isObjectValue
            or isInterestingFolder
            or (isPart and (hasRelevantAttributes or IsRecognizedName(instance)))
            or (isNestedMetadata and (hasRelevantAttributes or IsRecognizedName(instance)))
            or (isHumanoid and true)
            or (isAnimationController and true)

        if not watchAttributes and not watchName and not isStringValue and not isObjectValue then
            return
        end

        Engine.Watched[instance] = true

        if watchAttributes then
            ConnectWatched(instance, instance.AttributeChanged, function()
                if not Engine.Stopped and State.Master then
                    InvalidateRigCache(instance)
                    ConsiderInstance(instance)
                    ReevaluateAncestors(instance)
                end
            end)
        end

        if watchName then
            ConnectWatched(instance, instance:GetPropertyChangedSignal("Name"), function()
                if not Engine.Stopped and State.Master then
                    InvalidateRigCache(instance)
                    ConsiderInstance(instance)
                    ReevaluateAncestors(instance)
                end
            end)
        end

        if isHumanoid then
            ConnectWatched(instance, instance:GetPropertyChangedSignal("DisplayName"), function()
                if not Engine.Stopped and State.Master then
                    ConsiderInstance(instance)
                    ReevaluateAncestors(instance)
                end
            end)
        end

        if isStringValue or isObjectValue then
            ConnectWatched(instance, instance:GetPropertyChangedSignal("Value"), function()
                if not Engine.Stopped and State.Master then
                    ConsiderInstance(instance)
                    ReevaluateAncestors(instance)
                end
            end)
        end
    end

    --==========================================================
    -- INCREMENTAL SCAN QUEUE
    --==========================================================

    local StartWorker
    local Enqueue

    local function CanExpandForScan(instance)
        return instance == Workspace
            or instance:IsA("Model")
            or instance:IsA("Folder")
            or instance:IsA("Tool")
            or instance:IsA("Accessory")
            or instance:IsA("Configuration")
            or instance:IsA("Attachment")
            or instance:IsA("Bone")
            or instance:IsA("BasePart")
    end

    local function QueueExpansion(instance)
        -- Values, Humanoids, Animators, constraints and other leaf instances
        -- cannot contribute useful scanner children; avoid allocating an empty
        -- GetChildren array for every one of them.
        if not CanExpandForScan(instance) then
            return
        end
        if Engine.Expanded[instance] then
            return
        end
        local ok, children = pcall(function()
            return instance:GetChildren()
        end)
        if not ok or type(children) ~= "table" then
            return
        end
        Engine.Expanded[instance] = true
        if #children == 0 then
            return
        end
        if Engine.ExpansionTail - Engine.ExpansionHead + 1 >= MAX_EXPANSION_JOBS then
            Engine.QueueOverflowed = true
            return
        end
        Engine.ExpansionTail += 1
        Engine.ExpansionQueue[Engine.ExpansionTail] = {
            Children = children,
            Index = 1,
        }
    end

    local function ProcessOneExpansion()
        while Engine.ExpansionHead <= Engine.ExpansionTail do
            local job = Engine.ExpansionQueue[Engine.ExpansionHead]
            if not job then
                Engine.ExpansionHead += 1
            else
                local child = job.Children[job.Index]
                if child then
                    job.Index += 1
                    Enqueue(child, false)
                    if job.Index > #job.Children then
                        Engine.ExpansionQueue[Engine.ExpansionHead] = nil
                        Engine.ExpansionHead += 1
                    end
                    return true
                end
                Engine.ExpansionQueue[Engine.ExpansionHead] = nil
                Engine.ExpansionHead += 1
            end
        end
        return false
    end

    Enqueue = function(instance, force)
        if Engine.Stopped or not State.Master or not instance or instance == Workspace then
            return
        end
        if not instance:IsDescendantOf(Workspace) then
            return
        end
        if Engine.Queued[instance] then
            return
        end
        if Engine.Scanned[instance] and not force then
            return
        end

        if Engine.Tail - Engine.Head + 1 >= MAX_QUEUE then
            Engine.QueueOverflowed = true
            return
        end

        Engine.Tail += 1
        Engine.Queue[Engine.Tail] = instance
        Engine.Queued[instance] = true

        if not Engine.ScanRunning and StartWorker then
            if State.Settings.StreamBurstGuard then
                if not Engine.StartScheduled then
                    Engine.StartScheduled = true
                    task.defer(function()
                        Engine.StartScheduled = false
                        if not Engine.ScanRunning and not Engine.Stopped then
                            StartWorker()
                        end
                    end)
                end
            else
                StartWorker()
            end
        end
    end

    local function EnqueueWithAncestors(instance, force)
        if not instance then
            return
        end
        Enqueue(instance, force == true)

        local cursor = instance.Parent
        local depth = 0
        while cursor and cursor ~= Workspace and depth < 10 do
            if cursor:IsA("Model") or cursor:IsA("Tool") then
                Enqueue(cursor, false)
            end
            cursor = cursor.Parent
            depth += 1
        end
    end

    StartWorker = function()
        if Engine.ScanRunning or Engine.Stopped then
            return
        end

        Engine.ScanRunning = true

        task.spawn(function()
            local rateWindowStart = os.clock()
            local rateWindowCount = 0

            while not Engine.Stopped do
                local processed = 0
                local scannedInBurst = 0
                local batchStarted = os.clock()

                local scanBatch = math.clamp(
                    math.floor(tonumber(State.Settings.ScanBatchSize) or 24),
                    10,
                    100
                )
                local scanBudgetSeconds = math.clamp(
                    (tonumber(State.Settings.ScanBudgetMs) or 2.5) / 1000,
                    0.001,
                    0.008
                )
                local scanDelay = math.clamp(
                    (tonumber(State.Settings.ScanDelayMs) or 20) / 1000,
                    0.01,
                    0.15
                )
                local pendingWork = math.max(0, Engine.Tail - Engine.Head + 1)
                    + math.max(0, Engine.ExpansionTail - Engine.ExpansionHead + 1)

                if State.Settings.AdaptiveThrottle then
                    local visualCost = Engine.LastUpdateWorkMs or 0
                    if visualCost >= 4.5 then
                        scanBatch = math.max(10, math.floor(scanBatch * 0.65))
                        scanBudgetSeconds = math.max(0.001, scanBudgetSeconds * 0.65)
                        scanDelay = math.min(0.15, scanDelay * 1.45)
                    elseif visualCost >= 2.8 then
                        scanBatch = math.max(10, math.floor(scanBatch * 0.82))
                        scanBudgetSeconds = math.max(0.001, scanBudgetSeconds * 0.82)
                        scanDelay = math.min(0.15, scanDelay * 1.18)
                    elseif visualCost <= 1.2 and pendingWork > scanBatch * 4 then
                        scanBatch = math.min(100, math.floor(scanBatch * 1.12))
                        scanBudgetSeconds = math.min(0.008, scanBudgetSeconds * 1.10)
                        scanDelay = math.max(0.01, scanDelay * 0.88)
                    end
                end

                Engine.EffectiveScanBatch = scanBatch
                Engine.EffectiveScanBudgetMs = scanBudgetSeconds * 1000
                Engine.EffectiveScanDelayMs = scanDelay * 1000

                while (Engine.Head <= Engine.Tail or Engine.ExpansionHead <= Engine.ExpansionTail)
                    and processed < scanBatch
                    and (processed == 0 or os.clock() - batchStarted < scanBudgetSeconds) do
                    processed += 1

                    -- Interleave traversal and classification. A very wide model
                    -- cannot delay all its item checks until every child is queued.
                    local didExpand = false
                    if Engine.ExpansionHead <= Engine.ExpansionTail
                        and (Engine.Head > Engine.Tail or processed % 2 == 0) then
                        didExpand = ProcessOneExpansion()
                    end

                    if not didExpand and Engine.Head <= Engine.Tail then
                        local instance = Engine.Queue[Engine.Head]
                        Engine.Queue[Engine.Head] = nil
                        Engine.Head += 1

                        if instance then
                            Engine.Queued[instance] = nil

                            if instance.Parent and instance:IsDescendantOf(Workspace) then
                                Engine.Scanned[instance] = true
                                Engine.ScannedCount += 1
                                scannedInBurst += 1
                                local prefiltered = Engine.CandidatePrefilter[instance]
                                Engine.CandidatePrefilter[instance] = nil
                                if prefiltered or IsCandidate(instance) then
                                    WatchAttributes(instance)
                                    ConsiderInstance(instance, true)
                                end

                                QueueExpansion(instance)
                            end
                        end
                    elseif not didExpand and Engine.Head > Engine.Tail then
                        ProcessOneExpansion()
                    end
                end

                rateWindowCount += scannedInBurst
                local rateElapsed = os.clock() - rateWindowStart
                if rateElapsed >= 1 then
                    Engine.ScanRate = rateWindowCount / rateElapsed
                    rateWindowCount = 0
                    rateWindowStart = os.clock()
                end

                if Engine.Head > Engine.Tail and Engine.ExpansionHead > Engine.ExpansionTail then
                    if rateWindowCount > 0 then
                        Engine.ScanRate = rateWindowCount / math.max(os.clock() - rateWindowStart, 0.01)
                    end
                    Engine.Head = 1
                    Engine.Tail = 0
                    Engine.ScanRunning = false
                    return
                end

                task.wait(scanDelay)
            end

            Engine.ScanRunning = false
        end)
    end

    local function RescanWorkspace()
        if Engine.Stopped or not State.Master then
            return
        end

        Engine.QueueOverflowed = false
        Engine.ScanRate = 0
        table.clear(Engine.Queue)
        Engine.Head = 1
        Engine.Tail = 0
        table.clear(Engine.ExpansionQueue)
        Engine.ExpansionHead = 1
        Engine.ExpansionTail = 0
        table.clear(Engine.Queued)
        table.clear(Engine.Scanned)
        table.clear(Engine.CandidatePrefilter)
        table.clear(Engine.Expanded)
        Engine.ScannedCount = 0

        for _, child in ipairs(Workspace:GetChildren()) do
            Enqueue(child, true)
        end

        if not Engine.ScanRunning then
            StartWorker()
        end
    end

    -- A queue-cap hit no longer leaves the scanner permanently incomplete.
    -- Once the current worker drains, this monitor performs a paced full rescan.
    local overflowWindowStarted = os.clock()
    local overflowRecoveryCount = 0
    local lastOverflowRecovery = 0

    task.spawn(function()
        while not Engine.Stopped do
            task.wait(2)
            if Engine.QueueOverflowed and not Engine.ScanRunning and State.Master then
                local now = os.clock()
                if now - overflowWindowStarted >= 60 then
                    overflowWindowStarted = now
                    overflowRecoveryCount = 0
                end

                local backoff = math.min(24, 3 * (2 ^ overflowRecoveryCount))
                if overflowRecoveryCount < 3 and now - lastOverflowRecovery >= backoff then
                    overflowRecoveryCount += 1
                    lastOverflowRecovery = now
                    Engine.OverflowRecoveryCount = overflowRecoveryCount
                    RescanWorkspace()
                end
            end
        end
    end)

    local KnownRescanRunning = false
    local function RescanKnownInstances()
        if Engine.Stopped or not State.Master or KnownRescanRunning then
            return
        end
        KnownRescanRunning = true
        task.spawn(function()
            local visited = 0
            for instance in pairs(Engine.Scanned) do
                if Engine.Stopped then break end
                if instance and instance.Parent and instance:IsDescendantOf(Workspace) then
                    Enqueue(instance, true)
                end
                visited += 1
                if visited >= 120 then
                    visited = 0
                    task.wait()
                end
            end
            KnownRescanRunning = false
        end)
    end

    --==========================================================
    -- VISUAL UPDATE
    --==========================================================

    local function UpdateEntry(target, entry, cameraPosition, now)
        if not target or not target.Parent or not target:IsDescendantOf(Workspace) then
            RemoveTarget(target)
            return
        end

        if not State.Master or not CategoryEnabled(entry.Category) then
            RemoveVisuals(entry)
            return
        end

        local part = entry.Part
        local needsPartRefresh = not part
            or not part.Parent
            or not part:IsDescendantOf(Workspace)

        if not needsPartRefresh and (target:IsA("Model") or target:IsA("Tool")) then
            needsPartRefresh = not part:IsDescendantOf(target)
        elseif not needsPartRefresh and target:IsA("BasePart") then
            needsPartRefresh = part ~= target
        end

        if needsPartRefresh and now >= (entry.NextPartResolve or 0) then
            part = ResolvePart(target)
            entry.Part = part
            entry.NextPartResolve = now + 0.25
            RebuildEntryIndex(target, entry)
        end

        if not part or not part.Parent or not part:IsDescendantOf(Workspace) then
            -- A streamed model may temporarily have no client-side BasePart.
            -- Keep its record and retry; do not delete/recreate the entry.
            entry.Part = nil
            entry.WantsLabel = false
            RemoveVisuals(entry)
            return
        end

        -- A visual removed outside this engine is accounted for and recreated.
        if entry.Highlight and not entry.Highlight.Parent then
            entry.Highlight = nil
            Engine.Highlights = math.max(0, Engine.Highlights - 1)
        end
        if entry.Billboard and not entry.Billboard.Parent then
            entry.Billboard = nil
            Engine.Labels = math.max(0, Engine.Labels - 1)
        end

        local offset = cameraPosition - part.Position
        local distanceSquared = offset:Dot(offset)
        local maximum = GetCategoryMaxDistance(entry.Category)
        local hysteresis = math.clamp(maximum * 0.04, DISTANCE_HYSTERESIS_MIN, DISTANCE_HYSTERESIS_MAX)
        local outerDistance = maximum + hysteresis
        local innerDistance = math.max(10, maximum - hysteresis)
        entry.DistanceSquared = distanceSquared

        if entry.InRange == nil then
            entry.InRange = distanceSquared <= maximum * maximum
        elseif entry.InRange then
            entry.InRange = distanceSquared <= outerDistance * outerDistance
        else
            entry.InRange = distanceSquared <= innerDistance * innerDistance
        end

        if not entry.InRange then
            entry.WantsLabel = false
            RemoveVisuals(entry)
            return
        end

        entry.NextHighlightAttempt = entry.NextHighlightAttempt or 0

        local wantsHighlight = entry.Category ~= "Locations" or State.Settings.LocationMarkers == true
        if not wantsHighlight and entry.Highlight then
            entry.Highlight:Destroy()
            entry.Highlight = nil
            Engine.Highlights = math.max(0, Engine.Highlights - 1)
        elseif wantsHighlight and not entry.Highlight
            and Engine.ExternalHighlightScanReady and now >= entry.NextHighlightAttempt then
            entry.Highlight = CreateHighlight(target, entry)
            if not entry.Highlight then
                entry.NextHighlightAttempt = now + 1
            end
        end

        local wantsLabel = (entry.Category == "Locations" and State.Settings.LocationText)
            or (entry.Category ~= "Locations" and State.Settings.Names)
        entry.WantsLabel = wantsLabel

        -- Labels are allocated centrally by distance below. This avoids the
        -- old pairs() iteration-order bias that left some detections unnamed.
        if not wantsLabel and entry.Billboard then
            entry.Billboard:Destroy()
            entry.Billboard = nil
            Engine.Labels = math.max(0, Engine.Labels - 1)
        end

        if entry.Highlight and not entry.Highlight.Enabled then
            entry.Highlight.Enabled = true
        end

        if entry.Billboard then
            if entry.Billboard.Adornee ~= part then
                entry.Billboard.Adornee = part
            end
            local billboardRange = maximum + hysteresis
            if entry.Billboard.MaxDistance ~= billboardRange then
                entry.Billboard.MaxDistance = billboardRange
            end
            if now - entry.LastLabelUpdate >= LABEL_INTERVAL then
                entry.LastLabelUpdate = now
                UpdateBillboard(entry, math.sqrt(distanceSquared))
            end
        end
    end

    --==========================================================
    -- LABEL ALLOCATION
    -- Keep the existing hard cap, but assign labels to the nearest eligible
    -- detections instead of whichever entries happen to appear first in pairs().
    -- Rebalancing is throttled so sorting does not run every visual frame.
    --==========================================================

    local LABEL_REBALANCE_INTERVAL = 0.75
    local lastLabelRebalance = 0

    local function RebalanceLabels(now)
        local rebalanceInterval = LABEL_REBALANCE_INTERVAL
        if State.Settings.AdaptiveThrottle and (Engine.LastUpdateWorkMs or 0) >= 3.5 then
            rebalanceInterval = 1.35
        elseif State.Settings.AdaptiveThrottle and (Engine.LastUpdateWorkMs or 0) >= 2.5 then
            rebalanceInterval = 1.0
        end
        if now - lastLabelRebalance < rebalanceInterval then
            return
        end
        lastLabelRebalance = now

        local candidates = {}
        local labelLimit = GetMaxLabels()

        local function IsBetter(a, b)
            local aLocation = a.Entry.Category == "Locations"
            local bLocation = b.Entry.Category == "Locations"
            if aLocation ~= bLocation then
                return aLocation
            end
            if a.DistanceSquared == b.DistanceSquared then
                return tostring(a.Entry.DisplayName) < tostring(b.Entry.DisplayName)
            end
            return a.DistanceSquared < b.DistanceSquared
        end

        local function SiftDown(index)
            local count = #candidates
            while true do
                local left = index * 2
                local right = left + 1
                if left > count then
                    break
                end
                local worseChild = left
                if right <= count and IsBetter(candidates[left], candidates[right]) then
                    worseChild = right
                end
                -- The heap root is the worst currently selected candidate.
                if IsBetter(candidates[index], candidates[worseChild]) then
                    candidates[index], candidates[worseChild] = candidates[worseChild], candidates[index]
                    index = worseChild
                else
                    break
                end
            end
        end

        local function ConsiderLabel(entry)
            local candidate = {
                Entry = entry,
                DistanceSquared = entry.DistanceSquared,
            }

            if #candidates < labelLimit then
                candidates[#candidates + 1] = candidate
                local index = #candidates
                while index > 1 do
                    local parent = math.floor(index / 2)
                    if IsBetter(candidates[parent], candidates[index]) then
                        candidates[parent], candidates[index] = candidates[index], candidates[parent]
                        index = parent
                    else
                        break
                    end
                end
            elseif IsBetter(candidate, candidates[1]) then
                candidates[1] = candidate
                SiftDown(1)
            end
        end

        if State.Master then
            -- Keep only the nearest K candidates in a max-heap. This bounds
            -- temporary memory and reduces sorting work for very large rooms.
            for index = 1, #Engine.EntryList do
                local target = Engine.EntryList[index]
                local entry = target and Engine.Entries[target]
                local part = entry and entry.Part
                if entry and entry.WantsLabel
                    and CategoryEnabled(entry.Category)
                    and target.Parent and part and part.Parent
                    and entry.InRange == true
                    and entry.DistanceSquared then
                    ConsiderLabel(entry)
                end
            end
        end

        -- Sort at most the configured label cap for stable, deterministic order.
        table.sort(candidates, IsBetter)
        local selected = {}
        for index = 1, #candidates do
            selected[candidates[index].Entry] = true
        end

        -- Release labels outside the current nearest-target budget.
        for index = 1, #Engine.EntryList do
            local target = Engine.EntryList[index]
            local entry = target and Engine.Entries[target]
            if entry and entry.Billboard and not selected[entry] then
                entry.Billboard:Destroy()
                entry.Billboard = nil
                Engine.Labels = math.max(0, Engine.Labels - 1)
            end
        end

        for index = 1, #candidates do
            local candidate = candidates[index]
            local entry = candidate.Entry
            local part = entry.Part
            if not entry.Billboard then
                entry.Billboard = CreateBillboard(entry)
            end

            if entry.Billboard then
                if entry.Billboard.Adornee ~= part then
                    entry.Billboard.Adornee = part
                end
                local maximum = GetCategoryMaxDistance(entry.Category)
                local labelRange = maximum
                    + math.clamp(maximum * 0.04, DISTANCE_HYSTERESIS_MIN, DISTANCE_HYSTERESIS_MAX)
                if entry.Billboard.MaxDistance ~= labelRange then
                    entry.Billboard.MaxDistance = labelRange
                end
                UpdateBillboard(entry, math.sqrt(candidate.DistanceSquared))
                entry.LastLabelUpdate = now
            end
        end
    end

    --==========================================================
    -- VISUAL UPDATE SCHEDULER
    --==========================================================

    local function StartVisualUpdater()
        task.spawn(function()
            while not Engine.Stopped do
                if State.Master then
                    local camera = Workspace.CurrentCamera
                    if camera then
                        local cameraPosition = camera.CFrame.Position
                        local now = os.clock()
                        local updateWorkStarted = os.clock()
                        local updateBatch = math.clamp(
                            math.floor(tonumber(State.Settings.UpdateBatchSize) or 40),
                            10,
                            80
                        )
                        if State.Settings.AdaptiveThrottle then
                            local priorCost = Engine.LastUpdateWorkMs or 0
                            if priorCost >= 4.5 then
                                updateBatch = math.max(8, math.floor(updateBatch * 0.65))
                            elseif priorCost >= 2.8 then
                                updateBatch = math.max(8, math.floor(updateBatch * 0.82))
                            elseif priorCost <= 1.2 and #Engine.EntryList > updateBatch then
                                updateBatch = math.min(80, math.floor(updateBatch * 1.10))
                            end
                        end
                        Engine.EffectiveUpdateBatch = updateBatch
                        local total = #Engine.EntryList
                        local processed = math.min(updateBatch, total)

                        for _ = 1, processed do
                            if Engine.Stopped or not State.Master or #Engine.EntryList == 0 then
                                break
                            end
                            if Engine.VisualCursor > #Engine.EntryList then
                                Engine.VisualCursor = 1
                            end

                            local target = Engine.EntryList[Engine.VisualCursor]
                            Engine.VisualCursor += 1
                            local entry = target and Engine.Entries[target]
                            if entry then
                                UpdateEntry(target, entry, cameraPosition, now)
                            end
                        end

                        if not Engine.Stopped and State.Master then
                            RebalanceLabels(now)
                        end
                        Engine.LastUpdateWorkMs = (os.clock() - updateWorkStarted) * 1000
                    end
                end

                local rate = math.clamp(tonumber(State.Settings.RefreshRate) or 8, 1, 30)
                task.wait(1 / rate)
            end
        end)
    end
    --==========================================================
    -- HOOKS — connect the GUI's real callback contract
    --==========================================================

    Hooks.Master = function(enabled)
        if ApplyingPreset then
            return
        end

        if not enabled then
            table.clear(Engine.Queue)
            Engine.Head = 1
            Engine.Tail = 0
            table.clear(Engine.ExpansionQueue)
            Engine.ExpansionHead = 1
            Engine.ExpansionTail = 0
            table.clear(Engine.Queued)
            Engine.QueueOverflowed = false

            local targets = {}
            for target in pairs(Engine.Entries) do
                table.insert(targets, target)
            end
            for _, target in ipairs(targets) do
                RemoveTarget(target)
            end
        else
            RescanWorkspace()
        end
    end

    Hooks.Category = function(name, enabled)
        -- CategorySetters writes State before it invokes this hook.
        if State.Categories[name] ~= enabled then
            return
        end

        if ItemCategoryLookup[name] then
            ItemCategoryEnabledCount = math.max(
                0,
                ItemCategoryEnabledCount + (enabled and 1 or -1)
            )
        end

        if not enabled then
            RemoveCategoryTargets(name)
        elseif not ApplyingPreset then
            RescanKnownInstances()
        end
    end

    Hooks.Setting = function(name, value)
        if ApplyingPreset then
            return
        end
        if name == "Names" then
            if not value then
                for _, entry in pairs(Engine.Entries) do
                    if entry.Billboard and entry.Category ~= "Locations" then
                        entry.Billboard:Destroy()
                        entry.Billboard = nil
                        Engine.Labels = math.max(0, Engine.Labels - 1)
                    end
                end
            else
                lastLabelRebalance = 0
            end

        elseif name == "Distance" then
            -- Text is refreshed on the next normal label-update pass.
            for _, entry in pairs(Engine.Entries) do
                entry.LastLabelUpdate = 0
            end

        elseif name == "LocationText" then
            local hasLocationEntry = false
            for _, entry in pairs(Engine.Entries) do
                if entry.Category == "Locations" then
                    hasLocationEntry = true
                    entry.LastLabelUpdate = 0
                    if not value and entry.Billboard then
                        entry.Billboard:Destroy()
                        entry.Billboard = nil
                        Engine.Labels = math.max(0, Engine.Labels - 1)
                    end
                end
            end
            if not value and not State.Settings.LocationMarkers then
                RemoveCategoryTargets("Locations")
            elseif value then
                lastLabelRebalance = 0
                if not hasLocationEntry then
                    RescanKnownInstances()
                end
            end

        elseif name == "LocationMarkers" then
            local hasLocationEntry = false
            for _, entry in pairs(Engine.Entries) do
                if entry.Category == "Locations" then
                    hasLocationEntry = true
                    if not value and entry.Highlight then
                        entry.Highlight:Destroy()
                        entry.Highlight = nil
                        Engine.Highlights = math.max(0, Engine.Highlights - 1)
                    end
                    entry.NextHighlightAttempt = 0
                end
            end
            if not value and not State.Settings.LocationText then
                RemoveCategoryTargets("Locations")
            elseif value and not hasLocationEntry then
                RescanKnownInstances()
            end

        elseif name == "LocationXray" then
            for _, entry in pairs(Engine.Entries) do
                if entry.Category == "Locations" then
                    if entry.Highlight then
                        entry.Highlight.DepthMode = value
                            and Enum.HighlightDepthMode.AlwaysOnTop
                            or Enum.HighlightDepthMode.Occluded
                    end
                    if entry.Billboard then
                        entry.Billboard.AlwaysOnTop = value == true
                    end
                end
            end

        elseif name == "LocationDistance" then
            for _, entry in pairs(Engine.Entries) do
                if entry.Category == "Locations" then
                    entry.LastLabelUpdate = 0
                end
            end

        elseif name == "LocationLabelSize" then
            for _, entry in pairs(Engine.Entries) do
                if entry.Category == "Locations" and entry.Billboard then
                    UpdateBillboard(entry, entry.DistanceSquared and math.sqrt(entry.DistanceSquared) or nil)
                end
            end

        elseif name == "LocationMaxDistance" then
            for _, entry in pairs(Engine.Entries) do
                if entry.Category == "Locations" and entry.Billboard then
                    entry.Billboard.MaxDistance = value + math.clamp(value * 0.04, DISTANCE_HYSTERESIS_MIN, DISTANCE_HYSTERESIS_MAX)
                end
            end

        elseif name == "AlwaysOnTop" then
            for _, entry in pairs(Engine.Entries) do
                if entry.Highlight and entry.Category ~= "Locations" then
                    entry.Highlight.DepthMode = value
                        and Enum.HighlightDepthMode.AlwaysOnTop
                        or Enum.HighlightDepthMode.Occluded
                end
            end

        elseif name == "OutlineOnly" or name == "FillOpacity" then
            for _, entry in pairs(Engine.Entries) do
                if entry.Highlight and entry.Category ~= "Locations" then
                    entry.Highlight.FillTransparency = (entry.Category == "Creatures") and 1 or GetFillTransparency()
                end
            end

        elseif name == "LabelOffset" then
            local offset = Vector3.new(0, math.clamp(tonumber(value) or 27, 10, 50) / 10, 0)
            for _, entry in pairs(Engine.Entries) do
                if entry.Billboard then
                    entry.Billboard.StudsOffset = offset
                end
            end

        elseif name == "ShowCategory" or name == "HealthBars" or name == "HealthPercentage" or name == "LabelSize" then
            for _, entry in pairs(Engine.Entries) do
                entry.LastLabelUpdate = 0
            end

        elseif name == "MaxLabels" then
            lastLabelRebalance = 0

        elseif name == "MaxHighlights" then
            -- Keep the nearest existing effects when the user lowers the cap.
            local highlighted = {}
            for _, entry in pairs(Engine.Entries) do
                if entry.Highlight then
                    highlighted[#highlighted + 1] = {
                        Entry = entry,
                        DistanceSquared = entry.DistanceSquared or math.huge,
                    }
                end
            end
            table.sort(highlighted, function(a, b)
                return a.DistanceSquared < b.DistanceSquared
            end)
            for index = GetMaxHighlights() + 1, #highlighted do
                local entry = highlighted[index].Entry
                if entry.Highlight then
                    entry.Highlight:Destroy()
                    entry.Highlight = nil
                    Engine.Highlights = math.max(0, Engine.Highlights - 1)
                    entry.NextHighlightAttempt = os.clock() + 0.25
                end
            end

        elseif name == "ScanBatchSize" or name == "ScanDelayMs" or name == "ScanBudgetMs"
            or name == "UpdateBatchSize" or name == "AdaptiveThrottle"
            or name == "StreamBurstGuard" then
            -- Read directly by the corresponding worker/updater on its next cycle.

        elseif name == "HumanoidValidation" or name == "ExcludePlayers" or name == "IgnoreFurniture" then
            ReevaluateAll()
            RescanKnownInstances()

        elseif name == "MaxDistance" then
            for _, entry in pairs(Engine.Entries) do
                if entry.Billboard and entry.Category ~= "Locations" then
                    entry.Billboard.MaxDistance = value + math.clamp(value * 0.04, DISTANCE_HYSTERESIS_MIN, DISTANCE_HYSTERESIS_MAX)
                end
            end

        elseif name == "RefreshRate" then
            -- Read directly from State in the update loop.
        end
    end

    --==========================================================
    -- WORKSPACE / ATTRIBUTE / TAG EVENTS
    --==========================================================

    -- Game-owned Highlights are counted exactly once. The initial inventory is
    -- traversed in small yielding chunks rather than calling GetDescendants()
    -- synchronously on a potentially huge Workspace.
    local function RegisterExternalHighlight(instance)
        if instance:IsA("Highlight") and instance.Name ~= "UnfoundESPHighlight"
            and not Engine.ExternalHighlightSeen[instance] then
            Engine.ExternalHighlightSeen[instance] = true
            Engine.ExternalHighlights += 1
        end
    end

    local function UnregisterExternalHighlight(instance)
        if Engine.ExternalHighlightSeen[instance] then
            Engine.ExternalHighlightSeen[instance] = nil
            Engine.ExternalHighlights = math.max(0, Engine.ExternalHighlights - 1)
        end
    end

    Connect(Workspace.DescendantAdded, function(instance)
        if instance:IsA("Highlight") then
            RegisterExternalHighlight(instance)
            return
        end
        InvalidateRigCache(instance)
        local parent = instance.Parent
        if parent == Workspace or (parent and Engine.Expanded[parent]) then
            local candidate = IsCandidate(instance)
            if candidate then
                Engine.CandidatePrefilter[instance] = true
            end
            if candidate or instance:IsA("Folder")
                or instance:IsA("Accessory") or instance:IsA("Configuration")
                or instance:IsA("Attachment") or instance:IsA("Bone") then
                EnqueueWithAncestors(instance, false)
            elseif instance:IsA("BasePart") then
                for _, node in ipairs(GetAncestors(instance)) do
                    local pending = Engine.Entries[node]
                    if pending and not pending.Part then
                        pending.NextPartResolve = 0
                    end
                end
            else
                ReevaluateAncestors(instance)
            end
        end
    end)

    Connect(Workspace.DescendantRemoving, function(instance)
        if instance:IsA("Highlight") then
            UnregisterExternalHighlight(instance)
            return
        end
        DisconnectWatched(instance)
        Engine.Scanned[instance] = nil
        Engine.CandidatePrefilter[instance] = nil
        Engine.Expanded[instance] = nil
        Engine.RigCache[instance] = nil
        Engine.PlayerCharacters[instance] = nil
        Engine.ObjectValueTargets[instance] = nil
        InvalidateRigCache(instance)

        local removal = {}
        local reevaluate = {}
        local affected = {}
        local impactedTargets = Engine.DescendantEntries[instance]

        if impactedTargets then
            for target in pairs(impactedTargets) do
                affected[target] = true
            end
        end

        -- A rig's Humanoid can be a sibling of the Part used as its ESP source.
        -- Add entries indexed by the owning ancestor Model without scanning every target.
        if instance:IsA("Humanoid") or instance:IsA("AnimationController") then
            for _, node in ipairs(GetAncestors(instance)) do
                local ancestorTargets = Engine.DescendantEntries[node]
                if ancestorTargets then
                    for target in pairs(ancestorTargets) do
                        affected[target] = true
                    end
                end
            end
        end

        for target in pairs(affected) do
            local entry = Engine.Entries[target]
            if entry then
                if target == instance or target:IsDescendantOf(instance) then
                    table.insert(removal, target)
                else
                    if entry.Part == instance or (entry.Part and entry.Part:IsDescendantOf(instance)) then
                        entry.Part = nil
                    end

                    if entry.Source == instance or (entry.Source and entry.Source:IsDescendantOf(instance)) then
                        entry.Source = target
                        entry.NextPartResolve = 0
                    end

                    if entry.AliasEvidence == instance
                        or (entry.AliasEvidence and entry.AliasEvidence:IsDescendantOf(instance)) then
                        entry.AliasEvidence = nil
                        entry.AliasEvidenceInvalidated = true
                        entry.NextPartResolve = 0
                    end

                    if instance:IsA("Humanoid") or instance:IsA("AnimationController") then
                        table.insert(reevaluate, target)
                    end
                end
            end
        end

        for _, target in ipairs(removal) do
            RemoveTarget(target)
        end

        task.defer(function()
            if Engine.Stopped then
                return
            end
            local seen = {}
            for _, target in ipairs(reevaluate) do
                if not seen[target] and Engine.Entries[target] then
                    seen[target] = true
                    ReevaluateEntry(target)
                end
            end
        end)

        local parent = instance.Parent
        if parent then
            task.defer(function()
                if not Engine.Stopped and parent.Parent then
                    EnqueueWithAncestors(parent)
                end
            end)
        end
    end)

    task.spawn(function()
        local stack = {Workspace}
        local visited = 0
        local sliceStarted = os.clock()
        while #stack > 0 and not Engine.Stopped do
            local node = stack[#stack]
            stack[#stack] = nil
            if node == Workspace or CanExpandForScan(node) then
                local ok, children = pcall(function()
                    return node:GetChildren()
                end)
                if ok then
                    for _, child in ipairs(children) do
                        if child.Parent and child:IsDescendantOf(Workspace) then
                            RegisterExternalHighlight(child)
                            if CanExpandForScan(child) then
                                stack[#stack + 1] = child
                            end
                        end
                        visited += 1
                    end
                end
            end
            if visited >= 120 or os.clock() - sliceStarted >= 0.0025 then
                task.wait()
                visited = 0
                sliceStarted = os.clock()
            end
        end
        Engine.ExternalHighlightScanReady = true
    end)

    for tagName in pairs(TagMap) do
        Connect(CollectionService:GetInstanceAddedSignal(tagName), function(instance)
            EnqueueWithAncestors(instance, true)
        end)
        Connect(CollectionService:GetInstanceRemovedSignal(tagName), function(instance)
            EnqueueWithAncestors(instance, true)
        end)
    end

    for _, tagName in ipairs({"DevESP_Target", "DevESP_Excluded"}) do
        Connect(CollectionService:GetInstanceAddedSignal(tagName), function(instance)
            EnqueueWithAncestors(instance, true)
            ReevaluateAncestors(instance)
        end)
        Connect(CollectionService:GetInstanceRemovedSignal(tagName), function(instance)
            EnqueueWithAncestors(instance, true)
        end)
    end


    -- Existing excluded tags need to be respected on the first scan.
    -- The normal IsExcluded check reads all ancestors, so no separate table is needed.

    --==========================================================
    -- ENTITY STATUS INITIALIZATION
    --==========================================================

    for _, name in ipairs(EntityAliases) do
        pcall(function()
            Interface.SetEntityStatus(name, "SEARCHING", T.Muted)
        end)
    end

    --==========================================================
    -- PUBLIC DIAGNOSTICS / RESCAN API
    --==========================================================

    local function CountTracked()
        return #Engine.EntryList
    end

    -- A compact live readout and manual rescan control are added to
    -- Claude's existing Scanner page; the original visual design stays intact.
    local scanSection, scanActions = Section(
        Pages.Scanner.Scroll,
        "LIVE SCAN STATUS",
        "Workspace discovery and active ESP resource counts."
    )

    local scanStatusInfo = Info(
        scanSection,
        "Initializing Workspace scan...",
        76
    )

    ActionButton(scanActions, "Rescan", 74, 24, true, function()
        RescanWorkspace()
    end)

    task.spawn(function()
        while not Engine.Stopped do
            local tracked = CountTracked()
            scanStatusInfo.Text = string.format(
                "Scanned: %d    Tracked: %d    Queue: %d%s\nHighlights: %d / %d own + %d game    Labels: %d / %d\nScan rate: %.0f objects/s    Visual work: %.2f ms\nProfile: %s    Adaptive: %s    Effective batches: %d scan / %d visual",
                Engine.ScannedCount,
                tracked,
                math.max(0, Engine.Tail - Engine.Head + 1)
                    + math.max(0, Engine.ExpansionTail - Engine.ExpansionHead + 1),
                Engine.QueueOverflowed and "  (CAP HIT - RESCAN)" or "",
                Engine.Highlights,
                GetMaxHighlights(),
                Engine.ExternalHighlights,
                Engine.Labels,
                GetMaxLabels(),
                Engine.ScanRate,
                Engine.LastUpdateWorkMs,
                tostring(State.Settings.PerformanceProfile),
                State.Settings.AdaptiveThrottle and "ON" or "OFF",
                Engine.EffectiveScanBatch,
                Engine.EffectiveUpdateBatch
            )
            task.wait(1)
        end
    end)

    Interface.Rescan = RescanWorkspace

    Interface.GetScannerStats = function()
        local entities = {}
        for name, count in pairs(Engine.EntityCounts) do
            entities[name] = count
        end
        local categoryCounts = {}
        for _, entry in pairs(Engine.Entries) do
            categoryCounts[entry.Category] = (categoryCounts[entry.Category] or 0) + 1
        end

        return {
            Scanned = Engine.ScannedCount,
            ScanRate = Engine.ScanRate,
            EntryCount = #Engine.EntryList,
            ScanBudgetMs = math.clamp(tonumber(State.Settings.ScanBudgetMs) or 2.5, 1, 8),
            LastUpdateWorkMs = Engine.LastUpdateWorkMs,
            Tracked = CountTracked(),
            Highlights = Engine.Highlights,
            ExternalHighlights = Engine.ExternalHighlights,
            Labels = Engine.Labels,
            MaxLabels = GetMaxLabels(),
            MaxHighlights = GetMaxHighlights(),
            ScanBatchSize = math.clamp(math.floor(tonumber(State.Settings.ScanBatchSize) or 24), 10, 100),
            ScanDelayMs = math.clamp(tonumber(State.Settings.ScanDelayMs) or 20, 10, 150),
            UpdateBatchSize = math.clamp(math.floor(tonumber(State.Settings.UpdateBatchSize) or 40), 10, 80),
            EffectiveScanBatch = Engine.EffectiveScanBatch,
            EffectiveScanBudgetMs = Engine.EffectiveScanBudgetMs,
            EffectiveScanDelayMs = Engine.EffectiveScanDelayMs,
            EffectiveUpdateBatch = Engine.EffectiveUpdateBatch,
            PerformanceProfile = State.Settings.PerformanceProfile,
            AdaptiveThrottle = State.Settings.AdaptiveThrottle,
            StreamBurstGuard = State.Settings.StreamBurstGuard,
            ExternalHighlightScanReady = Engine.ExternalHighlightScanReady,
            Queue = math.max(0, Engine.Tail - Engine.Head + 1),
            ExpansionQueue = math.max(0, Engine.ExpansionTail - Engine.ExpansionHead + 1),
            QueueCapacity = MAX_QUEUE,
            ExpansionQueueCapacity = MAX_EXPANSION_JOBS,
            QueueOverflowed = Engine.QueueOverflowed,
            OverflowRecoveryCount = Engine.OverflowRecoveryCount,
            CategoryCounts = categoryCounts,
            Entities = entities,
        }
    end

    Interface.DebugClassify = function(instance)
        if typeof(instance) ~= "Instance" then
            return nil, "Expected an Instance"
        end
        local category, target, alias, _, aliasEvidence = Classify(instance)
        return category, target, alias, aliasEvidence
    end

    Interface.DebugEntity = function(instance)
        if typeof(instance) ~= "Instance" then
            return {Error = "Expected an Instance"}
        end

        local category, target, alias, source, aliasEvidence = Classify(instance)
        local rig = FindRigModel(instance)
        local rigInfo = rig and GetRigInfo(rig) or nil

        return {
            Instance = instance:GetFullName(),
            Class = instance.ClassName,
            Category = category,
            Alias = alias,
            Target = target and target:GetFullName() or nil,
            Source = source and source:GetFullName() or nil,
            AliasEvidence = aliasEvidence and aliasEvidence:GetFullName() or nil,
            Rig = rig and rig:GetFullName() or nil,
            HasHumanoid = rigInfo ~= nil and rigInfo.Humanoid ~= nil,
            HasAnimationController = rigInfo ~= nil and rigInfo.AnimationController ~= nil,
            PlayerCharacter = IsPlayerRelated(instance),
            Excluded = IsExcluded(instance),
        }
    end

    --==========================================================
    -- CLEANUP
    --==========================================================

    local function StopEngine()
        if Engine.Stopped then
            return
        end

        Engine.Stopped = true

        local targets = {}
        for target in pairs(Engine.Entries) do
            table.insert(targets, target)
        end
        for _, target in ipairs(targets) do
            RemoveTarget(target)
        end

        table.clear(Engine.Queue)

        for _, connection in ipairs(Engine.Connections) do
            pcall(function()
                connection:Disconnect()
            end)
        end
        table.clear(Engine.Connections)

        for instance, connections in pairs(Engine.WatchConnections) do
            for _, connection in ipairs(connections) do
                pcall(function()
                    connection:Disconnect()
                end)
            end
            Engine.WatchConnections[instance] = nil
        end

        print("[UNFOUND ESP] Scanner engine stopped.")
    end

    local originalDestroy = Interface.Destroy
    Interface.Destroy = function()
        StopEngine()
        if originalDestroy then
            originalDestroy()
        end
    end

    Connect(GUI.Destroying, StopEngine)

    --==========================================================
    -- STARTUP
    --==========================================================

    Interface.ClearDetections()
    Interface.SetConnectionStatus(true, "SCANNER ACTIVE")

    StartVisualUpdater()
    RescanWorkspace()

    print("[UNFOUND ESP] Crimson GUI scanner connected.")
    print("[UNFOUND ESP] Creature recognition: aliases, names, attributes, tags, Humanoids, AnimationControllers.")
    print("[UNFOUND ESP] Shields (Riot/Police/SWAT/Ballistic/Tactical) and Furniture (Wardrobe/Closet/Locker/etc.) are independent categories.")
    print("[UNFOUND ESP] Cabinet is not a target alias or standalone category; Pallets remain separate.")
    print("[UNFOUND ESP] Furniture/Shield recognition accepts names, subtype tags, and category metadata attributes.")
    print("[UNFOUND ESP] Worker / Infected and all listed entities are enabled through the Creatures category.")
    print("[UNFOUND ESP] Visual options: outline-only, category labels, health bars/percentage, label size/offset, fill opacity.")
    print("[UNFOUND ESP] Performance profiles: Light / Medium / High / Extreme, plus adaptive throttle and stream burst guard.")
end

AttachScannerEngine()
