-- AUTO FISHING FISCH v8.0 ULTIMATE
-- Multi-Platform Spot Rotation + Safe Mode
-- Anti Luck Decay: Rotasi 3 spot otomatis

-- Load LinoriaLib
local repo = 'https://raw.githubusercontent.com/violin-suzutsuki/LinoriaLib/main/'
local Library = loadstring(game:HttpGet(repo .. 'Library.lua'))()
local ThemeManager = loadstring(game:HttpGet(repo .. 'addons/ThemeManager.lua'))()
local SaveManager = loadstring(game:HttpGet(repo .. 'addons/SaveManager.lua'))()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalPlayer = Players.LocalPlayer

print("=== AUTO FISHING v8.0 ULTIMATE ===")
print("=== Multi-Platform Spot Rotation ===")

-- Settings
getgenv().AutoFishSettings = {
    Enabled = false,
    Debug = true,

    -- Safe Mode
    SafeMode = true,
    StuckTimeout = 30,
    MaxConsecutiveFails = 5,
    AutoRestart = true,

    -- Cast
    CastPowerMin = 0.88,
    CastPowerMax = 0.98,
    CastDelayMin = 0.1,
    CastDelayMax = 4.0,
    HoldTimeMin = 0.10,
    HoldTimeMax = 1.10,

    -- Minigame
    AutoComplete = true,
    MinigameDelayMin = 3.0,
    MinigameDelayMax = 6.0,

    -- Rod
    AutoDetectRod = true,
    UseAnyRod = true,
    SpecificRodName = "",
    UnequipAfterCatch = true,
    UnequipDelay = 0.2,
    ReequipDelay = 0.4,

    -- Sell
    AutoSell = false,
    SellInterval = 60,

    -- Teleport & Platform + SPOT ROTATION
    SafeSpotEnabled = false,
    SafeSpotPosition = Vector3.new(-48.78, 0.62, -1285.83),
    CreatePlatform = true,
    PlatformSize = Vector3.new(20, 1, 20),
    LockCharacter = true,

    -- Spot Rotation (NEW v8.0!)
    SpotRotationEnabled = true,
    SpotRotationInterval = 5,
    SpotOffset = 30,

    -- Anti-Pattern
    RandomPause = true,
    PauseChance = 7,
    PauseDelayMin = 3,
    PauseDelayMax = 7,
}

-- Stats
local Stats = {
    startTime = tick(),
    casts = 0,
    fish = 0,
    failed = 0,
    pauses = 0,
    sells = 0,
    lastSellTime = 0,
    consecutiveFails = 0,
    stuckResets = 0,
    lastStateChange = tick(),
    spotCastsAtCurrentSpot = 0,
    spotRotations = 0,
}

-- State
local State = {
    isCasting = false,
    inMinigame = false,
    isEquipping = false,
    isPaused = false,
    currentState = "Idle",
    lastCastTime = 0,
    rodEquipped = false,
    currentRodName = "None"
}

local function debug(...)
    if getgenv().AutoFishSettings.Debug then
        print("[DEBUG]", ...)
    end
end

local function randomDelay(min, max)
    return math.random(min * 100, max * 100) / 100
end

local function setState(newState)
    State.currentState = newState
    Stats.lastStateChange = tick()
    debug("State:", newState)
end

-- Random pause
local function randomPause()
    if not getgenv().AutoFishSettings.RandomPause then return end

    if math.random(1, 100) <= getgenv().AutoFishSettings.PauseChance then
        State.isPaused = true
        Stats.pauses = Stats.pauses + 1

        local pauseTime = randomDelay(
            getgenv().AutoFishSettings.PauseDelayMin,
            getgenv().AutoFishSettings.PauseDelayMax
        )

        setState("💤 Paused (" .. string.format("%.1f", pauseTime) .. "s)")
        task.wait(pauseTime)
        State.isPaused = false
        setState("Ready")
    end
end

-- ==================== SELL ====================

local function sellAllFish()
    debug("=== SELLING ALL FISH ===")
    setState("💰 Selling...")

    local success, result = pcall(function()
        local remoteFunctions = ReplicatedStorage:FindFirstChild("GameRemoteFunctions")
        if not remoteFunctions then
            warn("❌ GameRemoteFunctions not found!")
            return false
        end

        local sellRemote = remoteFunctions:FindFirstChild("SellAllFishFunction")
        if not sellRemote then
            warn("❌ SellAllFishFunction not found!")
            warn("Available remotes:")
            for _, remote in pairs(remoteFunctions:GetChildren()) do
                warn("  -", remote.Name, "(" .. remote.ClassName .. ")")
            end
            return false
        end

        local sellResult = sellRemote:InvokeServer()
        debug("Sell result:", sellResult)

        Stats.sells = Stats.sells + 1
        Stats.lastSellTime = tick()

        debug("✅ Sold! Total:", Stats.sells)
        setState("✅ Sold (#" .. Stats.sells .. ")")

        Library:Notify('💰 Sold all fish!', 2)
        return true
    end)

    if not success then
        warn("❌ Sell error:", result)
        setState("❌ Sell failed")
        Library:Notify('❌ Sell failed! Check F9', 3)
    end

    task.wait(1)
    setState("Ready")

    return success
end

local function startAutoSell()
    task.spawn(function()
        while true do
            task.wait(5)

            if not getgenv().AutoFishSettings.AutoSell then
                continue
            end

            local timeSinceLastSell = tick() - Stats.lastSellTime

            if timeSinceLastSell >= getgenv().AutoFishSettings.SellInterval then
                debug("Auto-sell triggered (interval reached)")
                sellAllFish()
            end
        end
    end)
end

-- ==================== ROD FUNCTIONS ====================

local function findAnyRod()
    local char = LocalPlayer.Character
    if char then
        for _, tool in pairs(char:GetChildren()) do
            if tool:IsA("Tool") and tool:FindFirstChild("Cast") then
                return tool
            end
        end
    end

    for _, tool in pairs(LocalPlayer.Backpack:GetChildren()) do
        if tool:IsA("Tool") and tool:FindFirstChild("Cast") then
            return tool
        end
    end

    return nil
end

local function findRodByName(name)
    local char = LocalPlayer.Character
    if char then
        local tool = char:FindFirstChild(name)
        if tool and tool:IsA("Tool") and tool:FindFirstChild("Cast") then
            return tool
        end
    end

    local tool = LocalPlayer.Backpack:FindFirstChild(name)
    if tool and tool:IsA("Tool") and tool:FindFirstChild("Cast") then
        return tool
    end

    return nil
