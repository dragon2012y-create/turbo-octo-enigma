--// UI สไตล์ Linoria ภาษาไทย (ทำตามรูป)
--// ฟังก์ชันที่ใช้งานได้: Crosshair, Color Correction, Bloom, Gun/Hand Chams, Visualize LocalPlayer
--// (ทั้งหมดเป็นเอฟเฟกต์บนจอของตัวเองเท่านั้น)

local repo = "https://raw.githubusercontent.com/violin-suzutsuki/LinoriaLib/main/"

--// แก้ปัญหา "กดอะไรไม่ได้" บนมือถือ:
--// Linoria ดั้งเดิมรับแค่ MouseButton1 แต่การแตะจอเป็น Touch จึงกดไม่ติด
--// เลยแพตช์ซอร์สให้นับ Touch เป็นการคลิกด้วย (ก่อน loadstring)
local UIS = game:GetService("UserInputService")
local env = (getgenv and getgenv()) or _G
-- สีเคอร์เซอร์เมาส์ของ Linoria: ให้ซอร์สที่แพตช์แล้วมาอ่านสีจากตรงนี้
env.__DragonCursorValue = nil
env.__DragonCursorColor = function() return env.__DragonCursorValue end
-- เก็บนิ้วแต่ละนิ้วแยกกัน (เดิมใช้ตัวแปรเดียว นิ้วนึงยกแล้วอีกนิ้วถูกนับว่ายกด้วย ทำให้สไลเดอร์/ลากค้าง)
local activeTouches = {}
env.__DragonIsTouching = function()
    for input in pairs(activeTouches) do
        if input.UserInputState == Enum.UserInputState.End
            or input.UserInputState == Enum.UserInputState.Cancel then
            activeTouches[input] = nil
        else
            return true
        end
    end
    return false
end
UIS.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.Touch then activeTouches[i] = true end
end)
UIS.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.Touch then activeTouches[i] = nil end
end)

local function loadLinoria()
    local src = game:HttpGet(repo .. "Library.lua")
    local patched = src
    -- X.UserInputType == MouseButton1  ->  (… หรือ Touch)
    patched = patched:gsub("([%w_%.]+)%.UserInputType == Enum%.UserInputType%.MouseButton1", function(v)
        return "(" .. v .. ".UserInputType == Enum.UserInputType.MouseButton1 or "
            .. v .. ".UserInputType == Enum.UserInputType.Touch)"
    end)
    -- สไลเดอร์/ลากที่ใช้ IsMouseButtonPressed
    patched = patched:gsub("([%w_]+):IsMouseButtonPressed%(Enum%.UserInputType%.MouseButton1%)", function(v)
        return "(" .. v .. ":IsMouseButtonPressed(Enum.UserInputType.MouseButton1) or getgenv().__DragonIsTouching())"
    end)
    -- ปิดระบบลากหน้าต่างของ Linoria เอง (มันชนกับระบบลากของเราจนหน้าต่างกระโดดไปมา)
    local removed
    patched, removed = patched:gsub("function Library:MakeDraggable%(Instance, Cutoff%)",
        "function Library:MakeDraggable(Instance, Cutoff) if true then return end")
    env.__DragonNativeDragRemoved = removed > 0
    -- เคอร์เซอร์เมาส์ของ Linoria (สามเหลี่ยม) ใช้สีเน้นเสมอ -> แพตช์ให้อ่านสีที่เราตั้ง
    local cursorPatched
    patched, cursorPatched = patched:gsub("Cursor%.Color%s*=%s*Library%.AccentColor", function()
        return "Cursor.Color = (getgenv().__DragonCursorColor and getgenv().__DragonCursorColor()) or Library.AccentColor"
    end)
    env.__DragonCursorPatched = cursorPatched > 0
    local fn = loadstring(patched)
    if not fn then fn = loadstring(src) end   -- ถ้าแพตช์พัง ใช้ของเดิม
    return fn()
end

local Library = loadLinoria()

local Toggles = getgenv().Toggles or Library.Toggles
local Options = getgenv().Options or Library.Options

local Players          = game:GetService("Players")
local Lighting         = game:GetService("Lighting")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer
local Camera      = workspace.CurrentCamera

-- ฟอนต์ที่แสดงภาษาไทยได้
Library.Font = Enum.Font.SourceSans

--------------------------------------------------
-- หน้าต่างหลัก
--------------------------------------------------
local Window = Library:CreateWindow({
    Title = "DRAGON HUB",
    Center = true,
    AutoShow = true,
    TabPadding = 8,
    MenuFadeTime = 0.2,
})

--------------------------------------------------
-- ขยายขนาด UI (ปรับตัวเลขได้ที่ UI_SCALE: 1 = ขนาดเดิม, 1.25 = ใหญ่ขึ้น)
--------------------------------------------------
local UI_SCALE = 1.7   -- ใหญ่สุดเท่าที่จอรับได้ (ปรับเพิ่ม/ลดได้ที่แท็บ การตั้งค่า)
local uiScale = 1
local scaleObj
do
    local holder = Window.Holder
    if holder then
        local vpY = workspace.CurrentCamera.ViewportSize.Y
        -- กันไม่ให้สูงเกินจอ (หน้าต่างเดิมสูงประมาณ 600)
        uiScale = math.clamp(math.min(UI_SCALE, (vpY - 40) / 600), 0.6, 2)
        local s = Instance.new("UIScale")
        s.Name = "DRAGON_Scale"
        s.Scale = uiScale
        s.Parent = holder
        scaleObj = s
        -- ให้ขยาย/ย่อจากกึ่งกลางจอ (ไม่งั้นหน้าต่างจะเลื่อนไปมุมขวาล่าง)
        holder.AnchorPoint = Vector2.new(0.5, 0.5)
        holder.Position = UDim2.fromScale(0.5, 0.5)
    end
end

local defaultScale = uiScale

--------------------------------------------------
-- ระบบลากย้ายหน้าต่าง (ปรับใหม่: มือถือ + เมาส์)
-- ติดตาม InputObject ที่เริ่มลากเท่านั้น ป้องกันนิ้วอื่นรบกวน
local DragAPI = { moveMode = false }
do
    local holder = Window.Holder
    if holder then
        local dragging, dragInput = false, nil
        local dragStart, startPosition
        local dragConns = {}

        local function locked()
            return Toggles.LockUI and Toggles.LockUI.Value
        end

        local function clampPosition()
            local camera = workspace.CurrentCamera
            if not camera then return end
            local viewport = camera.ViewportSize
            local p, sz = holder.AbsolutePosition, holder.AbsoluteSize
            local dx, dy = 0, 0

            if p.X < 0 then
                dx = -p.X
            elseif p.X + sz.X > viewport.X then
                dx = viewport.X - (p.X + sz.X)
            end
            if p.Y < 0 then
                dy = -p.Y
            elseif p.Y + math.min(sz.Y, 48) > viewport.Y then
                dy = viewport.Y - (p.Y + math.min(sz.Y, 48))
            end

            if dx ~= 0 or dy ~= 0 then
                holder.Position = UDim2.new(
                    holder.Position.X.Scale, holder.Position.X.Offset + dx,
                    holder.Position.Y.Scale, holder.Position.Y.Offset + dy
                )
            end
        end

        local function beginDrag(input)
            if locked() or dragging then return end
            local kind = input.UserInputType
            if kind ~= Enum.UserInputType.Touch
                and kind ~= Enum.UserInputType.MouseButton1 then return end

            dragging = true
            dragInput = input
            dragStart = Vector2.new(input.Position.X, input.Position.Y)
            startPosition = holder.Position
        end

        local function moveDrag(input)
            if not dragging or locked() then return end

            if dragInput.UserInputType == Enum.UserInputType.Touch then
                if input ~= dragInput then return end
            elseif input.UserInputType ~= Enum.UserInputType.MouseMovement then
                return
            end

            local current = Vector2.new(input.Position.X, input.Position.Y)
            local delta = current - dragStart
            holder.Position = UDim2.new(
                startPosition.X.Scale, startPosition.X.Offset + delta.X,
                startPosition.Y.Scale, startPosition.Y.Offset + delta.Y
            )
            clampPosition()
        end

        local function endDrag(input)
            if not dragging then return end
            if input == dragInput
                or (dragInput.UserInputType == Enum.UserInputType.MouseButton1
                    and input.UserInputType == Enum.UserInputType.MouseButton1) then
                dragging, dragInput, dragStart, startPosition = false, nil, nil, nil
            end
        end

        -- แตะ/กดลากที่แถบหัวหน้าต่าง
        local handle = Instance.new("TextButton")
        handle.Name = "DRAGON_DragHandle"
        handle.Size = UDim2.new(1, -52, 0, 30)
        handle.Position = UDim2.fromOffset(0, 0)
        handle.BackgroundTransparency = 1
        handle.Text = ""
        handle.AutoButtonColor = false
        handle.Active = true
        handle.Selectable = false
        handle.ZIndex = 50
        handle.Parent = holder
        table.insert(dragConns, handle.InputBegan:Connect(beginDrag))

        -- โหมดลากจากหน้าจอ (เปิดจากแท็บการตั้งค่า)
        table.insert(dragConns, UserInputService.InputBegan:Connect(function(input, processed)
            if DragAPI.moveMode and not processed then beginDrag(input) end
        end))
        table.insert(dragConns, UserInputService.InputChanged:Connect(moveDrag))
        table.insert(dragConns, UserInputService.InputEnded:Connect(endDrag))

        Library:OnUnload(function()
            for _, connection in ipairs(dragConns) do
                pcall(function() connection:Disconnect() end)
            end
            handle:Destroy()
        end)
    end
