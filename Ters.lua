--[[
    MM2 Ultimate Script by @Assistant
    Версия: 1.0 (2026-08-03)
    Поддержка: Synapse X, Krnl, ScriptWare, и другие эксплойты.
    Использует Rayfield UI.
    Все комментарии на русском.
]]

-- ===== СЕРВИСЫ =====
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local TeleportService = game:GetService("TeleportService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local VirtualInputManager = game:GetService("VirtualInputManager")

local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

-- ===== ПЕРЕМЕННЫЕ =====
local Settings = {
    AutoFarmCoins = false,
    ESP_Enabled = false,
    ESP_Box = true,
    ESP_Name = true,
    ESP_Distance = true,
    ESP_Weapon = true,
    Aimbot_Enabled = false,
    Aimbot_Silent = true,
    Aimbot_FOV = 200,
    Aimbot_Smoothness = 0.2,
    Aimbot_TargetRole = "All", -- "All", "Innocent", "Sheriff", "Murderer"
    KillAura_Enabled = false,
    KillAura_Radius = 15,
    KillAura_Delay = 0.3,
    GodMode = false,
    Noclip = false,
    WalkSpeed = 16,
    JumpPower = 50,
    AntiAFK = false,
    AutoMurdererWin = false,
    CollectAllCoins = false, -- мгновенный сбор по кнопке
}

local ESP_Objects = {}
local CoinCache = {}
local IsMurderer = false
local IsSheriff = false
local IsInnocent = true
local CurrentRole = "Innocent"

-- Флаги для предотвращения перекрытия функций
local AimbotActive = false
local KillAuraActive = false

-- ===== АНТИ-АФК =====
local AntiAFKConnection
local function StartAntiAFK()
    if AntiAFKConnection then AntiAFKConnection:Disconnect() end
    AntiAFKConnection = RunService.Heartbeat:Connect(function()
        if Settings.AntiAFK then
            VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.W, false, game)
            task.wait(0.1)
            VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.W, false, game)
        end
    end)
end

-- ===== ЗАГРУЗКА/СОХРАНЕНИЕ КОНФИГА =====
local ConfigPath = "MM2_Ultimate_Config.json"
local function SaveConfig()
    local json = HttpService:JSONEncode(Settings)
    if writefile then
        writefile(ConfigPath, json)
    end
end
local function LoadConfig()
    if readfile and isfile and isfile(ConfigPath) then
        local json = readfile(ConfigPath)
        local success, decoded = pcall(HttpService.JSONDecode, HttpService, json)
        if success and type(decoded) == "table" then
            for k, v in pairs(decoded) do
                if Settings[k] ~= nil then
                    Settings[k] = v
                end
            end
        end
    end
end
LoadConfig()

-- ===== БИБЛИОТЕКА UI =====
local Rayfield = nil
local success, err = pcall(function()
    Rayfield = loadstring(game:HttpGet('https://raw.githubusercontent.com/shlexware/Rayfield/main/source'))()
end)
if not success or not Rayfield then
    -- Пробуем Orion
    success = pcall(function()
        Rayfield = loadstring(game:HttpGet('https://raw.githubusercontent.com/xHeptc/Orion/main/source'))()
    end)
    if not success then
        -- Если ничего не загрузилось – завершаем
        return warn("Не удалось загрузить библиотеку UI")
    end
end

local Window = Rayfield:CreateWindow({
    Name = "MM2 Ultimate | v1.0",
    LoadingTitle = "Загрузка читов...",
    LoadingSubtitle = "by Assistant",
    ConfigurationSaving = {
        Enabled = true,
        FolderName = "MM2Ultimate",
        FileName = "Settings"
    },
    Discord = {
        Enabled = false,
        Invite = "",
        RememberJoins = true
    },
    KeySystem = false,
})

-- ===== ВКЛАДКИ =====
local MainTab = Window:CreateTab("Основное", 4483362458) -- иконка
local ESPTab = Window:CreateTab("ESP", 4483362458)
local AimbotTab = Window:CreateTab("Aimbot", 4483362458)
local SettingsTab = Window:CreateTab("Настройки", 4483362458)
local InfoTab = Window:CreateTab("Информация", 4483362458)

