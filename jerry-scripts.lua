--[[
    👑 Jerry Store 💀 — TRUE AI PREDICTION FOLLOW v4.2
    ✅ Compact GUI (200x360) | JRY Toggle + Smart Drag
    ✅ Gembok di header | Teks JRY JELAS
    ✅ PATCHED: nil guard, weak table, unpack, anti-detect cache
    ✅ ACCURACY: FOV Circle, Wall Check, Ping Adaptive, Confidence, Delay Random
    ✅ AI Trajectory Tracking | Crosshair & POV Follow Prediction
    ✅ UI UPDATE: Tombol JRY dikecilkan (45x45)
]]

local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local LocalPlayer       = Players.LocalPlayer
local Camera            = workspace.CurrentCamera
local Mouse             = LocalPlayer:GetMouse()
local unpack            = table.unpack or unpack

-- ========== UTIL ==========
local sign = math.sign or function(x)
    if x > 0 then return 1 elseif x < 0 then return -1 else return 0 end
end

-- ========== KONFIG ==========
local Config = {
    SilentAimEnabled = true,
    TargetPart       = "HumanoidRootPart",
    MaxDistance      = 10000,
    PredictMultiplier= 0.5,
    CrownLocked      = false,
}

local AIConfig = {
    Enabled = true,
    ZigzagTracking = true,
    PingCompensation = true,
    AntiDetect = true,
    MaxDistanceSafe = 1500,
    CloseRangeSafe = 50,
}

local AccuracyConfig = {
    FOVEnabled        = true,
    FOVRadius         = 120,
    WallCheckEnabled  = true,
    PingAdaptive      = true,
    PingHighThreshold = 150,
    ConfidenceMin     = 3,
    DelayRandomize    = false,
    DelayMin          = 5,
    DelayMax          = 25,
}

local KILLER_TEAM_KEYWORDS = { "Killer", "Murderer", "Slayer", "Hunter", "TheKiller", "Monster" }
local SilentPart = nil

-- ========== CACHE ==========
local Cache = {
    KillerCache    = {},
    CharCache      = {},
    TargetPos      = nil,
    TargetPosTime  = 0,
    TargetPosPart  = nil,
    TargetDist     = 0,
    LastCrossStyle = nil,
    LastCrossColor = nil,
}
local CACHE_KILLER_TTL = 2.0
local CACHE_CHAR_TTL   = 0.5
local SCAN_INTERVAL    = 0.25
local PingAI           = 60

local TrajectoryHistory = setmetatable({}, { __mode = "k" })
local MAX_HISTORY = 8

-- ========== CLEANUP ==========
if _G.__JerryStoreCleanup then pcall(_G.__JerryStoreCleanup) end
_G.__JerryStoreCleanup = function()
    _G.__JerryStoreWatchdogID = nil
    if _G.__JerryDrawingCleanup then pcall(_G.__JerryDrawingCleanup) end
    if _G.__JerryGUI then pcall(function() _G.__JerryGUI:Destroy() end) end
end

-- ========== VISUAL STATE ==========
local CrosshairColor   = Color3.fromRGB(255, 0, 0)
local CrosshairEnabled = false
local CrosshairStyle   = "Plus"
local CrosshairSize    = "Sedang"
local RainbowMode      = false
local RainbowHue       = 0
local POVScale         = 100
local POVEnabled       = true
local crossVisible     = false

-- ========== DRAWING ==========
local hasDrawing = pcall(function() return Drawing.new("Line") end)

local lineTop, lineBottom, lineLeft, lineRight
local dotCircle, lineDiag1, lineDiag2
local povCircle, povLine, fovCircle

if _G.__JerryDrawingCleanup then pcall(_G.__JerryDrawingCleanup) end

if hasDrawing then
    lineTop    = Drawing.new("Line")
    lineBottom = Drawing.new("Line")
    lineLeft   = Drawing.new("Line")
    lineRight  = Drawing.new("Line")
    lineDiag1  = Drawing.new("Line")
    lineDiag2  = Drawing.new("Line")

    dotCircle = Drawing.new("Circle")
    dotCircle.Filled = true
    dotCircle.Transparency = 0.95
    dotCircle.Visible = false

    for _, l in ipairs({lineTop, lineBottom, lineLeft, lineRight, lineDiag1, lineDiag2}) do
        l.Thickness = 2
        l.Transparency = 0.9
        l.Visible = false
    end

    povCircle = Drawing.new("Circle")
    povCircle.Filled = false
    povCircle.Thickness = 2
    povCircle.NumSides = 48
    povCircle.Transparency = 0.9
    povCircle.Color = Color3.fromRGB(255, 0, 0)
    povCircle.Visible = false

    povLine = Drawing.new("Line")
    povLine.Thickness = 1.5
    povLine.Transparency = 0.6
    povLine.Color = Color3.fromRGB(255, 0, 0)
    povLine.Visible = false

    fovCircle = Drawing.new("Circle")
    fovCircle.Filled = false
    fovCircle.Thickness = 1.5
    fovCircle.NumSides = 64
    fovCircle.Transparency = 0.5
    fovCircle.Color = Color3.fromRGB(0, 200, 255)
    fovCircle.Visible = false

    _G.__JerryDrawingCleanup = function()
        for _, d in ipairs({lineTop, lineBottom, lineLeft, lineRight, lineDiag1, lineDiag2, dotCircle, povCircle, povLine, fovCircle}) do
            if d then pcall(function() d:Remove() end) end
        end
    end
end

local SIZES = {
    Kecil  = { gap = 5,  len = 7,  dot = 4, thickness = 1.5 },
    Sedang = { gap = 8,  len = 11, dot = 6, thickness = 2   },
    Besar  = { gap = 12, len = 16, dot = 8, thickness = 2.5 },
}

-- ========== KILLER DETECTION ==========
local function keywordMatch(s, kw)
    return string.find(s, "%f[%a]" .. string.lower(kw) .. "%f[%A]") ~= nil
end