end

local function getRod()
    if getgenv().AutoFishSettings.UseAnyRod then
        return findAnyRod()
    else
        if getgenv().AutoFishSettings.SpecificRodName ~= "" then
            return findRodByName(getgenv().AutoFishSettings.SpecificRodName)
        else
            return findAnyRod()
        end
    end
end

local function isRodEquipped()
    local char = LocalPlayer.Character
    if not char then return false end

    for _, tool in pairs(char:GetChildren()) do
        if tool:IsA("Tool") and tool:FindFirstChild("Cast") then
            State.currentRodName = tool.Name
            return true
        end
    end

    State.currentRodName = "None"
    return false
end

local function unequipRod()
    if State.isEquipping then return false end

    setState("Unequipping rod")

    local char = LocalPlayer.Character
    if not char then return false end

    local humanoid = char:FindFirstChildOfClass("Humanoid")
    if not humanoid then return false end

    pcall(function()
        humanoid:UnequipTools()
    end)

    task.wait(0.15)
    State.rodEquipped = false
    State.currentRodName = "None"
    setState("Unequipped")
    return true
end

local function equipRod()
    if State.isEquipping then
        debug("Already equipping")
        return false
    end

    State.isEquipping = true
    setState("Equipping rod")

    local char = LocalPlayer.Character
    if not char then
        State.isEquipping = false
        return false
    end

    if isRodEquipped() then
        State.rodEquipped = true
        State.isEquipping = false

        local rod = getRod()
        if rod then
            local toolReady = rod:FindFirstChild("ToolReady")
            if toolReady then
                pcall(function()
                    toolReady:FireServer(tick())
                end)
            end
        end

        setState("Rod ready")
        return true
    end

    local rodTool = getRod()

    if not rodTool then
        warn("❌ No fishing rod found!")
        State.isEquipping = false
        setState("No rod found")
        return false
    end

    local humanoid = char:FindFirstChildOfClass("Humanoid")
    if not humanoid then
        State.isEquipping = false
        return false
    end

    humanoid:EquipTool(rodTool)
    task.wait(0.3)

    if not isRodEquipped() then
        warn("❌ Equip failed")
        State.isEquipping = false
        setState("Equip failed")
        return false
    end

    State.rodEquipped = true

    local equippedRod = getRod()
    if equippedRod then
        local toolReady = equippedRod:FindFirstChild("ToolReady")
        if toolReady then
            pcall(function()
                toolReady:FireServer(tick())
            end)
            task.wait(0.1)
        end
    end

    State.isEquipping = false
    setState("Equipped: " .. State.currentRodName)
    return true
end

-- ==================== MULTI-PLATFORM SPOT ROTATION (v8.0) ====================

local FishingPlatforms = {}
local CurrentSpotIndex = 1
local CharacterLocked = false
local LockedPosition = nil

local function getSpotPositions()
    local basePos = getgenv().AutoFishSettings.SafeSpotPosition
    local offset = getgenv().AutoFishSettings.SpotOffset

    return {
        [1] = basePos,
        [2] = basePos + Vector3.new(offset, 0, 0),
        [3] = basePos + Vector3.new(offset * 2, 0, 0),
    }
end

local function lockCharacter()
    if CharacterLocked then return end

    local char = LocalPlayer.Character
    if not char then return end

    local humanoidRootPart = char:FindFirstChild("HumanoidRootPart")
    if not humanoidRootPart then return end

    CharacterLocked = true
    LockedPosition = humanoidRootPart.CFrame

    debug("🔒 Character locked!")
    Library:Notify('🔒 Character locked in place', 2)

    task.spawn(function()
        while CharacterLocked and getgenv().AutoFishSettings.LockCharacter do
            task.wait(0.1)

            local currentChar = LocalPlayer.Character
            if currentChar then
                local hrp = currentChar:FindFirstChild("HumanoidRootPart")
                if hrp and LockedPosition then
                    hrp.CFrame = LockedPosition
                    hrp.Velocity = Vector3.new(0, 0, 0)
                    hrp.RotVelocity = Vector3.new(0, 0, 0)

                    local humanoid = currentChar:FindFirstChildOfClass("Humanoid")
                    if humanoid then
                        humanoid.WalkSpeed = 0
                        humanoid.JumpPower = 0
                    end
                end
            end
        end
    end)
end

local function unlockCharacter()
    if not CharacterLocked then return end

    CharacterLocked = false
    LockedPosition = nil

    local char = LocalPlayer.Character
    if char then
        local humanoid = char:FindFirstChildOfClass("Humanoid")
        if humanoid then
            humanoid.WalkSpeed = 16
            humanoid.JumpPower = 50
        end
    end

    debug("🔓 Character unlocked!")
    Library:Notify('🔓 Character unlocked', 2)
end

local function createAllPlatforms()
    for i, plat in pairs(FishingPlatforms) do
        if plat and plat.Parent then
            plat:Destroy()
        end
    end
    FishingPlatforms = {}

    local spots = getSpotPositions()
    local colors = {
        [1] = Color3.fromRGB(0, 170, 255),
        [2] = Color3.fromRGB(0, 255, 127),
        [3] = Color3.fromRGB(255, 170, 0),
    }

    for i = 1, 3 do
        local platform = Instance.new("Part")
        platform.Name = "FishingPlatform_" .. LocalPlayer.Name .. "_Spot" .. i
        platform.Size = getgenv().AutoFishSettings.PlatformSize
        platform.Position = spots[i]
        platform.Anchored = true
        platform.CanCollide = true
        platform.Transparency = 0.8
        platform.Material = Enum.Material.ForceField
        platform.Color = colors[i]
        platform.TopSurface = Enum.SurfaceType.Smooth
        platform.BottomSurface = Enum.SurfaceType.Smooth
        platform.Parent = workspace

        FishingPlatforms[i] = platform
        debug("✓ Platform " .. i .. " created at:", tostring(spots[i]))
    end

    debug("✓ All 3 platforms created!")
    Library:Notify('🏝️ 3 Platforms created!', 2)
end

local function removeAllPlatforms()
    for i, plat in pairs(FishingPlatforms) do
        if plat and plat.Parent then
            plat:Destroy()
            debug("✓ Platform " .. i .. " removed")
        end
    end
    FishingPlatforms = {}
    debug("✓ All platforms removed")
end