-- ===== ПОЛУЧЕНИЕ РОЛИ =====
local function UpdateRole()
    if not LocalPlayer.Character then return end
    local backpack = LocalPlayer.Backpack
    local character = LocalPlayer.Character
    -- Проверяем оружие
    local hasKnife = (backpack and backpack:FindFirstChild("Knife")) or (character and character:FindFirstChild("Knife"))
    local hasGun = (backpack and backpack:FindFirstChild("Gun")) or (character and character:FindFirstChild("Gun"))
    -- Также можно искать по тегам, если есть
    local roleValue = character:FindFirstChild("GameData") and character.GameData:FindFirstChild("Role")
    if roleValue and roleValue.Value == "Murderer" then
        IsMurderer = true; IsSheriff = false; IsInnocent = false; CurrentRole = "Murderer"
    elseif roleValue and roleValue.Value == "Sheriff" then
        IsMurderer = false; IsSheriff = true; IsInnocent = false; CurrentRole = "Sheriff"
    else
        -- fallback по оружию
        if hasKnife then
            IsMurderer = true; IsSheriff = false; IsInnocent = false; CurrentRole = "Murderer"
        elseif hasGun then
            IsMurderer = false; IsSheriff = true; IsInnocent = false; CurrentRole = "Sheriff"
        else
            IsMurderer = false; IsSheriff = false; IsInnocent = true; CurrentRole = "Innocent"
        end
    end
end

-- Определение роли другого игрока
local function GetPlayerRole(plr)
    if not plr.Character then return "Innocent" end
    local char = plr.Character
    local bp = plr.Backpack
    -- Проверяем GameData
    if char:FindFirstChild("GameData") and char.GameData:FindFirstChild("Role") then
        return char.GameData.Role.Value
    end
    -- По оружию
    if (bp and bp:FindFirstChild("Knife")) or (char and char:FindFirstChild("Knife")) then
        return "Murderer"
    elseif (bp and bp:FindFirstChild("Gun")) or (char and char:FindFirstChild("Gun")) then
        return "Sheriff"
    else
        return "Innocent"
    end
end

-- ===== ФУНКЦИИ ESP =====
local function ClearESP()
    for _, obj in pairs(ESP_Objects) do
        if obj.Remove then obj:Remove() end
    end
    table.clear(ESP_Objects)
end

local function CreateESP(player)
    local box = Drawing.new("Square")
    box.Visible = false
    box.Thickness = 1
    box.Filled = false
    box.Color = Color3.new(1,1,1)
    box.Transparency = 1

    local nameText = Drawing.new("Text")
    nameText.Visible = false
    nameText.Size = 13
    nameText.Center = true
    nameText.Outline = true
    nameText.Color = Color3.new(1,1,1)

    local distText = Drawing.new("Text")
    distText.Visible = false
    distText.Size = 12
    distText.Center = true
    distText.Outline = true
    distText.Color = Color3.new(1,1,1)

    local weaponText = Drawing.new("Text")
    weaponText.Visible = false
    weaponText.Size = 12
    weaponText.Center = true
    weaponText.Outline = true
    weaponText.Color = Color3.new(1,1,1)

    local espData = {
        Player = player,
        Box = box,
        Name = nameText,
        Distance = distText,
        Weapon = weaponText,
    }
    ESP_Objects[player] = espData
end