end

local Tabs = {
    Legit    = Window:AddTab("หน้าหลัก"),
    Teleport = Window:AddTab("เทเลพอร์ต"),
    Visuals  = Window:AddTab("ภาพ"),
    Rage     = Window:AddTab("ความโกรธ"),
    Misc     = Window:AddTab("เบ็ดเตล็ด"),
    Settings = Window:AddTab("การตั้งค่า"),
}

--------------------------------------------------
-- หัวข้อกล่อง (Groupbox) ตัวใหญ่
--  Linoria ทำหัวข้อกล่องเล็ก (ขนาด 14) จึงขยายตัวหนังสือหัวข้อเอง แล้วเว้นที่ว่างบนสุดของกล่อง
--  ให้รายการถัดลงมาไม่ชนกับหัวข้อ ต้องเรียกทันทีหลังสร้างกล่อง ก่อนใส่ปุ่มอื่น
--------------------------------------------------
local TITLE_SIZE = 26
local function bigTitle(box, name)
    pcall(function()
        for _, d in ipairs(box.BoxOuter:GetDescendants()) do
            if d:IsA("TextLabel") and d.Text == name then
                d.TextSize = TITLE_SIZE
            end
        end
    end)
    box:AddBlank(12)
end

--------------------------------------------------
-- แท็บ หน้าหลัก : ฟาร์ม
--------------------------------------------------
local FarmBox = Tabs.Legit:AddLeftGroupbox("ฟาร์ม")
bigTitle(FarmBox, "ฟาร์ม")

FarmBox:AddToggle("FlyLoot", {
    Text = "บินเก็บของอัตโนมัติ",
    Default = false,
    Tooltip = "บินไปเก็บไอเทมที่อยู่ใกล้ที่สุดเรื่อย ๆ จนหมดแมพ (ใช้ตอนเป็นผู้รอดชีวิต)",
})

-- เลือกความเร็วจากรายการ (ไม่ใช้แถบเลื่อน) ตัวเลข = studs ต่อวินาที
FarmBox:AddDropdown("FlyLootSpeed", {
    Text = "ความเร็วบิน",
    Values = { "ช้า — 30", "ปกติ — 60", "เร็ว — 100", "เร็วมาก — 150", "สุดๆ — 250" },
    Default = 3,
    Multi = false,
    Tooltip = "ถ้าบินเร็วแล้วโดนดึงกลับ/เก็บไม่ติด ให้ลดความเร็วลง",
})

--------------------------------------------------
-- แท็บ หน้าหลัก : ผู้เล่น (วิ่งเร็ว)
--------------------------------------------------
local PlayerBox = Tabs.Legit:AddLeftGroupbox("ผู้เล่น")

PlayerBox:AddToggle("SpeedHack", {
    Text = "วิ่งเร็ว",
    Default = false,
    Tooltip = "เพิ่มความเร็ววิ่งของตัวเอง ปิดแล้วกลับเป็นความเร็วปกติ",
})

-- ช่องพิมพ์ตัวเลขเอง (ไม่ใช้แถบเลื่อน) ช่วง 1-1000
PlayerBox:AddInput("SpeedValue", {
    Default = "50",
    Numeric = true,
    Finished = false,
    Text = "ความเร็ว (พิมพ์ 1-1000)",
    Placeholder = "พิมพ์ตัวเลข 1-1000",
    Tooltip = "พิมพ์ตัวเลข 1 ถึง 1000 (เกิน 1000 จะถูกจำกัดที่ 1000) ความเร็วปกติของเกมอยู่ราว 16-20",
})

PlayerBox:AddToggle("DoubleJump", {
    Text = "กระโดด×2",
    Default = false,
    Tooltip = "กดกระโดดซ้ำกลางอากาศเพื่อกระโดดอีกครั้ง (ครั้งละ 1 ครั้งต่อการลอย แตะพื้นแล้วใช้ได้ใหม่)",
})

--------------------------------------------------
-- แท็บ หน้าหลัก : เดินทะลุ
--------------------------------------------------
local WalkBox = Tabs.Legit:AddLeftGroupbox("เดินทะลุ")
bigTitle(WalkBox, "เดินทะลุ")

WalkBox:AddToggle("WalkThrough", {
    Text = "เดินทะลุ",
    Default = false,
    Tooltip = "เดินทะลุกำแพงและสิ่งของได้ ปิดแล้วกลับมาชนตามปกติ (ยังยืนบนพื้นได้ ไม่ตกแมพ)",
})
pcall(function()
    for _, d in ipairs(WalkBox.BoxOuter:GetDescendants()) do
        if d:IsA("TextLabel") and d.Text == "เดินทะลุ" and d.TextSize ~= TITLE_SIZE then
            d.TextSize = 20   -- ชื่อปุ่มก็ใหญ่
        end
    end
end)
WalkBox:AddBlank(6)

--------------------------------------------------
-- แท็บ หน้าหลัก : บิน
--------------------------------------------------
local FlyBox = Tabs.Legit:AddLeftGroupbox("บิน")
bigTitle(FlyBox, "บิน")

FlyBox:AddToggle("FlyMode", {
    Text = "บิน",
    Default = false,
    Tooltip = "บินไปตามทิศที่กล้องหันและจอยเดิน (ดันจอยไปข้างหน้าแล้วเงยกล้องขึ้น = บินขึ้น) กดปุ่มกระโดดค้างเพื่อพุ่งขึ้น",
})

-- ช่องพิมพ์ตัวเลขเอง (ไม่ใช้แถบเลื่อน) ช่วง 1-1000
FlyBox:AddInput("FlySpeedValue", {
    Default = "60",
    Numeric = true,
    Finished = false,
    Text = "ความเร็วบิน (พิมพ์ 1-1000)",
    Placeholder = "พิมพ์ตัวเลข 1-1000",
    Tooltip = "หน่วยเป็น studs ต่อวินาที เกิน 1000 จะถูกจำกัดที่ 1000 ถ้าบินเร็วแล้วโดนดึงกลับให้ลดลง",
})
FlyBox:AddBlank(6)

-- คอลัมน์ขวาของหน้าหลัก : หัวข้อ ESP (ตัวหนังสือสีขาว)
local MainESP = Tabs.Legit:AddRightGroupbox("ESP")
bigTitle(MainESP, "ESP")
pcall(function()
    for _, d in ipairs(MainESP.BoxOuter:GetDescendants()) do
        if d:IsA("TextLabel") and d.Text == "ESP" then
            d.TextColor3 = Color3.fromRGB(255, 255, 255)
        end
    end
end)

MainESP:AddToggle("RoleESP", {
    Text = "มอง",
    Default = false,
    Tooltip = "มองบทบาทผู้เล่นทะลุกำแพง: นักฆ่า=แดง ผู้รอดชีวิต=น้ำเงิน คนล้ม=เหลือง",
})

MainESP:AddToggle("NameRoleESP", {
    Text = "มองชื่อผู้เล่น",
    Default = false,
    Tooltip = "แสดงชื่อเหนือหัวทะลุกำแพง: ผู้รอดชีวิต=น้ำเงิน นักฆ่า=แดง",
})

MainESP:AddToggle("ExitESP", {
    Text = "มองทางออก",
    Default = false,
    Tooltip = "ไฮไลท์ประตูทางออกเป็นสีขาว มองทะลุกำแพง",
})

--------------------------------------------------
-- แท็บ เทเลพอร์ต
--------------------------------------------------
local TPBox = Tabs.Teleport:AddLeftGroupbox("เทเลพอร์ต")
bigTitle(TPBox, "เทเลพอร์ต")

TPBox:AddToggle("EscapeOn", {
    Text = "วาปออกประตูเมื่อประตูเปิด",
    Default = false,
    Tooltip = "ติ๊กค้างไว้ พอประตูทางออกเปิดจะวาปออกจากแมพทันที (ถ้าประตูเปิดอยู่แล้วตอนติ๊กก็ออกเลย) ใช้ตอนเป็นผู้รอดชีวิต",
})
Toggles.EscapeOn:OnChanged(function()
    local ok, e = pcall(function() _G.__DragonEscapeSet(Toggles.EscapeOn.Value) end)
    if not ok then pcall(function() Library:Notify("ผิดพลาด: " .. tostring(e), 5) end) end
end)
TPBox:AddBlank(6)

--------------------------------------------------
-- ซ้ายบน : [อีเอสพีศัตรู | การตั้งค่าอีเอสพี]  (หน้าตา UI เท่านั้น)
--------------------------------------------------
local EspBox      = Tabs.Visuals:AddLeftTabbox()
local EnemyESP    = EspBox:AddTab("อีเอสพีศัตรู")
local ESPSettings = EspBox:AddTab("การตั้งค่าอีเอสพี")