local function isKiller(plr)
    if plr == LocalPlayer then return false end
    local cached = Cache.KillerCache[plr]
    local now = os.clock()
    if cached and (now - cached.time) < CACHE_KILLER_TTL then
        return cached.result
    end

    local result = false
    if plr.Team then
        local tname = string.lower(plr.Team.Name)
        for _, kw in ipairs(KILLER_TEAM_KEYWORDS) do
            if keywordMatch(tname, kw) then result = true; break end
        end
    end
    if not result then
        local attr = plr:GetAttribute("Role") or plr:GetAttribute("Team") or plr:GetAttribute("IsKiller")
        if attr then
            local s = tostring(attr):lower()
            for _, kw in ipairs(KILLER_TEAM_KEYWORDS) do
                if keywordMatch(s, kw) then result = true; break end
            end
        end
    end
    if not result then
        local char = plr.Character
        if char then
            for _, obj in ipairs(char:GetChildren()) do
                if obj:IsA("StringValue") or obj:IsA("ObjectValue") then
                    local s = tostring(obj.Value):lower()
                    for _, kw in ipairs(KILLER_TEAM_KEYWORDS) do
                        if keywordMatch(s, kw) then result = true; break end
                    end
                    if result then break end
                end
            end
        end
    end

    Cache.KillerCache[plr] = { result = result, time = now }
    return result
end

local function getCharInfo(plr)
    local c = Cache.CharCache[plr]
    local now = os.clock()
    if c and (now - c.time) < CACHE_CHAR_TTL and c.char and c.char.Parent then
        return c.char, c.root, c.hum
    end
    local char = plr.Character
    if not char then
        Cache.CharCache[plr] = nil
        return nil, nil, nil
    end
    local hum  = char:FindFirstChildOfClass("Humanoid")
    local root = char:FindFirstChild("HumanoidRootPart")
    Cache.CharCache[plr] = { char = char, root = root, hum = hum, time = now }
    return char, root, hum
end

local function getClosestKiller()
    local myChar = LocalPlayer.Character
    if not myChar then return nil, nil end
    local myRoot = myChar:FindFirstChild("HumanoidRootPart")
    if not myRoot then return nil, nil end
    local myPos = myRoot.Position

    local closest, closestPart = nil, nil
    local shortest = Config.MaxDistance

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and isKiller(plr) then
            local char, root, hum = getCharInfo(plr)
            if char and root and hum and hum.Health > 0 then
                local dx = root.Position.X - myPos.X
                local dy = root.Position.Y - myPos.Y
                local dz = root.Position.Z - myPos.Z
                local distSq = dx*dx + dy*dy + dz*dz
                if distSq < shortest * shortest then
                    shortest = math.sqrt(distSq)
                    closest = plr
                    closestPart = char:FindFirstChild(Config.TargetPart) or root
                end
            end
        end
    end
    return closest, closestPart
end

-- ========== ACCURACY HELPERS ==========
local function isInFOV(worldPos)
    if not AccuracyConfig.FOVEnabled then return true end
    local screenPos, onScreen = Camera:WorldToViewportPoint(worldPos)
    if not onScreen then return false end
    local vp = Camera.ViewportSize
    local dx = screenPos.X - vp.X * 0.5
    local dy = screenPos.Y - vp.Y * 0.5
    return (dx * dx + dy * dy) <= (AccuracyConfig.FOVRadius * AccuracyConfig.FOVRadius)
end

local function isVisible(targetPart)
    if not AccuracyConfig.WallCheckEnabled then return true end
    local origin = Camera.CFrame.Position
    local dir = targetPart.Position - origin
    local params = RaycastParams.new()
    local myChar = LocalPlayer.Character
    params.FilterDescendantsInstances = { myChar, targetPart.Parent }
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.IgnoreWater = true

    local result = workspace:Raycast(origin, dir, params)
    return result == nil
end

-- ========== PING DETECTOR ==========
task.spawn(function()
    while AIConfig.Enabled and task.wait(5) do
        local success, ping = pcall(function()
            return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()
        end)
        if success and ping then PingAI = ping end
    end
end)