local function teleportToSpot(spotIndex)
    debug("=== TELEPORTING TO SPOT " .. spotIndex .. " ===")
    setState("🌊 Moving to Spot " .. spotIndex)

    local char = LocalPlayer.Character
    if not char then
        warn("❌ Character not found!")
        return false
    end

    local humanoidRootPart = char:FindFirstChild("HumanoidRootPart")
    if not humanoidRootPart then
        warn("❌ HumanoidRootPart not found!")
        return false
    end

    -- Unlock dulu sebelum teleport
    if CharacterLocked then
        CharacterLocked = false
        LockedPosition = nil

        local humanoid = char:FindFirstChildOfClass("Humanoid")
        if humanoid then
            humanoid.WalkSpeed = 16
            humanoid.JumpPower = 50
        end

        task.wait(0.2)
    end

    -- Create platforms kalau belum ada
    if getgenv().AutoFishSettings.CreatePlatform then
        if #FishingPlatforms == 0 or not FishingPlatforms[1] or not FishingPlatforms[1].Parent then
            createAllPlatforms()
            task.wait(0.5)
        end
    end

    -- Teleport ke spot yang dituju
    local spots = getSpotPositions()
    local targetPos = spots[spotIndex]
    humanoidRootPart.CFrame = CFrame.new(targetPos + Vector3.new(0, 3, 0))

    CurrentSpotIndex = spotIndex
    debug("✓ Teleported to Spot " .. spotIndex .. ":", tostring(targetPos))

    -- Re-lock character di posisi baru
    if getgenv().AutoFishSettings.LockCharacter then
        task.wait(0.5)
        lockCharacter()
    end

    setState("✓ At Spot " .. spotIndex)
    Library:Notify('🌊 Spot ' .. spotIndex .. '/3 | Rotation active', 2)

    task.wait(1)
    setState("Ready")

    return true
end

-- Backward compatible wrapper
local function teleportToSafeSpot()
    return teleportToSpot(CurrentSpotIndex)
end

-- SPOT ROTATION — dipanggil setelah catch berhasil
local function checkSpotRotation()
    if not getgenv().AutoFishSettings.SpotRotationEnabled then return end
    if not getgenv().AutoFishSettings.SafeSpotEnabled then return end

    Stats.spotCastsAtCurrentSpot = Stats.spotCastsAtCurrentSpot + 1

    debug("Spot " .. CurrentSpotIndex .. " catches: " .. Stats.spotCastsAtCurrentSpot .. "/" .. getgenv().AutoFishSettings.SpotRotationInterval)

    if Stats.spotCastsAtCurrentSpot >= getgenv().AutoFishSettings.SpotRotationInterval then
        Stats.spotCastsAtCurrentSpot = 0
        Stats.spotRotations = Stats.spotRotations + 1

        local nextSpot = (CurrentSpotIndex % 3) + 1

        debug("🔄 ROTATING: Spot " .. CurrentSpotIndex .. " → Spot " .. nextSpot)
        Library:Notify('🔄 Rotating to Spot ' .. nextSpot .. '...', 2)

        -- Pause fishing sementara
        State.isPaused = true

        -- Unequip rod sebelum teleport
        unequipRod()
        task.wait(0.3)

        -- Teleport ke spot baru
        teleportToSpot(nextSpot)
        task.wait(1)

        -- Re-equip rod + re-setup minigame di spot baru
        equipRod()
        task.wait(0.5)
        setupMinigame()
        task.wait(0.5)

        -- Resume fishing
        State.isPaused = false
        State.isCasting = false
        State.inMinigame = false
        State.isEquipping = false
        setState("Ready")

        debug("✓ Rotation complete! Now at Spot " .. nextSpot)
    end
end

-- ==================== SAFE MODE ====================

local function emergencyReset()
    debug("⚠️ EMERGENCY RESET ⚠️")
    Library:Notify('⚠️ Stuck detected! Resetting...', 3)

    State.isCasting = false
    State.inMinigame = false
    State.isEquipping = false
    State.isPaused = false

    pcall(function()
        local char = LocalPlayer.Character
        if char then
            local humanoid = char:FindFirstChildOfClass("Humanoid")
            if humanoid then
                humanoid:UnequipTools()
            end
        end
    end)

    task.wait(1)

    State.rodEquipped = false
    equipRod()

    Stats.stuckResets = Stats.stuckResets + 1
    Stats.consecutiveFails = 0

    setState("Reset complete")
    debug("✓ Reset complete!")
end

local function startSafeMode()
    task.spawn(function()
        while true do
            task.wait(5)

            if not getgenv().AutoFishSettings.SafeMode then
                continue
            end

            if not getgenv().AutoFishSettings.Enabled then
                continue
            end

            local timeSinceStateChange = tick() - Stats.lastStateChange
            if timeSinceStateChange > getgenv().AutoFishSettings.StuckTimeout then
                warn("⚠️ STUCK DETECTED: No state change for " .. math.floor(timeSinceStateChange) .. "s")

                if getgenv().AutoFishSettings.AutoRestart then
                    emergencyReset()
                else
                    Library:Notify('⚠️ Stuck detected! Enable Auto Restart', 5)
                end
            end

            if Stats.consecutiveFails >= getgenv().AutoFishSettings.MaxConsecutiveFails then
                warn("⚠️ TOO MANY FAILS: " .. Stats.consecutiveFails .. " consecutive")

                if getgenv().AutoFishSettings.AutoRestart then
                    emergencyReset()
                else
                    Library:Notify('⚠️ Too many fails! Enable Auto Restart', 5)
                end
            end

            if getgenv().AutoFishSettings.Enabled then
                if not State.inMinigame and not State.isEquipping then
                    if not isRodEquipped() then
                        warn("⚠️ ROD MISSING!")
                        State.rodEquipped = false
                        equipRod()
                    end
                end
            end
        end
    end)
end

-- ==================== CASTING ====================

local function canCast()
    if State.isPaused then return false end
    if State.isCasting then return false end
    if State.inMinigame then return false end
    if State.isEquipping then return false end

    local timeSinceCast = tick() - State.lastCastTime
    if timeSinceCast < 1.5 then return false end

    local char = LocalPlayer.Character
    if not char then return false end

    local humanoid = char:FindFirstChild("Humanoid")
    if not humanoid then return false end

    if humanoid.Health <= 0 then return false end
    if humanoid.MoveDirection.Magnitude > 0.01 then return false end
    if humanoid:GetState() == Enum.HumanoidStateType.Swimming then return false end

    return true
end

