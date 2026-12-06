--[[
    👑 Jerry Store 💀 — TRUE AI PREDICTION FOLLOW
    Violence District - Silent Aim + Multi Crosshair + POV Lingkaran
    ✅ Optimized: Cached Killer Scan, Frame-cache TargetPos, Heartbeat Loop
    ✅ Fast-path Namecall (skip unrelated calls), Drawing skip-if-same
    ✅ GUI Anti-Hilang 3 Lapis | Compact Cyan UI | Title 👑 BY JERRY 👑 | JRY Toggle
    ✅ NEW: AI Trajectory Tracking (Prediksi Pergerakan Zigzag / Berbelok)
    ✅ NEW: Crosshair & POV Follow Prediction (Crosshair bergerak mendahului target)
]]

local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local LocalPlayer       = Players.LocalPlayer
local Camera            = workspace.CurrentCamera
local Mouse             = LocalPlayer:GetMouse()

-- ========== KONFIG ==========
local Config = {
    SilentAimEnabled = true,
    TargetPart       = "HumanoidRootPart",
    MaxDistance      = 10000,
    PredictMultiplier= 0.5,
    CrownLocked      = false,
}

-- ========== AI CONFIG ==========
local AIConfig = {
    Enabled = true,
    ZigzagTracking = true,   -- AI History Tracker untuk Zigzag
    PingCompensation = true,
    AntiDetect = true,
    MaxDistanceSafe = 1500,
    CloseRangeSafe = 50,
}

local KILLER_TEAM_KEYWORDS = { "Killer", "Murderer", "Slayer", "Hunter", "TheKiller", "Monster" }
local SilentPart = nil

-- ========== CACHE & AI HISTORY ==========
local Cache = {
    KillerCache   = {},  -- [plr] = { result, time }
    CharCache     = {},  -- [plr] = { char, root, hum, time }
    TargetPos     = nil,
    TargetPosTime = 0,
    TargetPosPart = nil,
    LastCrossState= nil,
    LastPOVState  = nil,
}
local CACHE_KILLER_TTL = 2.0
local CACHE_CHAR_TTL   = 0.5
local SCAN_INTERVAL    = 0.25
local PingAI           = 60

-- AI Trajectory History (Untuk Zigzag)
local TrajectoryHistory = {}
local MAX_HISTORY = 8 -- Menyimpan 8 frame terakhir untuk mendeteksi pola

-- ========== CLEANUP GUARD ==========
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

-- ========== DRAWING OBJECTS ==========
local hasDrawing = pcall(function() return Drawing.new("Line") end)

local lineTop, lineBottom, lineLeft, lineRight
local dotCircle, lineDiag1, lineDiag2
local povCircle, povLine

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

    _G.__JerryDrawingCleanup = function()
        for _, d in ipairs({lineTop, lineBottom, lineLeft, lineRight, lineDiag1, lineDiag2, dotCircle, povCircle, povLine}) do
            if d then pcall(function() d:Remove() end) end
        end
    end
end

local SIZES = {
    Kecil  = { gap = 5,  len = 7,  dot = 4, thickness = 1.5 },
    Sedang = { gap = 8,  len = 11, dot = 6, thickness = 2   },
    Besar  = { gap = 12, len = 16, dot = 8, thickness = 2.5 },
}

-- ========== DETEKSI KILLER (CACHED) ==========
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

-- ========== PING DETECTOR (UNTUK AI) ==========
task.spawn(function()
    while AIConfig.Enabled and task.wait(5) do
        local success, ping = pcall(function()
            return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()
        end)
        if success and ping then PingAI = ping end
    end
end)