-- ========== AI ZIGZAG PREDICTION + PING ADAPTIVE + CONFIDENCE ==========
local function getTargetPosition(part)
    if not part then return Vector3.new(0, 0, 0) end
    local now = os.clock()

    if Cache.TargetPosPart == part and (now - Cache.TargetPosTime) < 0.02 then
        return Cache.TargetPos
    end

    local velocity = part.AssemblyLinearVelocity
    local pos = part.Position
    local dist = (pos - Camera.CFrame.Position).Magnitude
    Cache.TargetDist = dist

    local finalPos

    if AIConfig.Enabled then
        local baseMult = Config.PredictMultiplier
        local pingMult = 0
        if AIConfig.PingCompensation then
            pingMult = (PingAI / 1000) * 0.5
        end

        if AccuracyConfig.PingAdaptive and PingAI > AccuracyConfig.PingHighThreshold then
            local penalty = math.clamp((PingAI - AccuracyConfig.PingHighThreshold) / 200, 0, 0.5)
            pingMult = pingMult * (1 - penalty)
        end

        local confidenceOK = true

        if AIConfig.ZigzagTracking then
            if not TrajectoryHistory[part] then TrajectoryHistory[part] = {} end
            local history = TrajectoryHistory[part]

            table.insert(history, { pos = pos, time = now })
            if #history > MAX_HISTORY then table.remove(history, 1) end

            confidenceOK = #history >= AccuracyConfig.ConfidenceMin

            if confidenceOK and #history >= 3 then
                local oldest = history[1]
                local newest = history[#history]
                local deltaTime = newest.time - oldest.time

                if deltaTime > 0.01 then
                    local historyVel = (newest.pos - oldest.pos) / deltaTime
                    local isZigzag = (sign(historyVel.X) ~= sign(velocity.X)) or
                                     (sign(historyVel.Z) ~= sign(velocity.Z))
                    if isZigzag then
                        velocity = historyVel * 1.2
                    end
                end
            end
        end

        local finalMult = baseMult + pingMult
        if dist > 200 then
            finalMult = finalMult * 1.4
        end

        if not confidenceOK then
            finalPos = pos
        else
            finalPos = pos + (velocity * finalMult)
            if dist < AIConfig.CloseRangeSafe and AIConfig.AntiDetect then
                finalPos = pos + (velocity * 0.1)
            end
        end

        if AccuracyConfig.DelayRandomize and AIConfig.AntiDetect then
            finalPos = finalPos + Vector3.new(
                (math.random() - 0.5) * 0.15,
                (math.random() - 0.5) * 0.15,
                (math.random() - 0.5) * 0.15
            )
        end
    else
        local mult = dist > 200 and (Config.PredictMultiplier * 1.4) or Config.PredictMultiplier
        finalPos = pos + (velocity * mult)
    end

    Cache.TargetPos = finalPos
    Cache.TargetPosPart = part
    Cache.TargetPosTime = now
    return finalPos
end

-- ========== HOOK NAMECALL ==========
local mt, oldNamecall
local hookOK = pcall(function()
    mt = getrawmetatable(game)
    if mt then oldNamecall = mt.__namecall end
end)

if not hookOK or not mt or not oldNamecall then
    warn("[VD] ❌ Executor tidak support getrawmetatable! Silent aim dinonaktifkan.")
    Config.SilentAimEnabled = false
    _G.__JerryNoHook = true
else
    pcall(function() setreadonly(mt, false) end)

    mt.__namecall = newcclosure(function(self, ...)
        if not Config.SilentAimEnabled or not SilentPart or not SilentPart.Parent then
            return oldNamecall(self, ...)
        end

        local method = getnamecallmethod()
        if method ~= "Raycast"
            and method ~= "ScreenPointToRay"
            and method ~= "ViewportPointToRay"
            and method ~= "get"
        then
            return oldNamecall(self, ...)
        end

        if AIConfig.Enabled and AIConfig.AntiDetect then
            if Cache.TargetDist > AIConfig.MaxDistanceSafe then
                return oldNamecall(self, ...)
            end
        end

        local args = { ... }

        if method == "Raycast" and self == workspace then
            local origin, direction = args[1], args[2]
            if typeof(origin) == "Vector3" and typeof(direction) == "Vector3" then
                local mag = direction.Magnitude
                if mag > 5 and mag < 5000 then
                    local params = args[3]
                    local isGameRay = false
                    if typeof(params) == "RaycastParams" then
                        local ok, filter = pcall(function() return params.FilterDescendantsInstances end)
                        if ok and filter and #filter > 0 then
                            local char = SilentPart.Parent
                            for _, inst in ipairs(filter) do
                                if inst == char or inst == SilentPart then
                                    isGameRay = true; break
                                end
                            end
                        end
                    end
                    if not isGameRay then
                        if AccuracyConfig.WallCheckEnabled and not isVisible(SilentPart) then
                            return oldNamecall(self, ...)
                        end

                        local targetPos = getTargetPosition(SilentPart)
                        local newDir = targetPos - origin
                        if newDir.Magnitude > 0.01 then
                            args[2] = newDir.Unit * mag
                            return oldNamecall(self, unpack(args))
                        end
                    end
                end
            end
            return oldNamecall(self, ...)
        end

        if (method == "ScreenPointToRay" or method == "ViewportPointToRay") and self == Camera then
            local x, y = args[1], args[2]
            if typeof(x) == "number" and typeof(y) == "number" then
                local vp = Camera.ViewportSize
                local dx, dy = x - vp.X * 0.5, y - vp.Y * 0.5
                local radius = vp.Y * 0.15
                if (dx*dx + dy*dy) < (radius * radius) then
                    local targetPos = getTargetPosition(SilentPart)

                    if not isInFOV(targetPos) then
                        return oldNamecall(self, ...)
                    end
                    if AccuracyConfig.WallCheckEnabled and not isVisible(SilentPart) then
                        return oldNamecall(self, ...)
                    end

                    local origin = Camera.CFrame.Position
                    local dir = targetPos - origin
                    if dir.Magnitude > 0.01 then
                        return Ray.new(origin, dir.Unit * 10000)
                    end
                end
            end
            return oldNamecall(self, ...)
        end

        if method == "get" and self == Mouse then
            local key = args[1]
            if key == "Hit" then
                return CFrame.new(getTargetPosition(SilentPart))
            elseif key == "UnitRay" then
                local origin = Mouse.Origin.Position
                local dir = getTargetPosition(SilentPart) - origin
                if dir.Magnitude > 0.01 then
                    return Ray.new(origin, dir.Unit * 10000)
                end
            elseif key == "Target" then
                return SilentPart
            end
        end

        return oldNamecall(self, ...)
    end)
    pcall(function() setreadonly(mt, true) end)
end

-- ========== CROSSHAIR DRAW ==========
local function hideAll()
    if not hasDrawing or not crossVisible then return end
    lineTop.Visible    = false
    lineBottom.Visible = false
    lineLeft.Visible   = false
    lineRight.Visible  = false
    lineDiag1.Visible  = false
    lineDiag2.Visible  = false
    dotCircle.Visible  = false
    crossVisible = false
end

local lastCrossX, lastCrossY = -9999, -9999
local function drawCrosshair(x, y)
    if not hasDrawing then return end
    local s = SIZES[CrosshairSize] or SIZES.Sedang
    local drawColor = RainbowMode and Color3.fromHSV(RainbowHue, 1, 1) or CrosshairColor

    local moved = math.abs(x - lastCrossX) > 2 or math.abs(y - lastCrossY) > 2
    local styleChanged = Cache.LastCrossStyle ~= (CrosshairStyle .. CrosshairSize)
    local colorChanged = Cache.LastCrossColor ~= drawColor

    if not moved and not styleChanged and not colorChanged then return end
    lastCrossX, lastCrossY = x, y
    Cache.LastCrossStyle = CrosshairStyle .. CrosshairSize
    Cache.LastCrossColor = drawColor

    hideAll()
    local gap, len, thick = s.gap, s.len, s.thickness

    for _, l in ipairs({lineTop, lineBottom, lineLeft, lineRight, lineDiag1, lineDiag2}) do
        l.Color = drawColor
        l.Thickness = thick
    end
    dotCircle.Color = drawColor
    dotCircle.Radius = s.dot

    if CrosshairStyle == "Plus" then
        lineTop.From    = Vector2.new(x, y - gap - len); lineTop.To    = Vector2.new(x, y - gap)
        lineBottom.From = Vector2.new(x, y + gap);        lineBottom.To = Vector2.new(x, y + gap + len)
        lineLeft.From   = Vector2.new(x - gap - len, y); lineLeft.To   = Vector2.new(x - gap, y)
        lineRight.From  = Vector2.new(x + gap, y);       lineRight.To  = Vector2.new(x + gap + len, y)
        lineTop.Visible = true; lineBottom.Visible = true
        lineLeft.Visible = true; lineRight.Visible = true
    elseif CrosshairStyle == "Dot" then
        dotCircle.Position = Vector2.new(x, y); dotCircle.Visible = true
    elseif CrosshairStyle == "Cross" then
        lineTop.From    = Vector2.new(x, y - len); lineTop.To    = Vector2.new(x, y + len)
        lineLeft.From   = Vector2.new(x - len, y); lineLeft.To   = Vector2.new(x + len, y)
        lineTop.Visible = true; lineLeft.Visible = true
    elseif CrosshairStyle == "T" then
        lineTop.From    = Vector2.new(x, y - gap - len); lineTop.To    = Vector2.new(x, y - gap)
        lineLeft.From   = Vector2.new(x - gap - len, y); lineLeft.To   = Vector2.new(x - gap, y)
        lineRight.From  = Vector2.new(x + gap, y);       lineRight.To  = Vector2.new(x + gap + len, y)
        lineTop.Visible = true; lineLeft.Visible = true; lineRight.Visible = true
    elseif CrosshairStyle == "X" then
        local d = (gap + len) * 0.7
        lineDiag1.From = Vector2.new(x - d, y - d); lineDiag1.To = Vector2.new(x + d, y + d)
        lineDiag2.From = Vector2.new(x + d, y - d); lineDiag2.To = Vector2.new(x - d, y + d)
        lineDiag1.Visible = true; lineDiag2.Visible = true
    end
    crossVisible = true
end

-- ========== DRAGGABLE ==========
local function makeDraggable(frame, dragArea)
    local dragging, dragInput, dragStart, startPos
    local moved = false
    local DRAG_THRESHOLD = 5

    dragArea = dragArea or frame

    dragArea.InputBegan:Connect(function(input)
        if Config.CrownLocked then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1
           or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            moved = false
            dragStart = input.Position
            startPos = frame.Position

            local conn
            conn = input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragging = false
                    dragInput = nil
                    if conn then conn:Disconnect() end
                end
            end)
        end
    end)

    dragArea.InputChanged:Connect(function(input)
        if Config.CrownLocked then return end
        if input.UserInputType == Enum.UserInputType.MouseMovement
           or input.UserInputType == Enum.UserInputType.Touch then
            dragInput = input
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if Config.CrownLocked then return end
        if dragging and input == dragInput then
            local delta = input.Position - dragStart
            if math.abs(delta.X) > DRAG_THRESHOLD or math.abs(delta.Y) > DRAG_THRESHOLD then
                moved = true
            end
            if moved then
                frame.Position = UDim2.new(
                    startPos.X.Scale, startPos.X.Offset + delta.X,
                    startPos.Y.Scale, startPos.Y.Offset + delta.Y
                )
            end
        end
    end)

    return function() return moved end
