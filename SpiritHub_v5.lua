-- ╔══════════════════════════════════════════════════════════════════╗
-- ║              SPIRIT HUB v5.0 — Blox Fruits                      ║
-- ║  Auto Boss Hop + Attack | Fluent UI | Avatar 16060333448         ║
-- ╚══════════════════════════════════════════════════════════════════╝

-- ──────────────────── SERVICES ────────────────────────────────────
local Players          = game:GetService("Players")
local TeleportService  = game:GetService("TeleportService")
local HttpService      = game:GetService("HttpService")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local RS               = game:GetService("ReplicatedStorage")
local WS               = workspace
local CoreGui          = game:GetService("CoreGui")
local TweenService     = game:GetService("TweenService")
local Lighting         = game:GetService("Lighting")
local LP               = Players.LocalPlayer

-- ──────────────────── FLUENT ──────────────────────────────────────
local Fluent = loadstring(game:HttpGet(
    "https://github.com/dawid-scripts/Fluent/releases/latest/download/main.lua"))()
local SaveManager = loadstring(game:HttpGet(
    "https://raw.githubusercontent.com/dawid-scripts/Fluent/master/Addons/SaveManager.lua"))()
local InterfaceManager = loadstring(game:HttpGet(
    "https://raw.githubusercontent.com/dawid-scripts/Fluent/master/Addons/InterfaceManager.lua"))()

-- ──────────────────── STATE ───────────────────────────────────────
local State = {
    -- Hop
    HopEnabled    = {},    -- [bossKey] = true/false  (PERSISTENT, tidak mati saat hop)
    HopThreads    = {},    -- [bossKey] = thread
    CurrentBoss   = nil,
    IsFighting    = false,
    IsHopping     = false,

    -- Config hop
    ScanPages     = 10,    -- × 100 server per page
    JoinWait      = 5,     -- detik tunggu workspace load setelah join
    CheckTries    = 4,     -- berapa kali cek boss setelah join
    CheckWait     = 1.5,   -- detik antar cek
    HopDelay      = 0.5,   -- detik setelah boss mati sebelum hop

    -- Attack
    AutoAttack    = false,
    AttackRange   = 60,
    AttackBossOnly = true,
    AutoTP        = true,
    TPOffset      = 4,
    TPHeight      = 3,

    -- Visual
    ESP           = false,
    ESPBoss       = true,
    ESPPlayers    = false,
    ShowHP        = true,
    FullBright    = false,
    NoFog         = false,

    -- Player
    WalkSpeed     = 16,
    JumpPower     = 50,
    AntiKB        = false,
    InfJump       = false,
    NoClip        = false,

    -- Stats
    Kills         = 0,
    Hops          = 0,
    Hits          = 0,
    Misses        = 0,
    StartTime     = tick(),
    Logs          = {},

    -- UI
    AvatarId      = "rbxassetid://16060333448",
    UIOpen        = true,
}

local PLACE_ID = game.PlaceId

-- ──────────────────── BOSS LIST ───────────────────────────────────
local BOSS_LIST = {
    { key="Indra",      flag="HopIndra",     name="Rip Indra",   icon="💀", lv=5000,
      tags={"Rip_Indra","RipIndra","Indra","rip_indra"} },
    { key="Dough",      flag="HopDough",     name="Dough King",  icon="🍩", lv=4700,
      tags={"Dough_King","DoughKing","Dough King","dough_king"} },
    { key="Kuzan",      flag="HopKuzan",     name="Kuzan",       icon="🧊", lv=3500,
      tags={"Kuzan","kuzan","Ice_Admiral"} },
    { key="BigMom",     flag="HopBigMom",    name="Big Mom",     icon="👸", lv=4600,
      tags={"Big_Mom","BigMom","Big Mom","Charlotte_Linlin"} },
    { key="Queen",      flag="HopQueen",     name="Queen",       icon="👑", lv=4000,
      tags={"Queen","queen","Queen_Beast"} },
    { key="Whoswho",    flag="HopWhoswho",   name="Who's Who",   icon="🐯", lv=3800,
      tags={"Whoswho","Who_s_Who","WhoWho","Whos_Who"} },
    { key="Yamato",     flag="HopYamato",    name="Yamato",      icon="🐉", lv=4300,
      tags={"Yamato","yamato","Yamato_Boss"} },
    { key="Flamingo",   flag="HopFlamingo",  name="Doflamingo",  icon="🦅", lv=2000,
      tags={"Doflamingo","Flamingo","flamingo"} },
    { key="Buddha",     flag="HopBuddha",    name="Buddha Fist", icon="🙏", lv=1500,
      tags={"BuddhaFist","Buddha_Fist","FistMaster"} },
    { key="Alvida",     flag="HopAlvida",    name="Alvida",      icon="🪨", lv=1000,
      tags={"Alvida","alvida"} },
}

-- init flags
for _, b in ipairs(BOSS_LIST) do
    State[b.flag] = false
end

local BOSS_MAP = {}
for _, b in ipairs(BOSS_LIST) do BOSS_MAP[b.key] = b end

-- ──────────────────── HELPERS ─────────────────────────────────────
local function Log(msg)
    local s = ("[%ds] %s"):format(math.floor(tick()-State.StartTime), msg)
    table.insert(State.Logs, 1, s)
    if #State.Logs > 50 then table.remove(State.Logs) end
    pcall(print, "[SH] "..s)
end

local function Notif(title, body, dur, t)
    pcall(function()
        Fluent:Notify({Title=title, Content=body, Duration=dur or 3, Type=t or "info"})
    end)
    Log(title..": "..body)
end

-- ──────────────────── CHARACTER ───────────────────────────────────
local function GetChar()  return LP.Character end
local function GetHRP()   local c=GetChar() return c and c:FindFirstChild("HumanoidRootPart") end
local function GetHum()   local c=GetChar() return c and c:FindFirstChildOfClass("Humanoid") end
local function IsAlive()  local h=GetHum()  return h and h.Health > 0 end
local function GetTool()  local c=GetChar() return c and c:FindFirstChildOfClass("Tool") end

-- ──────────────────── BOSS SCAN ───────────────────────────────────
local function FindBoss(bossKey)
    local b = BOSS_MAP[bossKey]
    if not b then return nil end

    -- Match name
    local function tryMatch(obj)
        if not obj or not obj.Name then return nil end
        local low = obj.Name:lower()
        for _, tag in ipairs(b.tags) do
            if low:find(tag:lower(), 1, true) then
                local hum = obj:FindFirstChild("Humanoid")
                    or obj:FindFirstChildOfClass("Humanoid")
                if hum and hum.Health > 0 then
                    return obj
                end
            end
        end
        return nil
    end

    -- Scan containers
    for _, cname in ipairs({"Enemies","Characters","NPCs","Bosses"}) do
        local folder = WS:FindFirstChild(cname)
        if folder then
            for _, child in ipairs(folder:GetChildren()) do
                local found = tryMatch(child)
                if found then return found end
                -- one level deeper
                for _, sub in ipairs(child:GetChildren()) do
                    found = tryMatch(sub)
                    if found then return found end
                end
            end
        end
    end

    -- Scan workspace root
    for _, child in ipairs(WS:GetChildren()) do
        local found = tryMatch(child)
        if found then return found end
    end

    return nil