local function castRod()
    debug("=== CAST ATTEMPT ===")
    debug("States: casting=" .. tostring(State.isCasting) .. " minigame=" .. tostring(State.inMinigame) .. " equipping=" .. tostring(State.isEquipping))

    setState("Preparing cast")

    if not canCast() then
        debug("❌ Can't cast")
        return false
    end

    if not State.rodEquipped or not isRodEquipped() then
        debug("❌ Rod not equipped")
        setState("Rod not equipped")
        return false
    end

    local rod = getRod()
    if not rod then
        State.rodEquipped = false
        debug("❌ No rod")
        setState("Rod missing")
        return false
    end

    debug("→ Using rod:", rod.Name)

    local castRemote = rod:FindFirstChild("Cast")
    local toolReady = rod:FindFirstChild("ToolReady")

    if not castRemote then
        debug("❌ No Cast remote")
        return false
    end

    State.isCasting = true
    State.lastCastTime = tick()
    setState("🎣 Casting")
    debug("→ Casting...")

    if toolReady then
        pcall(function()
            toolReady:FireServer(tick())
        end)
        task.wait(0.25)
    end

    local VirtualInputManager = game:GetService("VirtualInputManager")
    local UserInputService = game:GetService("UserInputService")
    local mousePos = UserInputService:GetMouseLocation()

    local success = pcall(function()
        VirtualInputManager:SendMouseButtonEvent(mousePos.X, mousePos.Y, 0, true, game, 0)

        local holdTime = randomDelay(
            getgenv().AutoFishSettings.HoldTimeMin,
            getgenv().AutoFishSettings.HoldTimeMax
        )
        task.wait(holdTime)

        VirtualInputManager:SendMouseButtonEvent(mousePos.X, mousePos.Y, 0, false, game, 0)
    end)

    if not success then
        State.isCasting = false
        debug("❌ Hold failed")
        setState("Cast failed")
        return false
    end

    task.wait(0.5)

    debug("→ Checking for bait...")
    local baitExists = false
    pcall(function()
        baitExists = workspace.Temp:FindFirstChild("FishingBait") ~= nil
    end)

    if baitExists then
        Stats.casts = Stats.casts + 1
        debug("✅ Bait found! Cast #" .. Stats.casts)
        setState("✅ Casted (#" .. Stats.casts .. ")")
        return true
    else
        State.isCasting = false
        debug("❌ No bait")
        setState("No bait detected")
        return false
    end
end

-- ==================== MINIGAME ====================

local function waitForFishingUI()
    local timeout = 0
    while timeout < 50 do
        local fishingUI = LocalPlayer.PlayerGui:FindFirstChild("FishingUI")
        if fishingUI and fishingUI.Enabled then
            return fishingUI
        end
        task.wait(0.1)
        timeout = timeout + 1
    end
    return nil
end

local function simulateMinigameInteraction(fishingUI)
    pcall(function()
        local frame = fishingUI:FindFirstChild("FishingFrame")
        if not frame then
            frame = fishingUI:FindFirstChildWhichIsA("Frame", true)
        end

        if frame then
            local clicks = math.random(3, 5)

            for i = 1, clicks do
                task.wait(randomDelay(0.2, 0.5))

                for _, button in pairs(frame:GetDescendants()) do
                    if button:IsA("TextButton") or button:IsA("ImageButton") then
                        pcall(function()
                            for _, conn in pairs(getconnections(button.MouseButton1Click)) do
                                conn:Fire()
                            end
                            for _, conn in pairs(getconnections(button.Activated)) do
                                conn:Fire()
                            end
                        end)
                    end
                end
            end
        end
    end)
end

local MinigameConnection = nil

function setupMinigame()
    setState("Setting up minigame")

    if MinigameConnection then
        MinigameConnection:Disconnect()
        MinigameConnection = nil
        debug("Disconnected old minigame listener")
    end

    local attempts = 0
    while attempts < 10 do
        local rod = getRod()
        if rod then
            local startMinigame = rod:FindFirstChild("StartMinigame")
            if startMinigame then

                MinigameConnection = startMinigame.OnClientEvent:Connect(function(baitInstance, fishData, spotLuck)
                    State.inMinigame = true
                    State.isCasting = false
                    setState("🐟 Minigame: " .. fishData.FishName)

                    debug("Fish hooked:", fishData.FishName, fishData.Weight .. "kg")

                    if not getgenv().AutoFishSettings.Enabled then 
                        debug("Auto-fish disabled")
                        return 
                    end

                    if not getgenv().AutoFishSettings.AutoComplete then 
                        debug("Auto-complete disabled")
                        return 
                    end

                    task.spawn(function()
                        local mainDelay = randomDelay(
                            getgenv().AutoFishSettings.MinigameDelayMin,
                            getgenv().AutoFishSettings.MinigameDelayMax
                        )

                        if mainDelay > 2 then
                            setState("⏳ Waiting for UI...")
                            local fishingUI = waitForFishingUI()

                            if fishingUI then
                                debug("UI detected")
                                local uiWait = randomDelay(0.3, 0.6)
                                task.wait(uiWait)

                                setState("🖱️ Clicks")
                                simulateMinigameInteraction(fishingUI)
                                task.wait(randomDelay(0.2, 0.4))
                            end
                        else
                            debug("Instant mode - skipping UI interaction")
                        end

                        if mainDelay > 0.5 then
                            setState("⏳ " .. string.format("%.1f", mainDelay) .. "s")
                            debug("Main delay:", mainDelay .. "s")
                            task.wait(mainDelay)
                        else
                            debug("Ultra instant mode - minimal delay")
                            task.wait(0.1)
                        end

                        setState("📦 Claiming")
                        debug("Claiming now")

                        local claimSuccess = false

                        pcall(function()
                            local gameEvents = ReplicatedStorage:FindFirstChild("GameRemoteEvents")
                            if gameEvents then
                                local rewardEvent = gameEvents:FindFirstChild("CreateFishRewardInfoEvent")
                                if rewardEvent then
                                    debug("→ CreateFishRewardInfoEvent")
                                    rewardEvent:FireServer(fishData)
                                    task.wait(0.1)
                                end
                            end
                        end)

                        pcall(function()
                            local currentRod = getRod()
                            if currentRod then
                                local catchRemote = currentRod:FindFirstChild("Catch")
                                if catchRemote then
                                    debug("→ Catch")
                                    catchRemote:FireServer(true)

                                    Stats.fish = Stats.fish + 1
                                    claimSuccess = true
                                    setState("✅ #" .. Stats.fish)
                                    debug("Success!")

                                    if getgenv().AutoFishSettings.UnequipAfterCatch then
                                        task.wait(getgenv().AutoFishSettings.UnequipDelay)
                                        unequipRod()
                                        task.wait(getgenv().AutoFishSettings.ReequipDelay)
                                    end
                                else
                                    debug("ERROR: Catch remote not found!")
                                end
                            else
                                debug("ERROR: Rod not found!")
                            end
                        end)

                        if not claimSuccess then
                            debug("Claim failed!")
                            Stats.failed = Stats.failed + 1
                            Stats.consecutiveFails = Stats.consecutiveFails + 1
                        else
                            Stats.consecutiveFails = 0

                            -- CHECK SPOT ROTATION setelah catch berhasil
                            checkSpotRotation()
                        end

                        task.wait(0.5)

                        State.inMinigame = false
                        State.isCasting = false
                        State.isEquipping = false
                        State.isPaused = false

                        setState("Ready")
                        debug("✅ All states reset, ready for next cast")

                        randomPause()
                    end)
                end)

                setState("✅ Minigame ready")
                return true
            end
        end

        task.wait(1)
        attempts = attempts + 1
    end

    return false
