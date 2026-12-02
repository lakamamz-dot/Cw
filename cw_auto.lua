-- Combat Warriors | CTF Auto (Delta) - Humanized
local env = (getgenv and getgenv()) or _G
if env.CW_STOP then pcall(env.CW_STOP) end
local running = true
env.CW_STOP = function() running = false end

if not game:IsLoaded() then game.Loaded:Wait() end

local Players    = game:GetService("Players")
local UIS        = game:GetService("UserInputService")
local TS         = game:GetService("TeleportService")
local PFS        = game:GetService("PathfindingService")
local StarterGui = game:GetService("StarterGui")
local lp = Players.LocalPlayer

-- ================= الإعدادات =================
local CFG = {
    LEVEL = "intermediate",          -- "beginners" أو "intermediate"

    -- سيرفرات الـ GameMode. نفس المكان لو ما تعرف JobId: { place = 123 }
    TARGETS = {
        beginners_mobile    = nil,
        beginners_pc        = nil,
        intermediate_mobile = nil,
        intermediate_pc     = nil,
    },

    SCRIPT_URL  = nil,            -- "https://.../script.lua"
    SCRIPT_FILE = "cw_auto.lua",

    HOLD_TIME = 60,               -- مدة وقوفك بالعلم (سيضاف لها تنويع بشري طفيف)
    AFTER_HOLD_WAIT = 2,
    MAX_DEATHS = 2,
    KILLER_WAIT_TIMEOUT = 600,
    KILLER_RADIUS = 60,

    -- إعدادات المحاكاة البشرية
    HUMAN = {
        MIN_DELAY       = 0.25,   -- أقل تأخير بين الأفعال
        MAX_DELAY       = 0.85,   -- أقصى تأخير بين الأفعال
        WAYPOINT_JITTER = 1.6,    -- انحراف عشوائي بسيط للمسار (Studs)
        GOAL_JITTER     = 2.2,    -- انحراف عشوائي بسيط حول الهدف
        RANDOM_JUMP     = 0.14,   -- احتمال قفزة بشرية عشوائية أثناء المشي
        MICRO_PAUSE     = 0.08,   -- احتمال وقفة قصيرة جداً أثناء المسار
        HOLD_WIGGLE     = true,   -- حركة التفات/خطوة خفيفة أثناء مسك العلم
    },

    VOTE_TEXTS   = { "ctf", "capture the flag" },
    DEPLOY_TEXTS = { "deploy" },

    VOTE_REMOTE   = nil,
    DEPLOY_REMOTE = nil,
    ENEMY_FLAG    = nil,

    DEBUG = true,
    LOG_REMOTES = false,
}

-- ================= أدوات المحاكاة البشرية =================
local rng = Random.new()

local function hDelay(minSec, maxSec)
    local a = minSec or CFG.HUMAN.MIN_DELAY
    local b = maxSec or CFG.HUMAN.MAX_DELAY
    if b < a then b = a end
    task.wait(rng:NextNumber(a, b))
end

local function jitterPos(pos, radius)
    if not radius or radius <= 0 then return pos end
    local angle = rng:NextNumber(0, math.pi * 2)
    local dist  = rng:NextNumber(0, radius)
    return pos + Vector3.new(math.cos(angle) * dist, 0, math.sin(angle) * dist)
end

-- ================= أدوات عامة =================
local function notify(t)
    print("[CW]", t)
    pcall(function()
        StarterGui:SetCore("SendNotification", { Title = "CW Auto", Text = t, Duration = 4 })
    end)
end

local isMobile = UIS.TouchEnabled and not UIS.KeyboardEnabled
local device = isMobile and "mobile" or "pc"

local function getChar()
    local c = lp.Character
    if not c then return end
    local h = c:FindFirstChildOfClass("Humanoid")
    local r = c:FindFirstChild("HumanoidRootPart")
    if h and r and h.Health > 0 then return c, h, r end
end

-- Anti-AFK بطابع طبيعي
pcall(function()
    local VU = game:GetService("VirtualUser")
    lp.Idled:Connect(function()
        hDelay(0.3, 1.1)
        VU:CaptureController()
        VU:ClickButton2(Vector2.new(rng:NextInteger(300, 700), rng:NextInteger(200, 500)))
    end)
end)