end

-- ──────────────────── SERVER SCAN ─────────────────────────────────
local SrvCache   = { list={}, ts=0 }
local Visited    = {}

local function FetchPage(cursor)
    local url = ("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100"):format(PLACE_ID)
    if cursor and cursor ~= "" then url = url.."&cursor="..cursor end
    local ok, res = pcall(function()
        return HttpService:JSONDecode(game:HttpGet(url))
    end)
    if ok and res and res.data then
        return res.data, res.nextPageCursor
    end
    return {}, nil
end

local function GetServers(force)
    if not force and tick()-SrvCache.ts < 20 and #SrvCache.list > 0 then
        return SrvCache.list
    end
    local all, cur, jobId = {}, nil, game.JobId
    Log("Scanning servers...")
    for _ = 1, State.ScanPages do
        local data, nxt = FetchPage(cur)
        for _, s in ipairs(data) do
            if s.id and s.id ~= jobId then
                -- KHÔNG filter players – join bất kỳ
                table.insert(all, {
                    id      = s.id,
                    playing = tonumber(s.playing) or 0,
                    ping    = tonumber(s.ping)    or 999,
                })
            end
        end
        cur = nxt
        if not cur or cur == "" then break end
        task.wait(0.07)
    end
    -- Sort ít người nhất lên trước
    table.sort(all, function(a,b) return a.playing < b.playing end)
    SrvCache.list = all
    SrvCache.ts   = tick()
    Log("Found "..#all.." servers")
    return all
end

local function NextServer()
    local list = GetServers(false)
    for _, s in ipairs(list) do
        if not Visited[s.id] then return s end
    end
    -- Tất cả đã thử → reset và refresh
    Log("Reset visited set, force refresh")
    Visited = {}; SrvCache.ts = 0
    list = GetServers(true)
    return list[1]
end

local function DoHop(srv)
    State.Hops    = State.Hops + 1
    Visited[srv.id] = true
    State.IsHopping = true
    Log(("Hop #%d → %s (%d players)"):format(State.Hops, srv.id, srv.playing))
    Notif("Spirit Hub", ("🚀 Hop #%d – %d players"):format(State.Hops, srv.playing), 2)
    pcall(function()
        TeleportService:TeleportToPlaceInstance(PLACE_ID, srv.id, LP)
    end)
end

-- ──────────────────── HOP THREAD (PERSISTENT) ─────────────────────
--[[
  FLOW:
  1. Check boss trong server hiện tại
  2. Nếu có boss → AutoTP + đánh cho đến khi chết → hop tiếp
  3. Nếu không có → hop ngay server tiếp theo
  4. Sau khi join → đợi JoinWait giây → check lại (CheckTries lần)
  5. Loop KHÔNG BAO GIỜ tắt cho đến khi toggle OFF
--]]
local function StartHop(bossKey)
    local b = BOSS_MAP[bossKey]
    if not b then return end

    -- Hủy thread cũ
    if State.HopThreads[bossKey] then
        pcall(task.cancel, State.HopThreads[bossKey])
        State.HopThreads[bossKey] = nil
    end

    State.HopEnabled[bossKey] = true
    State[b.flag]              = true

    State.HopThreads[bossKey] = task.spawn(function()
        Log("Thread START: "..bossKey)

        while State.HopEnabled[bossKey] do
            task.wait(0.3)

            -- Phải có character sống
            if not IsAlive() then task.wait(2) continue end

            -- ── 1. Tìm boss trong server hiện tại ───────────────────────
            local boss = FindBoss(bossKey)

            if boss then
                -- ✅ Có boss
                State.CurrentBoss = boss
                State.IsFighting  = true
                State.Hits        = State.Hits + 1
                State.IsHopping   = false

                local hum = boss:FindFirstChild("Humanoid")
                    or boss:FindFirstChildOfClass("Humanoid")

                if not hum then
                    State.IsFighting  = false
                    State.CurrentBoss = nil
                    task.wait(1)
                    continue
                end

                local pct = math.floor(hum.Health/math.max(hum.MaxHealth,1)*100)
                Notif("Spirit Hub",
                    ("%s %s HP:%d%%"):format(b.icon, b.name, pct),
                    5, "success")

                -- Auto TP đến boss
                if State.AutoTP then
                    local bHRP = boss:FindFirstChild("HumanoidRootPart")
                    local mHRP = GetHRP()
                    if bHRP and mHRP then
                        mHRP.CFrame = bHRP.CFrame + Vector3.new(
                            math.random(-State.TPOffset, State.TPOffset),
                            State.TPHeight,
                            math.random(-State.TPOffset, State.TPOffset)
                        )
                    end
                end

                -- ── 2. Đợi boss chết ────────────────────────────────────
                while State.HopEnabled[bossKey]
                    and hum and hum.Parent
                    and hum.Health > 0
                do
                    -- Keep TP while fighting
                    if State.AutoTP then
                        local bHRP = boss:FindFirstChild("HumanoidRootPart")
                        local mHRP = GetHRP()
                        if bHRP and mHRP then
                            local d = (bHRP.Position - mHRP.Position).Magnitude
                            if d > State.AttackRange - 5 then
                                mHRP.CFrame = bHRP.CFrame + Vector3.new(
                                    math.random(-State.TPOffset, State.TPOffset),
                                    State.TPHeight,
                                    math.random(-State.TPOffset, State.TPOffset)
                                )
                            end
                        end
                    end
                    task.wait(0.25)
                end

                -- Boss mati
                State.Kills       = State.Kills + 1
                State.IsFighting  = false
                State.CurrentBoss = nil
                SrvCache.ts       = 0  -- invalidate cache
                Notif("Spirit Hub",
                    ("💀 Kill #%d – %s"):format(State.Kills, b.name),
                    4, "success")

                if not State.HopEnabled[bossKey] then break end
                task.wait(State.HopDelay)

            else
                -- ❌ Không có boss
                State.Misses    = State.Misses + 1
                State.IsFighting  = false
                State.CurrentBoss = nil

                if State.Misses % 3 == 1 then
                    Notif("Spirit Hub",
                        ("⚡ %s không có – tìm server..."):format(b.name), 2)
                end
            end

            -- ── 3. Hop sang server tiếp ─────────────────────────────────
            if not State.HopEnabled[bossKey] then break end

            local srv = NextServer()
            if not srv then
                Log("No server available, wait 5s")
                task.wait(5)
                continue
            end

            DoHop(srv)

            -- ── 4. Đợi workspace load sau join ──────────────────────────
            task.wait(State.JoinWait)
            State.IsHopping = false

            -- Check boss nhiều lần
            local found = false
            for _ = 1, State.CheckTries do
                if not State.HopEnabled[bossKey] then break end
                local b2 = FindBoss(bossKey)
                if b2 then found = true break end
                task.wait(State.CheckWait)
            end

            if found then
                Log("Boss confirmed after join!")
            else
                Log("No boss after join, continue loop")
            end
            -- Loop sẽ tự handle ở vòng tiếp theo
        end

        State.HopEnabled[bossKey] = false
        State[b.flag]              = false
        State.IsFighting           = false
        State.CurrentBoss          = nil
        Log("Thread STOP: "..bossKey)
    end)
end

local function StopHop(bossKey)
    local b = BOSS_MAP[bossKey]
    if b then State[b.flag] = false end
    State.HopEnabled[bossKey] = false
    if State.HopThreads[bossKey] then
        pcall(task.cancel, State.HopThreads[bossKey])
        State.HopThreads[bossKey] = nil
    end
end

local function StopAllHops()
    for _, b in ipairs(BOSS_LIST) do StopHop(b.key) end
    State.IsFighting  = false
    State.CurrentBoss = nil
    State.IsHopping   = false
end

-- ──────────────────── ATTACK ENGINE ──────────────────────────────
-- Dùng FireServer trực tiếp tới các remote Blox Fruits
-- Không dùng cloneref (không reliable trên mọi executor)

local AttRE  = nil   -- RegisterHit remote
local AttRE2 = nil   -- RegisterAttack remote
local AttSeed = nil  -- seed invoker

local function ScanRemotes()
    pcall(function()
        -- Tìm qua các module phổ biến của Blox Fruits
        local paths = {
            RS:FindFirstChild("Util"),
            RS:FindFirstChild("Common"),
            RS:FindFirstChild("Remotes"),
            RS:FindFirstChild("Assets"),
            RS:FindFirstChild("FX"),
        }
        for _, m in ipairs(paths) do
            if m then
                for _, obj in ipairs(m:GetChildren()) do
                    if obj:IsA("RemoteEvent") and obj:GetAttribute("Id") then
                        AttRE = obj
                        Log("Found AttRE: "..obj.Name)
                    end
                end
                m.ChildAdded:Connect(function(obj)
                    if obj:IsA("RemoteEvent") and obj:GetAttribute("Id") then
                        AttRE = obj
                    end
                end)
            end
        end

        -- Net module direct paths
        local Net = RS:FindFirstChild("Modules")
            and RS.Modules:FindFirstChild("Net")
        if Net then
            AttRE2  = Net:FindFirstChild("RE/RegisterAttack")
            AttSeed = Net:FindFirstChild("seed")
            Log("Net module found")
        end
    end)
end

ScanRemotes()
LP.CharacterAdded:Connect(function()
    task.wait(2)
    ScanRemotes()
end)

-- Attack loop
RunService.Heartbeat:Connect(function()
    if not State.AutoAttack then return end
    if not IsAlive() then return end

    pcall(function()
        local myChar = GetChar()
        local myHRP  = GetHRP()
        if not myHRP then return end

        -- Kumpul targets
        local targets = {}
        for _, cname in ipairs({"Enemies","Characters","NPCs","Bosses"}) do
            local folder = WS:FindFirstChild(cname)
            if folder then
                for _, obj in ipairs(folder:GetChildren()) do
                    local oHRP = obj:FindFirstChild("HumanoidRootPart")
                    local oHum = obj:FindFirstChild("Humanoid")
                        or obj:FindFirstChildOfClass("Humanoid")

                    if obj ~= myChar and oHRP and oHum
                        and oHum.Health > 0
                        and (oHRP.Position - myHRP.Position).Magnitude <= State.AttackRange
                    then
                        local allow = true
                        if State.AttackBossOnly and State.CurrentBoss then
                            allow = (obj == State.CurrentBoss)
                        end
                        if allow then
                            for _, part in ipairs(obj:GetChildren()) do
                                if part:IsA("BasePart") then
                                    table.insert(targets, {obj, part})
                                end
                            end
                        end
                    end
                end
            end
        end

        if #targets == 0 then return end

        local tool = GetTool()
        local isWeapon = tool and (
            tool:GetAttribute("WeaponType") == "Melee" or
            tool:GetAttribute("WeaponType") == "Sword"
        )
        if not isWeapon then return end

        -- Fire attack remotes
        local head = targets[1][1]:FindFirstChild("Head")
        if not head then return end

        -- Method 1: Net module (lebih stabil)
        pcall(function()
            local Net = require(RS.Modules.Net)
            if not Net then return end

            Net:RemoteEvent("RegisterHit", true)

            if Net["RE/RegisterAttack"] then
                Net["RE/RegisterAttack"]:FireServer()
            end

            local sessionKey = tostring(LP.UserId):sub(2,4)
                .. tostring(coroutine.running()):sub(11,15)

            if Net["RE/RegisterHit"] then
                Net["RE/RegisterHit"]:FireServer(
                    head, targets, {}, sessionKey
                )
            end

            -- Obfuscated call (dari attack.txt)
            if AttRE and Net.seed then
                local seedVal = pcall(function() return Net.seed:InvokeServer() end)
                    and Net.seed:InvokeServer() or 0

                local idVal = AttRE:GetAttribute("Id") or 0

                AttRE:FireServer(
                    string.gsub("RE/RegisterHit", ".", function(c)
                        return string.char(bit32.bxor(
                            string.byte(c),
                            math.floor(WS:GetServerTimeNow()/10 % 10) + 1
                        ))
                    end),
                    bit32.bxor(idVal + 909090, seedVal * 2),
                    head, targets
                )
            end
        end)

        -- Method 2: Direct remote fire (fallback)
        pcall(function()
            if AttRE2 then AttRE2:FireServer() end
        end)
    end)
end)

-- Auto TP loop
RunService.Heartbeat:Connect(function()
    if not State.AutoTP then return end
    if not State.CurrentBoss then return end
    if not State.IsFighting then return end
    if not IsAlive() then return end

    pcall(function()
        local bHRP = State.CurrentBoss:FindFirstChild("HumanoidRootPart")
        local mHRP = GetHRP()
        if not bHRP or not mHRP then return end
        if (bHRP.Position - mHRP.Position).Magnitude > State.AttackRange - 5 then
            mHRP.CFrame = bHRP.CFrame + Vector3.new(
                math.random(-State.TPOffset, State.TPOffset),
                State.TPHeight,
                math.random(-State.TPOffset, State.TPOffset)
            )
        end
    end)
end)

-- Anti KB
RunService.Heartbeat:Connect(function()
    if not State.AntiKB then return end
    if not IsAlive() then return end
    pcall(function()
        local hrp = GetHRP()
        if hrp then hrp.Velocity = Vector3.zero hrp.RotVelocity = Vector3.zero end
    end)
end)

-- Infinite Jump
UserInputService.JumpRequest:Connect(function()
    if State.InfJump then
        pcall(function()
            local h = GetHum()
            if h then h:ChangeState(Enum.HumanoidStateType.Jumping) end
        end)
    end
end)

-- No Clip
RunService.Stepped:Connect(function()
    if not State.NoClip then return end
    pcall(function()
        local c = GetChar()
        if not c then return end
        for _, p in ipairs(c:GetDescendants()) do
            if p:IsA("BasePart") then p.CanCollide = false end
        end
    end)
end)

-- Restore speed on respawn
LP.CharacterAdded:Connect(function(char)
    task.wait(1)
    pcall(function()
        local h = char:WaitForChild("Humanoid", 5)
        if h then
            h.WalkSpeed = State.WalkSpeed
            h.JumpPower = State.JumpPower
        end
    end)
end)

-- ──────────────────── VISUAL ─────────────────────────────────────
local function SetFullBright(on)
    pcall(function()
        Lighting.Brightness     = on and 2 or 1
        Lighting.ClockTime      = 14
        Lighting.GlobalShadows  = not on
        Lighting.FogEnd         = 100000
        Lighting.Ambient        = on and Color3.new(1,1,1) or Color3.fromRGB(127,127,127)
        Lighting.OutdoorAmbient = on and Color3.new(1,1,1) or Color3.fromRGB(127,127,127)
        for _, v in ipairs(Lighting:GetChildren()) do
            if v:IsA("Atmosphere") then v.Density = on and 0 or 0.3 end
            if v:IsA("FogEffect")  then v.FogEnd = 100000 v.FogStart = on and 100000 or 0 end
        end
    end)
end

local ESPFolder = Instance.new("Folder")
ESPFolder.Name = "SpiritESP"
ESPFolder.Parent = CoreGui

local function ClearESP()
    for _, v in ipairs(ESPFolder:GetChildren()) do v:Destroy() end
end

local function MakeESP(hrp, color, label, hum)
    local bg = Instance.new("BillboardGui")
    bg.AlwaysOnTop = true
    bg.Size        = UDim2.fromOffset(140, 50)
    bg.StudsOffset = Vector3.new(0, 5, 0)
    bg.MaxDistance = 2500
    bg.Adornee     = hrp
    bg.Parent      = ESPFolder

    local nl = Instance.new("TextLabel", bg)
    nl.Size                   = UDim2.new(1, 0, 0.55, 0)
    nl.BackgroundTransparency = 1
    nl.TextColor3             = color
    nl.TextStrokeTransparency = 0
    nl.TextStrokeColor3       = Color3.new(0,0,0)
    nl.Font                   = Enum.Font.GothamBold
    nl.TextScaled             = true
    nl.Text                   = label

    if hum and State.ShowHP then
        local hl = Instance.new("TextLabel", bg)
        hl.Size                   = UDim2.new(1, 0, 0.45, 0)
        hl.Position               = UDim2.fromScale(0, 0.55)
        hl.BackgroundTransparency = 1
        hl.TextColor3             = Color3.fromRGB(80, 255, 80)
        hl.TextStrokeTransparency = 0
        hl.Font                   = Enum.Font.Gotham
        hl.TextScaled             = true
        hl.Text                   = "HP"
        task.spawn(function()
            while bg and bg.Parent and State.ESP do
                if hum and hum.Parent then
                    hl.Text = math.floor(hum.Health)
                        .."/"..math.floor(hum.MaxHealth)
                end
                task.wait(0.15)
            end
        end)
    end
end

-- ESP update loop
task.spawn(function()
    while true do
        task.wait(0.7)
        if not State.ESP then ClearESP() continue end
        ClearESP()

        if State.ESPBoss then
            for _, b in ipairs(BOSS_LIST) do
                for _, cname in ipairs({"Enemies","Characters","NPCs","Bosses"}) do
                    local folder = WS:FindFirstChild(cname)
                    if folder then
                        for _, obj in ipairs(folder:GetChildren()) do
                            local low = obj.Name:lower()
                            for _, tag in ipairs(b.tags) do
                                if low:find(tag:lower(), 1, true) then
                                    local hum = obj:FindFirstChild("Humanoid")
                                    if hum and hum.Health > 0 then
                                        local hrp = obj:FindFirstChild("HumanoidRootPart")
                                        if hrp then
                                            MakeESP(hrp, Color3.fromRGB(255,60,60),
                                                b.icon.." "..b.name, hum)
                                        end
                                    end
                                    break
                                end
                            end
                        end
                    end
                end
            end
        end

        if State.ESPPlayers then
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr ~= LP and plr.Character then
                    local hum = plr.Character:FindFirstChild("Humanoid")
                    if hum and hum.Health > 0 then
                        local hrp = plr.Character:FindFirstChild("HumanoidRootPart")
                        if hrp then
                            MakeESP(hrp, Color3.fromRGB(60,200,255), plr.Name, hum)
                        end
                    end
                end
            end
        end
    end
end)

-- ──────────────────── FLUENT WINDOW ──────────────────────────────
local Window = Fluent:CreateWindow({
    Title       = "Spirit Hub",
    SubTitle    = "Blox Fruits",
    TabWidth    = 155,
    Theme       = "Darker",
    Acrylic     = true,
    Size        = UDim2.fromOffset(580, 370),
    MinimizeKey = Enum.KeyCode.LeftControl,
})
pcall(function() Window:SetAvatar(State.AvatarId) end)

local T = {
    Boss    = Window:AddTab({Title="Boss",   Icon="skull"}),
    Attack  = Window:AddTab({Title="Attack", Icon="sword"}),
    Visual  = Window:AddTab({Title="Visual", Icon="eye"}),
    Player  = Window:AddTab({Title="Player", Icon="user"}),
    Stats   = Window:AddTab({Title="Stats",  Icon="bar-chart-2"}),
    Setting = Window:AddTab({Title="Config", Icon="settings"}),
}

-- ═══════ TAB BOSS ══════════════════════════════════════════════════
local BT = T.Boss

BT:AddParagraph({
    Title   = "🔄 Auto Hop Engine",
    Content = "Join → scan workspace → có boss: đánh\nkhông có: hop ngay → vòng lặp vĩnh cửu",
})
BT:AddDivider()

for _, b in ipairs(BOSS_LIST) do
    -- PENTING: capture variable di dalam scope untuk setiap boss
    local captKey  = b.key
    local captFlag = b.flag
    local captName = b.name
    local captIcon = b.icon

    BT:AddToggle("T_"..b.key, {
        Title    = b.icon.."  "..b.name.."   Lv."..b.lv,
        Default  = false,
        Callback = function(val)
            if val then
                -- BẬT → start thread, flag giữ nguyên khi hop
                StartHop(captKey)
                Notif("Spirit Hub",
                    "🔄 "..captName.." BẬT – vòng lặp vĩnh cửu",
                    3, "success")
            else
                -- TẮT
                StopHop(captKey)
                Notif("Spirit Hub", "⏹ "..captName.." TẮT", 2)
            end
        end,
    })
end

BT:AddDivider()

BT:AddSlider("SlPages",{
    Title    = "Số trang quét  (×100 server)",
    Default  = State.ScanPages, Min=1, Max=20, Rounding=0,
    Callback = function(v) State.ScanPages = v end,
})
BT:AddSlider("SlJoinWait",{
    Title    = "Đợi sau join (giây)",
    Default  = State.JoinWait, Min=2, Max=15, Rounding=1,
    Callback = function(v) State.JoinWait = v end,
})
BT:AddSlider("SlHopDelay",{
    Title    = "Delay sau kill boss (giây)",
    Default  = State.HopDelay, Min=0.5, Max=10, Rounding=1,
    Callback = function(v) State.HopDelay = v end,
})
BT:AddDivider()

BT:AddButton({
    Title    = "🔍 Force Scan Server",
    Callback = function()
        task.spawn(function()
            SrvCache.ts = 0
            local list  = GetServers(true)
            Notif("Spirit Hub", "✅ "..#list.." server", 3)
        end)
    end,
})
BT:AddButton({
    Title    = "🗑️ Reset Cache & Visited",
    Callback = function()
        SrvCache = {list={}, ts=0}
        Visited  = {}
        Notif("Spirit Hub", "🔄 Cache reset!", 2)
    end,
})
BT:AddButton({
    Title    = "⏹  STOP ALL HOP",
    Callback = function()
        StopAllHops()
        Notif("Spirit Hub", "⏹ Đã dừng tất cả!", 3)
    end,
})

-- ═══════ TAB ATTACK ════════════════════════════════════════════════
local AT = T.Attack

AT:AddParagraph({
    Title   = "⚔️ Fast Attack",
    Content = "Dùng RegisterHit remote Blox Fruits\nYêu cầu: cầm vũ khí Melee/Sword",
})

AT:AddToggle("TAtk",{
    Title    = "Fast Attack",
    Default  = false,
    Callback = function(v)
        State.AutoAttack = v
        Notif("Spirit Hub", v and "⚔️ Attack BẬT" or "⏹ Attack TẮT", 2)
    end,
})
AT:AddToggle("TBossOnly",{
    Title    = "Chỉ đánh Boss (không đánh mob)",
    Default  = true,
    Callback = function(v) State.AttackBossOnly = v end,
})
AT:AddToggle("TAutoTP",{
    Title    = "Auto TP đến Boss",
    Default  = true,
    Callback = function(v) State.AutoTP = v end,
})
AT:AddDivider()

AT:AddSlider("SlRange",{
    Title    = "Attack Range (studs)",
    Default  = State.AttackRange, Min=10, Max=200, Rounding=0,
    Callback = function(v) State.AttackRange = v end,
})
AT:AddSlider("SlTPOff",{
    Title    = "TP Offset (random radius)",
    Default  = State.TPOffset, Min=1, Max=15, Rounding=0,
    Callback = function(v) State.TPOffset = v end,
})
AT:AddSlider("SlTPH",{
    Title    = "TP Height (+Y)",
    Default  = State.TPHeight, Min=0, Max=30, Rounding=0,
    Callback = function(v) State.TPHeight = v end,
})
AT:AddDivider()

AT:AddButton({
    Title    = "📍 TP đến Boss",
    Callback = function()
        if State.CurrentBoss then
            pcall(function()
                local bhrp = State.CurrentBoss:FindFirstChild("HumanoidRootPart")
                local mhrp = GetHRP()
                if bhrp and mhrp then
                    mhrp.CFrame = bhrp.CFrame + Vector3.new(0, 5, -5)
                    Notif("Spirit Hub", "📍 TP → "..State.CurrentBoss.Name, 2)
                end
            end)
        else
            Notif("Spirit Hub", "❌ Không có boss target", 2)
        end
    end,
})
AT:AddButton({
    Title    = "🔫 Rescan Remotes",
    Callback = function()
        ScanRemotes()
        Notif("Spirit Hub", "✅ Remote scanned!", 2)
    end,
})

-- ═══════ TAB VISUAL ════════════════════════════════════════════════
local VT = T.Visual

VT:AddToggle("TESP",{
    Title    = "ESP  (Boss + Player)",
    Default  = false,
    Callback = function(v)
        State.ESP = v
        if not v then ClearESP() end
        Notif("Spirit Hub", v and "👁 ESP BẬT" or "⏹ ESP TẮT", 2)
    end,
})
VT:AddToggle("TESPBoss",{
    Title    = "ESP Boss",
    Default  = true,
    Callback = function(v) State.ESPBoss = v end,
})
VT:AddToggle("TESPPlyr",{
    Title    = "ESP Players",
    Default  = false,
    Callback = function(v) State.ESPPlayers = v end,
})
VT:AddToggle("TShowHP",{
    Title    = "Show HP trên đầu",
    Default  = true,
    Callback = function(v) State.ShowHP = v end,
})
VT:AddDivider()

VT:AddToggle("TFB",{
    Title    = "Full Bright",
    Default  = false,
    Callback = function(v)
        State.FullBright = v
        SetFullBright(v)
        Notif("Spirit Hub", v and "☀️ Full Bright BẬT" or "⏹ Full Bright TẮT", 2)
    end,
})
VT:AddToggle("TNoFog",{
    Title    = "No Fog",
    Default  = false,
    Callback = function(v)
        State.NoFog = v
        pcall(function()
            for _, x in ipairs(Lighting:GetChildren()) do
                if x:IsA("Atmosphere") then x.Density = v and 0 or 0.3 end
                if x:IsA("FogEffect") then x.FogEnd = 100000 x.FogStart = v and 100000 or 0 end
            end
        end)
    end,
})
VT:AddSlider("SlFOV",{
    Title    = "Camera FOV",
    Default  = 70, Min=50, Max=120, Rounding=0,
    Callback = function(v) workspace.CurrentCamera.FieldOfView = v end,
})
VT:AddButton({Title="🔄 Reset Visual",Callback=function()
    SetFullBright(false) ClearESP()
    State.ESP=false State.FullBright=false State.NoFog=false
    workspace.CurrentCamera.FieldOfView = 70
    Notif("Spirit Hub","🔄 Reset!",2)
end})

-- ═══════ TAB PLAYER ════════════════════════════════════════════════
local PT = T.Player

PT:AddSlider("SlWS",{
    Title    = "Walk Speed",
    Default  = 16, Min=16, Max=300, Rounding=0,
    Callback = function(v)
        State.WalkSpeed = v
        pcall(function() local h=GetHum() if h then h.WalkSpeed=v end end)
    end,
})
PT:AddSlider("SlJP",{
    Title    = "Jump Power",
    Default  = 50, Min=50, Max=500, Rounding=0,
    Callback = function(v)
        State.JumpPower = v
        pcall(function() local h=GetHum() if h then h.JumpPower=v end end)
    end,
})
PT:AddDivider()

PT:AddToggle("TAntKB",{
    Title    = "Anti Knock Back",
    Default  = false,
    Callback = function(v) State.AntiKB = v end,
})
PT:AddToggle("TIJ",{
    Title    = "Infinite Jump",
    Default  = false,
    Callback = function(v) State.InfJump = v end,
})
PT:AddToggle("TNC",{
    Title    = "No Clip",
    Default  = false,
    Callback = function(v) State.NoClip = v end,
})
PT:AddDivider()

PT:AddButton({Title="⚡ Speed MAX",Callback=function()
    State.WalkSpeed = 300
    pcall(function() local h=GetHum() if h then h.WalkSpeed=300 end end)
end})
PT:AddButton({Title="🔄 Reset",Callback=function()
    State.WalkSpeed=16 State.JumpPower=50 State.AntiKB=false State.InfJump=false State.NoClip=false
    pcall(function() local h=GetHum() if h then h.WalkSpeed=16 h.JumpPower=50 end end)
    Notif("Spirit Hub","🔄 Player reset!",2)
end})

-- ═══════ TAB STATS ═════════════════════════════════════════════════
local StT   = T.Stats
local StPar = StT:AddParagraph({Title="📊 Session", Content="Loading..."})
local LgPar = StT:AddParagraph({Title="📋 Log",     Content="—"})

task.spawn(function()
    while true do
        task.wait(1.5)
        pcall(function()
            local e     = math.floor(tick()-State.StartTime)
            local h     = math.floor(e/3600)
            local m     = math.floor((e%3600)/60)
            local s     = e%60
            local tstr  = ("%02d:%02d:%02d"):format(h,m,s)
            local acc   = State.Hops > 0
                and math.floor(State.Hits/State.Hops*100) or 0
            local kph   = State.Kills / math.max(e/3600, 0.001)
            local bname = State.CurrentBoss and State.CurrentBoss.Name or "—"
            local st    = State.IsFighting and "⚔️ Fighting"
                       or (State.IsHopping and "🚀 Hopping" or "💤 Idle")

            StPar:SetDesc(
                "⏱  Time    : "..tstr.."\n"..
                "💀  Kills   : "..State.Kills.."\n"..
                "🚀  Hops    : "..State.Hops.."\n"..
                "✅  Hit      : "..State.Hits.."\n"..
                "❌  Miss     : "..State.Misses.."\n"..
                "🎯  Accuracy: "..acc.."%\n"..
                "📈  Kill/hr : "..math.floor(kph).."\n"..
                "🎯  Boss    : "..bname.."\n"..
                "📍  Status  : "..st
            )

            if #State.Logs > 0 then
                local lines = {}
                for i = 1, math.min(8, #State.Logs) do
                    lines[i] = State.Logs[i]
                end
                LgPar:SetDesc(table.concat(lines, "\n"))
            end
        end)
    end
end)

StT:AddButton({Title="🗑️ Reset Stats",Callback=function()
    State.Kills=0 State.Hops=0 State.Hits=0 State.Misses=0
    State.StartTime=tick() State.Logs={}
    Notif("Spirit Hub","🔄 Stats reset!",2)
end})

-- ═══════ TAB SETTING ═══════════════════════════════════════════════
local CF = T.Setting

CF:AddParagraph({Title="🎨 Avatar",Content=""})
CF:AddInput("InAvt",{
    Title       = "Avatar ID",
    Default     = State.AvatarId,
    Placeholder = "rbxassetid://16060333448",
    Callback    = function(v)
        if v and v ~= "" then
            State.AvatarId = v:find("rbxassetid") and v or ("rbxassetid://"..v)
            pcall(function() Window:SetAvatar(State.AvatarId) end)
            Notif("Spirit Hub","✅ Avatar updated!",2)
        end
    end,
})
CF:AddButton({Title="🔄 Reset Avatar",Callback=function()
    State.AvatarId = "rbxassetid://16060333448"
    pcall(function() Window:SetAvatar(State.AvatarId) end)
end})
CF:AddDivider()

CF:AddButton({Title="⏹ Stop All",Callback=function()
    StopAllHops()
    State.AutoAttack = false
    Notif("Spirit Hub","⏹ Stopped everything!",3)
end})

CF:AddParagraph({
    Title   = "⌨️ Hotkeys",
    Content = "LeftCtrl  = Ẩn/Hiện UI\nF1  = Fast Attack ON/OFF\nF2  = Auto TP ON/OFF\nF3  = ESP ON/OFF\nF4  = Full Bright\nF5  = Anti KB\nF9  = Stop All Hop\nF10 = Rescan Remotes",
})
CF:AddDivider()

CF:AddParagraph({
    Title   = "ℹ️ Spirit Hub v5.0",
    Content = "• Hop loop KHÔNG BAO GIỜ tắt khi teleport\n• Không giới hạn số người chơi\n• Scan 2000 server max\n• Check boss ngay sau khi join\n• Smart anti-revisit server",
})

-- Save/Interface Manager
SaveManager:SetLibrary(Fluent)
InterfaceManager:SetLibrary(Fluent)
SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreResetSettingsEvent(true)
SaveManager:SetFolder("SpiritHub_v5")
InterfaceManager:SetFolder("SpiritHub_v5")
InterfaceManager:BuildInterfaceSection(CF)
SaveManager:BuildConfigSection(CF)

-- ──────────────────── SIDE BUTTONS ───────────────────────────────
-- 3 nút góc trái dưới: Avatar(UI), Menu(☰), Status
local function BuildSideUI()
    pcall(function()
        local old = CoreGui:FindFirstChild("SH_Side")
        if old then old:Destroy() end
    end)

    local SG = Instance.new("ScreenGui")
    SG.Name           = "SH_Side"
    SG.ResetOnSpawn   = false
    SG.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    SG.DisplayOrder   = 9999

    -- ── helper: button factory ────────────────────────────────────
    local function MakeBtn(yOff, bg, stroke)
        local fr = Instance.new("Frame", SG)
        fr.Size             = UDim2.fromOffset(54, 54)
        fr.Position         = UDim2.new(0, 8, 1, yOff)
        fr.BackgroundColor3 = bg
        fr.BorderSizePixel  = 0
        fr.ZIndex           = 10
        Instance.new("UICorner", fr).CornerRadius = UDim.new(0, 13)

        local st = Instance.new("UIStroke", fr)
        st.Color     = stroke
        st.Thickness = 1.8

        local btn = Instance.new("TextButton", fr)
        btn.Size                   = UDim2.fromScale(1,1)
        btn.BackgroundTransparency = 1
        btn.Text                   = ""
        btn.ZIndex                 = 13

        btn.MouseEnter:Connect(function()
            TweenService:Create(fr, TweenInfo.new(0.12), {
                BackgroundColor3 = Color3.fromRGB(40,40,60)
            }):Play()
            st.Color = Color3.fromRGB(180,120,255)
        end)
        btn.MouseLeave:Connect(function()
            TweenService:Create(fr, TweenInfo.new(0.12), {
                BackgroundColor3 = bg
            }):Play()
            st.Color = stroke
        end)

        return fr, btn, st
    end

    -- ── [A] Nút Avatar → Bật/Tắt UI ──────────────────────────────
    local avtFr, avtBtn, avtSt = MakeBtn(-120,
        Color3.fromRGB(15,15,22), Color3.fromRGB(100,60,180))

    local avtImg = Instance.new("ImageLabel", avtFr)
    avtImg.Size                   = UDim2.fromOffset(40,40)
    avtImg.Position               = UDim2.fromOffset(7,7)
    avtImg.BackgroundTransparency = 1
    avtImg.Image                  = State.AvatarId
    avtImg.ScaleType              = Enum.ScaleType.Fit
    avtImg.ZIndex                 = 11
    Instance.new("UICorner", avtImg).CornerRadius = UDim.new(0,7)

    -- status dot
    local dot = Instance.new("Frame", avtFr)
    dot.Size             = UDim2.fromOffset(9,9)
    dot.Position         = UDim2.new(1,-11,1,-11)
    dot.BackgroundColor3 = Color3.fromRGB(80,255,80)
    dot.BorderSizePixel  = 0
    dot.ZIndex           = 12
    Instance.new("UICorner", dot).CornerRadius = UDim.new(1,0)

    -- dot pulse
    task.spawn(function()
        local d=-1
        while dot and dot.Parent do
            TweenService:Create(dot, TweenInfo.new(0.9, Enum.EasingStyle.Sine),
                {BackgroundTransparency = d==-1 and 0.5 or 0}):Play()
            d=d*-1; task.wait(0.9)
        end
    end)

    avtBtn.MouseButton1Click:Connect(function()
        State.UIOpen = not State.UIOpen
        Window:ToggleMinimize()
        dot.BackgroundColor3 = State.UIOpen
            and Color3.fromRGB(80,255,80)
            or  Color3.fromRGB(255,80,80)
        avtSt.Color = State.UIOpen
            and Color3.fromRGB(100,60,180)
            or  Color3.fromRGB(180,60,60)
    end)

    -- ── [B] Nút Menu ☰ → Quick Actions popup ────────────────────
    local menuOpen  = false
    local menuPop   = nil

    local menuFr, menuBtn, menuSt = MakeBtn(-62,
        Color3.fromRGB(10,20,10), Color3.fromRGB(50,160,50))

    local menuIcon = Instance.new("TextLabel", menuFr)
    menuIcon.Size             = UDim2.fromOffset(54,54)
    menuIcon.BackgroundTransparency = 1
    menuIcon.Text             = "☰"
    menuIcon.TextColor3       = Color3.fromRGB(80,255,100)
    menuIcon.Font             = Enum.Font.GothamBold
    menuIcon.TextSize         = 22
    menuIcon.ZIndex           = 12

    local QUICK_ACTIONS = {
        {"⚔️ Attack",    function() State.AutoAttack = not State.AutoAttack Notif("Quick","Attack: "..(State.AutoAttack and "ON" or "OFF"),2) end},
        {"📍 Auto TP",   function() State.AutoTP     = not State.AutoTP     Notif("Quick","AutoTP: "  ..(State.AutoTP and "ON" or "OFF"),2) end},
        {"👁 ESP Boss",  function() State.ESP=not State.ESP State.ESPBoss=State.ESP if not State.ESP then ClearESP() end Notif("Quick","ESP: "..(State.ESP and "ON" or "OFF"),2) end},
        {"☀️ FullBright",function() State.FullBright=not State.FullBright SetFullBright(State.FullBright) end},
        {"🛡️ Anti KB",   function() State.AntiKB=not State.AntiKB Notif("Quick","AntiKB: "..(State.AntiKB and "ON" or "OFF"),2) end},
        {"⏹ Stop All",   function() StopAllHops() State.AutoAttack=false Notif("Quick","⏹ All stopped",3) end},
        {"🔍 Scan Srv",  function() task.spawn(function() SrvCache.ts=0 local l=GetServers(true) Notif("Quick",#l.." servers",2) end) end},
        {"🔫 Scan RE",   function() ScanRemotes() Notif("Quick","Remotes scanned",2) end},
    }

    local function CloseMenu()
        menuOpen = false
        menuIcon.Text = "☰"
        menuSt.Color  = Color3.fromRGB(50,160,50)
        if menuPop then
            TweenService:Create(menuPop, TweenInfo.new(0.15),
                {BackgroundTransparency=1, Position=UDim2.new(0,70,1,-30)}):Play()
            task.delay(0.15, function()
                if menuPop then menuPop:Destroy() menuPop=nil end
            end)
        end
    end

    local function OpenMenu()
        menuOpen = true
        menuIcon.Text = "✕"
        menuSt.Color  = Color3.fromRGB(255,80,80)

        local popup = Instance.new("Frame", SG)
        popup.Name             = "Popup"
        popup.Size             = UDim2.fromOffset(185, #QUICK_ACTIONS*34+38)
        popup.Position         = UDim2.new(0, 70, 1, -(#QUICK_ACTIONS*34+38+4))
        popup.BackgroundColor3 = Color3.fromRGB(10,10,16)
        popup.BackgroundTransparency = 1
        popup.BorderSizePixel  = 0
        popup.ZIndex           = 20
        Instance.new("UICorner", popup).CornerRadius = UDim.new(0,12)
        local ps = Instance.new("UIStroke", popup) ps.Color=Color3.fromRGB(70,70,100) ps.Thickness=1.5

        local hdr = Instance.new("TextLabel", popup)
        hdr.Size             = UDim2.new(1,0,0,28)
        hdr.BackgroundColor3 = Color3.fromRGB(20,20,35)
        hdr.BackgroundTransparency = 0
        hdr.BorderSizePixel  = 0
        hdr.Text             = "⚡ Quick Menu"
        hdr.TextColor3       = Color3.fromRGB(190,160,255)
        hdr.Font             = Enum.Font.GothamBold
        hdr.TextScaled       = true
        hdr.ZIndex           = 21
        Instance.new("UICorner", hdr).CornerRadius = UDim.new(0,12)

        for i, item in ipairs(QUICK_ACTIONS) do
            local row = Instance.new("TextButton", popup)
            row.Size             = UDim2.new(1,-12,0,28)
            row.Position         = UDim2.fromOffset(6, 30+(i-1)*34)
            row.BackgroundColor3 = Color3.fromRGB(20,20,32)
            row.BackgroundTransparency = 0
            row.BorderSizePixel  = 0
            row.Text             = item[1]
            row.TextColor3       = Color3.fromRGB(220,220,240)
            row.Font             = Enum.Font.Gotham
            row.TextSize         = 12
            row.TextXAlignment   = Enum.TextXAlignment.Left
            row.ZIndex           = 22
            Instance.new("UICorner", row).CornerRadius = UDim.new(0,7)

            row.MouseEnter:Connect(function()
                TweenService:Create(row,TweenInfo.new(0.1),
                    {BackgroundColor3=Color3.fromRGB(38,38,58)}):Play()
            end)
            row.MouseLeave:Connect(function()
                TweenService:Create(row,TweenInfo.new(0.1),
                    {BackgroundColor3=Color3.fromRGB(20,20,32)}):Play()
            end)

            local captAction = item[2]
            row.MouseButton1Click:Connect(function()
                pcall(captAction)
                CloseMenu()
            end)
        end

        menuPop = popup
        -- animate in
        TweenService:Create(popup, TweenInfo.new(0.18, Enum.EasingStyle.Quart),
            {BackgroundTransparency=0}):Play()
    end

    menuBtn.MouseButton1Click:Connect(function()
        if menuOpen then CloseMenu() else OpenMenu() end
    end)

    -- ── [C] Status indicator ──────────────────────────────────────
    local stFr, stBtn = MakeBtn(-178,
        Color3.fromRGB(20,12,8), Color3.fromRGB(180,100,30))

    local stIco = Instance.new("TextLabel", stFr)
    stIco.Size             = UDim2.fromOffset(54,36)
    stIco.Position         = UDim2.fromOffset(0,2)
    stIco.BackgroundTransparency = 1
    stIco.Text             = "💤"
    stIco.TextSize         = 20
    stIco.ZIndex           = 12

    local stTxt = Instance.new("TextLabel", stFr)
    stTxt.Size             = UDim2.fromOffset(54,16)
    stTxt.Position         = UDim2.new(0,0,1,-16)
    stTxt.BackgroundTransparency = 1
    stTxt.Text             = "IDLE"
    stTxt.TextColor3       = Color3.fromRGB(255,180,80)
    stTxt.Font             = Enum.Font.GothamBold
    stTxt.TextScaled       = true
    stTxt.ZIndex           = 12

    stBtn.MouseButton1Click:Connect(function()
        local e   = math.floor(tick()-State.StartTime)
        local acc = State.Hops>0 and math.floor(State.Hits/State.Hops*100) or 0
        Notif("Stats",
            ("Kill:%d Hop:%d Acc:%d%% Time:%ds"):format(
                State.Kills, State.Hops, acc, e), 4)
    end)

    -- ── Sync loop ─────────────────────────────────────────────────
    task.spawn(function()
        while SG and SG.Parent do
            task.wait(0.8)
            pcall(function()
                -- sync avatar
                if avtImg.Image ~= State.AvatarId then
                    avtImg.Image = State.AvatarId
                end

                -- status dot + icon
                if State.IsFighting then
                    dot.BackgroundColor3 = Color3.fromRGB(255,200,0)
                    stIco.Text = "⚔️"; stTxt.Text = "FIGHT"
                elseif State.IsHopping then
                    dot.BackgroundColor3 = Color3.fromRGB(0,160,255)
                    stIco.Text = "🔄"; stTxt.Text = "HOP"
                elseif next(State.HopThreads) ~= nil then
                    dot.BackgroundColor3 = Color3.fromRGB(0,200,200)
                    stIco.Text = "🔄"; stTxt.Text = "SCAN"
                elseif State.UIOpen then
                    dot.BackgroundColor3 = Color3.fromRGB(80,255,80)
                    stIco.Text = "💤"; stTxt.Text = "IDLE"
                else
                    dot.BackgroundColor3 = Color3.fromRGB(255,80,80)
                    stIco.Text = "👻"; stTxt.Text = "HIDE"
                end
            end)
        end
    end)

    pcall(function() SG.Parent = CoreGui end)
end

BuildSideUI()

-- ──────────────────── HOTKEYS ────────────────────────────────────
UserInputService.InputBegan:Connect(function(inp, gp)
    if gp then return end
    if inp.KeyCode == Enum.KeyCode.F1 then
        State.AutoAttack = not State.AutoAttack
        Notif("HK", "F1 Attack: "..(State.AutoAttack and "ON" or "OFF"), 2)
    elseif inp.KeyCode == Enum.KeyCode.F2 then
        State.AutoTP = not State.AutoTP
        Notif("HK", "F2 AutoTP: "..(State.AutoTP and "ON" or "OFF"), 2)
    elseif inp.KeyCode == Enum.KeyCode.F3 then
        State.ESP = not State.ESP; State.ESPBoss = State.ESP
        if not State.ESP then ClearESP() end
        Notif("HK", "F3 ESP: "..(State.ESP and "ON" or "OFF"), 2)
    elseif inp.KeyCode == Enum.KeyCode.F4 then
        State.FullBright = not State.FullBright; SetFullBright(State.FullBright)
    elseif inp.KeyCode == Enum.KeyCode.F5 then
        State.AntiKB = not State.AntiKB
        Notif("HK", "F5 AntiKB: "..(State.AntiKB and "ON" or "OFF"), 2)
    elseif inp.KeyCode == Enum.KeyCode.F9 then
        StopAllHops(); State.AutoAttack = false
        Notif("HK", "F9: STOP ALL", 3)
    elseif inp.KeyCode == Enum.KeyCode.F10 then
        ScanRemotes(); Notif("HK", "F10: Rescan Remotes", 2)
    end
end)

-- ──────────────────── SELECT TAB + WELCOME ───────────────────────
Window:SelectTab(1)

task.wait(0.4)
Notif(
    "Spirit Hub v5.0 🔥",
    "✅ Ready!\n"..
    "• Bật toggle boss để bắt đầu hop\n"..
    "• Nút ☰ góc trái dưới = Quick Menu\n"..
    "• Nút 🖼 = Ẩn/Hiện UI  |  LeftCtrl",
    6, "success"
)

Log("Spirit Hub v5.0 loaded | PlaceId="..PLACE_ID)