end

-- ==================== MAIN LOOP ====================

local function startAutoFish()
    task.spawn(function()
        while true do
            task.wait(0.5)

            if not getgenv().AutoFishSettings.Enabled then
                continue
            end

            if not State.rodEquipped or not isRodEquipped() then
                if not State.isEquipping and not State.inMinigame then
                    setState("Need rod")
                    equipRod()
                end
                task.wait(1)
                continue
            end

            if State.isCasting or State.inMinigame or State.isPaused or State.isEquipping then
                continue
            end

            local success = castRod()

            if success then
                local cooldown = randomDelay(
                    getgenv().AutoFishSettings.CastDelayMin,
                    getgenv().AutoFishSettings.CastDelayMax
                )
                task.wait(cooldown)
            else
                task.wait(1)
            end
        end
    end)
end

-- Monitor rod changes
local LastRodName = nil

local function monitorRodChanges()
    task.spawn(function()
        while true do
            task.wait(2)

            if not getgenv().AutoFishSettings.Enabled then
                continue
            end

            local rod = getRod()
            if rod then
                local currentRodName = rod.Name

                if LastRodName and LastRodName ~= currentRodName then
                    warn("🔄 ROD CHANGED: " .. LastRodName .. " → " .. currentRodName)
                    Library:Notify('🔄 Rod changed! Re-setting up...', 3)

                    task.wait(0.5)
                    setupMinigame()

                    debug("✅ New rod ready: " .. currentRodName)
                    Library:Notify('✅ ' .. currentRodName .. ' ready!', 2)
                end

                LastRodName = currentRodName
            end
        end
    end)
end

-- ==================== PRESETS ====================

local Presets = {
    Legit = {
        name = "🟢 LEGIT (Safest)",
        CastPowerMin = 0.80,
        CastPowerMax = 0.95,
        CastDelayMin = 3,
        CastDelayMax = 5,
        HoldTimeMin = 0.85,
        HoldTimeMax = 1.15,
        MinigameDelayMin = 5,
        MinigameDelayMax = 8,
        UnequipAfterCatch = true,
        UnequipDelay = 0.3,
        ReequipDelay = 0.6,
        RandomPause = true,
        PauseChance = 10,
        PauseDelayMin = 4,
        PauseDelayMax = 9,
    },
    SemiLegit = {
        name = "🟡 SEMI-LEGIT (Balanced)",
        CastPowerMin = 0.88,
        CastPowerMax = 0.98,
        CastDelayMin = 0.1,
        CastDelayMax = 2,
        HoldTimeMin = 0.10,
        HoldTimeMax = 1.10,
        MinigameDelayMin = 1,
        MinigameDelayMax = 3,
        UnequipAfterCatch = true,
        UnequipDelay = 0.2,
        ReequipDelay = 0.4,
        RandomPause = true,
        PauseChance = 7,
        PauseDelayMin = 3,
        PauseDelayMax = 7,
    },
    Blatant = {
        name = "🔴 BLATANT (Fastest)",
        CastPowerMin = 0.95,
        CastPowerMax = 0.99,
        CastDelayMin = 0.1,
        CastDelayMax = 0.5,
        HoldTimeMin = 0.1,
        HoldTimeMax = 0.2,
        MinigameDelayMin = 0.1,
        MinigameDelayMax = 0.5,
        UnequipAfterCatch = true,
        UnequipDelay = 0.1,
        ReequipDelay = 0.2,
        RandomPause = false,
        PauseChance = 0,
        PauseDelayMin = 0,
        PauseDelayMax = 0,
    }
}

local function applyPreset(presetData)
    for key, value in pairs(presetData) do
        if key ~= "name" then
            getgenv().AutoFishSettings[key] = value
        end
    end

    if Options then
        for key, value in pairs(presetData) do
            if key ~= "name" and Options[key] then
                Options[key]:SetValue(value)
            end
        end
    end

    Library:Notify('Applied: ' .. presetData.name, 3)
end

-- ==================== UI ====================

local Window = Library:CreateWindow({
    Title = '🎣 Auto Fishing v8.0 | Spot Rotation',
    Center = true,
    AutoShow = true,
    TabPadding = 8,
    MenuFadeTime = 0.2
})

local Tabs = {
    Main = Window:AddTab('Main'),
    Stats = Window:AddTab('Statistics'),
    ['UI Settings'] = Window:AddTab('UI Settings'),
}

-- ========== Controls ==========
local ControlGroup = Tabs.Main:AddLeftGroupbox('Controls')