-- ========== AI ZIGZAG PREDICTION (FRAME-CACHE) ==========
local function getTargetPosition(part)
    if not part then return Vector3.new(0, 0, 0) end
    local now = os.clock()
    
    -- Frame Cache agar tetap hemat performa
    if Cache.TargetPosPart == part and (now - Cache.TargetPosTime) < 0.016 then
        return Cache.TargetPos
    end

    local velocity = part.AssemblyLinearVelocity
    local pos = part.Position
    local dist = (pos - Camera.CFrame.Position).Magnitude
    local finalPos

    if AIConfig.Enabled then
        local baseMult = Config.PredictMultiplier
        local pingMult = 0
        if AIConfig.PingCompensation then
            pingMult = (PingAI / 1000) * 0.5
        end

        -- AI ZIGZAG TRACKING LOGIC
        if AIConfig.ZigzagTracking then
            if not TrajectoryHistory[part] then TrajectoryHistory[part] = {} end
            local history = TrajectoryHistory[part]
            
            table.insert(history, { pos = pos, time = now })
            if #history > MAX_HISTORY then table.remove(history, 1) end

            if #history >= 3 then
                local oldest = history[1]
                local newest = history[#history]
                local deltaTime = newest.time - oldest.time
                
                if deltaTime > 0.01 then
                    local historyVel = (newest.pos - oldest.pos) / deltaTime
                    
                    -- Deteksi Zigzag: Jika arah X/Z berubah drastis
                    local isZigzag = (math.sign(historyVel.X) ~= math.sign(velocity.X)) or 
                                     (math.sign(historyVel.Z) ~= math.sign(velocity.Z))
                    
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

        finalPos = pos + (velocity * finalMult)

        if dist < AIConfig.CloseRangeSafe and AIConfig.AntiDetect then
            finalPos = pos + (velocity * 0.1)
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

-- ========== HOOK NAMECALL (FAST PATH + ANTI-DETECT AI) ==========
local mt = getrawmetatable(game)
if not mt or not mt.__namecall then
    warn("[VD] ❌ Executor tidak support getrawmetatable / __namecall!")
    return
end
local oldNamecall = mt.__namecall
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
        local targetDist = (SilentPart.Position - Camera.CFrame.Position).Magnitude
        if targetDist > AIConfig.MaxDistanceSafe then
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
            local radius = (vp.Y * 0.15) 
            if (dx*dx + dy*dy) < (radius * radius) then
                local targetPos = getTargetPosition(SilentPart)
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

-- ========== CROSSHAIR DRAW ==========
local function hideAll()
    if not hasDrawing then return end
    lineTop.Visible    = false
    lineBottom.Visible = false
    lineLeft.Visible   = false
    lineRight.Visible  = false
    lineDiag1.Visible  = false
    lineDiag2.Visible  = false
    dotCircle.Visible  = false
end

-- Diubah agar bisa menerima posisi dinamis (X, Y)
local function drawCrosshair(x, y)
    if not hasDrawing then return end
    local s = SIZES[CrosshairSize] or SIZES.Sedang
    local drawColor = RainbowMode and Color3.fromHSV(RainbowHue, 1, 1) or CrosshairColor

    local state = CrosshairStyle .. "|" .. CrosshairSize .. "|" ..
                  tostring(math.floor(drawColor.R * 255)) .. "," ..
                  tostring(math.floor(drawColor.G * 255)) .. "," ..
                  tostring(math.floor(drawColor.B * 255)) .. "|" ..
                  tostring(math.floor(x)) .. "|" .. tostring(math.floor(y)) -- Tambah X & Y ke state cache
    
    -- Cache akan sering berubah jika posisi berubah (mengikuti target)
    if Cache.LastCrossState == state then return end
    Cache.LastCrossState = state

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
end

-- ========== POV DRAW ==========
local function drawSilentPOV()
    if not hasDrawing then return end

    if not POVEnabled or not Config.SilentAimEnabled or not SilentPart or not SilentPart.Parent then
        if Cache.LastPOVState ~= "off" then
            povCircle.Visible = false
            povLine.Visible = false
            Cache.LastPOVState = "off"
        end
        return
    end

    local hum = SilentPart.Parent:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then
        if Cache.LastPOVState ~= "off" then
            povCircle.Visible = false; povLine.Visible = false
            Cache.LastPOVState = "off"
        end
        return
    end

    -- MENGGUNAKAN POSISI PREDIKSI AI
    local worldPos = getTargetPosition(SilentPart)
    local screenPos, onScreen = Camera:WorldToViewportPoint(worldPos)
    if not onScreen then
        if Cache.LastPOVState ~= "off" then
            povCircle.Visible = false; povLine.Visible = false
            Cache.LastPOVState = "off"
        end
        return
    end

    local vp = Camera.ViewportSize
    local target2D = Vector2.new(screenPos.X, screenPos.Y)
    local dist = (worldPos - Camera.CFrame.Position).Magnitude
    local mult = POVScale * 0.01
    local radius = math.clamp((1200 / math.max(dist, 1)) * mult, 6 * mult, 120 * mult)
    local col = RainbowMode and Color3.fromHSV(RainbowHue, 1, 1) or Color3.fromRGB(255, 50, 50)

    povCircle.Color = col
    povCircle.Position = target2D
    povCircle.Radius = radius
    povCircle.Visible = true

    povLine.Color = col
    povLine.From = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
    povLine.To = target2D
    povLine.Visible = true

    Cache.LastPOVState = "on"
end

-- ========== GUI (SAMA SEPERTI SEBELUMNYA) ==========
local function makeDraggable(frame, dragArea)
    local dragging, dragInput, dragStart, startPos
    dragArea = dragArea or frame
    dragArea.InputBegan:Connect(function(input)
        if Config.CrownLocked then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true; dragStart = input.Position; startPos = frame.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false; dragInput = nil end
            end)
        end
    end)
    dragArea.InputChanged:Connect(function(input)
        if Config.CrownLocked then return end
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
            dragInput = input
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if Config.CrownLocked then return end
        if dragging and input == dragInput then
            local delta = input.Position - dragStart
            frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end)
