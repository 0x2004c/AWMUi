local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local env = getgenv()
if env.HydraBountyUi then
    env.HydraBountyUi.unload()
end

local ASSET_URL = "https://raw.githubusercontent.com/0x2004c/AWMUi/main/assets/bounty/"
local ASSET_FOLDER = "awp_bounty"
local WIDTH = 790
local HEIGHT = 488
local MINI_WIDTH = 383
local HEADER_HEIGHT = 65
local WHITE = Color3.fromRGB(245, 243, 255)
local DIM = Color3.fromRGB(177, 175, 205)
local ACCENT = Color3.fromRGB(180, 162, 255)
local GREEN = Color3.fromRGB(101, 236, 170)
local GREY = Color3.fromRGB(170, 170, 170)

if not isfolder(ASSET_FOLDER) then
    makefolder(ASSET_FOLDER)
end

local function getAsset(name)
    local path = ASSET_FOLDER .. "/" .. name
    if not isfile(path) then
        local data = game:HttpGet(ASSET_URL .. name)
        assert(string.sub(data, 2, 4) == "PNG", "asset inválido: " .. name)
        writefile(path, data)
    end
    return getcustomasset(path)
end

local function create(className, parent, properties)
    local instance = Instance.new(className)
    if instance:IsA("GuiObject") then
        instance.BorderSizePixel = 0
        instance.BackgroundTransparency = 1
    end
    for name, value in properties do
        instance[name] = value
    end
    instance.Parent = parent
    return instance
end

-- x is the left edge, or the right edge for right-aligned text; y is the vertical center.
local function addText(parent, x, y, size, weight, color, value, alignment)
    local right = alignment == Enum.TextXAlignment.Right
    return create("TextLabel", parent, {
        AnchorPoint = Vector2.new(right and 1 or 0, 0.5),
        Position = UDim2.fromOffset(x, y),
        Size = UDim2.fromOffset(0, size * 1.3),
        AutomaticSize = Enum.AutomaticSize.X,
        FontFace = Font.new("rbxassetid://12187365364", weight),
        TextSize = size,
        TextColor3 = color,
        TextXAlignment = alignment or Enum.TextXAlignment.Left,
        Text = value,
    })
end

local function addImage(parent, name, x, y, width, height)
    return create("ImageLabel", parent, {
        Position = UDim2.fromOffset(x, y),
        Size = UDim2.fromOffset(width, height),
        Image = getAsset(name),
    })
end

local function addBar(parent, width, height, color, x, y, rotation)
    return create("Frame", parent, {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, x or 0, 0.5, y or 0),
        Size = UDim2.fromOffset(width, height),
        Rotation = rotation or 0,
        BackgroundColor3 = color,
        BackgroundTransparency = 0,
    })
end

local function addLine(parent, y)
    create("Frame", parent, {
        Position = UDim2.fromOffset(355, y),
        Size = UDim2.fromOffset(407, 1),
        BackgroundColor3 = ACCENT,
        BackgroundTransparency = 0.83,
    })
end

local function addButton(parent, x, y, width, height, color, transparency, hoverTransparency)
    local button = create("TextButton", parent, {
        Position = UDim2.fromOffset(x, y),
        Size = UDim2.fromOffset(width, height),
        BackgroundColor3 = color,
        BackgroundTransparency = transparency,
        AutoButtonColor = false,
        Text = "",
    })
    create("UICorner", button, { CornerRadius = UDim.new(1, 0) })
    button.MouseEnter:Connect(function()
        button.BackgroundTransparency = hoverTransparency
    end)
    button.MouseLeave:Connect(function()
        button.BackgroundTransparency = transparency
    end)
    return button
end

local function formatNumber(value)
    local digits = tostring(math.floor(math.abs(value) + 0.5))
    return (string.gsub(string.gsub(string.reverse(digits), "(%d%d%d)", "%1."), "%.$", "")):reverse()
end