ControlGroup:AddToggle('AutoFish', {
    Text = '🎣 Enable Auto Fishing',
    Default = false,
    Callback = function(Value)
        getgenv().AutoFishSettings.Enabled = Value

        if Value then
            Library:Notify('Starting...', 2)

            task.spawn(function()
                task.wait(0.5)

                if getgenv().AutoFishSettings.SafeSpotEnabled then
                    debug("TP to safe spot...")
                    teleportToSpot(CurrentSpotIndex)
                    task.wait(1.5)
                end

                debug("Checking rod...")
                if not isRodEquipped() then
                    debug("Equipping rod...")
                    local equipSuccess = equipRod()
                    if equipSuccess then
                        Library:Notify('✅ Rod equipped!', 2)
                        task.wait(1)

                        debug("Re-setting up minigame...")
                        setupMinigame()
                        task.wait(0.5)

                        Library:Notify('✅ Ready to fish!', 2)
                    else
                        Library:Notify('❌ Failed to equip rod!', 3)
                        warn("Failed to equip rod on start")
                    end
                else
                    Library:Notify('✅ Rod already equipped', 2)
                    setupMinigame()
                    task.wait(0.5)
                end

                State.isCasting = false
                State.inMinigame = false
                State.isEquipping = false
                State.isPaused = false
                Stats.spotCastsAtCurrentSpot = 0
                setState("Ready to cast")

                debug("✅ All setup complete, starting fishing...")
            end)
        else
            Library:Notify('Stopped', 2)

            if CharacterLocked then
                unlockCharacter()
            end
        end
    end
})

ControlGroup:AddDivider()

ControlGroup:AddToggle('UseAnyRod', {
    Text = '🔍 Auto-Detect Any Rod',
    Default = true,
    Tooltip = 'Automatically use any fishing rod',
    Callback = function(Value)
        getgenv().AutoFishSettings.UseAnyRod = Value
    end
})

ControlGroup:AddInput('SpecificRodName', {
    Default = '',
    Numeric = false,
    Finished = true,
    Text = 'Specific Rod Name (Optional)',
    Tooltip = 'Leave empty to use any rod',
    Placeholder = 'e.g. Mythical Rod',
    Callback = function(Value)
        getgenv().AutoFishSettings.SpecificRodName = Value
        if Value ~= "" then
            getgenv().AutoFishSettings.UseAnyRod = false
            Toggles.UseAnyRod:SetValue(false)
        end
    end
})

ControlGroup:AddButton({
    Text = '🎣 Equip Rod Now',
    Func = function()
        equipRod()
    end
})

ControlGroup:AddButton({
    Text = '🔄 Re-Setup Rod',
    Func = function()
        setupMinigame()
        Library:Notify('🔄 Rod re-setup complete!', 2)
    end,
    Tooltip = 'Re-setup minigame for current rod (use after buying new rod)'
})

ControlGroup:AddButton({
    Text = '⚡ Force Cast Now',
    Func = function()
        State.isCasting = false
        State.inMinigame = false
        State.isEquipping = false
        State.isPaused = false

        castRod()
        Library:Notify('⚡ Forced cast attempt', 2)
    end,
    Tooltip = 'Force a cast attempt (use if stuck on Ready)'
})

ControlGroup:AddDivider()

ControlGroup:AddToggle('AutoSell', {
    Text = '💰 Auto Sell Fish',
    Default = false,
    Tooltip = 'Automatically sell all fish every X seconds',
    Callback = function(Value)
        getgenv().AutoFishSettings.AutoSell = Value
        if Value then
            Library:Notify('Auto Sell Enabled!', 2)
        end
    end
})

ControlGroup:AddSlider('SellInterval', {
    Text = 'Sell Every (seconds)',
    Default = 60,
    Min = 10,
    Max = 300,
    Rounding = 0,
    Compact = true,
    Suffix = 's',
    Callback = function(Value)
        getgenv().AutoFishSettings.SellInterval = Value
    end
})

ControlGroup:AddButton({
    Text = '💰 Sell All Now',
    Func = function()
        sellAllFish()
    end,
    Tooltip = 'Manually sell all fish'
})

-- ========== Teleport & Spot Rotation ==========
local TeleportGroup = Tabs.Main:AddLeftGroupbox('🌊 Teleport & Spot Rotation')

TeleportGroup:AddToggle('SafeSpotEnabled', {
    Text = '🌊 Use Safe Fishing Spot',
    Default = false,
    Tooltip = 'Auto TP to safe fishing location',
    Callback = function(Value)
        getgenv().AutoFishSettings.SafeSpotEnabled = Value
        if Value then
            Library:Notify('Safe spot enabled!', 3)
        else
            if #FishingPlatforms > 0 then
                removeAllPlatforms()
            end
        end
    end
})

TeleportGroup:AddToggle('CreatePlatform', {
    Text = '🏝️ Create Platforms',
    Default = true,
    Tooltip = 'Create 3 platforms at fishing spots',
    Callback = function(Value)
        getgenv().AutoFishSettings.CreatePlatform = Value
    end
})

TeleportGroup:AddToggle('LockCharacter', {
    Text = '🔒 Lock Character',
    Default = true,
    Tooltip = 'Force lock character in place',
    Callback = function(Value)
        getgenv().AutoFishSettings.LockCharacter = Value

        if not Value and CharacterLocked then
            unlockCharacter()
        end
    end
})

TeleportGroup:AddButton({
    Text = '🌊 TP to Current Spot',
    Func = function()
        teleportToSpot(CurrentSpotIndex)
    end,
    Tooltip = 'Teleport to current active spot'
})

TeleportGroup:AddButton({
    Text = '🔓 Unlock Character',
    Func = function()
        unlockCharacter()
    end,
    Tooltip = 'Manually unlock character movement'
})

TeleportGroup:AddDivider()
TeleportGroup:AddLabel('🔄 Spot Rotation (Anti Luck Decay)')

TeleportGroup:AddToggle('SpotRotationEnabled', {
    Text = '🔄 Enable Spot Rotation',
    Default = true,
    Tooltip = 'Rotate between 3 spots to maintain luck',
    Callback = function(Value)
        getgenv().AutoFishSettings.SpotRotationEnabled = Value
        if Value then
            Library:Notify('🔄 Spot rotation ON! (' .. getgenv().AutoFishSettings.SpotRotationInterval .. ' catches/spot)', 3)
        end
    end
})

TeleportGroup:AddSlider('SpotRotationInterval', {
    Text = 'Catches per Spot',
    Default = 5,
    Min = 3,
    Max = 10,
    Rounding = 0,
    Compact = true,
    Suffix = ' catches',
    Tooltip = 'Pindah spot setiap X kali catch',
    Callback = function(Value)
        getgenv().AutoFishSettings.SpotRotationInterval = Value
    end
})

TeleportGroup:AddSlider('SpotOffset', {
    Text = 'Spot Distance',
    Default = 30,
    Min = 10,
    Max = 100,
    Rounding = 0,
    Compact = true,
    Suffix = ' studs',
    Tooltip = 'Jarak antar spot (ke kanan)',
    Callback = function(Value)
        getgenv().AutoFishSettings.SpotOffset = Value
        if #FishingPlatforms > 0 then
            createAllPlatforms()
        end
    end
})