-- ================= ضغط أزرار الواجهة =================
local function isShown(o)
    local cur = o
    while cur and cur ~= game do
        if cur:IsA("GuiObject") and not cur.Visible then return false end
        if cur:IsA("ScreenGui") and not cur.Enabled then return false end
        cur = cur.Parent
    end
    return true
end

local function getText(b)
    local t = b.Name
    if b:IsA("TextButton") then t = t .. " " .. b.Text end
    for _, d in ipairs(b:GetDescendants()) do
        if d:IsA("TextLabel") or d:IsA("TextButton") then t = t .. " " .. d.Text end
    end
    return (t:lower():gsub("%s+", " "))
end

local function fireButton(b)
    hDelay(0.18, 0.55)
    local ok = false
    if getconnections then
        for _, sig in ipairs({ b.MouseButton1Down, b.MouseButton1Up, b.MouseButton1Click, b.Activated }) do
            local okc, conns = pcall(getconnections, sig)
            if okc then
                for _, c in ipairs(conns) do
                    pcall(c.Fire, c)
                    ok = true
                end
            end
            task.wait(rng:NextNumber(0.03, 0.09))
        end
    end
    if not ok and firesignal then
        pcall(firesignal, b.MouseButton1Click)
        pcall(firesignal, b.Activated)
        ok = true
    end
    return ok
end

local lastDump = 0
local function pressButton(patterns)
    local pg = lp:FindFirstChild("PlayerGui")
    if not pg then return false end
    local shown = {}
    for _, o in ipairs(pg:GetDescendants()) do
        if (o:IsA("TextButton") or o:IsA("ImageButton")) and isShown(o) then
            local txt = getText(o)
            shown[#shown + 1] = txt
            for _, p in ipairs(patterns) do
                if txt:find(p, 1, true) then
                    if fireButton(o) then return true end
                end
            end
        end
    end
    if CFG.DEBUG and tick() - lastDump > 15 then
        lastDump = tick()
        print("[CW] ما لقيت زر مطابق. الأزرار الظاهرة:")
        for _, t in ipairs(shown) do print("  -", (t:gsub("%s+", " "))) end
    end
    return false
end

local function doVote()
    if CFG.VOTE_REMOTE then
        hDelay(0.2, 0.6)
        pcall(CFG.VOTE_REMOTE)
    end
    pressButton(CFG.VOTE_TEXTS)
end

local function doDeploy()
    if CFG.DEPLOY_REMOTE then
        hDelay(0.2, 0.6)
        pcall(CFG.DEPLOY_REMOTE)
    end
    pressButton(CFG.DEPLOY_TEXTS)
end

-- ================= لوغ الريموتات (اختياري) =================
if CFG.LOG_REMOTES and hookmetamethod and getnamecallmethod then
    pcall(function()
        local wrap = newcclosure or function(f) return f end
        local old
        old = hookmetamethod(game, "__namecall", wrap(function(self, ...)
            local m = getnamecallmethod()
            if (m == "FireServer" or m == "InvokeServer") and typeof(self) == "Instance" then
                print("[REMOTE]", self:GetFullName(), ...)
            end
            return old(self, ...)
        end))
    end)
end

-- ================= 1) الانتقال للسيرفر المناسب =================
do
    local entry = CFG.TARGETS[CFG.LEVEL .. "_" .. device]
    if entry then
        local inRight = game.PlaceId == entry.place and (not entry.job or game.JobId == entry.job)
        if not inRight then
            local q = queue_on_teleport or queueonteleport
                or (syn and syn.queue_on_teleport) or (fluxus and fluxus.queue_on_teleport)
            local src
            if CFG.SCRIPT_URL then
                src = 'loadstring(game:HttpGet("' .. CFG.SCRIPT_URL .. '"))()'
            elseif isfile and isfile(CFG.SCRIPT_FILE) then
                src = 'loadstring(readfile("' .. CFG.SCRIPT_FILE .. '"))()'
            end
            if q and src then
                pcall(q, src)
            else
                notify("ما يقدر يعيد تشغيل السكربت بعد النقل (حط SCRIPT_URL أو احفظه بملف)")
            end
            notify("انتقال إلى سيرفر " .. CFG.LEVEL .. " (" .. device .. ")")
            hDelay(0.4, 1.0)
            if entry.job then
                TS:TeleportToPlaceInstance(entry.place, entry.job, lp)
            else
                TS:Teleport(entry.place, lp)
            end
            return
        end
    else
        notify("TARGETS فاضية: السكربت يفترض إنك بالسيرفر الصحيح")
    end