EnemyESP:AddToggle("Nametags", { Text = "ป้ายชื่อ", Default = true })
    :AddColorPicker("NametagsColor", { Default = Color3.fromRGB(255, 255, 255), Title = "ป้ายชื่อ" })

EnemyESP:AddToggle("DisplayDistance", { Text = "แสดงระยะทาง", Default = true })

EnemyESP:AddToggle("Boxes", { Text = "กล่อง", Default = true })
    :AddColorPicker("BoxesColor", { Default = Color3.fromRGB(255, 255, 255), Title = "กล่อง" })
    :AddColorPicker("BoxesOutline", { Default = Color3.fromRGB(255, 255, 255), Title = "ขอบกล่อง" })

EnemyESP:AddToggle("Healthbars", { Text = "แถบสุขภาพ", Default = true })
    :AddColorPicker("HealthbarsColor", { Default = Color3.fromRGB(140, 170, 255), Title = "แถบสุขภาพ" })

EnemyESP:AddToggle("OffscreenArrows", { Text = "ลูกศรนอกจอ", Default = true })
    :AddColorPicker("OffscreenArrowsColor", { Default = Color3.fromRGB(255, 0, 255), Title = "ลูกศรนอกจอ" })

--------------------------------------------------
-- ซ้ายล่าง : [ท้องถิ่น | ศัตรู]
--------------------------------------------------
local ChamsBox = Tabs.Visuals:AddLeftTabbox()
local LocalTab = ChamsBox:AddTab("ท้องถิ่น")
local EnemyTab = ChamsBox:AddTab("ศัตรู")

LocalTab:AddToggle("GunChams", { Text = "กัน ชัมส์", Default = true })
    :AddColorPicker("GunChamsColor", { Default = Color3.fromRGB(110, 40, 255), Title = "กัน ชัมส์" })
LocalTab:AddSlider("GunChamsTransparency", {
    Text = "ความโปร่งใสของ Gun Chams", Default = 33, Min = 0, Max = 100, Rounding = 0, Suffix = "%",
})

LocalTab:AddToggle("HandChams", { Text = "จามมือ", Default = true })
    :AddColorPicker("HandChamsColor", { Default = Color3.fromRGB(80, 30, 255), Title = "จามมือ" })
LocalTab:AddSlider("HandChamsTransparency", {
    Text = "ความโปร่งใสของ Hand Chams", Default = 33, Min = 0, Max = 100, Rounding = 0, Suffix = "%",
})

LocalTab:AddToggle("VisualizeLocalPlayer", { Text = "เห็นภาพ LocalPlayer", Default = true })
    :AddColorPicker("VisualizeLocalPlayerColor", { Default = Color3.fromRGB(80, 30, 255), Title = "LocalPlayer" })
LocalTab:AddSlider("LocalPlayerTransparency", {
    Text = "ความโปร่งใสของ LocalPlayer", Default = 78, Min = 0, Max = 100, Rounding = 0, Suffix = "%",
})

LocalTab:AddToggle("UseCustomCharacterModel", { Text = "ใช้โมเดลตัวละครแบบกำหนดเอง", Default = false })
LocalTab:AddDropdown("SelectedCharacterModel", {
    Text = "โมเดลตัวละครที่เลือก",
    Values = { "เสื้อคลุม (กำหนดเอง)" },
    Default = 1,
    Multi = false,
})
LocalTab:AddSlider("CharacterModelTransparency", {
    Text = "ความโปร่งใสของโมเดลตัวละคร", Default = 0, Min = 0, Max = 100, Rounding = 0, Suffix = "%",
})

--------------------------------------------------
-- ขวาบน : ครอสแฮร์
--------------------------------------------------
local Crosshair = Tabs.Visuals:AddRightGroupbox("ครอสแฮร์")

Crosshair:AddToggle("EnableCrosshair", { Text = "เปิดใช้งาน Crosshair", Default = true })
    :AddColorPicker("CrosshairColor", { Default = Color3.fromRGB(140, 0, 255), Title = "Crosshair" })
Crosshair:AddToggle("AttachToMouse", { Text = "แนบไปกับเมาส์", Default = true })
Crosshair:AddToggle("ShowCrosshairDot", { Text = "แสดงจุดเล็ง", Default = false })
Crosshair:AddSlider("CrosshairSize", {
    Text = "ขนาดเป้าเล็ง", Default = 7, Min = 0, Max = 100, Rounding = 0, Suffix = "px",
})
Crosshair:AddSlider("CrosshairSpacing", {
    Text = "ระยะห่างของ Crosshair", Default = 2, Min = 0, Max = 20, Rounding = 0, Suffix = "px",
})

--------------------------------------------------
-- ขวาล่าง : [เรนเดอร์ | โลก]
--------------------------------------------------
local WorldBox  = Tabs.Visuals:AddRightTabbox()
local RenderTab = WorldBox:AddTab("เรนเดอร์")
local WorldTab  = WorldBox:AddTab("โลก")

RenderTab:AddToggle("ColorCorrection", { Text = "การแก้ไขสี", Default = true })
    :AddColorPicker("ColorCorrectionColor", { Default = Color3.fromRGB(170, 150, 220), Title = "การแก้ไขสี" })
RenderTab:AddSlider("Brightness", {
    Text = "ความสว่าง", Default = 0, Min = 0, Max = 100, Rounding = 0, Suffix = "%",
})
RenderTab:AddSlider("Contrast", {
    Text = "ตัดกัน", Default = 0, Min = 0, Max = 100, Rounding = 0, Suffix = "%",
})
RenderTab:AddSlider("Saturation", {
    Text = "ความอิ่มตัว", Default = 65, Min = 0, Max = 100, Rounding = 0, Suffix = "%",
})

RenderTab:AddToggle("Bloom", { Text = "บลูม", Default = false })
RenderTab:AddSlider("BloomIntensity", { Text = "ความเข้ม", Default = 12, Min = 0, Max = 40, Rounding = 0 })
RenderTab:AddSlider("BloomSize",      { Text = "ขนาด",     Default = 24, Min = 0, Max = 56, Rounding = 0 })
RenderTab:AddSlider("BloomThreshold", { Text = "เกณฑ์",    Default = 8,  Min = 0, Max = 40, Rounding = 0 })

--------------------------------------------------
-- แท็บ การตั้งค่า : ล็อก UI + ปรับขนาด UI
--------------------------------------------------
local UIGroup = Tabs.Settings:AddLeftGroupbox("ตั้งค่า UI")

-- แผ่นโปร่งใสคลุมแถบชื่อ เพื่อกันการลากย้ายของ Linoria ตอนล็อก
local lockOverlay = Instance.new("TextButton")
lockOverlay.Name = "DRAGON_LockOverlay"
lockOverlay.Size = UDim2.new(1, 0, 0, 26)
lockOverlay.BackgroundTransparency = 1
lockOverlay.Text = ""
lockOverlay.AutoButtonColor = false
lockOverlay.Active = true
lockOverlay.ZIndex = 1000
lockOverlay.Visible = false
if Window.Holder then lockOverlay.Parent = Window.Holder end

UIGroup:AddToggle("LockUI", { Text = "ล็อก UI (กันเผลอลากย้าย)", Default = false })
Toggles.LockUI:OnChanged(function()
    lockOverlay.Visible = Toggles.LockUI.Value
end)

UIGroup:AddToggle("MoveMode", {
    Text = "โหมดย้ายหน้าต่าง (ลากนิ้วตรงไหนก็ได้)",
    Default = false,
    Tooltip = "เปิดแล้วลากนิ้วที่ไหนบนจอก็ย้ายเมนูได้ ย้ายเสร็จให้ปิดกลับ (กล้องอาจหมุนตามตอนลาก)",
})
Toggles.MoveMode:OnChanged(function()
    DragAPI.moveMode = Toggles.MoveMode.Value
end)

UIGroup:AddSlider("UISize", {
    Text = "ขนาด UI", Default = uiScale, Min = 0.5, Max = 2, Rounding = 2, Suffix = "x",
})
Options.UISize:OnChanged(function()
    uiScale = Options.UISize.Value
    if scaleObj then scaleObj.Scale = uiScale end
end)

UIGroup:AddButton({
    Text = "รีเซ็ตขนาด / ตำแหน่ง",
    Func = function()
        Options.UISize:SetValue(defaultScale)
        if Window.Holder then Window.Holder.Position = UDim2.fromScale(0.5, 0.5) end
    end,
})

--------------------------------------------------
-- แท็บ การตั้งค่า (ขวา) : สี UI + สายรุ้ง / เคอร์เซอร์เมาส์
--------------------------------------------------
local ColorBox = Tabs.Settings:AddRightGroupbox("สี UI")