TeleportGroup:AddButton({
    Text = '🏝️ Create 3 Platforms',
    Func = function()
        createAllPlatforms()
    end,
    Tooltip = 'Create/recreate all 3 platforms'
})

TeleportGroup:AddButton({
    Text = '⏭️ Force Next Spot',
    Func = function()
        local nextSpot = (CurrentSpotIndex % 3) + 1
        Stats.spotCastsAtCurrentSpot = 0

        State.isPaused = true
        unequipRod()
        task.wait(0.3)
        teleportToSpot(nextSpot)
        task.wait(1)
        equipRod()
        task.wait(0.5)
        setupMinigame()
        task.wait(0.5)
        State.isPaused = false
        State.isCasting = false
        State.inMinigame = false
        State.isEquipping = false
        setState("Ready")

        Library:Notify('⏭️ Forced to Spot ' .. nextSpot, 2)
    end,
    Tooltip = 'Manually skip to next spot'
})

TeleportGroup:AddButton({
    Text = '🗑️ Remove All Platforms',
    Func = function()
        removeAllPlatforms()
        Library:Notify('All platforms removed', 2)
    end,
})

-- ========== Presets ==========
local PresetGroup = Tabs.Main:AddRightGroupbox('⚙️ Presets')

PresetGroup:AddButton({
    Text = '🟢 LEGIT',
    Func = function()
        applyPreset(Presets.Legit)
    end,
    Tooltip = '~300-400 fish/hr | Safest'
})

PresetGroup:AddButton({
    Text = '🟡 SEMI-LEGIT',
    Func = function()
        applyPreset(Presets.SemiLegit)
    end,
    Tooltip = '~500-700 fish/hr | Balanced'
})

PresetGroup:AddButton({
    Text = '🔴 BLATANT',
    Func = function()
        applyPreset(Presets.Blatant)
    end,
    Tooltip = '~800-1000 fish/hr | Risky'
})

PresetGroup:AddLabel('Current: Semi-Legit')

-- ========== Cast Settings ==========
local CastGroup = Tabs.Main:AddRightGroupbox('Cast')

CastGroup:AddSlider('CastPowerMin', {
    Text = 'Min Power',
    Default = 0.88,
    Min = 0.5,
    Max = 1.0,
    Rounding = 2,
    Compact = true,
})

CastGroup:AddSlider('CastPowerMax', {
    Text = 'Max Power',
    Default = 0.98,
    Min = 0.5,
    Max = 1.0,
    Rounding = 2,
    Compact = true,
})

CastGroup:AddSlider('CastDelayMin', {
    Text = 'Min Delay',
    Default = 0.1,
    Min = 0.1,
    Max = 10,
    Rounding = 1,
    Compact = true,
    Suffix = 's',
})

CastGroup:AddSlider('CastDelayMax', {
    Text = 'Max Delay',
    Default = 4.0,
    Min = 0.1,
    Max = 10,
    Rounding = 1,
    Compact = true,
    Suffix = 's',
})

CastGroup:AddSlider('HoldTimeMin', {
    Text = 'Min Hold',
    Default = 0.10,
    Min = 0.1,
    Max = 2.0,
    Rounding = 2,
    Compact = true,
    Suffix = 's',
})

CastGroup:AddSlider('HoldTimeMax', {
    Text = 'Max Hold',
    Default = 1.10,
    Min = 0.1,
    Max = 2.0,
    Rounding = 2,
    Compact = true,
    Suffix = 's',
})

-- ========== Minigame ==========
local MinigameGroup = Tabs.Main:AddRightGroupbox('Minigame')

MinigameGroup:AddToggle('AutoComplete', {
    Text = 'Auto Complete',
    Default = true,
})

MinigameGroup:AddSlider('MinigameDelayMin', {
    Text = 'Min Delay',
    Default = 3.0,
    Min = 0.1,
    Max = 15,
    Rounding = 1,
    Compact = true,
    Suffix = 's',
})

MinigameGroup:AddSlider('MinigameDelayMax', {
    Text = 'Max Delay',
    Default = 6.0,
    Min = 0.1,
    Max = 15,
    Rounding = 1,
    Compact = true,
    Suffix = 's',
})

-- ========== Advanced ==========
local AdvancedGroup = Tabs.Main:AddLeftGroupbox('Advanced')

AdvancedGroup:AddToggle('UnequipAfterCatch', {
    Text = 'Unequip After Catch',
    Default = true,
})

AdvancedGroup:AddSlider('UnequipDelay', {
    Text = 'Unequip',
    Default = 0.2,
    Min = 0.1,
    Max = 2.0,
    Rounding = 2,
    Compact = true,
    Suffix = 's',
})

AdvancedGroup:AddSlider('ReequipDelay', {
    Text = 'Re-equip',
    Default = 0.4,
    Min = 0.1,
    Max = 3.0,
    Rounding = 2,
    Compact = true,
    Suffix = 's',
})

AdvancedGroup:AddToggle('RandomPause', {
    Text = 'Random Pauses',
    Default = true,
})

AdvancedGroup:AddSlider('PauseChance', {
    Text = 'Pause %',
    Default = 7,
    Min = 0,
    Max = 30,
    Rounding = 0,
    Compact = true,
    Suffix = '%',
})

AdvancedGroup:AddToggle('Debug', {
    Text = 'Debug',
    Default = false,
})

AdvancedGroup:AddDivider()
AdvancedGroup:AddLabel('🛡️ Safe Mode')

AdvancedGroup:AddToggle('SafeMode', {
    Text = 'Enable Safe Mode',
    Default = true,
    Tooltip = 'Anti-stuck protection',
    Callback = function(Value)
        getgenv().AutoFishSettings.SafeMode = Value
    end
})

AdvancedGroup:AddToggle('AutoRestart', {
    Text = 'Auto Restart',
    Default = true,
    Tooltip = 'Auto reset when stuck',
    Callback = function(Value)
        getgenv().AutoFishSettings.AutoRestart = Value
    end
})

AdvancedGroup:AddSlider('StuckTimeout', {
    Text = 'Stuck Timeout',
    Default = 30,
    Min = 10,
    Max = 120,
    Rounding = 0,
    Compact = true,
    Suffix = 's',
    Tooltip = 'Reset if stuck for X seconds',
    Callback = function(Value)
        getgenv().AutoFishSettings.StuckTimeout = Value
    end
})