local function formatTime(seconds)
    return string.format("%02d:%02d:%02d", seconds // 3600, seconds // 60 % 60, seconds % 60)
end

local gui = create("ScreenGui", gethui(), {
    Name = "AWPBounty",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
local viewport = workspace.CurrentCamera.ViewportSize
create("UIScale", gui, { Scale = math.min(1, viewport.X * 0.94 / WIDTH, viewport.Y * 0.9 / HEIGHT) })

local panelImage = getAsset("panel.png")
local miniImage = getAsset("mini.png")
local panel = create("ImageLabel", gui, {
    AnchorPoint = Vector2.new(0.5, 0),
    Position = UDim2.new(0.5, 0, 0.5, -HEIGHT / 2),
    Size = UDim2.fromOffset(WIDTH, HEIGHT),
    Image = panelImage,
    Active = true,
})
local header = create("Frame", panel, { Size = UDim2.new(1, 0, 0, HEADER_HEIGHT), Active = true })
addImage(header, "logo.png", 20, 22, 73, 20.5)
addText(header, 104, 32, 12, Enum.FontWeight.Medium, Color3.fromRGB(181, 179, 211), "Auto Bounty")

local controls = create("Frame", header, {
    AnchorPoint = Vector2.new(1, 0),
    Position = UDim2.new(1, -16, 0, 14),
    Size = UDim2.fromOffset(81, 37),
})
local miniButton = addButton(controls, 0, 0, 37, 37, Color3.new(1, 1, 1), 0.93, 0.86)
addBar(miniButton, 10, 1.5, Color3.fromRGB(193, 185, 223))
local miniPlus = addBar(miniButton, 1.5, 10, Color3.fromRGB(193, 185, 223))
miniPlus.Visible = false
local closeButton = addButton(controls, 44, 0, 37, 37, Color3.new(1, 1, 1), 0.93, 0.86)
addBar(closeButton, 12, 1.5, Color3.fromRGB(193, 185, 223), 0, 0, 45)
addBar(closeButton, 12, 1.5, Color3.fromRGB(193, 185, 223), 0, 0, -45)

local layout = create("Frame", panel, { Size = UDim2.fromScale(1, 1) })

-- A CanvasGroup lets the gradient fade both ends of the scrolling text.
local marquee = create("CanvasGroup", layout, {
    Position = UDim2.fromOffset(0, 65),
    Size = UDim2.fromOffset(339, 60),
})
create("UIGradient", marquee, {
    Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 1),
        NumberSequenceKeypoint.new(0.1, 0),
        NumberSequenceKeypoint.new(0.84, 0),
        NumberSequenceKeypoint.new(1, 1),
    }),
})
local track = create("Frame", marquee, { Size = UDim2.fromScale(1, 1) })
for i = 0, 1 do
    local label = addText(track, i * 600, 30, 52, Enum.FontWeight.Bold, Color3.fromRGB(208, 187, 255), "AUTO BOUNTY · AWP ·")
    label.TextTransparency = 0.87
end
TweenService:Create(track, TweenInfo.new(17, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1), {
    Position = UDim2.fromOffset(-600, 0),
}):Play()
addImage(layout, "portrait.png", 0, 64.5, 339.5, 423)

local stateLabel = addText(layout, 26, 409, 25, Enum.FontWeight.Bold, WHITE, "")
local badge = create("Frame", layout, {
    Position = UDim2.fromOffset(26, 434),
    Size = UDim2.fromOffset(92, 30),
    BackgroundColor3 = Color3.fromRGB(10, 11, 19),
    BackgroundTransparency = 0.28,
})
create("UICorner", badge, { CornerRadius = UDim.new(1, 0) })
create("UIStroke", badge, { Color = Color3.new(1, 1, 1), Transparency = 0.86 })
local stateDot = addBar(badge, 9, 9, GREEN, -28, 0)
create("UICorner", stateDot, { CornerRadius = UDim.new(1, 0) })
local timeLabel = addText(badge, 29, 15, 11.5, Enum.FontWeight.Medium, WHITE, "00:00:00")

local RIGHT = Enum.TextXAlignment.Right
addText(layout, 355, 84, 12, Enum.FontWeight.Medium, DIM, "Bounty atual")
local amount = create("Frame", layout, { Position = UDim2.fromOffset(355, 95), Size = UDim2.fromOffset(407, 51) })
create("UIListLayout", amount, {
    FillDirection = Enum.FillDirection.Horizontal,
    VerticalAlignment = Enum.VerticalAlignment.Center,
    Padding = UDim.new(0, 14),
    SortOrder = Enum.SortOrder.LayoutOrder,
})
local balanceLabel = addText(amount, 0, 0, 46, Enum.FontWeight.Bold, WHITE, "0")
local rewardLabel = addText(amount, 0, 0, 22.5, Enum.FontWeight.Bold, GREEN, "")
rewardLabel.LayoutOrder = 1
rewardLabel.Visible = false
local sessionLabel = addText(layout, 355, 159, 13, Enum.FontWeight.SemiBold, GREEN, "+0")