local function UpdateESP()
    for player, esp in pairs(ESP_Objects) do
        if not player.Character or not player.Character:FindFirstChild("HumanoidRootPart") then
            esp.Box.Visible = false
            esp.Name.Visible = false
            esp.Distance.Visible = false
            esp.Weapon.Visible = false
            continue
        end
        local hrp = player.Character.HumanoidRootPart
        local rootPos, visible = Camera:WorldToScreenPoint(hrp.Position)
        if not visible or rootPos.Z < 0 then
            esp.Box.Visible = false
            esp.Name.Visible = false
            esp.Distance.Visible = false
            esp.Weapon.Visible = false
            continue
        end

        local role = GetPlayerRole(player)
        local roleColor = {
            Murderer = Color3.fromRGB(255,0,0),
            Sheriff = Color3.fromRGB(0,0,255),
            Innocent = Color3.fromRGB(0,255,0),
        }
        local color = roleColor[role] or Color3.new(1,1,1)

        -- Размеры коробки (приблизительно)
        local headPos = player.Character.Head.Position
        local legPos = player.Character.HumanoidRootPart.Position - Vector3.new(0,2,0)
        local headScreen = Camera:WorldToScreenPoint(headPos)
        local legScreen = Camera:WorldToScreenPoint(legPos)
        if headScreen.Z < 0 or legScreen.Z < 0 then
            esp.Box.Visible = false
        else
            local height = math.abs(headScreen.Y - legScreen.Y)
            local width = height * 0.65
            esp.Box.Size = Vector2.new(width, height)
            esp.Box.Position = Vector2.new(headScreen.X - width/2, headScreen.Y)
            esp.Box.Color = color
            esp.Box.Visible = Settings.ESP_Box
        end

        local dist = math.floor((LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") and (LocalPlayer.Character.HumanoidRootPart.Position - hrp.Position).Magnitude) or 0)
        local weaponName = "None"
        if player.Character:FindFirstChild("Knife") then
            weaponName = "Knife"
        elseif player.Character:FindFirstChild("Gun") then
            weaponName = "Gun"
        elseif player.Backpack and player.Backpack:FindFirstChild("Knife") then
            weaponName = "Knife"
        elseif player.Backpack and player.Backpack:FindFirstChild("Gun") then
            weaponName = "Gun"
        end

        esp.Name.Text = player.Name
        esp.Name.Position = Vector2.new(rootPos.X, rootPos.Y - 20)
        esp.Name.Color = color
        esp.Name.Visible = Settings.ESP_Name

        esp.Distance.Text = "[" .. dist .. "m]"
        esp.Distance.Position = Vector2.new(rootPos.X, rootPos.Y + 10)
        esp.Distance.Color = color
        esp.Distance.Visible = Settings.ESP_Distance

        esp.Weapon.Text = weaponName
        esp.Weapon.Position = Vector2.new(rootPos.X, rootPos.Y + 25)
        esp.Weapon.Color = color
        esp.Weapon.Visible = Settings.ESP_Weapon
    end
end

local function ESPLoop()
    while true do
        if Settings.ESP_Enabled then
            UpdateESP()
        end
        task.wait()
    end
end

-- ===== ОБРАБОТКА МОНЕТ =====
local function FindAllCoins()
    local coins = {}
    -- Ищем монеты по имени или классу
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj.Name == "Coin" and obj:IsA("BasePart") then
            table.insert(coins, obj)
        end
    end
    return coins
end

local function GetClosestCoin()
    local coins = FindAllCoins()
    if #coins == 0 then return nil end
    local char = LocalPlayer.Character
    if not char or not char:FindFirstChild("HumanoidRootPart") then return nil end
    local rootPos = char.HumanoidRootPart.Position
    local closest = nil
    local minDist = math.huge
    for _, coin in ipairs(coins) do
        local dist = (coin.Position - rootPos).Magnitude
        if dist < minDist then
            minDist = dist
            closest = coin
        end
    end
    return closest
end

local function CollectCoin(coin)
    local prompt = coin:FindFirstChildWhichIsA("ProximityPrompt")
    if prompt then
        fireproximityprompt(prompt)
    end
end

-- ===== АВТОФАРМ МОНЕТ =====
local function AutoFarmLoop()
    while task.wait(0.5) do
        if Settings.AutoFarmCoins then
            UpdateRole()
            local coin = GetClosestCoin()
            if coin and LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") then
                LocalPlayer.Character.HumanoidRootPart.CFrame = coin.CFrame * CFrame.new(0,3,0)
                task.wait(0.2)
                CollectCoin(coin)
            end
        end
    end
end

-- ===== МГНОВЕННЫЙ СБОР ВСЕХ МОНЕТ =====
local function CollectAllCoinsNow()
    local coins = FindAllCoins()
    for _, coin in ipairs(coins) do
        CollectCoin(coin)
        task.wait(0.05) -- чтобы не спамить
    end
end

-- ===== КИЛЛ АУРА =====
local function KillAuraLoop()
    while task.wait(Settings.KillAura_Delay) do
        if Settings.KillAura_Enabled and IsMurderer then
            local char = LocalPlayer.Character
            if not char then continue end
            local knife = char:FindFirstChild("Knife") or (LocalPlayer.Backpack and LocalPlayer.Backpack:FindFirstChild("Knife"))
            if not knife then continue end
            local root = char:FindFirstChild("HumanoidRootPart")
            if not root then continue end
            local myPos = root.Position
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr == LocalPlayer then continue end
                local targetChar = plr.Character
                if not targetChar then continue end
                local targetRoot = targetChar:FindFirstChild("HumanoidRootPart")
                if not targetRoot then continue end
                local dist = (targetRoot.Position - myPos).Magnitude
                if dist <= Settings.KillAura_Radius then
                    -- Активируем нож
                    if knife:IsA("Tool") then
                        knife:Activate()
                    end
                    task.wait(0.1)
                    break
                end
            end
        end
    end
end

-- ===== ГОД МОД (защита от урона) =====
local OldTakeDamage
local function SetupGodMode()
    -- Хукаем Humanoid.TakeDamage для блокировки урона
    local humanoid = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
    if not humanoid then return end
    if not OldTakeDamage then
        OldTakeDamage = hookfunction(humanoid.TakeDamage, function(self, damageInfo)
            if Settings.GodMode then
                return 0 -- не наносим урон
            end
            return OldTakeDamage(self, damageInfo)
        end)
    end
end
-- Мониторим изменение персонажа
LocalPlayer.CharacterAdded:Connect(function(char)
    task.wait(1) -- ждём загрузки Humanoid
    SetupGodMode()
end)

-- ===== НОКЛИП =====
local NoclipConnection
local function StartNoclip()
    if NoclipConnection then NoclipConnection:Disconnect() end
    NoclipConnection = RunService.Stepped:Connect(function()
        if Settings.Noclip and LocalPlayer.Character then
            for _, part in ipairs(LocalPlayer.Character:GetDescendants()) do
                if part:IsA("BasePart") and part.CanCollide then
                    part.CanCollide = false
                end
            end
        end
    end)
end

-- ===== ВОЛКСПИД / ДЖАМППАУЭР =====
local function UpdateMovement()
    if LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid") then
        LocalPlayer.Character.Humanoid.WalkSpeed = Settings.WalkSpeed
        LocalPlayer.Character.Humanoid.JumpPower = Settings.JumpPower
    end
end

-- ===== AIMBOT =====
local FOVCircle = Drawing.new("Circle")
FOVCircle.Visible = false
FOVCircle.Radius = Settings.Aimbot_FOV
FOVCircle.Color = Color3.fromRGB(255,255,255)
FOVCircle.Thickness = 1
FOVCircle.Filled = false
FOVCircle.Position = Vector2.new(Camera.ViewportSize.X/2, Camera.ViewportSize.Y/2)

local function GetClosestPlayerToCursor(roleFilter)
    local closest = nil
    local closestDist = Settings.Aimbot_FOV
    local mousePos = UserInputService:GetMouseLocation()
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr == LocalPlayer then continue end
        local role = GetPlayerRole(plr)
        if roleFilter ~= "All" and role ~= roleFilter then continue end
        if not plr.Character or not plr.Character:FindFirstChild("HumanoidRootPart") then continue end
        local head = plr.Character:FindFirstChild("Head")
        if not head then continue end
        local screenPos, visible = Camera:WorldToScreenPoint(head.Position)
        if visible and screenPos.Z > 0 then
            local dist = (Vector2.new(screenPos.X, screenPos.Y) - mousePos).Magnitude
            if dist < closestDist then
                closestDist = dist
                closest = plr
            end
        end
    end
    return closest
end

local function SilentAim(targetPlayer)
    if not targetPlayer or not targetPlayer.Character then return end
    local head = targetPlayer.Character:FindFirstChild("Head")
    if not head then return end
    local oldIndex = hookfunction(Camera, "__index", function(t, k)
        if k == "CFrame" and Settings.Aimbot_Silent then
            return CFrame.new(Camera.CFrame.Position, head.Position)
        end
        return oldIndex(t, k)
    end)
    task.wait() -- отпускаем хук
    hookfunction(Camera, "__index", oldIndex) -- восстанавливаем
end

-- Привязка к активации оружия
local function WeaponActivatedHook()
    local function HookTool(tool)
        local oldActivate = tool.Activate
        tool.Activate = function(...)
            if Settings.Aimbot_Enabled and (IsMurderer or IsSheriff) then
                local target = GetClosestPlayerToCursor(Settings.Aimbot_TargetRole)
                if target then
                    SilentAim(target)
                end
            end
            return oldActivate(...)
        end
    end

    -- Хукаем все инструменты игрока
    LocalPlayer.CharacterAdded:Connect(function(char)
        for _, tool in ipairs(char:GetChildren()) do
            if tool:IsA("Tool") then HookTool(tool) end
        end
        char.ChildAdded:Connect(function(child)
            if child:IsA("Tool") then HookTool(child) end
        end)
    end)
    if LocalPlayer.Character then
        for _, tool in ipairs(LocalPlayer.Character:GetChildren()) do
            if tool:IsA("Tool") then HookTool(tool) end
        end
    end
    LocalPlayer.Backpack.ChildAdded:Connect(function(tool)
        if tool:IsA("Tool") then HookTool(tool) end
    end)
end

local function UpdateFOV()
    FOVCircle.Radius = Settings.Aimbot_FOV
    FOVCircle.Position = Vector2.new(Camera.ViewportSize.X/2, Camera.ViewportSize.Y/2)
    FOVCircle.Visible = Settings.Aimbot_Enabled
end

-- ===== АВТО ПОБЕДА ДЛЯ МУРДЕРА =====
local function AutoMurdererWinLoop()
    while task.wait(0.1) do
        if Settings.AutoMurdererWin and IsMurderer then
            -- комбинация Kill Aura и телепорта к ближайшему не Murderer
            local char = LocalPlayer.Character
            if not char then continue end
            local knife = char:FindFirstChild("Knife") or (LocalPlayer.Backpack and LocalPlayer.Backpack:FindFirstChild("Knife"))
            if not knife then continue end
            local root = char:FindFirstChild("HumanoidRootPart")
            if not root then continue end

            -- Ищем ближайшего игрока (не Murderer)
            local target = nil
            local minDist = math.huge
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr == LocalPlayer then continue end
                local role = GetPlayerRole(plr)
                if role ~= "Murderer" then
                    local targetRoot = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
                    if targetRoot then
                        local dist = (targetRoot.Position - root.Position).Magnitude
                        if dist < minDist then
                            minDist = dist
                            target = plr
                        end
                    end
                end
            end
            if target and target.Character then
                -- телепорт к цели
                root.CFrame = target.Character.HumanoidRootPart.CFrame * CFrame.new(0,0,2)
                task.wait(0.1)
                knife:Activate() -- атака
            end
        end
    end
end

-- ===== UI: ОСНОВНАЯ ВКЛАДКА =====
MainTab:CreateToggle({
    Name = "Автофарм монет",
    CurrentValue = false,
    Flag = "AutoFarmCoins",
    Callback = function(Value)
        Settings.AutoFarmCoins = Value
        SaveConfig()
    end,
})

MainTab:CreateButton({
    Name = "Собрать все монеты (мгновенно)",
    Callback = function()
        CollectAllCoinsNow()
    end,
})

MainTab:CreateToggle({
    Name = "Kill Aura (для Murderer)",
    CurrentValue = false,
    Flag = "KillAura",
    Callback = function(Value)
        Settings.KillAura_Enabled = Value
        SaveConfig()
    end,
})

MainTab:CreateSlider({
    Name = "Радиус Kill Aura",
    Range = {5, 50},
    Increment = 1,
    CurrentValue = Settings.KillAura_Radius,
    Flag = "KillAuraRadius",
    Callback = function(Value)
        Settings.KillAura_Radius = Value
        SaveConfig()
    end,
})

MainTab:CreateSlider({
    Name = "Задержка Kill Aura (сек)",
    Range = {0.1, 2},
    Increment = 0.1,
    CurrentValue = Settings.KillAura_Delay,
    Flag = "KillAuraDelay",
    Callback = function(Value)
        Settings.KillAura_Delay = Value
        SaveConfig()
    end,
})

MainTab:CreateToggle({
    Name = "Авто-победа Murderer",
    CurrentValue = false,
    Flag = "AutoMurdererWin",
    Callback = function(Value)
        Settings.AutoMurdererWin = Value
        SaveConfig()
    end,
})

MainTab:CreateToggle({
    Name = "God Mode (бессмертие)",
    CurrentValue = false,
    Flag = "GodMode",
    Callback = function(Value)
        Settings.GodMode = Value
        SetupGodMode()
        SaveConfig()
    end,
})

MainTab:CreateToggle({
    Name = "Noclip (ходьба сквозь стены)",
    CurrentValue = false,
    Flag = "Noclip",
    Callback = function(Value)
        Settings.Noclip = Value
        StartNoclip()
        SaveConfig()
    end,
})

MainTab:CreateSlider({
    Name = "Скорость ходьбы",
    Range = {16, 100},
    Increment = 1,
    CurrentValue = Settings.WalkSpeed,
    Flag = "WalkSpeed",
    Callback = function(Value)
        Settings.WalkSpeed = Value
        UpdateMovement()
        SaveConfig()
    end,
})

MainTab:CreateSlider({
    Name = "Сила прыжка",
    Range = {50, 200},
    Increment = 1,
    CurrentValue = Settings.JumpPower,
    Flag = "JumpPower",
    Callback = function(Value)
        Settings.JumpPower = Value
        UpdateMovement()
        SaveConfig()
    end,
})

MainTab:CreateToggle({
    Name = "Анти-АФК",
    CurrentValue = false,
    Flag = "AntiAFK",
    Callback = function(Value)
        Settings.AntiAFK = Value
        SaveConfig()
    end,
})

-- ===== UI: ESP =====
ESPTab:CreateToggle({
    Name = "Включить ESP",
    CurrentValue = false,
    Flag = "ESP_Enabled",
    Callback = function(Value)
        Settings.ESP_Enabled = Value
        SaveConfig()
    end,
})

ESPTab:CreateToggle({
    Name = "Коробки (Box)",
    CurrentValue = true,
    Flag = "ESP_Box",
    Callback = function(Value)
        Settings.ESP_Box = Value
        SaveConfig()
    end,
})

ESPTab:CreateToggle({
    Name = "Имена",
    CurrentValue = true,
    Flag = "ESP_Name",
    Callback = function(Value)
        Settings.ESP_Name = Value
        SaveConfig()
    end,
})

ESPTab:CreateToggle({
    Name = "Дистанция",
    CurrentValue = true,
    Flag = "ESP_Distance",
    Callback = function(Value)
        Settings.ESP_Distance = Value
        SaveConfig()
    end,
})

ESPTab:CreateToggle({
    Name = "Оружие",
    CurrentValue = true,
    Flag = "ESP_Weapon",
    Callback = function(Value)
        Settings.ESP_Weapon = Value
        SaveConfig()
    end,
})

-- ===== UI: AIMBOT =====
AimbotTab:CreateToggle({
    Name = "Включить Aimbot",
    CurrentValue = false,
    Flag = "Aimbot_Enabled",
    Callback = function(Value)
        Settings.Aimbot_Enabled = Value
        UpdateFOV()
        SaveConfig()
    end,
})

AimbotTab:CreateToggle({
    Name = "Silent Aim (без доворота камеры)",
    CurrentValue = true,
    Flag = "Aimbot_Silent",
    Callback = function(Value)
        Settings.Aimbot_Silent = Value
        SaveConfig()
    end,
})

AimbotTab:CreateSlider({
    Name = "FOV (радиус захвата)",
    Range = {50, 500},
    Increment = 10,
    CurrentValue = Settings.Aimbot_FOV,
    Flag = "Aimbot_FOV",
    Callback = function(Value)
        Settings.Aimbot_FOV = Value
        UpdateFOV()
        SaveConfig()
    end,
})

AimbotTab:CreateSlider({
    Name = "Плавность (Smoothness)",
    Range = {0.05, 1},
    Increment = 0.05,
    CurrentValue = Settings.Aimbot_Smoothness,
    Flag = "Aimbot_Smoothness",
    Callback = function(Value)
        Settings.Aimbot_Smoothness = Value
        SaveConfig()
    end,
})

AimbotTab:CreateDropdown({
    Name = "Цель (роль)",
    Options = {"All", "Innocent", "Sheriff", "Murderer"},
    CurrentOption = Settings.Aimbot_TargetRole,
    Flag = "Aimbot_TargetRole",
    Callback = function(Option)
        Settings.Aimbot_TargetRole = Option
        SaveConfig()
    end,
})

-- ===== UI: ИНФОРМАЦИЯ =====
local FPS_Label = InfoTab:CreateLabel("FPS: --")
local Role_Label = InfoTab:CreateLabel("Роль: загрузка...")
local Coins_Label = InfoTab:CreateLabel("Монет на карте: --")

-- Обновление информации в реальном времени
task.spawn(function()
    while task.wait(1) do
        UpdateRole()
        local fps = math.floor(1 / RunService.RenderStepped:Wait())
        FPS_Label:Set("FPS: " .. tostring(fps))
        Role_Label:Set("Роль: " .. CurrentRole)
        local coins = #FindAllCoins()
        Coins_Label:Set("Монет на карте: " .. coins)
    end
end)

-- ===== ИНИЦИАЛИЗАЦИЯ ФУНКЦИЙ =====
-- Запуск потоков
task.spawn(AutoFarmLoop)
task.spawn(ESPLoop)
task.spawn(KillAuraLoop)
task.spawn(AutoMurdererWinLoop)
task.spawn(function()
    while task.wait() do
        if Settings.AntiAFK then StartAntiAFK() else if AntiAFKConnection then AntiAFKConnection:Disconnect() end end
        UpdateMovement()
    end
end)

-- Подключение ESP для всех игроков
for _, player in ipairs(Players:GetPlayers()) do
    if player ~= LocalPlayer then
        CreateESP(player)
    end
end
Players.PlayerAdded:Connect(function(player)
    if player ~= LocalPlayer then
        CreateESP(player)
    end
end)
Players.PlayerRemoving:Connect(function(player)
    if ESP_Objects[player] then
        local esp = ESP_Objects[player]
        esp.Box:Remove()
        esp.Name:Remove()
        esp.Distance:Remove()
        esp.Weapon:Remove()
        ESP_Objects[player] = nil
    end
end)

-- Запуск Noclip
StartNoclip()

-- Хук для Aimbot
WeaponActivatedHook()

-- Инициализация God Mode при входе
if LocalPlayer.Character then
    SetupGodMode()
end

-- ===== ЗАГРУЗКА НАСТРОЕК В UI =====
-- Rayfield сам восстанавливает флаги, если они сохранены в ConfigurationSaving, но мы используем наши сохранённые значения.
-- Принудительно применяем значения из Settings к элементам UI (если возможно)
-- Обходим все элементы и устанавливаем
for _, tab in ipairs(Window.Tabs) do
    for _, element in ipairs(tab.Elements) do
        if element.Flag and Settings[element.Flag] ~= nil then
            if element.Set then
                element:Set(Settings[element.Flag])
            end
        end
    end
end

-- ===== ПРИВЕТСТВЕННОЕ УВЕДОМЛЕНИЕ =====
Rayfield:Notify({
    Title = "MM2 Ultimate",
    Content = "Скрипт успешно загружен!",
    Duration = 5,
    Image = 4483362458,
})

print("MM2 Ultimate Script загружен. Удачи!")