end

-- ========== GUI ==========
local gui, main, toggleBtn, lockTxtRef, lockIconRef

local function buildGUI()
    for _, container in ipairs({LocalPlayer:FindFirstChild("PlayerGui"), game:GetService("CoreGui")}) do
        if container then
            for _, c in ipairs(container:GetChildren()) do
                if c.Name == "JerryStore_AimOnly" then pcall(function() c:Destroy() end) end
            end
        end
    end
    task.wait()

    local Theme = {
        BgMain = Color3.fromRGB(15, 20, 25), BgHeader = Color3.fromRGB(10, 15, 20),
        BgItem = Color3.fromRGB(20, 28, 35), Cyan = Color3.fromRGB(0, 200, 255),
        TextWhite = Color3.fromRGB(240, 240, 240), TextGray = Color3.fromRGB(140, 140, 140),
    }

    gui = Instance.new("ScreenGui")
    gui.Name = "JerryStore_AimOnly"; gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true; gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    _G.__JerryGUI = gui
    local parented = pcall(function() gui.Parent = game:GetService("CoreGui") end)
    if not parented then gui.Parent = LocalPlayer:WaitForChild("PlayerGui") end

    main = Instance.new("Frame")
    main.Size = UDim2.new(0, 200, 0, 360)
    main.Position = UDim2.new(0.5, -100, 0.5, -180)
    main.BackgroundColor3 = Theme.BgMain; main.BorderSizePixel = 0
    main.Active = true; main.ClipsDescendants = true; main.Parent = gui
    Instance.new("UICorner", main).CornerRadius = UDim.new(0, 8)
    local mainStroke = Instance.new("UIStroke", main)
    mainStroke.Color = Theme.Cyan; mainStroke.Thickness = 1.5

    local header = Instance.new("Frame")
    header.Name = "Header"
    header.Size = UDim2.new(1, 0, 0, 28)
    header.BackgroundColor3 = Theme.BgHeader
    header.BackgroundTransparency = 0.4; header.BorderSizePixel = 0; header.Parent = main
    Instance.new("UICorner", header).CornerRadius = UDim.new(0, 8)

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -90, 1, 0); title.Position = UDim2.new(0, 8, 0, 0)
    title.BackgroundTransparency = 1
    title.Text = "👑 BY JERRY 👑"; title.TextColor3 = Theme.Cyan
    title.Font = Enum.Font.GothamBlack; title.TextSize = 12
    title.TextXAlignment = Enum.TextXAlignment.Left; title.Parent = header

    local lockBtnHeader = Instance.new("TextButton")
    lockBtnHeader.Size = UDim2.new(0, 20, 0, 20); lockBtnHeader.Position = UDim2.new(1, -70, 0.5, -10)
    lockBtnHeader.BackgroundColor3 = Color3.fromRGB(50, 60, 70)
    lockBtnHeader.Text = "🔒"; lockBtnHeader.TextColor3 = Color3.fromRGB(200, 200, 200)
    lockBtnHeader.Font = Enum.Font.GothamBold; lockBtnHeader.TextSize = 11
    lockBtnHeader.BorderSizePixel = 0; lockBtnHeader.Parent = header
    Instance.new("UICorner", lockBtnHeader).CornerRadius = UDim.new(0, 4)
    lockIconRef = lockBtnHeader

    local hideBtn = Instance.new("TextButton")
    hideBtn.Size = UDim2.new(0, 20, 0, 20); hideBtn.Position = UDim2.new(1, -46, 0.5, -10)
    hideBtn.BackgroundColor3 = Color3.fromRGB(50, 60, 70); hideBtn.Text = "−"
    hideBtn.TextColor3 = Color3.fromRGB(200, 200, 200); hideBtn.Font = Enum.Font.GothamBold
    hideBtn.TextSize = 14; hideBtn.BorderSizePixel = 0; hideBtn.Parent = header
    Instance.new("UICorner", hideBtn).CornerRadius = UDim.new(0, 4)

    local dragHandle = Instance.new("TextLabel")
    dragHandle.Size = UDim2.new(0, 20, 0, 20); dragHandle.Position = UDim2.new(1, -22, 0.5, -10)
    dragHandle.BackgroundTransparency = 1; dragHandle.Text = "⋮⋮"
    dragHandle.TextColor3 = Theme.TextGray; dragHandle.Font = Enum.Font.GothamBold
    dragHandle.TextSize = 14; dragHandle.Parent = header

    -- ✅ UKURAN JRY DIKECILKAN LAGI (45x45)
    toggleBtn = Instance.new("TextButton")
    toggleBtn.Size = UDim2.new(0, 45, 0, 45)
    toggleBtn.Position = UDim2.new(0, 20, 0, 80)
    toggleBtn.BackgroundColor3 = Color3.fromRGB(10, 15, 20)
    toggleBtn.BackgroundTransparency = 0
    toggleBtn.Text = "JRY"
    toggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    toggleBtn.Font = Enum.Font.GothamBlack
    toggleBtn.TextSize = 15
    toggleBtn.BorderSizePixel = 0
    toggleBtn.Visible = false
    toggleBtn.Parent = gui
    toggleBtn.AutoButtonColor = false
    toggleBtn.ZIndex = 100
    Instance.new("UICorner", toggleBtn).CornerRadius = UDim.new(1, 0)

    local toggleStroke = Instance.new("UIStroke", toggleBtn)
    toggleStroke.Color = Theme.Cyan
    toggleStroke.Thickness = 2
    toggleStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

    local toggleTextStroke = Instance.new("UIStroke", toggleBtn)
    toggleTextStroke.Color = Color3.fromRGB(0, 0, 0)
    toggleTextStroke.Thickness = 1
    toggleTextStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual

    toggleBtn.MouseEnter:Connect(function()
        toggleBtn.BackgroundColor3 = Color3.fromRGB(0, 60, 80)
        toggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    end)
    toggleBtn.MouseLeave:Connect(function()
        toggleBtn.BackgroundColor3 = Color3.fromRGB(10, 15, 20)
        toggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    end)

    makeDraggable(main, header)
    local wasDragged = makeDraggable(toggleBtn, toggleBtn)

    hideBtn.MouseButton1Click:Connect(function()
        main.Visible = false; toggleBtn.Visible = true
    end)
    toggleBtn.MouseButton1Click:Connect(function()
        if wasDragged and wasDragged() then return end
        main.Visible = true; toggleBtn.Visible = false
    end)

    lockBtnHeader.MouseButton1Click:Connect(function()
        Config.CrownLocked = not Config.CrownLocked
        if Config.CrownLocked then
            lockBtnHeader.Text = "🔓"
            lockBtnHeader.BackgroundColor3 = Theme.Cyan
            lockBtnHeader.TextColor3 = Color3.fromRGB(10, 15, 20)
        else
            lockBtnHeader.Text = "🔒"
            lockBtnHeader.BackgroundColor3 = Color3.fromRGB(50, 60, 70)
            lockBtnHeader.TextColor3 = Color3.fromRGB(200, 200, 200)
        end
    end)

    local scroll = Instance.new("ScrollingFrame")
    scroll.Size = UDim2.new(1, -12, 1, -36); scroll.Position = UDim2.new(0, 6, 0, 32)
    scroll.BackgroundTransparency = 1; scroll.BorderSizePixel = 0
    scroll.ScrollBarThickness = 2; scroll.ScrollBarImageColor3 = Theme.Cyan
    scroll.CanvasSize = UDim2.new(0, 0, 0, 0); scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.Parent = main

    local listLayout = Instance.new("UIListLayout")
    listLayout.Padding = UDim.new(0, 4); listLayout.SortOrder = Enum.SortOrder.LayoutOrder
    listLayout.Parent = scroll

    local function createSwitch(labelText, descText, iconText, initialState, callback)
        local bg = Instance.new("Frame")
        bg.Size = UDim2.new(1, 0, 0, 32); bg.BackgroundColor3 = Theme.BgItem
        bg.BorderSizePixel = 0; bg.Parent = scroll
        Instance.new("UICorner", bg).CornerRadius = UDim.new(0, 5)
        local stroke = Instance.new("UIStroke", bg)
        stroke.Color = Theme.Cyan; stroke.Thickness = 1; stroke.Transparency = 0.6

        local txt = Instance.new("TextLabel")
        txt.Size = UDim2.new(1, -46, 0, 12); txt.Position = UDim2.new(0, 6, 0, 2)
        txt.BackgroundTransparency = 1; txt.Text = iconText .. " " .. labelText
        txt.TextColor3 = Theme.TextWhite; txt.Font = Enum.Font.GothamBold
        txt.TextSize = 9; txt.TextXAlignment = Enum.TextXAlignment.Left; txt.Parent = bg

        local desc = Instance.new("TextLabel")
        desc.Size = UDim2.new(1, -46, 0, 10); desc.Position = UDim2.new(0, 6, 0, 14)
        desc.BackgroundTransparency = 1; desc.Text = descText
        desc.TextColor3 = Theme.TextGray; desc.Font = Enum.Font.Gotham
        desc.TextSize = 7; desc.TextXAlignment = Enum.TextXAlignment.Left; desc.Parent = bg

        local switchBg = Instance.new("Frame")
        switchBg.Size = UDim2.new(0, 26, 0, 14); switchBg.Position = UDim2.new(1, -32, 0.5, -7)
        switchBg.BackgroundColor3 = initialState and Theme.Cyan or Color3.fromRGB(50, 60, 70)
        switchBg.BorderSizePixel = 0; switchBg.Parent = bg
        Instance.new("UICorner", switchBg).CornerRadius = UDim.new(1, 0)

        local dot = Instance.new("Frame")
        dot.Size = UDim2.new(0, 10, 0, 10)
        dot.Position = initialState and UDim2.new(1, -12, 0.5, -5) or UDim2.new(0, 2, 0.5, -5)
        dot.BackgroundColor3 = Color3.fromRGB(255, 255, 255); dot.BorderSizePixel = 0; dot.Parent = switchBg
        Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1, 0, 1, 0); btn.BackgroundTransparency = 1; btn.Text = ""; btn.Parent = bg

        local state = initialState
        btn.MouseButton1Click:Connect(function()
            state = not state
            switchBg.BackgroundColor3 = state and Theme.Cyan or Color3.fromRGB(50, 60, 70)
            dot.Position = state and UDim2.new(1, -12, 0.5, -5) or UDim2.new(0, 2, 0.5, -5)
            callback(state)
        end)
    end

    local function createList(labelText, descText, initialValue, callback)
        local bg = Instance.new("Frame")
        bg.Size = UDim2.new(1, 0, 0, 32); bg.BackgroundColor3 = Theme.BgItem
        bg.BorderSizePixel = 0; bg.Parent = scroll
        Instance.new("UICorner", bg).CornerRadius = UDim.new(0, 5)
        local stroke = Instance.new("UIStroke", bg)
        stroke.Color = Theme.Cyan; stroke.Thickness = 1; stroke.Transparency = 0.6

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(0.6, 0, 0, 12); lbl.Position = UDim2.new(0, 6, 0, 2)
        lbl.BackgroundTransparency = 1; lbl.Text = labelText
        lbl.TextColor3 = Theme.TextWhite; lbl.Font = Enum.Font.GothamBold
        lbl.TextSize = 9; lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.Parent = bg

        local desc = Instance.new("TextLabel")
        desc.Size = UDim2.new(0.6, 0, 0, 10); desc.Position = UDim2.new(0, 6, 0, 14)
        desc.BackgroundTransparency = 1; desc.Text = descText
        desc.TextColor3 = Theme.TextGray; desc.Font = Enum.Font.Gotham
        desc.TextSize = 7; desc.TextXAlignment = Enum.TextXAlignment.Left; desc.Parent = bg

        local val = Instance.new("TextLabel")
        val.Size = UDim2.new(0, 60, 0, 18); val.Position = UDim2.new(1, -66, 0.5, -9)
        val.BackgroundColor3 = Theme.BgMain; val.Text = initialValue
        val.TextColor3 = Theme.Cyan; val.Font = Enum.Font.GothamBold
        val.TextSize = 9; val.Parent = bg
        Instance.new("UICorner", val).CornerRadius = UDim.new(0, 3)

        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1, 0, 1, 0); btn.BackgroundTransparency = 1; btn.Text = ""; btn.Parent = bg

        btn.MouseButton1Click:Connect(function()
            local newVal, newColor = callback()
            val.Text = newVal
            if newColor then val.TextColor3 = newColor end
        end)
    end

    local function createSlider(titleText, minVal, maxVal, getValue, setValue, suffix)
        local bg = Instance.new("Frame")
        bg.Size = UDim2.new(1, 0, 0, 40); bg.BackgroundColor3 = Theme.BgItem
        bg.BorderSizePixel = 0; bg.Parent = scroll
        Instance.new("UICorner", bg).CornerRadius = UDim.new(0, 5)
        local stroke = Instance.new("UIStroke", bg)
        stroke.Color = Theme.Cyan; stroke.Thickness = 1; stroke.Transparency = 0.6

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, -20, 0, 12); lbl.Position = UDim2.new(0, 6, 0, 2)
        lbl.BackgroundTransparency = 1; lbl.Text = titleText
        lbl.TextColor3 = Theme.TextWhite; lbl.Font = Enum.Font.GothamBold
        lbl.TextSize = 9; lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.Parent = bg

        local valLbl = Instance.new("TextLabel")
        valLbl.Size = UDim2.new(0, 52, 0, 12); valLbl.Position = UDim2.new(1, -58, 0, 2)
        valLbl.BackgroundTransparency = 1; valLbl.Text = getValue() .. (suffix or "")
        valLbl.TextColor3 = Theme.TextGray; valLbl.Font = Enum.Font.Gotham
        valLbl.TextSize = 7; valLbl.TextXAlignment = Enum.TextXAlignment.Right; valLbl.Parent = bg

        local track = Instance.new("Frame")
        track.Size = UDim2.new(1, -12, 0, 4); track.Position = UDim2.new(0, 6, 0, 26)
        track.BackgroundColor3 = Color3.fromRGB(50, 60, 70); track.BorderSizePixel = 0; track.Parent = bg
        Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

        local function relFromVal()
            return math.clamp((getValue() - minVal) / (maxVal - minVal), 0, 1)
        end

        local fill = Instance.new("Frame")
        fill.Size = UDim2.new(relFromVal(), 0, 1, 0); fill.BackgroundColor3 = Theme.Cyan
        fill.BorderSizePixel = 0; fill.Parent = track
        Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

        local knob = Instance.new("Frame")
        knob.Size = UDim2.new(0, 8, 0, 8); knob.AnchorPoint = Vector2.new(0.5, 0.5)
        knob.Position = UDim2.new(relFromVal(), 0, 0.5, 0)
        knob.BackgroundColor3 = Theme.Cyan; knob.BorderSizePixel = 0; knob.Parent = track
        Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

        local clickArea = Instance.new("TextButton")
        clickArea.Size = UDim2.new(1, 20, 0, 18); clickArea.Position = UDim2.new(0, -10, 0.5, -9)
        clickArea.BackgroundTransparency = 1; clickArea.Text = ""; clickArea.Parent = track

        local dragging = false
        local function updateFromX(x)
            local rel = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
            local newVal = math.floor(minVal + rel * (maxVal - minVal))
            setValue(newVal)
            fill.Size = UDim2.new(rel, 0, 1, 0)
            knob.Position = UDim2.new(rel, 0, 0.5, 0)
            valLbl.Text = newVal .. (suffix or "")
        end

        clickArea.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true; updateFromX(input.Position.X)
            end
        end)
        UserInputService.InputChanged:Connect(function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                updateFromX(input.Position.X)
            end
        end)
        UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)
    end

    -- ===== LIST ITEMS =====
    createSwitch("SILENT AIM", "AKTIFKAN AIMBOT", "⚡", Config.SilentAimEnabled, function(state)
        Config.SilentAimEnabled = state
        if state then local _, part = getClosestKiller(); SilentPart = part
        else SilentPart = nil end
    end)

    createSwitch("AI PREDICTION", "ZIGZAG & ANTI-DETECT", "🧠", AIConfig.Enabled, function(state)
        AIConfig.Enabled = state
    end)

    createSwitch("ZIGZAG TRACKING", "PREDIKSI BERBELOK", "〰️", AIConfig.ZigzagTracking, function(state)
        AIConfig.ZigzagTracking = state
        for k in pairs(TrajectoryHistory) do TrajectoryHistory[k] = nil end
    end)

    createSwitch("FOV CIRCLE", "BATASI AREA AIM", "🔵", AccuracyConfig.FOVEnabled, function(state)
        AccuracyConfig.FOVEnabled = state
        if not state and hasDrawing then fovCircle.Visible = false end
    end)

    createSwitch("WALL CHECK", "AIM HANYA VISIBLE", "🧱", AccuracyConfig.WallCheckEnabled, function(state)
        AccuracyConfig.WallCheckEnabled = state
    end)

    createSwitch("PING ADAPTIVE", "ANTI OVER-SHOOT", "📡", AccuracyConfig.PingAdaptive, function(state)
        AccuracyConfig.PingAdaptive = state
    end)

    createSwitch("DELAY RANDOM", "ANTI TOO-PERFECT", "🎲", AccuracyConfig.DelayRandomize, function(state)
        AccuracyConfig.DelayRandomize = state
    end)

    createSwitch("CROSSHAIR", "TAMPILKAN CROSSHAIR", "🎯", CrosshairEnabled, function(state)
        CrosshairEnabled = state
        if not state then lastCrossX = -9999; lastCrossY = -9999; if hasDrawing then hideAll() end end
    end)

    local styles = { "Plus", "Dot", "Cross", "T", "X" }
    local styleIndex = 1
    createList("STYLE", "BENTUK CROSSHAIR", "Plus", function()
        styleIndex = styleIndex % #styles + 1
        CrosshairStyle = styles[styleIndex]
        Cache.LastCrossStyle = nil
        return CrosshairStyle
    end)

    local sizeList = { "Kecil", "Sedang", "Besar" }
    local sizeIndex = 2
    createList("UKURAN", "UKURAN CROSSHAIR", "Sedang", function()
        sizeIndex = sizeIndex % #sizeList + 1
        CrosshairSize = sizeList[sizeIndex]
        Cache.LastCrossStyle = nil
        return CrosshairSize
    end)

    local colorIndex = 1
    local colorList = {
        { name = "Merah", color = Color3.fromRGB(255, 0, 0) },
        { name = "Biru", color = Color3.fromRGB(0, 150, 255) },
        { name = "Hijau", color = Color3.fromRGB(0, 255, 80) },
        { name = "Kuning", color = Color3.fromRGB(255, 220, 0) },
        { name = "Ungu", color = Color3.fromRGB(180, 0, 255) },
        { name = "Pink", color = Color3.fromRGB(255, 105, 180) },
        { name = "Rainbow", color = nil },
    }
    createList("WARNA", "WARNA CROSSHAIR", "Merah", function()
        colorIndex = colorIndex % #colorList + 1
        local c = colorList[colorIndex]
        Cache.LastCrossStyle = nil
        Cache.LastCrossColor = nil
        if c.name == "Rainbow" then RainbowMode = true; return c.name, Color3.fromRGB(255, 255, 255)
        else RainbowMode = false; CrosshairColor = c.color; return c.name, c.color end
    end)

    createSwitch("POV LINGKARAN", "TAMPILKAN POV", "⭕", POVEnabled, function(state)
        POVEnabled = state
        if not state and hasDrawing then povCircle.Visible = false; povLine.Visible = false end
    end)

    createSlider("POV SIZE", 50, 250,
        function() return POVScale end,
        function(v) POVScale = v end,
        "%"
    )

    createSlider("FOV RADIUS", 50, 500,
        function() return AccuracyConfig.FOVRadius end,
        function(v) AccuracyConfig.FOVRadius = v end,
        "px"
    )