addLine(layout, 185)
addImage(layout, "emblem.png", 355, 200, 47, 47)
addText(layout, 413, 210, 11, Enum.FontWeight.Medium, ACCENT, "Alvo atual")
local targetLabel = addText(layout, 413, 231, 20.5, Enum.FontWeight.Bold, WHITE, "")
targetLabel.AutomaticSize = Enum.AutomaticSize.None
targetLabel.Size = UDim2.fromOffset(180, 27)
targetLabel.TextTruncate = Enum.TextTruncate.AtEnd
local details = create("Frame", layout, {
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.fromOffset(762, 223),
    Size = UDim2.fromOffset(0, 16),
    AutomaticSize = Enum.AutomaticSize.X,
})
create("UIListLayout", details, {
    FillDirection = Enum.FillDirection.Horizontal,
    VerticalAlignment = Enum.VerticalAlignment.Center,
    Padding = UDim.new(0, 8),
    SortOrder = Enum.SortOrder.LayoutOrder,
})
local levelLabel = addText(details, 0, 0, 12.5, Enum.FontWeight.Medium, Color3.fromRGB(238, 234, 255), "")
create("Frame", details, {
    Size = UDim2.fromOffset(1, 16),
    BackgroundColor3 = ACCENT,
    BackgroundTransparency = 0.73,
    LayoutOrder = 1,
})
addImage(details, "pin.png", 0, 0, 12, 14.5).LayoutOrder = 2
local distanceLabel = addText(details, 0, 0, 12.5, Enum.FontWeight.Medium, DIM, "")
distanceLabel.LayoutOrder = 3
addLine(layout, 261)

addText(layout, 355, 287, 12, Enum.FontWeight.Medium, DIM, "Últimos abates")
local killsLabel = addText(layout, 762, 287, 12, Enum.FontWeight.Medium, DIM, "0 abates", RIGHT)
local rows = {}
for i = 1, 3 do
    local y = 316 + (i - 1) * 32.4
    rows[i] = {
        time = addText(layout, 355, y, 11.5, Enum.FontWeight.Medium, Color3.fromRGB(153, 149, 183), ""),
        name = addText(layout, 404, y, 13.5, Enum.FontWeight.Medium, Color3.fromRGB(228, 226, 242), ""),
        gain = addText(layout, 762, y, 13.5, Enum.FontWeight.SemiBold, GREEN, "", RIGHT),
    }
end

addLine(layout, 415)
local pauseButton = addButton(layout, 661, 431, 101, 35, ACCENT, 0.87, 0.75)
local PAUSE_COLOR = Color3.fromRGB(234, 230, 255)
local pauseIcon = create("Frame", pauseButton, { Position = UDim2.fromOffset(19, 10), Size = UDim2.fromOffset(14, 14) })
addBar(pauseIcon, 3, 10, PAUSE_COLOR, -3, 0)
addBar(pauseIcon, 3, 10, PAUSE_COLOR, 3, 0)
local playIcon = addImage(pauseButton, "play.png", 22, 12.5, 8.5, 10)
playIcon.ImageColor3 = PAUSE_COLOR
playIcon.Visible = false
local pauseLabel = addText(pauseButton, 40, 17.5, 12.5, Enum.FontWeight.SemiBold, PAUSE_COLOR, "Pausar")