end

-- ================= 2) تتبع القتلات =================
local deaths, blocked = {}, nil

local function hookCharacter(char)
    local hum  = char:WaitForChild("Humanoid", 10)
    local root = char:WaitForChild("HumanoidRootPart", 10)
    if not hum or not root then return end
    hum.Died:Connect(function()
        local killer
        local tag = hum:FindFirstChild("creator")
        if tag and typeof(tag.Value) == "Instance" and tag.Value:IsA("Player") then
            killer = tag.Value
        end
        if not killer then
            local bd = CFG.KILLER_RADIUS
            for _, p in ipairs(Players:GetPlayers()) do
                if p ~= lp and (not lp.Team or p.Team ~= lp.Team) and p.Character then
                    local r = p.Character:FindFirstChild("HumanoidRootPart")
                    if r then
                        local d = (r.Position - root.Position).Magnitude
                        if d < bd then killer, bd = p, d end
                    end
                end
            end
        end
        if killer and killer ~= lp then
            deaths[killer.UserId] = (deaths[killer.UserId] or 0) + 1
            if deaths[killer.UserId] >= CFG.MAX_DEATHS then
                blocked = { name = killer.Name, id = killer.UserId }
                notify("قتلك " .. killer.Name .. " مرتين، بنتظره يطلع")
            end
        end
    end)
end
if lp.Character then task.spawn(hookCharacter, lp.Character) end
lp.CharacterAdded:Connect(hookCharacter)

local function waitBlocked()
    local t = tick()
    while running and blocked and Players:GetPlayerByUserId(blocked.id)
        and tick() - t < CFG.KILLER_WAIT_TIMEOUT do
        task.wait(rng:NextNumber(0.8, 1.5))
    end
    if blocked then deaths[blocked.id] = nil end
    blocked = nil
end

-- ================= 3) العلم والحركة البشرية =================
local function insideCharacter(o)
    local cur = o.Parent
    while cur and cur ~= workspace do
        if cur:IsA("Model") and Players:GetPlayerFromCharacter(cur) then return true end
        cur = cur.Parent
    end
    return false
end

local function partOf(o)
    if o:IsA("BasePart") then return o end
    if o:IsA("Model") then return o.PrimaryPart or o:FindFirstChildWhichIsA("BasePart", true) end
end

local function isOwnFlag(o)
    local team = lp.Team
    if not team then return false end
    local tn = team.Name:lower()
    local cur = o
    while cur and cur ~= workspace do
        if cur.Name:lower():find(tn, 1, true) then return true end
        local a = cur:GetAttribute("Team")
        if a and tostring(a):lower() == tn then return true end
        cur = cur.Parent
    end
    return false
end

local function getEnemyFlag(home)
    if CFG.ENEMY_FLAG then
        local ok, p = pcall(CFG.ENEMY_FLAG)
        if ok and p then return partOf(p) or p end
    end
    local best, bd
    for _, o in ipairs(workspace:GetDescendants()) do
        if (o:IsA("BasePart") or o:IsA("Model")) and o.Name:lower():find("flag", 1, true)
            and not insideCharacter(o) and not isOwnFlag(o) then
            local part = partOf(o)
            if part then
                local d = home and (part.Position - home).Magnitude or 0
                if not bd or d > bd then best, bd = part, d end
            end
        end
    end
    return best
end

local function hasFlag(char)
    for _, d in ipairs(char:GetDescendants()) do
        if d.Name:lower():find("flag", 1, true) then return true end
    end
    return (char:GetAttribute("HasFlag") or char:GetAttribute("Flag")) and true or false
end