end

buildGUI()

-- ========== ANTI-HILANG ==========
do
    local pg = LocalPlayer:WaitForChild("PlayerGui", 10)
    if pg then
        pg.ChildRemoved:Connect(function(child)
            if child.Name == "JerryStore_AimOnly" then task.wait(0.1); gui = nil; buildGUI() end
        end)
    end
end
do
    local guardParent = gui and gui.Parent or game:GetService("CoreGui")
    if guardParent then
        guardParent.ChildRemoved:Connect(function(child)
            if child.Name == "JerryStore_AimOnly" then task.wait(0.1); gui = nil; buildGUI() end
        end)
    end
end
LocalPlayer.CharacterAdded:Connect(function()
    task.wait(1)
    if not gui or not gui.Parent then gui = nil; buildGUI() end
end)

local INSTANCE_ID = tostring(os.clock()) .. "_" .. tostring(math.random(1, 99999))
_G.__JerryStoreWatchdogID = INSTANCE_ID
task.spawn(function()
    while _G.__JerryStoreWatchdogID == INSTANCE_ID do
        task.wait(3)
        if _G.__JerryStoreWatchdogID ~= INSTANCE_ID then break end
        if not gui or not gui.Parent then
            pcall(function() if gui then gui:Destroy() end end)
            gui = nil
            local ok, err = pcall(buildGUI)
            if not ok then warn("[VD] Watchdog rebuild error:", err) end
        end
    end
end)