AdvancedGroup:AddSlider('MaxConsecutiveFails', {
    Text = 'Max Fails',
    Default = 5,
    Min = 3,
    Max = 20,
    Rounding = 0,
    Compact = true,
    Tooltip = 'Reset after X consecutive fails',
    Callback = function(Value)
        getgenv().AutoFishSettings.MaxConsecutiveFails = Value
    end
})

-- Link sliders
for key, _ in pairs(getgenv().AutoFishSettings) do
    if Options[key] then
        Options[key].Callback = function(Value)
            getgenv().AutoFishSettings[key] = Value
        end
    end
end

-- ========== Status ==========
local StatusGroup = Tabs.Main:AddRightGroupbox('📊 Status')

local StatusLabels = {
    Status = StatusGroup:AddLabel('Status: Idle', true),
    State = StatusGroup:AddLabel('State: Waiting', true),
    Rod = StatusGroup:AddLabel('Rod: None', true),
    Spot = StatusGroup:AddLabel('Spot: 1/3 (0 catches)', true),
}

task.spawn(function()
    while task.wait(0.5) do
        pcall(function()
            if getgenv().AutoFishSettings.Enabled then
                StatusLabels.Status:SetText('Status: ✅ Running')
            else
                StatusLabels.Status:SetText('Status: ⏸️ Stopped')
            end

            StatusLabels.State:SetText('State: ' .. State.currentState)

            if isRodEquipped() then
                StatusLabels.Rod:SetText('Rod: ✅ ' .. State.currentRodName)
            else
                StatusLabels.Rod:SetText('Rod: ❌ Not Equipped')
            end

            StatusLabels.Spot:SetText('Spot: ' .. CurrentSpotIndex .. '/3 (' .. Stats.spotCastsAtCurrentSpot .. '/' .. getgenv().AutoFishSettings.SpotRotationInterval .. ' catches)')
        end)
    end
end)

-- ========== Stats Tab ==========
local StatsGroup = Tabs.Stats:AddLeftGroupbox('📊 Statistics')

local StatsLabels = {
    Runtime = StatsGroup:AddLabel('Runtime: 0s', true),
    Casts = StatsGroup:AddLabel('Casts: 0', true),
    Fish = StatsGroup:AddLabel('Fish: 0', true),
    Failed = StatsGroup:AddLabel('Failed: 0', true),
    Pauses = StatsGroup:AddLabel('Pauses: 0', true),
    Sells = StatsGroup:AddLabel('Sells: 0', true),
    Resets = StatsGroup:AddLabel('Resets: 0', true),
    SpotRotations = StatsGroup:AddLabel('Spot Rotations: 0', true),
    FishPerHour = StatsGroup:AddLabel('Fish/Hour: 0', true),
}

StatsGroup:AddButton({
    Text = 'Reset Stats',
    Func = function()
        Stats = {
            startTime = tick(),
            casts = 0,
            fish = 0,
            failed = 0,
            pauses = 0,
            sells = 0,
            lastSellTime = 0,
            consecutiveFails = 0,
            stuckResets = 0,
            lastStateChange = tick(),
            spotCastsAtCurrentSpot = 0,
            spotRotations = 0,
        }
    end
})

task.spawn(function()
    while task.wait(1) do
        pcall(function()
            local runtime = tick() - Stats.startTime
            local hours = runtime / 3600
            local fishPerHour = hours > 0 and math.floor(Stats.fish / hours) or 0

            StatsLabels.Runtime:SetText('Runtime: ' .. math.floor(runtime) .. 's')
            StatsLabels.Casts:SetText('Casts: ' .. Stats.casts)
            StatsLabels.Fish:SetText('Fish: ' .. Stats.fish)
            StatsLabels.Failed:SetText('Failed: ' .. Stats.failed)
            StatsLabels.Pauses:SetText('Pauses: ' .. Stats.pauses)
            StatsLabels.Sells:SetText('Sells: ' .. Stats.sells)
            StatsLabels.Resets:SetText('Resets: ' .. Stats.stuckResets)
            StatsLabels.SpotRotations:SetText('Spot Rotations: ' .. Stats.spotRotations)
            StatsLabels.FishPerHour:SetText('Fish/Hour: ' .. fishPerHour)
        end)
    end
end)

-- ========== UI Settings ==========
ThemeManager:SetLibrary(Library)
SaveManager:SetLibrary(Library)

SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreIndexes({'MenuKeybind'})

ThemeManager:SetFolder('AutoFishing')
SaveManager:SetFolder('AutoFishing/configs')

SaveManager:BuildConfigSection(Tabs['UI Settings'])
ThemeManager:ApplyToTab(Tabs['UI Settings'])

-- ==================== INITIALIZE ====================

print("=== INITIALIZING v8.0 ===")
print("→ Please wait...")
task.wait(1)

print("→ Setting up minigame...")
local minigameOK = setupMinigame()
if minigameOK then
    print("  ✓ Minigame ready")
else
    warn("  ⚠ Minigame setup failed (will retry when rod equipped)")
end

task.wait(0.5)
print("→ Starting loops...")
startAutoFish()
task.wait(0.3)
startAutoSell()
task.wait(0.3)
startSafeMode()
task.wait(0.3)
monitorRodChanges()
print("  ✓ All loops started")

task.wait(0.5)
setState("Script initialized")

print("")
print("=== AUTO FISHING v8.0 ULTIMATE ===")
print("✅ Multi-Platform Spot Rotation (3 spots)")
print("✅ Anti Luck Decay system")
print("✅ Auto rod change detection")
print("✅ Position: -48.78, 0.62, -1285.83")
print("✅ Spots: Original → +30 studs → +60 studs")
print("✅ Character lock + Safe Mode")
print("")
print("📋 HOW TO START:")
print("1. Enable 'Use Safe Fishing Spot'")
print("2. Enable 'Spot Rotation'")
print("3. Click 'Enable Auto Fishing' toggle")
print("4. Script rotates spots every 5 catches!")
print("")
print("⚠ If stuck on 'Ready':")
print("- Click 'Force Cast Now' button")
print("- Or disable/re-enable toggle")
print("")
Library:Notify('🎣 v8.0 Ready! Spot Rotation enabled', 5)

Library:OnUnload(function()
    print('Unloaded')
    removeAllPlatforms()
    if CharacterLocked then
        unlockCharacter()
    end
    Library.Unloaded = true
end)

pcall(function()
    SaveManager:LoadAutoloadConfig()
end)