local function humanHoldStep(hum, root)
    if not CFG.HUMAN.HOLD_WIGGLE or not hum or not root then return end
    if rng:NextNumber() < 0.25 then
        local offset = Vector3.new(rng:NextNumber(-2.5, 2.5), 0, rng:NextNumber(-2.5, 2.5))
        hum:MoveTo(root.Position + offset)
    end
    if rng:NextNumber() < 0.08 then
        hum.Jump = true
    end
end

local function walkTo(pos, timeout)
    local t0 = tick()
    local targetPos = jitterPos(pos, CFG.HUMAN.GOAL_JITTER)
    hDelay(0.15, 0.45)

    while running and tick() - t0 < timeout do
        local _, hum, root = getChar()
        if not hum then return false end
        if (root.Position - targetPos).Magnitude < 5 then return true end

        local path = PFS:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true })
        local ok = pcall(function() path:ComputeAsync(root.Position, targetPos) end)
        if ok and path.Status == Enum.PathStatus.Success then
            for _, wp in ipairs(path:GetWaypoints()) do
                local _, h2, r2 = getChar()
                if not h2 then return false end

                local stepGoal = jitterPos(wp.Position, CFG.HUMAN.WAYPOINT_JITTER)
                if wp.Action == Enum.PathWaypointAction.Jump or rng:NextNumber() < CFG.HUMAN.RANDOM_JUMP then
                    h2.Jump = true
                end

                if rng:NextNumber() < CFG.HUMAN.MICRO_PAUSE then
                    task.wait(rng:NextNumber(0.12, 0.3))
                end

                h2:MoveTo(stepGoal)
                local t1 = tick()
                repeat
                    task.wait(rng:NextNumber(0.08, 0.16))
                until not running or not getChar()
                    or (r2.Position - stepGoal).Magnitude < 4.2 or tick() - t1 > rng:NextNumber(1.7, 2.4)

                if (r2.Position - targetPos).Magnitude < 5 then return true end
            end
        else
            hum:MoveTo(jitterPos(targetPos, 1.5))
            task.wait(rng:NextNumber(0.35, 0.65))
        end
    end
    return false
end

local function grab(part)
    local _, _, root = getChar()
    if root and part and part:IsA("BasePart") and firetouchinterest then
        hDelay(0.15, 0.45)
        pcall(function()
            firetouchinterest(root, part, 0)
            task.wait(rng:NextNumber(0.08, 0.2))
            firetouchinterest(root, part, 1)
        end)
        hDelay(0.2, 0.6)
    end
end

-- ================= الحلقة الرئيسية =================
local home, holdStart
local lastMenu = 0

local function joinGM()
    pressButton({ "gms " .. device .. " " .. CFG.LEVEL })
    hDelay(0.7, 1.3)
    pressButton({ "search", "البحث" })
end

local function menuActions()
    if tick() - lastMenu < rng:NextNumber(3.2, 5.0) then return end
    lastMenu = tick()
    pcall(joinGM)
    hDelay(1.2, 2.0)
    pcall(doVote)
    hDelay(1.2, 2.0)
    pcall(doDeploy)
end

task.spawn(function()
    notify("السكربت اشتغل بنمط بشري (" .. device .. ")")
    while running do
        if blocked then waitBlocked() end

        local char, hum, root = getChar()
        if char then
            home = home or root.Position
            if hasFlag(char) then
                holdStart = holdStart or tick()
                local targetHold = CFG.HOLD_TIME + rng:NextNumber(-1.5, 2.5)
                while running and getChar() and hasFlag(char)
                    and tick() - holdStart < targetHold do
                    humanHoldStep(hum, root)
                    task.wait(rng:NextNumber(0.45, 0.85))
                end
                if tick() - holdStart >= targetHold then
                    holdStart = nil
                    hDelay(CFG.AFTER_HOLD_WAIT * 0.8, CFG.AFTER_HOLD_WAIT * 1.4)
                end
            else
                holdStart = nil
                local flag = getEnemyFlag(home)
                if flag then
                    walkTo(flag.Position, 65)
                    grab(flag)
                else
                    menuActions()
                end
            end
        else
            home, holdStart = nil, nil
            if not blocked then menuActions() end
        end
        task.wait(rng:NextNumber(0.8, 1.4))
    end
end)