-- ========== FALLBACK DOT ==========
local fbDot
if not hasDrawing and gui then
    fbDot = Instance.new("Frame")
    fbDot.Size = UDim2.new(0, 10, 0, 10); fbDot.AnchorPoint = Vector2.new(0.5, 0.5)
    fbDot.Position = UDim2.new(0.5, 0, 0.5, 0); fbDot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    fbDot.BorderSizePixel = 0; fbDot.Visible = false; fbDot.Parent = gui
    Instance.new("UICorner", fbDot).CornerRadius = UDim.new(1, 0)
end

-- ========== LOOP UTAMA ==========
local lastTargetUpdate = 0
local lastCacheSweep   = 0
local lastSilentPart   = nil

RunService.Heartbeat:Connect(function(dt)
    local now = os.clock()

    if now - lastTargetUpdate >= SCAN_INTERVAL then
        lastTargetUpdate = now
        if Config.SilentAimEnabled then
            local _, part = getClosestKiller()
            SilentPart = part
        else
            SilentPart = nil
        end
    end

    if lastSilentPart ~= SilentPart then
        if lastSilentPart then TrajectoryHistory[lastSilentPart] = nil end
        lastSilentPart = SilentPart
    end

    if now - lastCacheSweep >= 2 then
        lastCacheSweep = now
        for plr in pairs(Cache.KillerCache) do if not plr.Parent then Cache.KillerCache[plr] = nil end end
        for plr in pairs(Cache.CharCache) do if not plr.Parent then Cache.CharCache[plr] = nil end end
    end

    if RainbowMode then RainbowHue = (RainbowHue + dt * 0.5) % 1 end

    local sharedTargetPos = nil
    local sharedScreenPos = nil
    local sharedOnScreen = false

    if SilentPart and SilentPart.Parent then
        sharedTargetPos = getTargetPosition(SilentPart)
        sharedScreenPos, sharedOnScreen = Camera:WorldToViewportPoint(sharedTargetPos)
    end

    if CrosshairEnabled then
        if sharedOnScreen and sharedScreenPos then
            drawCrosshair(sharedScreenPos.X, sharedScreenPos.Y)
        elseif not SilentPart or not SilentPart.Parent then
            local vp = Camera.ViewportSize
            drawCrosshair(vp.X * 0.5, vp.Y * 0.5)
        else
            if hasDrawing then hideAll() end
        end

        if fbDot then
            fbDot.Visible = true
            fbDot.BackgroundColor3 = RainbowMode and Color3.fromHSV(RainbowHue, 1, 1) or CrosshairColor
        end
    else
        if hasDrawing then hideAll() end
        if fbDot then fbDot.Visible = false end
    end

    if hasDrawing then
        if AccuracyConfig.FOVEnabled and Config.SilentAimEnabled then
            local vp = Camera.ViewportSize
            fovCircle.Position = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
            fovCircle.Radius = AccuracyConfig.FOVRadius
            fovCircle.Visible = true
        else
            fovCircle.Visible = false
        end
    end

    if hasDrawing then
        if POVEnabled and Config.SilentAimEnabled and SilentPart and SilentPart.Parent then
            local hum = SilentPart.Parent:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 and sharedOnScreen and sharedScreenPos and sharedTargetPos then
                local vp = Camera.ViewportSize
                local target2D = Vector2.new(sharedScreenPos.X, sharedScreenPos.Y)
                local dist = (sharedTargetPos - Camera.CFrame.Position).Magnitude
                local mult = math.max(POVScale * 0.01, 0.1)
                local safeDist = math.max(dist, 1)
                local radius = math.clamp((1200 / safeDist) * mult, 6 * mult, 120 * mult)
                local col = RainbowMode and Color3.fromHSV(RainbowHue, 1, 1) or Color3.fromRGB(255, 50, 50)

                povCircle.Color = col
                povCircle.Position = target2D
                povCircle.Radius = radius
                povCircle.Visible = true

                povLine.Color = col
                povLine.From = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
                povLine.To = target2D
                povLine.Visible = true
            else
                povCircle.Visible = false
                povLine.Visible = false
            end
        else
            povCircle.Visible = false
            povLine.Visible = false
        end
    end
end)

print("[VD] 👑 Jerry Store 💀 v4.2 — Accuracy Patch Applied")
print("[VD] ✅ FOV Circle | Wall Check | Ping Adaptive | Confidence | Delay Random")
print("[VD] ✅ nil-guard | weak-table | unpack | anti-detect cache")
if _G.__JerryNoHook then
    print("[VD] ⚠️ WARNING: getrawmetatable tidak support — Silent Aim OFF")
end