-- sat/val = ความสดและความสว่างของสายรุ้งของสีนั้น (พื้นหลังจะเข้มกว่าเพื่อให้ยังอ่านออก)
local UI_COLOR_DEFS = {
    { key = "Accent",     text = "สีเน้น",       prop = "AccentColor",     sat = 1,    val = 1    },
    { key = "Main",       text = "สีกล่อง/ปุ่ม",  prop = "MainColor",       sat = 1,    val = 0.30 },
    { key = "Background", text = "สีพื้นหลัง",   prop = "BackgroundColor", sat = 1,    val = 0.18 },
    { key = "Outline",    text = "สีขอบ",        prop = "OutlineColor",    sat = 1,    val = 0.80 },
    { key = "Font",       text = "สีตัวหนังสือ",  prop = "FontColor",       sat = 0.45, val = 1    },
}
local uiColorDefaults = {}

for _, def in ipairs(UI_COLOR_DEFS) do
    uiColorDefaults[def.prop] = Library[def.prop]
    ColorBox:AddLabel(def.text):AddColorPicker("UIColor_" .. def.key, {
        Default = Library[def.prop],
        Title = def.text,
    })
    ColorBox:AddToggle("UIRainbow_" .. def.key, { Text = "สายรุ้ง: " .. def.text, Default = false })
end

ColorBox:AddSlider("RainbowSpeed", {
    Text = "ความเร็วสายรุ้ง", Default = 5, Min = 1, Max = 30, Rounding = 0,
})

local applyUIColors   -- กำหนดค่าจริงด้านล่างในส่วนฟังก์ชัน
ColorBox:AddButton({
    Text = "รีเซ็ตสี UI",
    Func = function()
        for _, def in ipairs(UI_COLOR_DEFS) do
            Toggles["UIRainbow_" .. def.key]:SetValue(false)
            Options["UIColor_" .. def.key]:SetValueRGB(uiColorDefaults[def.prop])
        end
        applyUIColors()
    end,
})

local CursorBox = Tabs.Settings:AddRightGroupbox("เคอร์เซอร์เมาส์")
CursorBox:AddLabel("สีเคอร์เซอร์"):AddColorPicker("CursorColor", {
    Default = Library.AccentColor,
    Title = "สีเคอร์เซอร์",
})
CursorBox:AddToggle("CursorRainbow", { Text = "สายรุ้งเคอร์เซอร์", Default = false })

--------------------------------------------------
-- ขยายปุ่ม/ช่องกดของ Linoria ให้กดง่ายขึ้น (ทำหลังสร้างเมนูครบแล้ว)
--  - ช่องติ๊ก 13px -> 24px, ปุ่ม/ช่องพิมพ์/ดรอปดาวน์ 20px -> 32px, แถบเลื่อน 13px -> 22px
--  - ขยายพื้นที่แตะของข้อความหลังช่องติ๊กด้วย แล้วคำนวณความสูงกล่องใหม่
--  - ใส่ pcall ไว้ทั้งหมด ถ้าโครงสร้าง Linoria ต่างไปแค่ไม่ขยาย เมนูยังใช้ได้ปกติ
--------------------------------------------------
local function enlargeControls()
    local BOX, ROW, SLIDER, TEXT = 24, 32, 22, 18
    local holder = Window.Holder
    if not holder then return end

    local function inContainer(d)
        return d.Parent and d.Parent:FindFirstChildOfClass("UIListLayout") ~= nil
    end

    for _, d in ipairs(holder:GetDescendants()) do
        if d:IsA("Frame") and inContainer(d) then
            local sz = d.Size
            if sz == UDim2.new(0, 13, 0, 13) then
                d.Size = UDim2.new(0, BOX, 0, BOX)
                for _, c in ipairs(d:GetChildren()) do
                    if c:IsA("TextLabel") then
                        c.TextSize = TEXT
                    elseif c:IsA("Frame") and c.Size.X.Offset == 170 then
                        c.Size = UDim2.new(0, 240, 1, 0)   -- พื้นที่แตะของแถว
                    end
                end
            elseif sz == UDim2.new(1, -4, 0, 20) or sz == UDim2.new(1, 0, 0, 20) then
                d.Size = UDim2.new(sz.X.Scale, sz.X.Offset, 0, ROW)
                for _, c in ipairs(d:GetDescendants()) do
                    if c:IsA("TextLabel") or c:IsA("TextBox") or c:IsA("TextButton") then
                        c.TextSize = TEXT
                    end
                end
            elseif sz == UDim2.new(1, -4, 0, 13) then
                d.Size = UDim2.new(1, -4, 0, SLIDER)
                for _, c in ipairs(d:GetDescendants()) do
                    if c:IsA("TextLabel") then c.TextSize = 16 end
                end
            end
        end
    end

    for _, box in ipairs({
        FarmBox, PlayerBox, WalkBox, FlyBox, TPBox, MainESP, EnemyESP, ESPSettings, LocalTab, EnemyTab,
        Crosshair, RenderTab, WorldTab, UIGroup, ColorBox, CursorBox,
    }) do
        pcall(function() box:Resize() end)
    end
end
pcall(enlargeControls)

--==================================================
-- ฟังก์ชันการทำงาน
--==================================================
local connections, cleanups = {}, {}
local function connect(signal, fn)
    local c = signal:Connect(fn)
    table.insert(connections, c)
    return c
end

--------------------------------------------------
-- Crosshair (ใช้ Drawing API)
--------------------------------------------------
local lines = {}
for i = 1, 4 do
    local l = Drawing.new("Line")
    l.Thickness = 1.5
    l.Visible = false
    lines[i] = l
end
local dot = Drawing.new("Circle")
dot.Radius = 2
dot.Filled = true
dot.NumSides = 16
dot.Visible = false

connect(RunService.RenderStepped, function()
    if not Toggles.EnableCrosshair.Value then
        for _, l in ipairs(lines) do l.Visible = false end
        dot.Visible = false
        return
    end

    local center = Toggles.AttachToMouse.Value
        and UserInputService:GetMouseLocation()
        or (Camera.ViewportSize / 2)

    local size  = Options.CrosshairSize.Value
    local gap   = Options.CrosshairSpacing.Value
    local color = Options.CrosshairColor.Value

    local dirs = { Vector2.new(0, -1), Vector2.new(0, 1), Vector2.new(-1, 0), Vector2.new(1, 0) }
    for i, d in ipairs(dirs) do
        local l = lines[i]
        l.From = center + d * gap
        l.To   = center + d * (gap + size)
        l.Color = color
        l.Visible = size > 0
    end

    dot.Position = center
    dot.Color = color
    dot.Visible = Toggles.ShowCrosshairDot.Value
end)

table.insert(cleanups, function()
    for _, l in ipairs(lines) do l:Remove() end
    dot:Remove()
end)

--------------------------------------------------
-- Color Correction + Bloom (Lighting)
--------------------------------------------------
local cc = Instance.new("ColorCorrectionEffect")
cc.Name = "UI_ColorCorrection"
cc.Parent = Lighting

local bloom = Instance.new("BloomEffect")
bloom.Name = "UI_Bloom"
bloom.Parent = Lighting

local function updateRender()
    cc.Enabled = Toggles.ColorCorrection.Value
    cc.Brightness = Options.Brightness.Value / 100
    cc.Contrast   = Options.Contrast.Value / 100
    cc.Saturation = Options.Saturation.Value / 100
    cc.TintColor  = Options.ColorCorrectionColor.Value

    bloom.Enabled   = Toggles.Bloom.Value
    bloom.Intensity = Options.BloomIntensity.Value / 10
    bloom.Size      = Options.BloomSize.Value
    bloom.Threshold = Options.BloomThreshold.Value / 10
end

for _, id in ipairs({ "ColorCorrection", "Bloom" }) do
    Toggles[id]:OnChanged(updateRender)
end
for _, id in ipairs({ "Brightness", "Contrast", "Saturation", "ColorCorrectionColor",
                      "BloomIntensity", "BloomSize", "BloomThreshold" }) do
    Options[id]:OnChanged(updateRender)
end
updateRender()

table.insert(cleanups, function()
    cc:Destroy()
    bloom:Destroy()
end)

--------------------------------------------------
-- Gun Chams / Hand Chams (viewmodel ของตัวเองบน Camera)
--------------------------------------------------
local original = setmetatable({}, { __mode = "k" })

local function isHandPart(part)
    local m = part:FindFirstAncestorWhichIsA("Model")
    while m do
        if m.Name:lower():find("arm") or m.Name:lower():find("hand") then return true end
        m = m:FindFirstAncestorWhichIsA("Model")
    end
    return false
end

local function paint(part, enabled, color, transparency)
    if enabled then
        if not original[part] then
            original[part] = { part.Material, part.Color, part.Transparency }
        end
        part.Material = Enum.Material.ForceField
        part.Color = color
        part.Transparency = transparency
    elseif original[part] then
        local o = original[part]
        part.Material, part.Color, part.Transparency = o[1], o[2], o[3]
        original[part] = nil
    end
end

local chamAcc = 0
connect(RunService.RenderStepped, function(dt)
    chamAcc += dt
    if chamAcc < 0.25 then return end   -- เดิมไล่ทุกชิ้นส่วนบนกล้องทุกเฟรม ทำให้เกมหน่วง
    chamAcc = 0
    for _, obj in ipairs(Camera:GetDescendants()) do
        if obj:IsA("BasePart") and obj.Name ~= "HumanoidRootPart" then
            if isHandPart(obj) then
                paint(obj, Toggles.HandChams.Value,
                    Options.HandChamsColor.Value, Options.HandChamsTransparency.Value / 100)
            else
                paint(obj, Toggles.GunChams.Value,
                    Options.GunChamsColor.Value, Options.GunChamsTransparency.Value / 100)
            end
        end
    end
end)