end

local gui, main, toggleBtn, lockTxtRef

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
    main.Size = UDim2.new(0, 240, 0, 350) -- Diperbesar untuk UI AI
    main.Position = UDim2.new(0.5, -120, 0.5, -175)
    main.BackgroundColor3 = Theme.BgMain; main.BorderSizePixel = 0
    main.Active = true; main.ClipsDescendants = true; main.Parent = gui
    Instance.new("UICorner", main).CornerRadius = UDim.new(0, 10)
    local mainStroke = Instance.new("UIStroke", main)
    mainStroke.Color = Theme.Cyan; mainStroke.Thickness = 1.5

    local header = Instance.new("Frame")
    header.Size = UDim2.new(1, 0, 0, 35); header.BackgroundColor3 = Theme.BgHeader
    header.BackgroundTransparency = 0.5; header.BorderSizePixel = 0; header.Parent = main
    Instance.new("UICorner", header).CornerRadius = UDim.new(0, 10)

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, 0, 1, 0); title.BackgroundTransparency = 1
    title.Text = "👑 BY JERRY 👑"; title.TextColor3 = Theme.Cyan
    title.Font = Enum.Font.GothamBlack; title.TextSize = 14; title.Parent = header

    local btnHolder = Instance.new("Frame")
    btnHolder.Size = UDim2.new(0, 30, 0, 35); btnHolder.Position = UDim2.new(1, -35, 0, 0)
    btnHolder.BackgroundTransparency = 1; btnHolder.Parent = header

    local hideBtn = Instance.new("TextButton")
    hideBtn.Size = UDim2.new(0, 24, 0, 24); hideBtn.Position = UDim2.new(0, 0, 0.5, -12)
    hideBtn.BackgroundColor3 = Color3.fromRGB(50, 60, 70); hideBtn.Text = "−"
    hideBtn.TextColor3 = Color3.fromRGB(200, 200, 200); hideBtn.Font = Enum.Font.GothamBold
    hideBtn.TextSize = 16; hideBtn.BorderSizePixel = 0; hideBtn.Parent = btnHolder
    Instance.new("UICorner", hideBtn).CornerRadius = UDim.new(0, 4)

    toggleBtn = Instance.new("TextButton")
    toggleBtn.Size = UDim2.new(0, 28, 0, 28); toggleBtn.Position = UDim2.new(0, 20, 0, 80)
    toggleBtn.BackgroundColor3 = Theme.BgHeader; toggleBtn.BackgroundTransparency = 0.2
    toggleBtn.Text = "JRY"; toggleBtn.TextColor3 = Theme.Cyan
    toggleBtn.Font = Enum.Font.GothamBold; toggleBtn.TextSize = 11
    toggleBtn.BorderSizePixel = 0; toggleBtn.Visible = false; toggleBtn.Parent = gui
    Instance.new("UICorner", toggleBtn).CornerRadius = UDim.new(1, 0)

    makeDraggable(main, header); makeDraggable(toggleBtn, toggleBtn)

    hideBtn.MouseButton1Click:Connect(function()
        main.Visible = false; toggleBtn.Visible = true; Config.CrownLocked = true
        if lockTxtRef then lockTxtRef.Text = "🔓 GEMBOK: TERKUNCI"; lockTxtRef.TextColor3 = Theme.Cyan end
    end)

    toggleBtn.MouseButton1Click:Connect(function()
        main.Visible = true; toggleBtn.Visible = false
    end)

    local scroll = Instance.new("ScrollingFrame")
    scroll.Size = UDim2.new(1, -20, 1, -45); scroll.Position = UDim2.new(0, 10, 0, 40)
    scroll.BackgroundTransparency = 1; scroll.BorderSizePixel = 0
    scroll.ScrollBarThickness = 2; scroll.ScrollBarImageColor3 = Theme.Cyan
    scroll.CanvasSize = UDim2.new(0, 0, 0, 0); scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.Parent = main

    local listLayout = Instance.new("UIListLayout")
    listLayout.Padding = UDim.new(0, 6); listLayout.SortOrder = Enum.SortOrder.LayoutOrder
    listLayout.Parent = scroll

    local function createSwitch(labelText, descText, iconText, initialState, callback)
        local bg = Instance.new("Frame")
        bg.Size = UDim2.new(1, 0, 0, 42); bg.BackgroundColor3 = Theme.BgItem
        bg.BorderSizePixel = 0; bg.Parent = scroll
        Instance.new("UICorner", bg).CornerRadius = UDim.new(0, 6)
        local stroke = Instance.new("UIStroke", bg)
        stroke.Color = Theme.Cyan; stroke.Thickness = 1; stroke.Transparency = 0.5

        local txt = Instance.new("TextLabel")
        txt.Size = UDim2.new(1, -60, 0, 16); txt.Position = UDim2.new(0, 8, 0, 4)
        txt.BackgroundTransparency = 1; txt.Text = iconText .. " " .. labelText
        txt.TextColor3 = Theme.TextWhite; txt.Font = Enum.Font.GothamBold
        txt.TextSize = 11; txt.TextXAlignment = Enum.TextXAlignment.Left; txt.Parent = bg

        local desc = Instance.new("TextLabel")
        desc.Size = UDim2.new(1, -60, 0, 14); desc.Position = UDim2.new(0, 8, 0, 20)
        desc.BackgroundTransparency = 1; desc.Text = descText
        desc.TextColor3 = Theme.TextGray; desc.Font = Enum.Font.Gotham
        desc.TextSize = 9; desc.TextXAlignment = Enum.TextXAlignment.Left; desc.Parent = bg

        local switchBg = Instance.new("Frame")
        switchBg.Size = UDim2.new(0, 30, 0, 16); switchBg.Position = UDim2.new(1, -38, 0.5, -8)
        switchBg.BackgroundColor3 = initialState and Theme.Cyan or Color3.fromRGB(50, 60, 70)
        switchBg.BorderSizePixel = 0; switchBg.Parent = bg
        Instance.new("UICorner", switchBg).CornerRadius = UDim.new(1, 0)

        local dot = Instance.new("Frame")
        dot.Size = UDim2.new(0, 12, 0, 12)
        dot.Position = initialState and UDim2.new(1, -14, 0.5, -6) or UDim2.new(0, 2, 0.5, -6)
        dot.BackgroundColor3 = Color3.fromRGB(255, 255, 255); dot.BorderSizePixel = 0; dot.Parent = switchBg
        Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1, 0, 1, 0); btn.BackgroundTransparency = 1; btn.Text = ""; btn.Parent = bg

        local state = initialState
        btn.MouseButton1Click:Connect(function()
            state = not state
            switchBg.BackgroundColor3 = state and Theme.Cyan or Color3.fromRGB(50, 60, 70)
            dot.Position = state and UDim2.new(1, -14, 0.5, -6) or UDim2.new(0, 2, 0.5, -6)
            callback(state)
        end)
    end

    local function createList(labelText, descText, initialValue, callback, isColor)
        local bg = Instance.new("Frame")
        bg.Size = UDim2.new(1, 0, 0, 42); bg.BackgroundColor3 = Theme.BgItem
        bg.BorderSizePixel = 0; bg.Parent = scroll
        Instance.new("UICorner", bg).CornerRadius = UDim.new(0, 6)
        local stroke = Instance.new("UIStroke", bg)
        stroke.Color = Theme.Cyan; stroke.Thickness = 1; stroke.Transparency = 0.5

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(0.6, 0, 0, 16); lbl.Position = UDim2.new(0, 8, 0, 4)
        lbl.BackgroundTransparency = 1; lbl.Text = labelText
        lbl.TextColor3 = Theme.TextWhite; lbl.Font = Enum.Font.GothamBold
        lbl.TextSize = 11; lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.Parent = bg

        local desc = Instance.new("TextLabel")
        desc.Size = UDim2.new(0.6, 0, 0, 14); desc.Position = UDim2.new(0, 8, 0, 20)
        desc.BackgroundTransparency = 1; desc.Text = descText
        desc.TextColor3 = Theme.TextGray; desc.Font = Enum.Font.Gotham
        desc.TextSize = 9; desc.TextXAlignment = Enum.TextXAlignment.Left; desc.Parent = bg

        local val = Instance.new("TextLabel")
        val.Size = UDim2.new(0, 70, 0, 22); val.Position = UDim2.new(1, -78, 0.5, -11)
        val.BackgroundColor3 = Theme.BgMain; val.Text = initialValue
        val.TextColor3 = Theme.Cyan; val.Font = Enum.Font.GothamBold
        val.TextSize = 11; val.Parent = bg
        Instance.new("UICorner", val).CornerRadius = UDim.new(0, 4)

        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1, 0, 1, 0); btn.BackgroundTransparency = 1; btn.Text = ""; btn.Parent = bg

        btn.MouseButton1Click:Connect(function()
            local newVal, newColor = callback()
            val.Text = newVal
            if newColor then val.TextColor3 = newColor end
        end)
    end

    local function createPOVSlider()
        local bg = Instance.new("Frame")
        bg.Size = UDim2.new(1, 0, 0, 48); bg.BackgroundColor3 = Theme.BgItem
        bg.BorderSizePixel = 0; bg.Parent = scroll
        Instance.new("UICorner", bg).CornerRadius = UDim.new(0, 6)
        local stroke = Instance.new("UIStroke", bg)
        stroke.Color = Theme.Cyan; stroke.Thickness = 1; stroke.Transparency = 0.5

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, -20, 0, 16); lbl.Position = UDim2.new(0, 8, 0, 4)
        lbl.BackgroundTransparency = 1; lbl.Text = "POV SIZE"
        lbl.TextColor3 = Theme.TextWhite; lbl.Font = Enum.Font.GothamBold
        lbl.TextSize = 11; lbl.TextXAlignment = Enum.TextXAlignment.Left; lbl.Parent = bg

        local valLbl = Instance.new("TextLabel")
        valLbl.Size = UDim2.new(0, 50, 0, 16); valLbl.Position = UDim2.new(1, -58, 0, 4)
        valLbl.BackgroundTransparency = 1; valLbl.Text = POVScale .. "%"
        valLbl.TextColor3 = Theme.TextGray; valLbl.Font = Enum.Font.Gotham
        valLbl.TextSize = 9; valLbl.TextXAlignment = Enum.TextXAlignment.Right; valLbl.Parent = bg

        local track = Instance.new("Frame")
        track.Size = UDim2.new(1, -16, 0, 4); track.Position = UDim2.new(0, 8, 0, 30)
        track.BackgroundColor3 = Color3.fromRGB(50, 60, 70); track.BorderSizePixel = 0; track.Parent = bg
        Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

        local fill = Instance.new("Frame")
        fill.Size = UDim2.new((POVScale - 50) / 200, 0, 1, 0); fill.BackgroundColor3 = Theme.Cyan
        fill.BorderSizePixel = 0; fill.Parent = track
        Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

        local knob = Instance.new("Frame")
        knob.Size = UDim2.new(0, 10, 0, 10); knob.AnchorPoint = Vector2.new(0.5, 0.5)
        knob.Position = UDim2.new((POVScale - 50) / 200, 0, 0.5, 0)
        knob.BackgroundColor3 = Theme.Cyan; knob.BorderSizePixel = 0; knob.Parent = track
        Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

        local clickArea = Instance.new("TextButton")
        clickArea.Size = UDim2.new(1, 20, 0, 20); clickArea.Position = UDim2.new(0, -10, 0.5, -10)
        clickArea.BackgroundTransparency = 1; clickArea.Text = ""; clickArea.Parent = track

        local dragging = false
        local function updateFromX(x)
            local rel = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
            POVScale = math.floor(rel * 250)
            fill.Size = UDim2.new(rel, 0, 1, 0)
            knob.Position = UDim2.new(rel, 0, 0.5, 0)
            valLbl.Text = POVScale .. "%"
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

    -- ==== KOMPONEN ====
    createSwitch("SILENT AIM", "AKTIFKAN FITUR AIMBOT", "⚡", Config.SilentAimEnabled, function(state)
        Config.SilentAimEnabled = state
        if state then local _, part = getClosestKiller(); SilentPart = part
        else SilentPart = nil end
    end)

    createSwitch("AI PREDICTION", "AUTO ZIGZAG & ANTI-DETECT", "🧠", AIConfig.Enabled, function(state)
        AIConfig.Enabled = state
    end)
    
    createSwitch("ZIGZAG TRACKING", "PREDIKSI TARGET BERBELOK", "〰️", AIConfig.ZigzagTracking, function(state)
        AIConfig.ZigzagTracking = state
        TrajectoryHistory = {} -- Reset history saat di toggle
    end)

    createSwitch("CROSSHAIR", "TAMPILKAN CROSSHAIR", "🎯", CrosshairEnabled, function(state)
        CrosshairEnabled = state
        if not state then Cache.LastCrossState = nil; if hasDrawing then hideAll() end end
    end)

    local styles = { "Plus", "Dot", "Cross", "T", "X" }
    local styleIndex = 1
    createList("STYLE CROSSHAIR", "PILIH BENTUK", "Plus", function()
        styleIndex = styleIndex % #styles + 1
        CrosshairStyle = styles[styleIndex]
        Cache.LastCrossState = nil
        return CrosshairStyle
    end)

    local sizeList = { "Kecil", "Sedang", "Besar" }
    local sizeIndex = 2
    createList("UKURAN", "PILIH UKURAN", "Sedang", function()
        sizeIndex = sizeIndex % #sizeList + 1
        CrosshairSize = sizeList[sizeIndex]
        Cache.LastCrossState = nil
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
    createList("WARNA", "PILIH WARNA", "Merah", function()
        colorIndex = colorIndex % #colorList + 1
        local c = colorList[colorIndex]
        Cache.LastCrossState = nil
        if c.name == "Rainbow" then RainbowMode = true; return c.name, Color3.fromRGB(255, 255, 255)
        else RainbowMode = false; CrosshairColor = c.color; return c.name, c.color end
    end, true)

    createSwitch("POV LINGKARAN", "TAMPILKAN POV LINGKARAN", "⭕", POVEnabled, function(state)
        POVEnabled = state; Cache.LastPOVState = nil
        if not state and hasDrawing then povCircle.Visible = false; povLine.Visible = false end
    end)

    createPOVSlider()

    -- GEMBOK
    local lockBg = Instance.new("Frame")
    lockBg.Size = UDim2.new(1, 0, 0, 42); lockBg.BackgroundColor3 = Theme.BgItem
    lockBg.BorderSizePixel = 0; lockBg.Parent = scroll
    Instance.new("UICorner", lockBg).CornerRadius = UDim.new(0, 6)
    local lockStroke = Instance.new("UIStroke", lockBg)
    lockStroke.Color = Theme.Cyan; lockStroke.Thickness = 1; lockStroke.Transparency = 0.5

    local lockTxt = Instance.new("TextLabel")
    lockTxt.Name = "LockStatusTxt"; lockTxt.Size = UDim2.new(1, 0, 0, 16)
    lockTxt.Position = UDim2.new(0, 8, 0, 4); lockTxt.BackgroundTransparency = 1
    lockTxt.Text = "🔒 GEMBOK: BEBAS"; lockTxt.TextColor3 = Theme.TextWhite
    lockTxt.Font = Enum.Font.GothamBold; lockTxt.TextSize = 11
    lockTxt.TextXAlignment = Enum.TextXAlignment.Left; lockTxt.Parent = lockBg
    lockTxtRef = lockTxt

    local lockDesc = Instance.new("TextLabel")
    lockDesc.Size = UDim2.new(1, 0, 0, 14); lockDesc.Position = UDim2.new(0, 8, 0, 20)
    lockDesc.BackgroundTransparency = 1; lockDesc.Text = "KUNCI POSISI GUI"
    lockDesc.TextColor3 = Theme.TextGray; lockDesc.Font = Enum.Font.Gotham
    lockDesc.TextSize = 9; lockDesc.TextXAlignment = Enum.TextXAlignment.Left; lockDesc.Parent = lockBg

    local lockBtn = Instance.new("TextButton")
    lockBtn.Size = UDim2.new(1, 0, 1, 0); lockBtn.BackgroundTransparency = 1
    lockBtn.Text = ""; lockBtn.Parent = lockBg

    lockBtn.MouseButton1Click:Connect(function()
        Config.CrownLocked = not Config.CrownLocked
        if Config.CrownLocked then lockTxt.Text = "🔓 GEMBOK: TERKUNCI"; lockTxt.TextColor3 = Theme.Cyan
        else lockTxt.Text = "🔒 GEMBOK: BEBAS"; lockTxt.TextColor3 = Theme.TextWhite end
    end)
end

buildGUI()

-- ========== ANTI-HILANG ==========
do
    local pg = LocalPlayer:WaitForChild("PlayerGui", 10)
    if pg then
        pg.ChildRemoved:Connect(function(child)
            if child.Name == "JerryStore_AimOnly" then task.wait(0.1); buildGUI() end
        end)
    end
end
do
    local guardParent = gui and gui.Parent or game:GetService("CoreGui")
    if guardParent then
        guardParent.ChildRemoved:Connect(function(child)
            if child.Name == "JerryStore_AimOnly" then task.wait(0.1); buildGUI() end
        end)
    end
end
LocalPlayer.CharacterAdded:Connect(function()
    task.wait(1)
    if not gui or not gui.Parent then buildGUI() end
end)

local INSTANCE_ID = tostring(os.clock()) .. "_" .. tostring(math.random(1, 99999))
_G.__JerryStoreWatchdogID = INSTANCE_ID
task.spawn(function()
    while _G.__JerryStoreWatchdogID == INSTANCE_ID do
        task.wait(3)
        if _G.__JerryStoreWatchdogID ~= INSTANCE_ID then break end
        if not gui or not gui.Parent then
            local ok, err = pcall(buildGUI)
            if not ok then warn("[VD] Watchdog rebuild error:", err) end
        end
    end
end)

-- ========== FALLBACK DOT ==========
local fbDot
if not hasDrawing then
    fbDot = Instance.new("Frame")
    fbDot.Size = UDim2.new(0, 10, 0, 10); fbDot.AnchorPoint = Vector2.new(0.5, 0.5)
    fbDot.Position = UDim2.new(0.5, 0, 0.5, 0); fbDot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    fbDot.BorderSizePixel = 0; fbDot.Visible = false; fbDot.Parent = gui
    Instance.new("UICorner", fbDot).CornerRadius = UDim.new(1, 0)
end

-- ========== LOOP UTAMA ==========
local lastTargetUpdate = 0
local lastCacheSweep    = 0

RunService.Heartbeat:Connect(function(dt)
    local now = os.clock()

    -- 1. Update Target Killer
    if now - lastTargetUpdate >= SCAN_INTERVAL then
        lastTargetUpdate = now
        if Config.SilentAimEnabled then
            local _, part = getClosestKiller()
            SilentPart = part
        else
            SilentPart = nil
        end
    end

    -- 2. Cache Sweep
    if now - lastCacheSweep >= 2 then
        lastCacheSweep = now
        for plr in pairs(Cache.KillerCache) do if not plr.Parent then Cache.KillerCache[plr] = nil end end
        for plr in pairs(Cache.CharCache) do if not plr.Parent then Cache.CharCache[plr] = nil end end
        for part in pairs(TrajectoryHistory) do if not part.Parent then TrajectoryHistory[part] = nil end end
    end

    -- 3. Rainbow Hue
    if RainbowMode then RainbowHue = (RainbowHue + dt * 0.5) % 1 end

    -- 4. Draw Crosshair (MENGIKUTI PREDIKSI AI)
    if CrosshairEnabled then
        if SilentPart and SilentPart.Parent then
            -- Gunakan posisi prediksi AI (bukan posisi asli)
            local targetPos = getTargetPosition(SilentPart)
            local screenPos, onScreen = Camera:WorldToViewportPoint(targetPos)
            if onScreen then
                -- Menggambar crosshair tepat di posisi prediksi
                drawCrosshair(screenPos.X, screenPos.Y)
            else
                if hasDrawing then hideAll() end
            end
        else
            -- Jika tidak ada target, tampilkan crosshair di tengah layar
            local vp = Camera.ViewportSize
            drawCrosshair(vp.X * 0.5, vp.Y * 0.5)
        end
        
        if fbDot and not hasDrawing then
            fbDot.Visible = true
            fbDot.BackgroundColor3 = RainbowMode and Color3.fromHSV(RainbowHue, 1, 1) or CrosshairColor
        end
    else
        if Cache.LastCrossState ~= "off" then
            if hasDrawing then hideAll() end
            if fbDot then fbDot.Visible = false end
            Cache.LastCrossState = "off"
        end
    end

    -- 5. POV Lingkaran (MENGIKUTI PREDIKSI AI)
    drawSilentPOV()
end)

print("[VD] 👑 Jerry Store 💀 — TRUE AI PREDICTION FOLLOW Loaded!")
print("[VD] 🧠 AI Trajectory Tracking Aktif (Deteksi Target Berbelok)")
print("[VD] 🎯 Crosshair & POV sekarang MENGIKUTI posisi prediksi AI")
print("[VD] 🛡️ Anti-Detect Bypass | Fast-path Namecall | Watchdog 3s")