local openButton = addButton(gui, 0, 0, 170, 42, Color3.fromRGB(27, 24, 48), 0, 0.1)
openButton.AnchorPoint = Vector2.new(0.5, 0)
openButton.Position = UDim2.new(0.5, 0, 0, 60)
openButton.Visible = false
create("UIStroke", openButton, { Color = Color3.fromRGB(80, 70, 121), ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
local openLabel = addText(openButton, 0, 21, 12.5, Enum.FontWeight.Medium, WHITE, "AWP · Auto Bounty", Enum.TextXAlignment.Center)
openLabel.AnchorPoint = Vector2.new(0.5, 0.5)
openLabel.Position = UDim2.fromScale(0.5, 0.5)

local connections = {}
local paused = false
local elapsed = 0
local startBounty = nil
local lastBounty = nil
local lastTarget = nil
local kills = 0
local history = {}

-- A server hop drops everything, so the session lives in a file and is picked up again soon after.
local SESSION_PATH = ASSET_FOLDER .. "/session_" .. player.UserId .. ".json"
local SESSION_EXPIRES = 300

local function saveSession()
    -- Before the bounty loads there is nothing worth keeping, and it would erase the last server's session.
    if not startBounty then
        return
    end
    writefile(SESSION_PATH, HttpService:JSONEncode({
        savedAt = os.time(),
        elapsed = elapsed,
        startBounty = startBounty,
        kills = kills,
        history = history,
        minimized = not layout.Visible,
    }))
end

local function setMinimized(minimized)
    layout.Visible = not minimized
    panel.Image = minimized and miniImage or panelImage
    miniPlus.Visible = minimized
    panel.Size = minimized and UDim2.fromOffset(MINI_WIDTH, HEADER_HEIGHT) or UDim2.fromOffset(WIDTH, HEIGHT)
end

local function showKills()
    for i, entry in history do
        rows[i].time.Text = entry.time
        rows[i].name.Text = entry.name
        rows[i].gain.Text = "+" .. formatNumber(entry.gain)
    end
    killsLabel.Text = kills .. (kills == 1 and " abate" or " abates")
end

local function recordKill(gain)
    kills += 1
    table.insert(history, 1, { time = string.sub(formatTime(elapsed), 4), name = lastTarget or "?", gain = gain })
    history[4] = nil
    showKills()
    rewardLabel.Text = "+" .. formatNumber(gain)
    rewardLabel.Visible = true
    rewardLabel.TextTransparency = 1
    TweenService:Create(rewardLabel, TweenInfo.new(0.5), { TextTransparency = 0 }):Play()
end

local function updateBounty()
    local stats = player:FindFirstChild("leaderstats")
    local bounty = stats and stats:FindFirstChild("Bounty/Honor")
    -- Zero is also what it reads before the data loads.
    if not bounty or bounty.Value == 0 then
        return
    end
    startBounty = startBounty or bounty.Value
    local gain = bounty.Value - (lastBounty or bounty.Value)
    lastBounty = bounty.Value
    if gain > 0 then
        recordKill(gain)
    end
    local session = lastBounty - startBounty
    balanceLabel.Text = formatNumber(lastBounty)
    sessionLabel.Text = (session < 0 and "-" or "+") .. formatNumber(session)
end

local function updateTarget(target)
    local character = target and target.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local ownRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    details.Visible = root ~= nil and ownRoot ~= nil
    targetLabel.Text = target and target.DisplayName or "Nenhum"
    if not details.Visible then
        return
    end
    lastTarget = target.DisplayName
    local data = target:FindFirstChild("Data")
    local level = data and data:FindFirstChild("Level")
    levelLabel.Text = "Nível " .. (level and level.Value or "?")
    distanceLabel.Text = math.floor((root.Position - ownRoot.Position).Magnitude) .. " studs"
end

local function refresh()
    local hub = env.HydraAutoBounty
    local target = hub and hub.getTarget and hub.getTarget()
    -- The bounty goes first: it credits the kill to the target shown until now.
    updateBounty()
    updateTarget(target)
    stateLabel.Text = paused and "Pausado" or not hub and "Parado" or target and "Caçando" or "Sem alvo"
    stateDot.BackgroundColor3 = not paused and hub and GREEN or GREY
    timeLabel.Text = formatTime(elapsed)
end

miniButton.Activated:Connect(function()
    setMinimized(layout.Visible)
end)
closeButton.Activated:Connect(function()
    panel.Visible = false
    openButton.Visible = true
end)
openButton.Activated:Connect(function()
    openButton.Visible = false
    panel.Visible = true
    setMinimized(false)
end)
pauseButton.Activated:Connect(function()
    paused = not paused
    pauseLabel.Text = paused and "Retomar" or "Pausar"
    pauseIcon.Visible = not paused
    playIcon.Visible = paused
    local hub = env.HydraAutoBounty
    if hub and hub.setPaused then
        hub.setPaused(paused)
    end
    refresh()
end)

local dragStart = nil
local panelStart = nil
header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragStart = input.Position
        panelStart = panel.Position
    end
end)
table.insert(connections, UserInputService.InputChanged:Connect(function(input)
    if dragStart and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        panel.Position = panelStart + UDim2.fromOffset(delta.X, delta.Y)
    end
end))
table.insert(connections, UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragStart = nil
    end
end))

if isfile(SESSION_PATH) then
    local ok, session = pcall(HttpService.JSONDecode, HttpService, readfile(SESSION_PATH))
    if ok and os.time() - session.savedAt <= SESSION_EXPIRES then
        elapsed = session.elapsed
        startBounty = session.startBounty
        kills = session.kills
        history = session.history
        showKills()
        setMinimized(session.minimized)
    end
end

local sinceRefresh = 0
local sinceSave = 0
table.insert(connections, RunService.Heartbeat:Connect(function(dt)
    if not paused then
        elapsed += dt
    end
    sinceRefresh += dt
    if sinceRefresh >= 0.25 then
        sinceRefresh = 0
        refresh()
    end
    sinceSave += dt
    if sinceSave >= 2 then
        sinceSave = 0
        saveSession()
    end
end))
refresh()

env.HydraBountyUi = {
    unload = function()
        for _, connection in connections do
            connection:Disconnect()
        end
        gui:Destroy()
        env.HydraBountyUi = nil
    end,
}