table.insert(cleanups, function()
    for part, o in pairs(original) do
        if part and part.Parent then
            part.Material, part.Color, part.Transparency = o[1], o[2], o[3]
        end
    end
end)

--------------------------------------------------
-- Visualize LocalPlayer (Highlight บนตัวละครตัวเอง)
--------------------------------------------------
local hl = Instance.new("Highlight")
hl.Name = "UI_LocalHighlight"
hl.DepthMode = Enum.HighlightDepthMode.Occluded
hl.OutlineTransparency = 1

connect(RunService.RenderStepped, function()
    local char = LocalPlayer.Character
    if Toggles.VisualizeLocalPlayer.Value and char then
        hl.Adornee = char
        hl.Parent = char
        hl.FillColor = Options.VisualizeLocalPlayerColor.Value
        hl.FillTransparency = Options.LocalPlayerTransparency.Value / 100
        hl.Enabled = true
    else
        hl.Enabled = false
    end
end)
table.insert(cleanups, function() hl:Destroy() end)

--------------------------------------------------
-- บินเก็บของ (แท็บ หน้าหลัก)
--  - ของในเกมคือโมเดลที่มีแท็ก "Loot" และมีพาร์ท "Border" เกมนับว่าเก็บเมื่อตัวละครแตะ Border
--    (เกมนี้ฝั่งฆาตกรจะไม่มีของให้เก็บ จึงทำงานเฉพาะตอนเป็นผู้รอดชีวิต)
--  - บินตรงไปหา Border ของที่ใกล้ที่สุดด้วยความเร็วที่เลือก ทะลุกำแพงได้ (ปิดการชนชั่วคราว)
--    พอเก็บแล้วไปชิ้นถัดไปทันที ถ้าถึงแล้วเก็บไม่ติดเกิน 1.2 วิ จะข้ามชิ้นนั้น 8 วิ
--  - ไม่บินตอนล้ม / ติดกับดัก / โดนอุ้ม และคืนค่าการชนให้เองเมื่อปิดปุ่มหรือไม่มีของเหลือ
--  - ถ้าใช้กับเกมอื่นที่ของไม่ได้ใช้แท็ก "Loot" ต้องแก้ GetTagged("Loot") และชื่อพาร์ท "Border"
--------------------------------------------------
do
    local CollectionService = game:GetService("CollectionService")

    local target                -- Border ของที่กำลังบินไปหา
    local arrivedAt             -- เวลาที่ไปถึงเป้าหมาย (รอให้เกมนับว่าเก็บแล้ว)
    local skip = {}             -- [Border] = เวลาที่ลองใหม่ได้
    local savedCollide = {}     -- [BasePart] = ค่า CanCollide เดิม
    local noclipOn = false

    local function flySpeed()
        local v = Options.FlyLootSpeed and Options.FlyLootSpeed.Value
        return tonumber(tostring(v):match("%d+")) or 100
    end

    local function lootValid(border)
        if not border or not border.Parent then return false end
        local loot = border.Parent
        return loot:IsDescendantOf(workspace) and not loot:GetAttribute("CollectedLocally")
    end

    local function pickTarget(root)
        local best, bestDist
        for _, loot in ipairs(CollectionService:GetTagged("Loot")) do
            if loot:IsA("Model") and loot:IsDescendantOf(workspace)
                and not loot:GetAttribute("CollectedLocally") then
                local border = loot:FindFirstChild("Border")
                if border and border:IsA("BasePart") and (skip[border] or 0) <= os.clock() then
                    local d = (border.Position - root.Position).Magnitude
                    if not bestDist or d < bestDist then
                        best, bestDist = border, d
                    end
                end
            end
        end
        return best
    end

    local function setNoclip(char, on)
        if on then
            if not char then return end
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") then
                    if savedCollide[part] == nil then savedCollide[part] = part.CanCollide end
                    part.CanCollide = false
                end
            end
            noclipOn = true
        elseif noclipOn then
            for part, was in pairs(savedCollide) do
                if part and part.Parent then part.CanCollide = was end
                savedCollide[part] = nil
            end
            noclipOn = false
        end
    end

    connect(RunService.Heartbeat, function(dt)
        dt = math.min(dt, 0.1)   -- กันกระโดดไกลตอนเฟรมสะดุด

        local char = LocalPlayer.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local hum  = char and char:FindFirstChildOfClass("Humanoid")

        local active = Toggles.FlyLoot.Value
            and root and hum and hum.Health > 0
            and LocalPlayer:GetAttribute("TeamID") ~= "Killer"
            and not LocalPlayer:GetAttribute("Downed")
            and not LocalPlayer:GetAttribute("IsTrapped")
            and not LocalPlayer:GetAttribute("HeldByPlayer")

        if not active then
            target, arrivedAt = nil, nil
            setNoclip(char, false)
            return
        end

        if target and not lootValid(target) then
            target, arrivedAt = nil, nil
        end
        if not target then
            target = pickTarget(root)
            arrivedAt = nil
            if not target then
                setNoclip(char, false)   -- ไม่มีของเหลือ: คืนการชนกันตกพื้น
                return
            end
        end

        setNoclip(char, true)

        local pos = target.Position
        local delta = pos - root.Position
        local dist = delta.Magnitude
        local step = flySpeed() * dt
        local keepRot = root.CFrame - root.CFrame.Position

        if dist <= math.max(step, 1.5) then
            -- ถึงแล้ว: วางทับ Border เพื่อให้เกมนับว่าแตะ
            root.CFrame = CFrame.new(pos) * keepRot
            root.AssemblyLinearVelocity = Vector3.zero
            if not arrivedAt then
                arrivedAt = os.clock()
                if firetouchinterest then
                    pcall(function()
                        firetouchinterest(root, target, 0)
                        firetouchinterest(root, target, 1)
                    end)
                end
            elseif os.clock() - arrivedAt > 1.2 then
                skip[target] = os.clock() + 8   -- เก็บไม่ติด ข้ามไปก่อน
                target, arrivedAt = nil, nil
            end
        else
            root.CFrame = CFrame.new(root.Position + delta.Unit * step) * keepRot
            root.AssemblyLinearVelocity = Vector3.zero   -- ไม่ให้แรงโน้มถ่วงดึงลง
            arrivedAt = nil
        end
    end)

    table.insert(cleanups, function()
        setNoclip(LocalPlayer.Character, false)
    end)
end

--------------------------------------------------
-- มอง (ESP บทบาทผู้เล่น) : ไฮไลท์ทะลุกำแพงตามบทบาท
--  - บทบาทอ่านจาก Attribute "TeamID" ของผู้เล่น (Killer / Survivor) และ "Downed" ของคนล้ม
--  - นักฆ่า = แดง / ผู้รอดชีวิต = น้ำเงิน / คนล้ม = เหลือง
--  - คนที่ไม่ได้อยู่ในรอบ (ล็อบบี้) และคนที่หนีออกจากแมพแล้ว จะไม่มีไฮไลท์
--  - ไฮไลท์วางในที่ซ่อนของตัวรันสคริปต์ ปิดปุ่มแล้วลบหมดทันที
--------------------------------------------------
do
    local ROLE_COLORS = {
        Killer   = Color3.fromRGB(255, 40, 40),
        Survivor = Color3.fromRGB(40, 110, 255),
        Downed   = Color3.fromRGB(255, 215, 40),
    }
    local folder
    local highlights = {}   -- [Player] = Highlight
    local acc = 0

    local function getFolder()
        if folder and folder.Parent then return folder end
        local f = Instance.new("Folder")
        f.Name = "DragonRoleESP"
        local ok = pcall(function()
            f.Parent = (gethui and gethui()) or game:GetService("CoreGui")
        end)
        if not ok or not f.Parent then
            f.Parent = LocalPlayer:WaitForChild("PlayerGui")
        end
        folder = f
        return f
    end

    local function clear(p)
        local h = highlights[p]
        highlights[p] = nil
        if h then pcall(function() h:Destroy() end) end
    end

    local function clearAll()
        for p in pairs(highlights) do
            clear(p)
        end
        if folder then
            pcall(function() folder:Destroy() end)
            folder = nil
        end
    end

    local function roleOf(p)
        local team = p:GetAttribute("TeamID") or (p.Team and p.Team.Name)
        if team == "Killer" then return "Killer" end
        if team == "Survivor" then
            if p:GetAttribute("Escaped") then return nil end
            if p:GetAttribute("Downed") then return "Downed" end
            return "Survivor"
        end
        return nil
    end

    connect(RunService.Heartbeat, function(dt)
        acc += dt
        if acc < 0.2 then return end
        acc = 0

        if not Toggles.RoleESP.Value then
            if next(highlights) or folder then clearAll() end
            return
        end

        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer then
                local char = p.Character
                local role = char and char.Parent and roleOf(p)
                if role then
                    local h = highlights[p]
                    if not h or not h.Parent then
                        h = Instance.new("Highlight")
                        h.Name = "RoleESP"
                        h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                        h.FillTransparency = 0.5
                        h.OutlineTransparency = 0
                        h.Parent = getFolder()
                        highlights[p] = h
                    end
                    if h.Adornee ~= char then h.Adornee = char end   -- ตัวละครใหม่ (รีสปอน)
                    local c = ROLE_COLORS[role]
                    h.FillColor = c
                    h.OutlineColor = c
                else
                    clear(p)
                end
            end
        end

        for p in pairs(highlights) do
            if not p.Parent then clear(p) end   -- คนที่ออกจากเกมไปแล้ว
        end
    end)

    table.insert(cleanups, clearAll)
end

--------------------------------------------------
-- มองชื่อผู้เล่น : ชื่อเหนือหัวทะลุกำแพง สีตามบทบาท
--  - ผู้รอดชีวิต = น้ำเงิน / นักฆ่า = แดง (อ่านจาก Attribute "TeamID" ของผู้เล่น)
--  - คนที่ไม่ได้อยู่ในรอบ (ล็อบบี้) และคนที่หนีออกจากแมพแล้ว จะไม่มีป้ายชื่อ
--  - ป้ายวางในที่ซ่อนของตัวรันสคริปต์ ปิดปุ่มแล้วลบหมดทันที
--------------------------------------------------
do
    local NAME_COLORS = {
        Killer   = Color3.fromRGB(255, 40, 40),
        Survivor = Color3.fromRGB(40, 110, 255),
    }
    local folder
    local guis = {}   -- [Player] = { gui, label }
    local acc = 0

    local function getFolder()
        if folder and folder.Parent then return folder end
        local f = Instance.new("Folder")
        f.Name = "DragonNameESP"
        local ok = pcall(function()
            f.Parent = (gethui and gethui()) or game:GetService("CoreGui")
        end)
        if not ok or not f.Parent then
            f.Parent = LocalPlayer:WaitForChild("PlayerGui")
        end
        folder = f
        return f
    end

    local function makeGui()
        local gui = Instance.new("BillboardGui")
        gui.Name = "RoleName"
        gui.AlwaysOnTop = true
        gui.Size = UDim2.fromOffset(180, 28)
        gui.StudsOffset = Vector3.new(0, 3, 0)
        gui.MaxDistance = 2000
        local label = Instance.new("TextLabel")
        label.Name = "Label"
        label.BackgroundTransparency = 1
        label.Size = UDim2.fromScale(1, 1)
        label.Font = Enum.Font.SourceSansBold
        label.TextSize = 18
        label.TextStrokeTransparency = 0
        label.Parent = gui
        gui.Parent = getFolder()
        return { gui = gui, label = label }
    end

    local function clear(p)
        local d = guis[p]
        guis[p] = nil
        if d and d.gui then pcall(function() d.gui:Destroy() end) end
    end

    local function clearAll()
        for p in pairs(guis) do
            clear(p)
        end
        if folder then
            pcall(function() folder:Destroy() end)
            folder = nil
        end
    end

    local function roleOf(p)
        local team = p:GetAttribute("TeamID") or (p.Team and p.Team.Name)
        if team == "Killer" then return "Killer" end
        if team == "Survivor" and not p:GetAttribute("Escaped") then return "Survivor" end
        return nil
    end

    connect(RunService.Heartbeat, function(dt)
        acc += dt
        if acc < 0.2 then return end
        acc = 0

        if not Toggles.NameRoleESP.Value then
            if next(guis) or folder then clearAll() end
            return
        end

        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer then
                local char = p.Character
                local adornee = char and (char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart"))
                local role = adornee and roleOf(p)
                if role then
                    local d = guis[p]
                    if not d or not d.gui.Parent then
                        d = makeGui()
                        guis[p] = d
                    end
                    if d.gui.Adornee ~= adornee then d.gui.Adornee = adornee end   -- ตัวละครใหม่ (รีสปอน)
                    d.label.Text = p.DisplayName
                    d.label.TextColor3 = NAME_COLORS[role]
                else
                    clear(p)
                end
            end
        end

        for p in pairs(guis) do
            if not p.Parent then clear(p) end   -- คนที่ออกจากเกมไปแล้ว
        end
    end)

    table.insert(cleanups, clearAll)
end

--------------------------------------------------
-- วิ่งเร็ว (แท็บ หน้าหลัก > ผู้เล่น)
--  - เกมตั้ง Humanoid.WalkSpeed จากฝั่งเครื่องเราเอง (ตอนคลาน/ฟื้น) จึงตั้งซ้ำทุกเฟรมตอนเปิดเพื่อกันถูกเขียนทับ
--  - ค่าที่พิมพ์ถูกจำกัดที่ 1-1000 ถ้าพิมพ์ผิด/ว่าง ใช้ค่าล่าสุดที่ถูกต้อง
--  - ปิดปุ่มแล้วคืนความเร็วเดิม (ค่าจาก Attribute "WalkSpeed" ของเกม หรือค่าที่จำไว้ตอนเปิด)
--------------------------------------------------
do
    local lastValid = 50
    local appliedHum, savedSpeed

    local function targetSpeed()
        local n = tonumber(Options.SpeedValue and Options.SpeedValue.Value)
        if n then lastValid = math.clamp(n, 1, 1000) end
        return lastValid
    end

    local function restore()
        if appliedHum and appliedHum.Parent then
            local base = LocalPlayer:GetAttribute("WalkSpeed")
            if type(base) ~= "number" then base = savedSpeed end
            if type(base) ~= "number" then base = 16 end
            appliedHum.WalkSpeed = base
        end
        appliedHum, savedSpeed = nil, nil
    end

    connect(RunService.Heartbeat, function()
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local on = Toggles.SpeedHack.Value and hum and hum.Health > 0

        if not on then
            if appliedHum then restore() end
            return
        end

        if appliedHum ~= hum then
            if appliedHum then restore() end      -- ตัวละครใหม่ (รีสปอน)
            appliedHum, savedSpeed = hum, hum.WalkSpeed
        end

        local v = targetSpeed()
        if hum.WalkSpeed ~= v then hum.WalkSpeed = v end
    end)

    table.insert(cleanups, restore)
end

--------------------------------------------------
-- เดินทะลุ (แท็บ หน้าหลัก > เดินทะลุ)
--  - ปิดการชน (CanCollide) ของทุกชิ้นส่วนตัวละครทุกเฟรมฟิสิกส์ (Stepped) เพราะเกม/Humanoid ชอบเปิดคืน
--  - จำค่าเดิมของแต่ละชิ้นไว้ ปิดปุ่มแล้วคืนให้เหมือนเดิม ไม่ใช่เปิดชนทุกชิ้นมั่ว ๆ
--  - ยังยืนบนพื้นได้ปกติ (Humanoid ตรวจพื้นด้วยการยิงเรย์ ไม่ได้ใช้การชนของตัวละคร)
--------------------------------------------------
do
    local saved = {}      -- [BasePart] = CanCollide เดิม
    local active = false

    local function restore()
        for part, was in pairs(saved) do
            if part and part.Parent then part.CanCollide = was end
            saved[part] = nil
        end
        active = false
    end

    connect(RunService.Stepped, function()
        local char = LocalPlayer.Character
        if Toggles.WalkThrough.Value and char then
            active = true
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") then
                    if saved[part] == nil then saved[part] = part.CanCollide end
                    if part.CanCollide then part.CanCollide = false end
                end
            end
        elseif active then
            restore()
        end
    end)

    table.insert(cleanups, restore)
end

--------------------------------------------------
-- กระโดด×2 (แท็บ หน้าหลัก > ผู้เล่น)
--  - เกมคุมการกระโดดเองทั้งหมด (ตั้ง JumpHeight ตอนกดกระโดด) และเปิดสองครั้งให้เฉพาะคนที่มี Gamepass
--    จึงทำกระโดดครั้งที่สองของเราเอง: กดกระโดดตอนอยู่กลางอากาศ -> ดันตัวขึ้นด้วยความสูง 7.2 (ค่าเดียวกับกระโดดที่สองของเกม)
--  - ใช้ได้ 1 ครั้งต่อการลอย แตะพื้นแล้วได้ใหม่ / ไม่ทำงานตอนคลาน ล้ม ติดกับดัก โดนอุ้ม
--  - กระโดดครั้งที่ 2 เล่นท่าตีลังกา (front_flip) เหมือนที่เกมทำ
--  - ถ้าเกมเปิดกระโดดสองครั้งให้อยู่แล้ว (Settings.double_jump) จะปล่อยให้ระบบของเกมทำ ไม่ซ้อนเป็นสามครั้ง
--------------------------------------------------
do
    local DOUBLE_JUMP_HEIGHT = 7.2
    local extraReady = true
    local lastGround = os.clock()

    local function gameHasDoubleJump()
        local ok, v = pcall(function()
            local s = LocalPlayer:FindFirstChild("Settings")
            return s and s:GetAttribute("double_jump")
        end)
        return ok and v and true or false
    end

    local function getParts()
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local root = char and char:FindFirstChild("HumanoidRootPart")
        return hum, root
    end

    -- ท่าตีลังกาหน้า: เกมเล่นแอนิเมชัน ReplicatedStorage.Assets.Animations.front_flip ตอนกระโดดครั้งที่ 2
    -- (โหลดผ่าน Animator ของตัวละครแล้วเก็บไว้ใช้ซ้ำ โหลดใหม่เมื่อเปลี่ยนตัวละคร)
    local flipTrack, flipChar
    local function playFlip(hum)
        pcall(function()
            local char = hum.Parent
            if not flipTrack or flipChar ~= char then
                local assets = game:GetService("ReplicatedStorage"):FindFirstChild("Assets")
                local anims = assets and assets:FindFirstChild("Animations")
                local anim = anims and anims:FindFirstChild("front_flip")
                local animator = hum:FindFirstChildOfClass("Animator")
                if not anim or not animator then return end
                flipTrack = animator:LoadAnimation(anim)
                flipChar = char
            end
            flipTrack:Play()
        end)
    end

    connect(RunService.Heartbeat, function()
        local hum = getParts()
        if hum and hum.Health > 0 and hum.FloorMaterial ~= Enum.Material.Air then
            extraReady = true
            lastGround = os.clock()
        end
    end)

    connect(UserInputService.JumpRequest, function()
        if not Toggles.DoubleJump.Value then return end

        local hum, root = getParts()
        if not hum or not root or hum.Health <= 0 then return end
        if gameHasDoubleJump() then return end
        if LocalPlayer:GetAttribute("Crawling") or LocalPlayer:GetAttribute("Downed")
            or LocalPlayer:GetAttribute("IsTrapped") or LocalPlayer:GetAttribute("HeldByPlayer") then
            return
        end

        local state = hum:GetState()
        if state ~= Enum.HumanoidStateType.Freefall and state ~= Enum.HumanoidStateType.Jumping then return end
        if hum.FloorMaterial ~= Enum.Material.Air then return end
        if not extraReady or os.clock() - lastGround < 0.15 then return end

        extraReady = false
        local v = root.AssemblyLinearVelocity
        root.AssemblyLinearVelocity = Vector3.new(v.X, math.sqrt(2 * workspace.Gravity * DOUBLE_JUMP_HEIGHT), v.Z)
        playFlip(hum)   -- ตีลังกาเหมือนกระโดดครั้งที่ 2 ของเกม
    end)
end

--------------------------------------------------
-- บิน (แท็บ หน้าหลัก > บิน)
--  - ทิศบิน = ทิศที่กล้องหัน x ทิศที่ดันจอยเดิน (ดันหน้า = บินไปทางที่กล้องมอง รวมก้ม/เงย, ดันข้าง = เลื่อนข้าง)
--  - กดปุ่มกระโดดค้าง (หรือ Space) = พุ่งขึ้น / Ctrl ซ้าย = ลง / ปล่อยจอยแล้วลอยนิ่ง
--  - เลื่อนตัวด้วย CFrame ทุกเฟรม ตั้งความเร็วฟิสิกส์เป็น 0 เพื่อไม่ให้แรงโน้มถ่วงดึง (วิธีเดียวกับบินเก็บของ)
--  - เปิด PlatformStand ระหว่างบิน กันตัวละครเดินซ้อนกับการบิน ปิดปุ่มแล้วคืนค่าให้เอง
--  - ไม่ทำงานตอนล้ม / ติดกับดัก / โดนอุ้ม และไม่ทำงานซ้อนตอนเปิด "บินเก็บของอัตโนมัติ"
--------------------------------------------------
do
    local lastValid = 60
    local flyingHum

    local function flySpeedValue()
        local n = tonumber(Options.FlySpeedValue and Options.FlySpeedValue.Value)
        if n then lastValid = math.clamp(n, 1, 1000) end
        return lastValid
    end

    local function stopFlying()
        if flyingHum and flyingHum.Parent then
            flyingHum.PlatformStand = false
        end
        flyingHum = nil
    end

    connect(RunService.Heartbeat, function(dt)
        dt = math.min(dt, 0.1)

        local char = LocalPlayer.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local hum  = char and char:FindFirstChildOfClass("Humanoid")

        local active = Toggles.FlyMode.Value
            and root and hum and hum.Health > 0
            and not Toggles.FlyLoot.Value
            and not LocalPlayer:GetAttribute("Downed")
            and not LocalPlayer:GetAttribute("IsTrapped")
            and not LocalPlayer:GetAttribute("HeldByPlayer")

        if not active then
            if flyingHum then stopFlying() end
            return
        end

        if flyingHum ~= hum then
            if flyingHum then stopFlying() end     -- ตัวละครใหม่ (รีสปอน)
            flyingHum = hum
        end
        hum.PlatformStand = true

        local cam = workspace.CurrentCamera
        local look = cam.CFrame.LookVector
        local right = cam.CFrame.RightVector
        local dir = Vector3.zero

        local md = hum.MoveDirection
        if md.Magnitude > 0.05 then
            local flatLook = Vector3.new(look.X, 0, look.Z)
            local flatRight = Vector3.new(right.X, 0, right.Z)
            if flatLook.Magnitude > 0.01 and flatRight.Magnitude > 0.01 then
                local fwd  = md:Dot(flatLook.Unit)
                local side = md:Dot(flatRight.Unit)
                dir = look * fwd + right * side
            end
        end

        if hum.Jump or UserInputService:IsKeyDown(Enum.KeyCode.Space) then
            dir += Vector3.new(0, 1, 0)
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
            dir -= Vector3.new(0, 1, 0)
        end

        if dir.Magnitude > 1 then dir = dir.Unit end

        local keepRot = root.CFrame - root.CFrame.Position
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
        if dir.Magnitude > 0.01 then
            root.CFrame = CFrame.new(root.Position + dir * flySpeedValue() * dt) * keepRot
        end
    end)

    table.insert(cleanups, stopFlying)
end

--------------------------------------------------
-- มองทางออก (แท็บ หน้าหลัก > ESP > มองทางออก)
--  - ประตูทางออกของเกมคือโมเดลที่มีแท็ก "Exit" ใส่ไฮไลท์สีขาวมองทะลุกำแพง
--  - ถ้าประตูยังไม่โหลดในฉาก (ไกลมาก) จะไปปรากฏเองตอนโหลดเสร็จ
--------------------------------------------------
do
    local CollectionService = game:GetService("CollectionService")
    local folder
    local highlights = {}   -- [Instance] = Highlight
    local acc = 0

    local function getFolder()
        if folder and folder.Parent then return folder end
        local f = Instance.new("Folder")
        f.Name = "DragonExitESP"
        local ok = pcall(function()
            f.Parent = (gethui and gethui()) or game:GetService("CoreGui")
        end)
        if not ok or not f.Parent then
            f.Parent = LocalPlayer:WaitForChild("PlayerGui")
        end
        folder = f
        return f
    end

    local function clearAll()
        for m, h in pairs(highlights) do
            highlights[m] = nil
            pcall(function() h:Destroy() end)
        end
        if folder then
            pcall(function() folder:Destroy() end)
            folder = nil
        end
    end

    connect(RunService.Heartbeat, function(dt)
        acc += dt
        if acc < 0.5 then return end
        acc = 0

        if not Toggles.ExitESP.Value then
            if next(highlights) or folder then clearAll() end
            return
        end

        local seen = {}
        for _, m in ipairs(CollectionService:GetTagged("Exit")) do
            if m.Parent then
                seen[m] = true
                local h = highlights[m]
                if not h or not h.Parent then
                    h = Instance.new("Highlight")
                    h.Name = "ExitESP"
                    h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    h.FillColor = Color3.fromRGB(255, 255, 255)
                    h.OutlineColor = Color3.fromRGB(255, 255, 255)
                    h.FillTransparency = 0.5
                    h.OutlineTransparency = 0
                    h.Parent = getFolder()
                    highlights[m] = h
                end
                if h.Adornee ~= m then h.Adornee = m end
            end
        end
        for m, h in pairs(highlights) do
            if not seen[m] then
                highlights[m] = nil
                pcall(function() h:Destroy() end)
            end
        end
    end)

    table.insert(cleanups, clearAll)
end

--------------------------------------------------
-- วาปออกประตู (แท็บ เทเลพอร์ต)
--  - ประตูทางออก = โมเดลแท็ก "Exit" เกมตั้ง attribute "Open" = true เมื่อประตูเปิด
--  - ติ๊กแล้วคอยดู พอมีประตูเปิดจะวาปไปที่พาร์ท Trigger ของประตู (จุดที่แตะแล้วหนีออกจากแมพ)
--    แล้วค้างอยู่ตรงนั้นสั้นๆ เพื่อให้เกมนับว่าแตะ จนกว่าจะหนีสำเร็จ (attribute "Escaped")
--  - เลือกประตูที่ไกลนักฆ่าที่สุด (ไม่มีนักฆ่า = ประตูที่ใกล้ตัวเรา)
--  - ใช้ได้เฉพาะตอนเป็นผู้รอดชีวิต และยังไม่ได้หนี
--------------------------------------------------
do
    local CollectionService = game:GetService("CollectionService")
    local escapeOn, escapeToken = false, 0

    local function note(msg)
        pcall(function() Library:Notify(msg, 4) end)
    end

    local function myRoot()
        local c = LocalPlayer.Character
        local h = c and c:FindFirstChildOfClass("Humanoid")
        local r = c and c:FindFirstChild("HumanoidRootPart")
        if r and h and h.Health > 0 then return r end
    end

    local function isKiller(p)
        return (p:GetAttribute("TeamID") or (p.Team and p.Team.Name)) == "Killer"
    end

    local function killerPositions()
        local list = {}
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer and isKiller(p) then
                local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
                if r then table.insert(list, r.Position) end
            end
        end
        return list
    end

    -- ประตูที่เปิดแล้ว -> Trigger ที่ดีที่สุด
    local function bestOpenTrigger(me)
        local killers = killerPositions()
        local best, bestScore
        for _, m in ipairs(CollectionService:GetTagged("Exit")) do
            if m:GetAttribute("Open") then
                local t = m:FindFirstChild("Trigger", true)
                if t and t:IsA("BasePart") then
                    local score
                    if #killers > 0 then
                        score = math.huge
                        for _, kp in ipairs(killers) do score = math.min(score, (kp - t.Position).Magnitude) end
                    else
                        score = -(me.Position - t.Position).Magnitude
                    end
                    if not bestScore or score > bestScore then best, bestScore = t, score end
                end
            end
        end
        return best
    end

    local function escapeNow(trigger)
        -- วาปไปที่ Trigger ซ้ำหลายเฟรม + สั่งแตะ เผื่อเกมเช็กตำแหน่ง/การแตะ
        for _ = 1, 20 do
            local r = myRoot()
            if not r or LocalPlayer:GetAttribute("Escaped") then return end
            r.AssemblyLinearVelocity = Vector3.zero
            r.AssemblyAngularVelocity = Vector3.zero
            local cf = CFrame.new(trigger.Position) * (r.CFrame - r.CFrame.Position)
            pcall(function() r.Parent:PivotTo(cf) end)
            r.CFrame = cf
            if firetouchinterest then
                pcall(function() firetouchinterest(r, trigger, 0) end)
                pcall(function() firetouchinterest(r, trigger, 1) end)
            end
            RunService.Heartbeat:Wait()
        end
    end

    _G.__DragonEscapeSet = function(state)
        escapeOn = state and true or false
        escapeToken += 1
        local token = escapeToken
        if not escapeOn then return end
        task.spawn(function()
            local waitedNote = false
            while escapeOn and token == escapeToken do
                local r = myRoot()
                if r and not isKiller(LocalPlayer) and not LocalPlayer:GetAttribute("Escaped") then
                    local t = bestOpenTrigger(r)
                    if t then
                        note("ประตูเปิดแล้ว วาปออก")
                        escapeNow(t)
                        waitedNote = false
                        task.wait(1)
                    elseif not waitedNote then
                        waitedNote = true
                        note("รอประตูทางออกเปิด...")
                    end
                end
                task.wait(0.3)
            end
        end)
    end

    table.insert(cleanups, function()
        escapeOn = false
        escapeToken += 1
        _G.__DragonEscapeSet = nil
    end)
end

--------------------------------------------------
-- สี UI + สายรุ้ง
--  - ตั้งค่าผ่าน Library.*Color แล้วสั่ง UpdateColorsUsingRegistry (วิธีเดียวกับ ThemeManager ของ Linoria)
--  - สายรุ้งอัปเดตประมาณ 20 ครั้ง/วินาที เพื่อไม่ให้เครื่องหน่วง
--------------------------------------------------
local function rainbowColor(sat, val, offset)
    local speed = Options.RainbowSpeed and Options.RainbowSpeed.Value or 5
    return Color3.fromHSV(((os.clock() * speed * 0.05) + (offset or 0)) % 1, sat, val)
end

function applyUIColors()
    for i, def in ipairs(UI_COLOR_DEFS) do
        local rb = Toggles["UIRainbow_" .. def.key]
        if rb and rb.Value then
            Library[def.prop] = rainbowColor(def.sat, def.val, (i - 1) * 0.12)
        else
            Library[def.prop] = Options["UIColor_" .. def.key].Value
        end
    end
    pcall(function()
        Library.AccentColorDark = Library:GetDarkerColor(Library.AccentColor)
    end)
    Library:UpdateColorsUsingRegistry()
end

for _, def in ipairs(UI_COLOR_DEFS) do
    Options["UIColor_" .. def.key]:OnChanged(applyUIColors)
    Toggles["UIRainbow_" .. def.key]:OnChanged(applyUIColors)
end

local rainbowAcc = 0
connect(RunService.RenderStepped, function(dt)
    rainbowAcc += dt
    if rainbowAcc < 0.05 then return end
    rainbowAcc = 0
    for _, def in ipairs(UI_COLOR_DEFS) do
        if Toggles["UIRainbow_" .. def.key].Value then
            applyUIColors()
            return
        end
    end
end)

--------------------------------------------------
-- สีเคอร์เซอร์เมาส์ (สามเหลี่ยมตอนเปิดเมนู)
--  - ปกติแพตช์ซอร์ส Linoria ให้ใช้สีที่เราตั้ง ถ้าแพตช์ไม่ติด (ซอร์สเปลี่ยน) จะวาดเคอร์เซอร์เองแทน
--------------------------------------------------
do
    local ownCursor
    if not env.__DragonCursorPatched then
        pcall(function() Library.ShowCustomCursor = false end)
        ownCursor = Drawing.new("Triangle")
        ownCursor.Filled = true
        ownCursor.Thickness = 1
        ownCursor.Visible = false
        table.insert(cleanups, function() ownCursor:Remove() end)
    end

    connect(RunService.RenderStepped, function()
        local c
        if Toggles.CursorRainbow.Value then
            c = rainbowColor(1, 1, 0)
        else
            c = Options.CursorColor.Value
        end
        env.__DragonCursorValue = c

        if ownCursor then
            local show = Window.Holder and Window.Holder.Visible
            ownCursor.Visible = show and true or false
            if show then
                local m = UserInputService:GetMouseLocation()
                ownCursor.Color = c
                ownCursor.PointA = Vector2.new(m.X, m.Y)
                ownCursor.PointB = Vector2.new(m.X + 16, m.Y + 6)
                ownCursor.PointC = Vector2.new(m.X + 6, m.Y + 16)
            end
        end
    end)

    table.insert(cleanups, function() env.__DragonCursorValue = nil end)
end

--------------------------------------------------
-- แตะ 3 นิ้ว 2 ครั้ง เพื่อเปิด/ปิดเมนู (มือถือ)
--   ใช้ท่าเดียวกันทั้งเปิดและปิด
--------------------------------------------------
local REQUIRED_FINGERS = 3
local REQUIRED_TAPS    = 2     -- ตั้งเป็น 1 ถ้าอยากแตะครั้งเดียว
local TAP_GAP          = 1.5   -- แตะครั้งที่ 2 ต้องตามมาภายในกี่วินาที
local FINGER_WINDOW    = 0.35  -- 3 นิ้วต้องแตะลงมาภายในกี่วินาที (กันนิ้วที่ค้างจอยอยู่/นิ้วค้างเก่านับรวม)

local touches, armed = {}, true
local tapCount, lastTap = 0, 0

-- นับเฉพาะนิ้วที่เพิ่งแตะลงมาพร้อมกัน ไม่นับนิ้วที่ค้างอยู่ก่อน (เช่นนิ้วที่คุมจอยเดิน)
local function recentCount(now)
    local n = 0
    for input, t in pairs(touches) do
        if input.UserInputState == Enum.UserInputState.End
            or input.UserInputState == Enum.UserInputState.Cancel then
            touches[input] = nil
        elseif now - t <= FINGER_WINDOW then
            n += 1
        end
    end
    return n
end

connect(UserInputService.InputBegan, function(input)
    if input.UserInputType ~= Enum.UserInputType.Touch then return end
    local now = os.clock()
    touches[input] = now

    if armed and recentCount(now) >= REQUIRED_FINGERS then
        armed = false
        if now - lastTap > TAP_GAP then tapCount = 0 end
        lastTap = now
        tapCount += 1

        if tapCount >= REQUIRED_TAPS then
            tapCount = 0
            Library:Toggle()
        end
    end
end)

connect(UserInputService.InputEnded, function(input)
    if input.UserInputType ~= Enum.UserInputType.Touch then return end
    touches[input] = nil
    -- ยกนิ้วจนเหลือน้อยกว่า 3 แล้วถึงนับครั้งถัดไป
    local n = 0
    for _ in pairs(touches) do n += 1 end
    if n < REQUIRED_FINGERS then armed = true end
end)

--------------------------------------------------
-- เก็บกวาดตอนปิดสคริปต์
--------------------------------------------------
Library:OnUnload(function()
    for _, c in ipairs(connections) do c:Disconnect() end
    for _, f in ipairs(cleanups) do pcall(f) end
end)
