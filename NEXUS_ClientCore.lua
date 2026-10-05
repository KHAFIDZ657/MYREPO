--[[
    ███╗   ██╗███████╗██╗  ██╗██╗   ██╗███████╗
    ████╗  ██║██╔════╝╚██╗██╔╝██║   ██║██╔════╝
    ██╔██╗ ██║█████╗   ╚███╔╝ ██║   ██║███████╗
    ██║╚██╗██║██╔══╝   ██╔██╗ ██║   ██║╚════██║
    ██║ ╚████║███████╗██╔╝ ██╗╚██████╔╝███████║
    ╚═╝  ╚═══╝╚══════╝╚═╝  ╚═╝ ╚═════╝ ╚══════╝
    NEXUS // CLIENT CORE v2.0  -  LocalScript, 100% client-side

    CARA PAKAI:
    Taruh sebagai LocalScript di StarterPlayer > StarterPlayerScripts
    - Buka/tutup UI : RightShift (bisa diganti di tab Settings) atau tap orb "N"
    - Semua fitur hanya berjalan & terlihat di client kamu sendiri
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local Stats = game:GetService("Stats")
local TeleportService = game:GetService("TeleportService")

local LP = Players.LocalPlayer
local PG = LP:WaitForChild("PlayerGui")
local VERSION = "2.0"
local T0 = os.clock()

-- bersihkan instance lama
do
	local old = PG:FindFirstChild("NEXUS_UI")
	if old then old:Destroy() end
	for _, c in ipairs(PG:GetChildren()) do
		if c.Name == "NX_Tag" then c:Destroy() end
	end
end

------------------------------------------------------------------
-- THEME & HELPERS
------------------------------------------------------------------
local Theme = {
	Bg = Color3.fromRGB(9, 12, 21),
	Panel = Color3.fromRGB(15, 20, 33),
	Panel2 = Color3.fromRGB(22, 29, 47),
	Stroke = Color3.fromRGB(40, 52, 82),
	Text = Color3.fromRGB(232, 241, 255),
	Dim = Color3.fromRGB(125, 140, 172),
	Accent = Color3.fromRGB(0, 229, 255),
	Good = Color3.fromRGB(80, 255, 150),
	Bad = Color3.fromRGB(255, 85, 110),
	Warn = Color3.fromRGB(255, 200, 70),
}

local S = {
	toggleKey = Enum.KeyCode.RightShift,
	rebinding = false,
	notif = true,
	winTrans = 0,
	fovOn = false, fov = 90,
	zoomOn = false, zoomFov = 25,
	radar = false, radarRange = 150,
	nametags = false, hideOthers = false, trail = false,
	crosshair = false, rain = false,
}

local conns = {}
local function bind(sig, fn)
	local c = sig:Connect(fn)
	conns[#conns + 1] = c
	return c
end

local accentFns = {}
local function onAccent(fn)
	accentFns[#accentFns + 1] = fn
	fn(Theme.Accent)
end
local function accent(obj, prop)
	onAccent(function(c) obj[prop] = c end)
end
local function setAccent(c)
	Theme.Accent = c
	for _, fn in ipairs(accentFns) do pcall(fn, c) end
end

local order = 0
local function nextOrd() order += 1 return order end

local function new(class, props, kids)
	local o = Instance.new(class)
	local parent
	for k, v in pairs(props or {}) do
		if k == "Parent" then parent = v else o[k] = v end
	end
	for _, k in ipairs(kids or {}) do k.Parent = o end
	if parent then o.Parent = parent end
	return o
end
local function corner(r)
	return new("UICorner", { CornerRadius = (r >= 100) and UDim.new(0.5, 0) or UDim.new(0, r) })
end
local function stroke(c, t, tr)
	return new("UIStroke", { Color = c, Thickness = t or 1, Transparency = tr or 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end
local function tw(o, t, p, style, dir)
	local tween = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), p)
	tween:Play()
	return tween
end
local function txt(parent, text, size, color, font, xa)
	return new("TextLabel", {
		BackgroundTransparency = 1, BorderSizePixel = 0, Text = text, TextSize = size,
		TextColor3 = color or Theme.Text, Font = font or Enum.Font.GothamMedium,
		TextXAlignment = xa or Enum.TextXAlignment.Left, Parent = parent,
	})
end

------------------------------------------------------------------
-- LOG SYSTEM
------------------------------------------------------------------
local logs, logLabels, logList = {}, {}, nil
local logId, autoScroll = 0, true
local suppress = false
local LVL = { INFO = Theme.Accent, OK = Theme.Good, WARN = Theme.Warn, ERR = Theme.Bad }

local function renderLog(e)
	if not logList then return end
	local col = (e.l == "INFO") and Theme.Accent or LVL[e.l]
	local lbl = new("TextLabel", {
		BackgroundTransparency = 1, RichText = true, TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0),
		Font = Enum.Font.Code, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.Text, LayoutOrder = e.id, Parent = logList,
		Text = string.format('<font color="#%s">[%s]</font> <font color="#%s">%-4s</font> %s',
			Theme.Dim:ToHex(), e.t, col:ToHex(), e.l, e.m),
	})
	logLabels[#logLabels + 1] = lbl
	if #logLabels > 150 then
		table.remove(logLabels, 1):Destroy()
	end
	if autoScroll then
		task.defer(function()
			if logList and logList.Parent then
				logList.CanvasPosition = Vector2.new(0, logList.AbsoluteCanvasSize.Y)
			end
		end)
	end
end

local function Log(msg, lvl)
	logId += 1
	local e = { id = logId, t = os.date("%H:%M:%S"), l = lvl or "INFO", m = msg }
	logs[#logs + 1] = e
	if #logs > 300 then table.remove(logs, 1) end
	renderLog(e)
end

------------------------------------------------------------------
-- SCREEN GUI + TOASTS
------------------------------------------------------------------
local Gui = new("ScreenGui", {
	Name = "NEXUS_UI", ResetOnSpawn = false, IgnoreGuiInset = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 999, Parent = PG,
})

local toasts = new("Frame", {
	Name = "Toasts", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -14, 0, 50), Size = UDim2.fromOffset(250, 400), ZIndex = 50, Parent = Gui,
}, {
	new("UIListLayout", { Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Right, SortOrder = Enum.SortOrder.LayoutOrder }),
})

local function Toast(title, msg, col)
	if not S.notif or suppress then return end
	col = col or Theme.Accent
	local t = new("CanvasGroup", {
		Size = UDim2.fromOffset(240, 48), BackgroundColor3 = Theme.Panel,
		GroupTransparency = 1, LayoutOrder = nextOrd(), Parent = toasts,
	}, { corner(8) })
	new("Frame", { Size = UDim2.new(0, 3, 1, 0), BackgroundColor3 = col, BorderSizePixel = 0, Parent = t })
	local a = txt(t, title, 12, col, Enum.Font.GothamBold); a.Position = UDim2.fromOffset(12, 6); a.Size = UDim2.new(1, -16, 0, 16)
	local b = txt(t, msg, 11, Theme.Dim); b.Position = UDim2.fromOffset(12, 24); b.Size = UDim2.new(1, -16, 0, 16)
	tw(t, 0.25, { GroupTransparency = 0 })
	task.delay(3, function()
		if t.Parent then
			tw(t, 0.3, { GroupTransparency = 1 })
			task.wait(0.35)
			t:Destroy()
		end
	end)
end

local function Notify(title, msg, lvl)
	if suppress then return end
	Log(title .. " - " .. msg, lvl or "INFO")
	local col = (lvl == "OK" and Theme.Good) or (lvl == "WARN" and Theme.Warn) or (lvl == "ERR" and Theme.Bad) or Theme.Accent
	Toast(title, msg, col)
end

------------------------------------------------------------------
-- WINDOW SHELL (border gradient animasi) + WINDOW
------------------------------------------------------------------
local Shell = new("Frame", {
	Name = "Shell", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(600, 400), BackgroundColor3 = Color3.new(1, 1, 1),
	BorderSizePixel = 0, ZIndex = 10, Parent = Gui,
}, { corner(14) })
local shellGrad = new("UIGradient", { Parent = Shell })
onAccent(function(c)
	shellGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, c),
		ColorSequenceKeypoint.new(0.5, Theme.Stroke),
		ColorSequenceKeypoint.new(1, c),
	})
end)

local Win = new("CanvasGroup", {
	Name = "Win", Position = UDim2.fromOffset(2, 2), Size = UDim2.new(1, -4, 1, -4),
	BackgroundColor3 = Theme.Bg, BorderSizePixel = 0, Parent = Shell,
}, {
	corner(12),
	new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.fromRGB(14, 19, 34), Color3.fromRGB(7, 9, 16)),
	}),
})

-- Header
local Header = new("Frame", { Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = Theme.Panel, BorderSizePixel = 0, Parent = Win })
local logo = txt(Header, "NEXUS", 20, nil, Enum.Font.GothamBlack)
logo.Position = UDim2.fromOffset(14, 3); logo.Size = UDim2.fromOffset(100, 24); accent(logo, "TextColor3")
local sub = txt(Header, "CLIENT CORE v" .. VERSION .. "  //  LOCAL ONLY", 9, Theme.Dim, Enum.Font.Code)
sub.Position = UDim2.fromOffset(15, 27); sub.Size = UDim2.fromOffset(230, 12)
local hline = new("Frame", { Position = UDim2.new(0, 0, 1, -1), Size = UDim2.new(1, 0, 0, 1), BorderSizePixel = 0, Parent = Header })
accent(hline, "BackgroundColor3")
new("UIGradient", {
	Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }),
	Parent = hline,
})

local pill = new("Frame", {
	AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -78, 0.5, 0), Size = UDim2.fromOffset(84, 22),
	BackgroundColor3 = Theme.Bg, Parent = Header,
}, { corner(11), stroke(Theme.Stroke, 1) })
local pillDot = new("Frame", { Size = UDim2.fromOffset(6, 6), Position = UDim2.new(0, 9, 0.5, -3), BackgroundColor3 = Theme.Good, BorderSizePixel = 0, Parent = pill }, { corner(3) })
local pillTxt = txt(pill, "-- FPS", 11, Theme.Text, Enum.Font.Code); pillTxt.Position = UDim2.fromOffset(21, 0); pillTxt.Size = UDim2.new(1, -24, 1, 0)

local function winBtn(label, xoff, col)
	local b = new("TextButton", {
		Text = label, Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = Theme.Dim, AutoButtonColor = false,
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, xoff, 0.5, 0), Size = UDim2.fromOffset(28, 28),
		BackgroundColor3 = Theme.Panel2, Parent = Header,
	}, { corner(8) })
	b.MouseEnter:Connect(function() tw(b, 0.12, { BackgroundColor3 = col, TextColor3 = Color3.new(1, 1, 1) }) end)
	b.MouseLeave:Connect(function() tw(b, 0.12, { BackgroundColor3 = Theme.Panel2, TextColor3 = Theme.Dim }) end)
	return b
end
local btnClose = winBtn("✕", -10, Theme.Bad)
local btnMin = winBtn("–", -44, Theme.Warn)

-- Footer
local Footer = new("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 22), BackgroundColor3 = Theme.Panel, BorderSizePixel = 0, Parent = Win })
local footTxt = txt(Footer, "", 10, Theme.Dim, Enum.Font.Code); footTxt.Position = UDim2.fromOffset(12, 0); footTxt.Size = UDim2.new(1, -24, 1, 0)
footTxt.Text = "● CLIENT-SIDE ONLY  |  " .. LP.Name

-- Body
local Body = new("Frame", { Position = UDim2.fromOffset(0, 44), Size = UDim2.new(1, 0, 1, -66), BackgroundTransparency = 1, Parent = Win })
local Sidebar = new("Frame", {
	Position = UDim2.fromOffset(6, 6), Size = UDim2.new(0, 128, 1, -12), BackgroundColor3 = Theme.Panel, BorderSizePixel = 0, Parent = Body,
}, {
	corner(10), stroke(Theme.Stroke, 1, 0.5),
	new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
	new("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5) }),
})
local Content = new("Frame", { Position = UDim2.new(0, 142, 0, 6), Size = UDim2.new(1, -148, 1, -12), BackgroundTransparency = 1, ClipsDescendants = true, Parent = Body })

------------------------------------------------------------------
-- TABS
------------------------------------------------------------------
local pages, tabBtns, currentTab = {}, {}, nil

local function selectTab(name)
	currentTab = name
	for n, p in pairs(pages) do
		local on = (n == name)
		if on and not p.Visible then
			p.Position = UDim2.fromOffset(0, 12)
			p.Visible = true
			tw(p, 0.2, { Position = UDim2.fromOffset(0, 0) })
		elseif not on then
			p.Visible = false
		end
		local b = tabBtns[n]
		tw(b.btn, 0.15, { BackgroundTransparency = on and 0 or 1 })
		b.ind.Visible = on
		b.label.TextColor3 = on and Theme.Accent or Theme.Dim
	end
end
onAccent(function() if currentTab then selectTab(currentTab) end end)

local function addTab(name, icon, scroll)
	local b = new("TextButton", {
		Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = Theme.Panel2, BackgroundTransparency = 1,
		Text = "", AutoButtonColor = false, LayoutOrder = nextOrd(), Parent = Sidebar,
	}, { corner(8) })
	local ind = new("Frame", { Size = UDim2.fromOffset(3, 18), Position = UDim2.new(0, 0, 0.5, -9), BorderSizePixel = 0, Visible = false, Parent = b }, { corner(2) })
	accent(ind, "BackgroundColor3")
	local ic = txt(b, icon, 15, Theme.Text, nil, Enum.TextXAlignment.Center); ic.Position = UDim2.fromOffset(4, 0); ic.Size = UDim2.fromOffset(30, 36)
	local lb = txt(b, name, 13, Theme.Dim, Enum.Font.GothamBold); lb.Position = UDim2.fromOffset(38, 0); lb.Size = UDim2.new(1, -40, 1, 0)
	tabBtns[name] = { btn = b, ind = ind, label = lb }

	local page
	if scroll then
		page = new("ScrollingFrame", {
			Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3,
			AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Visible = false, Parent = Content,
		}, {
			new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
			new("UIPadding", { PaddingRight = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }),
		})
		accent(page, "ScrollBarImageColor3")
	else
		page = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, Parent = Content })
	end
	pages[name] = page
	b.MouseButton1Click:Connect(function() selectTab(name) end)
	b.MouseEnter:Connect(function() if currentTab ~= name then tw(b, 0.12, { BackgroundTransparency = 0.6 }) end end)
	b.MouseLeave:Connect(function() if currentTab ~= name then tw(b, 0.12, { BackgroundTransparency = 1 }) end end)
	return page
end

------------------------------------------------------------------
-- UI COMPONENTS
------------------------------------------------------------------
local setters = {}

local function row(page, h)
	return new("Frame", {
		Size = UDim2.new(1, 0, 0, h), BackgroundColor3 = Theme.Panel2, BorderSizePixel = 0,
		LayoutOrder = nextOrd(), Parent = page,
	}, { corner(8), stroke(Theme.Stroke, 1, 0.5) })
end

local function section(page, title)
	local l = txt(page, "// " .. title:upper(), 11, nil, Enum.Font.GothamBlack)
	l.Size = UDim2.new(1, 0, 0, 20); l.LayoutOrder = nextOrd(); accent(l, "TextColor3")
end

local function toggle(page, name, desc, cb)
	local r = row(page, desc and 50 or 40)
	local t = txt(r, name, 13, Theme.Text, Enum.Font.GothamBold)
	t.Position = UDim2.fromOffset(12, desc and 7 or 0); t.Size = UDim2.new(1, -70, 0, desc and 18 or 40)
	if desc then
		local d = txt(r, desc, 10, Theme.Dim); d.Position = UDim2.fromOffset(12, 26); d.Size = UDim2.new(1, -70, 0, 16)
	end
	local sw = new("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(40, 20), BackgroundColor3 = Theme.Stroke, BorderSizePixel = 0, Parent = r }, { corner(10) })
	local knob = new("Frame", { Size = UDim2.fromOffset(14, 14), Position = UDim2.fromOffset(3, 3), BackgroundColor3 = Theme.Text, BorderSizePixel = 0, Parent = sw }, { corner(7) })
	local state = false
	local function render()
		tw(sw, 0.18, { BackgroundColor3 = state and Theme.Accent or Theme.Stroke })
		tw(knob, 0.18, { Position = state and UDim2.fromOffset(23, 3) or UDim2.fromOffset(3, 3) })
	end
	onAccent(function(c) if state then sw.BackgroundColor3 = c end end)
	local function set(v)
		state = v and true or false
		render()
		cb(state)
	end
	local btn = new("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = r })
	btn.MouseButton1Click:Connect(function() set(not state) end)
	btn.MouseEnter:Connect(function() tw(r, 0.12, { BackgroundColor3 = Theme.Panel2:Lerp(Theme.Accent, 0.08) }) end)
	btn.MouseLeave:Connect(function() tw(r, 0.12, { BackgroundColor3 = Theme.Panel2 }) end)
	table.insert(setters, set)
	return set
end

local function slider(page, name, min, max, def, step, cb, fmt)
	local r = row(page, 50)
	local t = txt(r, name, 13, Theme.Text, Enum.Font.GothamBold); t.Position = UDim2.fromOffset(12, 5); t.Size = UDim2.new(0.6, 0, 0, 18)
	local vl = txt(r, "", 12, Theme.Accent, Enum.Font.Code, Enum.TextXAlignment.Right); vl.Position = UDim2.new(0.5, 0, 0, 5); vl.Size = UDim2.new(0.5, -12, 0, 18)
	accent(vl, "TextColor3")
	local track = new("Frame", { Position = UDim2.new(0, 12, 0, 34), Size = UDim2.new(1, -24, 0, 6), BackgroundColor3 = Theme.Stroke, BorderSizePixel = 0, Parent = r }, { corner(3) })
	local fill = new("Frame", { Size = UDim2.fromScale(0, 1), BorderSizePixel = 0, Parent = track }, { corner(3) })
	accent(fill, "BackgroundColor3")
	local knob = new("Frame", { Size = UDim2.fromOffset(14, 14), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), BackgroundColor3 = Theme.Text, BorderSizePixel = 0, Parent = track }, { corner(7) })
	local function set(v, silent)
		v = math.clamp(math.floor(v / step + 0.5) * step, min, max)
		local a = (v - min) / (max - min)
		fill.Size = UDim2.fromScale(a, 1)
		knob.Position = UDim2.fromScale(a, 0.5)
		vl.Text = fmt and fmt(v) or tostring(v)
		if not silent then cb(v) end
	end
	local hit = new("TextButton", { Text = "", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 22), Size = UDim2.new(1, 0, 1, -22), Parent = r })
	local dragging = false
	local function fromX(x)
		set(min + math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1) * (max - min))
	end
	hit.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			if page:IsA("ScrollingFrame") then page.ScrollingEnabled = false end
			fromX(i.Position.X)
		end
	end)
	bind(UIS.InputChanged, function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			fromX(i.Position.X)
		end
	end)
	bind(UIS.InputEnded, function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging = false
			if page:IsA("ScrollingFrame") then page.ScrollingEnabled = true end
		end
	end)
	set(def, true)
	return set
end

local function button(page, name, desc, label, cb, danger)
	local r = row(page, desc and 50 or 40)
	local t = txt(r, name, 13, Theme.Text, Enum.Font.GothamBold)
	t.Position = UDim2.fromOffset(12, desc and 7 or 0); t.Size = UDim2.new(1, -120, 0, desc and 18 or 40)
	if desc then
		local d = txt(r, desc, 10, Theme.Dim); d.Position = UDim2.fromOffset(12, 26); d.Size = UDim2.new(1, -120, 0, 16)
	end
	local b = new("TextButton", {
		Text = label, Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = danger and Theme.Bad or Theme.Accent,
		AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(96, 26), BackgroundColor3 = Theme.Bg, Parent = r,
	}, { corner(7) })
	local st = stroke(danger and Theme.Bad or Theme.Accent, 1, 0.2); st.Parent = b
	if not danger then
		accent(b, "TextColor3"); accent(st, "Color")
	end
	b.MouseEnter:Connect(function() tw(b, 0.12, { BackgroundColor3 = Theme.Panel }) end)
	b.MouseLeave:Connect(function() tw(b, 0.12, { BackgroundColor3 = Theme.Bg }) end)
	b.MouseButton1Click:Connect(function() cb(b) end)
	return b
end

local function chips(page, name, opts, cb)
	local r = row(page, 60)
	r.AutomaticSize = Enum.AutomaticSize.Y
	new("UIPadding", { PaddingBottom = UDim.new(0, 8), Parent = r })
	local t = txt(r, name, 13, Theme.Text, Enum.Font.GothamBold); t.Position = UDim2.fromOffset(12, 6); t.Size = UDim2.new(1, -24, 0, 18)
	local holder = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 30), Size = UDim2.new(1, -24, 0, 22), AutomaticSize = Enum.AutomaticSize.Y, Parent = r }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Wraps = true, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local items, selected = {}, nil
	local function mark()
		for i, it in ipairs(items) do
			local on = (i == selected)
			if it.o.color then
				it.st.Color = on and Theme.Text or it.o.color
				it.st.Thickness = on and 2 or 1
			else
				it.b.BackgroundColor3 = on and Theme.Accent or Theme.Bg
				it.b.TextColor3 = on and Color3.fromRGB(8, 10, 16) or Theme.Dim
			end
		end
	end
	onAccent(mark)
	for idx, o in ipairs(opts) do
		local b = new("TextButton", {
			Text = o.name, Font = Enum.Font.GothamBold, TextSize = 11, AutoButtonColor = false,
			AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 22),
			BackgroundColor3 = o.color or Theme.Bg, TextColor3 = o.color and Color3.fromRGB(8, 10, 16) or Theme.Dim,
			LayoutOrder = idx, Parent = holder,
		}, { corner(6), new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }) })
		local st = stroke(o.color or Theme.Stroke, 1, 0.2); st.Parent = b
		items[idx] = { b = b, st = st, o = o }
		b.MouseButton1Click:Connect(function() selected = idx; mark(); cb(o) end)
	end
	mark()
	return function(i) selected = i; mark() end
end

local function info(page, name)
	local r = row(page, 30)
	local t = txt(r, name, 12, Theme.Dim); t.Position = UDim2.fromOffset(12, 0); t.Size = UDim2.new(0.4, 0, 1, 0)
	local v = txt(r, "-", 12, Theme.Text, Enum.Font.Code, Enum.TextXAlignment.Right); v.Position = UDim2.new(0.4, 0, 0, 0); v.Size = UDim2.new(0.6, -12, 1, 0)
	return function(s) v.Text = s end
end

local function draggable(handle, target, onTap)
	local dragging, startIn, startPos, moved = false, nil, nil, false
	handle.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging, moved, startIn, startPos = true, false, i.Position, target.Position
			local c
			c = i.Changed:Connect(function()
				if i.UserInputState == Enum.UserInputState.End then
					dragging = false
					if c then c:Disconnect() end
					if not moved and onTap then onTap() end
				end
			end)
		end
	end)
	bind(UIS.InputChanged, function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			local d = i.Position - startIn
			if d.Magnitude > 5 then moved = true end
			if moved then
				target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
			end
		end
	end)
end

------------------------------------------------------------------
-- BUILD TABS
------------------------------------------------------------------
local DashP = addTab("Dashboard", "📊", true)
local MainP = addTab("Main", "⚡", true)
local VisP = addTab("Visual", "🎨", true)
local LogP = addTab("Log", "📜", false)
local SetP = addTab("Settings", "🔧", true)

------------------------------------------------------------------
-- DASHBOARD
------------------------------------------------------------------
section(DashP, "Live Telemetry")
local cardRow = new("Frame", { Size = UDim2.new(1, 0, 0, 62), BackgroundTransparency = 1, LayoutOrder = nextOrd(), Parent = DashP }, {
	new("UIGridLayout", { CellSize = UDim2.new(0.25, -5, 1, 0), CellPadding = UDim2.fromOffset(6, 0), SortOrder = Enum.SortOrder.LayoutOrder }),
})
local function card(name, order)
	local c = new("Frame", { BackgroundColor3 = Theme.Panel2, BorderSizePixel = 0, LayoutOrder = order, Parent = cardRow }, { corner(8), stroke(Theme.Stroke, 1, 0.5) })
	local n = txt(c, name, 10, Theme.Dim, Enum.Font.GothamBold, Enum.TextXAlignment.Center); n.Position = UDim2.fromOffset(0, 6); n.Size = UDim2.new(1, 0, 0, 14)
	local v = txt(c, "--", 18, Theme.Accent, Enum.Font.GothamBlack, Enum.TextXAlignment.Center)
	v.Position = UDim2.fromOffset(4, 22); v.Size = UDim2.new(1, -8, 0, 30); v.TextScaled = true
	new("UITextSizeConstraint", { MaxTextSize = 20, MinTextSize = 8, Parent = v })
	return v
end
local cFps, cPing, cMem, cPl = card("FPS", 1), card("PING", 2), card("MEM", 3), card("PLAYERS", 4)

section(DashP, "Frame Graph")
local GN = 40
local graph = row(DashP, 84)
local bars = {}
local gHolder = new("Frame", { Position = UDim2.fromOffset(10, 10), Size = UDim2.new(1, -20, 1, -20), BackgroundTransparency = 1, Parent = graph })
for i = 1, GN do
	bars[i] = new("Frame", {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new((i - 1) / GN, 0, 1, 0),
		Size = UDim2.new(1 / GN, -2, 0.05, 0), BorderSizePixel = 0, Parent = gHolder,
	}, { corner(2) })
	accent(bars[i], "BackgroundColor3")
end
local hist = table.create(GN, 0)

section(DashP, "Player Profile")
local prof = row(DashP, 76)
local av = new("ImageLabel", { Position = UDim2.fromOffset(10, 10), Size = UDim2.fromOffset(56, 56), BackgroundColor3 = Theme.Bg, BorderSizePixel = 0, Parent = prof }, { corner(100), stroke(Theme.Accent, 2) })
for _, c in ipairs(av:GetChildren()) do if c:IsA("UIStroke") then accent(c, "Color") end end
task.spawn(function()
	local ok, img = pcall(function() return Players:GetUserThumbnailAsync(LP.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100) end)
	if ok and av.Parent then av.Image = img end
end)
local p1 = txt(prof, LP.DisplayName, 15, Theme.Text, Enum.Font.GothamBlack); p1.Position = UDim2.fromOffset(76, 10); p1.Size = UDim2.new(1, -86, 0, 20)
local p2 = txt(prof, "@" .. LP.Name .. "  •  ID " .. LP.UserId, 11, Theme.Dim, Enum.Font.Code); p2.Position = UDim2.fromOffset(76, 31); p2.Size = UDim2.new(1, -86, 0, 14)
local device = (UIS.TouchEnabled and not UIS.KeyboardEnabled) and "Mobile" or (UIS.GamepadEnabled and not UIS.KeyboardEnabled and "Console" or "PC")
local p3 = txt(prof, "Akun " .. LP.AccountAge .. " hari  •  " .. device, 11, Theme.Accent, Enum.Font.Code); p3.Position = UDim2.fromOffset(76, 47); p3.Size = UDim2.new(1, -86, 0, 14)
accent(p3, "TextColor3")

section(DashP, "Session")
local iSession, iPos, iClock = info(DashP, "Waktu sesi"), info(DashP, "Posisi (XYZ)"), info(DashP, "Jam in-game")
local iPlace = info(DashP, "Place ID")
iPlace(tostring(game.PlaceId))
local iJob = info(DashP, "Job ID")
iJob(game.JobId ~= "" and game.JobId:sub(1, 8) or "studio")

------------------------------------------------------------------
-- FEATURE: LIGHTING / FX
------------------------------------------------------------------
local createdFx = {}
local function getFx(class, name)
	local o = Lighting:FindFirstChild(name)
	if not o then
		o = Instance.new(class); o.Name = name; o.Enabled = false; o.Parent = Lighting
		createdFx[#createdFx + 1] = o
	end
	return o
end

local origLight
local function setFullbright(on)
	if on then
		origLight = {
			Brightness = Lighting.Brightness, Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient,
			FogEnd = Lighting.FogEnd, GlobalShadows = Lighting.GlobalShadows,
		}
		Lighting.Brightness = 2; Lighting.Ambient = Color3.fromRGB(190, 190, 190)
		Lighting.OutdoorAmbient = Color3.fromRGB(190, 190, 190); Lighting.FogEnd = 1e6; Lighting.GlobalShadows = false
	elseif origLight then
		for k, v in pairs(origLight) do Lighting[k] = v end
		origLight = nil
	end
end

local presets = {
	{ name = "NEUTRAL", tint = Color3.new(1, 1, 1), sat = 0, con = 0 },
	{ name = "CYBER", tint = Color3.fromRGB(190, 240, 255), sat = 0.25, con = 0.15 },
	{ name = "MATRIX", tint = Color3.fromRGB(150, 255, 175), sat = -0.1, con = 0.2 },
	{ name = "SUNSET", tint = Color3.fromRGB(255, 210, 180), sat = 0.3, con = 0.1 },
	{ name = "NOIR", tint = Color3.new(1, 1, 1), sat = -1, con = 0.25 },
}
local function applyPreset(p)
	local cc = getFx("ColorCorrectionEffect", "NX_CC")
	cc.Enabled = true
	tw(cc, 0.5, { TintColor = p.tint, Saturation = p.sat, Contrast = p.con })
end

------------------------------------------------------------------
-- FEATURE: OVERLAYS (crosshair, bars, vignette, rain, radar)
------------------------------------------------------------------
local Cross = new("Frame", { Name = "Crosshair", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(40, 40), BackgroundTransparency = 1, Visible = false, ZIndex = 2, Parent = Gui })
local crossParts = {}
for i = 1, 5 do
	local f = new("Frame", { BorderSizePixel = 0, Parent = Cross })
	accent(f, "BackgroundColor3")
	crossParts[i] = f
end
local function layoutCross(s)
	Cross.Size = UDim2.fromOffset(s, s)
	local L = math.floor(s * 0.3)
	local a = crossParts
	a[1].AnchorPoint = Vector2.new(0.5, 0); a[1].Position = UDim2.fromScale(0.5, 0); a[1].Size = UDim2.fromOffset(2, L)
	a[2].AnchorPoint = Vector2.new(0.5, 1); a[2].Position = UDim2.fromScale(0.5, 1); a[2].Size = UDim2.fromOffset(2, L)
	a[3].AnchorPoint = Vector2.new(0, 0.5); a[3].Position = UDim2.fromScale(0, 0.5); a[3].Size = UDim2.fromOffset(L, 2)
	a[4].AnchorPoint = Vector2.new(1, 0.5); a[4].Position = UDim2.fromScale(1, 0.5); a[4].Size = UDim2.fromOffset(L, 2)
	a[5].AnchorPoint = Vector2.new(0.5, 0.5); a[5].Position = UDim2.fromScale(0.5, 0.5); a[5].Size = UDim2.fromOffset(3, 3)
end
layoutCross(40)

local BarTop = new("Frame", { Size = UDim2.new(1, 0, 0, 0), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 1, Parent = Gui })
local BarBot = new("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 0), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 1, Parent = Gui })

local Vig = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 1, Parent = Gui })
local function vigEdge(pos, size, anchor, rot)
	new("Frame", {
		Position = pos, Size = size, AnchorPoint = anchor, BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Parent = Vig,
	}, { new("UIGradient", { Rotation = rot, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) }) }) })
end
vigEdge(UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.22), Vector2.new(0, 0), 90)
vigEdge(UDim2.fromScale(0, 1), UDim2.fromScale(1, 0.22), Vector2.new(0, 1), 270)
vigEdge(UDim2.fromScale(0, 0), UDim2.fromScale(0.16, 1), Vector2.new(0, 0), 0)
vigEdge(UDim2.fromScale(1, 0), UDim2.fromScale(0.16, 1), Vector2.new(1, 0), 180)

-- Data rain
local Rain = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ClipsDescendants = true, Visible = false, ZIndex = 1, Parent = Gui })
local RC = 28
local rainChars = "01ABCDEF<>/\\{}[]$#@%&"
local function randStr(n)
	local t = {}
	for i = 1, n do
		local k = math.random(#rainChars)
		t[i] = rainChars:sub(k, k)
	end
	return table.concat(t, "\n")
end
local cols = {}
for i = 1, RC do
	local l = new("TextLabel", {
		BackgroundTransparency = 1, Font = Enum.Font.Code, TextSize = 14, TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.fromOffset(16, 260), Position = UDim2.new((i - 1) / RC, 0, 0, -math.random(0, 600)),
		Text = randStr(16), Parent = Rain,
	}, { new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.1) }) }) })
	accent(l, "TextColor3")
	cols[i] = { l = l, y = -math.random(0, 600), v = math.random(120, 300) }
end

-- Radar
local Radar = new("Frame", {
	Name = "Radar", Position = UDim2.fromOffset(16, 56), Size = UDim2.fromOffset(140, 140),
	BackgroundColor3 = Theme.Bg, BackgroundTransparency = 0.25, Visible = false, ZIndex = 2, Parent = Gui,
}, { corner(100) })
local rst = stroke(Theme.Accent, 2); rst.Parent = Radar; accent(rst, "Color")
for _, s in ipairs({ 0.34, 0.67 }) do
	new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(s, s), BackgroundTransparency = 1, Parent = Radar }, { corner(100), stroke(Theme.Stroke, 1, 0.3) })
end
new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = Theme.Stroke, BorderSizePixel = 0, Parent = Radar })
new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = Theme.Stroke, BorderSizePixel = 0, Parent = Radar })
local sweep = new("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 2, 0.5, 0), BackgroundTransparency = 0.4, BorderSizePixel = 0, Parent = Radar })
accent(sweep, "BackgroundColor3")
sweep.Position = UDim2.fromScale(0.5, 0.5)
local sweepHolder = sweep
local selfDot = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(6, 6), BorderSizePixel = 0, Parent = Radar }, { corner(100) })
accent(selfDot, "BackgroundColor3")
local dotHolder = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = Radar })
local dots = {}
local function dotFor(p)
	if not dots[p] then
		dots[p] = new("Frame", { Size = UDim2.fromOffset(6, 6), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Theme.Bad, BorderSizePixel = 0, Parent = dotHolder }, { corner(100) })
	end
	return dots[p]
end

------------------------------------------------------------------
-- FEATURE: NAMETAGS / HIDE OTHERS / TRAIL
------------------------------------------------------------------
local tags = {}
local function clearTags()
	for p, t in pairs(tags) do t.gui:Destroy(); tags[p] = nil end
end
local function makeTag(p, head)
	local bb = new("BillboardGui", { Name = "NX_Tag", Adornee = head, AlwaysOnTop = true, Size = UDim2.fromOffset(130, 38), StudsOffset = Vector3.new(0, 2.8, 0), ResetOnSpawn = false, Parent = PG })
	local n = txt(bb, p.DisplayName, 13, Theme.Text, Enum.Font.GothamBold, Enum.TextXAlignment.Center); n.Size = UDim2.new(1, 0, 0, 16); n.TextStrokeTransparency = 0.5
	local hpBg = new("Frame", { Position = UDim2.new(0.1, 0, 0, 18), Size = UDim2.new(0.8, 0, 0, 4), BackgroundColor3 = Color3.fromRGB(20, 20, 30), BorderSizePixel = 0, Parent = bb }, { corner(2) })
	local hp = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.Good, BorderSizePixel = 0, Parent = hpBg }, { corner(2) })
	local d = txt(bb, "", 11, Theme.Accent, Enum.Font.Code, Enum.TextXAlignment.Center); d.Position = UDim2.fromOffset(0, 24); d.Size = UDim2.new(1, 0, 0, 14); accent(d, "TextColor3")
	return { gui = bb, dist = d, hp = hp, head = head }
end

local function updateTags()
	local cam = workspace.CurrentCamera
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LP then
			local ch = p.Character
			local head = ch and ch:FindFirstChild("Head")
			local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			if head and hum then
				local t = tags[p]
				if not t or t.head ~= head then
					if t then t.gui:Destroy() end
					t = makeTag(p, head); tags[p] = t
				end
				t.dist.Text = math.floor((head.Position - cam.CFrame.Position).Magnitude) .. " studs"
				local f = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
				t.hp.Size = UDim2.fromScale(f, 1)
				t.hp.BackgroundColor3 = Theme.Bad:Lerp(Theme.Good, f)
			elseif tags[p] then
				tags[p].gui:Destroy(); tags[p] = nil
			end
		end
	end
	for p, t in pairs(tags) do
		if not p.Parent then t.gui:Destroy(); tags[p] = nil end
	end
end

local function setOthersHidden(on)
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LP and p.Character then
			for _, d in ipairs(p.Character:GetDescendants()) do
				if d:IsA("BasePart") then d.LocalTransparencyModifier = on and 1 or 0 end
			end
		end
	end
end

local trailObjs = {}
local function clearTrail()
	for _, o in ipairs(trailObjs) do o:Destroy() end
	table.clear(trailObjs)
end
local function buildTrail(char)
	clearTrail()
	local hrp = char and (char:FindFirstChild("HumanoidRootPart") or char:WaitForChild("HumanoidRootPart", 3))
	if not hrp then return end
	local a0 = new("Attachment", { Name = "NX_A0", Position = Vector3.new(0, 1, 0), Parent = hrp })
	local a1 = new("Attachment", { Name = "NX_A1", Position = Vector3.new(0, -1, 0), Parent = hrp })
	local tr = new("Trail", {
		Name = "NX_Trail", Attachment0 = a0, Attachment1 = a1, Lifetime = 0.7, LightEmission = 1, FaceCamera = true,
		Color = ColorSequence.new(Theme.Accent),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) }),
		Parent = hrp,
	})
	trailObjs = { a0, a1, tr }
end
onAccent(function(c)
	local tr = trailObjs[3]
	if tr then tr.Color = ColorSequence.new(c) end
end)

------------------------------------------------------------------
-- MAIN TAB
------------------------------------------------------------------
local defaultFov = (workspace.CurrentCamera and workspace.CurrentCamera.FieldOfView) or 70
local defaultMaxZoom = LP.CameraMaxZoomDistance
local restoring = false
local zoomHeld = false

section(MainP, "Camera")
toggle(MainP, "Custom FOV", "Ubah field of view kamera", function(v)
	S.fovOn = v
	if not v then restoring = true end
	Notify("Camera", "Custom FOV " .. (v and "ON" or "OFF"), v and "OK" or "INFO")
end)
slider(MainP, "FOV", 40, 120, 90, 1, function(v) S.fov = v end, function(v) return v .. "°" end)
toggle(MainP, "Hold-Zoom [Z]", "Tahan Z untuk zoom sinematik", function(v)
	S.zoomOn = v
	if not v then restoring = true end
	Notify("Camera", "Hold-Zoom " .. (v and "ON" or "OFF"), v and "OK" or "INFO")
end)
slider(MainP, "Max Zoom Out", 10, 500, math.clamp(defaultMaxZoom, 10, 500), 5, function(v)
	LP.CameraMaxZoomDistance = v
end, function(v) return v .. " studs" end)

section(MainP, "World (client only)")
toggle(MainP, "Fullbright", "Terangi seluruh map di layarmu", function(v)
	setFullbright(v)
	Notify("World", "Fullbright " .. (v and "ON" or "OFF"), v and "OK" or "INFO")
end)
slider(MainP, "Waktu (ClockTime)", 0, 24, math.floor(Lighting.ClockTime * 4) / 4, 0.25, function(v)
	Lighting.ClockTime = v
end, function(v) return string.format("%02d:%02d", math.floor(v) % 24, math.floor((v % 1) * 60)) end)

section(MainP, "HUD")
toggle(MainP, "Radar", "Radar pemain sekitar, mengikuti kameramu", function(v)
	S.radar = v; Radar.Visible = v
	Notify("HUD", "Radar " .. (v and "ON" or "OFF"), v and "OK" or "INFO")
end)
slider(MainP, "Radar Range", 50, 500, 150, 10, function(v) S.radarRange = v end, function(v) return v .. " studs" end)
toggle(MainP, "Nametag HUD", "Nama, HP & jarak pemain lain", function(v)
	S.nametags = v
	if not v then clearTags() else updateTags() end
	Notify("HUD", "Nametag " .. (v and "ON" or "OFF"), v and "OK" or "INFO")
end)
toggle(MainP, "Crosshair", "Crosshair custom di tengah layar", function(v)
	S.crosshair = v; Cross.Visible = v
	Notify("HUD", "Crosshair " .. (v and "ON" or "OFF"), v and "OK" or "INFO")
end)
slider(MainP, "Crosshair Size", 16, 100, 40, 2, layoutCross, function(v) return v .. " px" end)

section(MainP, "Efek Karakter")
toggle(MainP, "Motion Trail", "Jejak neon di belakang karaktermu", function(v)
	S.trail = v
	if v then buildTrail(LP.Character) else clearTrail() end
	Notify("FX", "Motion Trail " .. (v and "ON" or "OFF"), v and "OK" or "INFO")
end)
toggle(MainP, "Focus Mode", "Sembunyikan pemain lain (hanya di layarmu)", function(v)
	S.hideOthers = v
	if not v then setOthersHidden(false) else setOthersHidden(true) end
	Notify("FX", "Focus Mode " .. (v and "ON" or "OFF"), v and "OK" or "INFO")
end)

------------------------------------------------------------------
-- VISUAL TAB
------------------------------------------------------------------
section(VisP, "Post-Processing")
local setPreset = chips(VisP, "Color Grade", (function()
	local o = {}
	for _, p in ipairs(presets) do o[#o + 1] = { name = p.name, p = p } end
	return o
end)(), function(o)
	applyPreset(o.p)
	Notify("Visual", "Grade: " .. o.name, "OK")
end)
setPreset(1)
toggle(VisP, "Bloom", "Cahaya glow di objek terang", function(v)
	getFx("BloomEffect", "NX_Bloom").Enabled = v
	Notify("Visual", "Bloom " .. (v and "ON" or "OFF"), v and "OK" or "INFO")
end)
slider(VisP, "Bloom Intensity", 0, 3, 1, 0.1, function(v)
	local b = getFx("BloomEffect", "NX_Bloom"); b.Intensity = v; b.Size = 28; b.Threshold = 0.85
end, function(v) return string.format("%.1f", v) end)
toggle(VisP, "Sun Rays", "Berkas cahaya matahari", function(v)
	local s = getFx("SunRaysEffect", "NX_Rays"); s.Intensity = 0.2; s.Spread = 0.8; s.Enabled = v
	Notify("Visual", "Sun Rays " .. (v and "ON" or "OFF"), v and "OK" or "INFO")
end)

section(VisP, "Screen Overlay")
toggle(VisP, "Cinematic Bars", "Letterbox film di atas & bawah", function(v)
	tw(BarTop, 0.5, { Size = UDim2.new(1, 0, v and 0.11 or 0, 0) })
	tw(BarBot, 0.5, { Size = UDim2.new(1, 0, v and 0.11 or 0, 0) })
	Notify("Visual", "Cinematic Bars " .. (v and "ON" or "OFF"), v and "OK" or "INFO")
end)
toggle(VisP, "Vignette", "Pinggir layar menggelap", function(v)
	Vig.Visible = v
	Notify("Visual", "Vignette " .. (v and "ON" or "OFF"), v and "OK" or "INFO")
end)
toggle(VisP, "Data Rain", "Hujan kode ala matrix di layar", function(v)
	S.rain = v; Rain.Visible = v
	Notify("Visual", "Data Rain " .. (v and "ON" or "OFF"), v and "OK" or "INFO")
end)

------------------------------------------------------------------
-- LOG TAB
------------------------------------------------------------------
local logBar = new("Frame", { Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1, Parent = LogP })
local logTitle = txt(logBar, "SYSTEM LOG", 12, nil, Enum.Font.GothamBlack); logTitle.Size = UDim2.new(0.4, 0, 1, 0); accent(logTitle, "TextColor3")
local function smallBtn(label, xoff)
	local b = new("TextButton", {
		Text = label, Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = Theme.Accent, AutoButtonColor = false,
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, xoff, 0.5, 0), Size = UDim2.fromOffset(86, 24),
		BackgroundColor3 = Theme.Panel2, Parent = logBar,
	}, { corner(7) })
	local st = stroke(Theme.Accent, 1, 0.3); st.Parent = b
	accent(b, "TextColor3"); accent(st, "Color")
	return b
end
local bClear = smallBtn("CLEAR", -2)
local bAuto = smallBtn("AUTO: ON", -94)
logList = new("ScrollingFrame", {
	Position = UDim2.fromOffset(0, 36), Size = UDim2.new(1, 0, 1, -36), BackgroundColor3 = Theme.Panel, BorderSizePixel = 0,
	ScrollBarThickness = 3, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = LogP,
}, {
	corner(8), stroke(Theme.Stroke, 1, 0.5),
	new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }),
	new("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 6) }),
})
accent(logList, "ScrollBarImageColor3")
for _, e in ipairs(logs) do renderLog(e) end
bClear.MouseButton1Click:Connect(function()
	for _, l in ipairs(logLabels) do l:Destroy() end
	table.clear(logLabels); table.clear(logs)
	Log("Log dibersihkan", "INFO")
end)
bAuto.MouseButton1Click:Connect(function()
	autoScroll = not autoScroll
	bAuto.Text = autoScroll and "AUTO: ON" or "AUTO: OFF"
end)

------------------------------------------------------------------
-- SETTINGS TAB
------------------------------------------------------------------
local Unload
local accents = {
	{ name = "CYAN", color = Color3.fromRGB(0, 229, 255) },
	{ name = "GREEN", color = Color3.fromRGB(57, 255, 120) },
	{ name = "MAGENTA", color = Color3.fromRGB(255, 60, 200) },
	{ name = "ORANGE", color = Color3.fromRGB(255, 150, 40) },
	{ name = "RED", color = Color3.fromRGB(255, 70, 90) },
	{ name = "VIOLET", color = Color3.fromRGB(150, 110, 255) },
}
section(SetP, "Tampilan")
local setAcc = chips(SetP, "Warna Aksen", accents, function(o)
	setAccent(o.color)
	Notify("Theme", "Aksen: " .. o.name, "OK")
end)
setAcc(1)
slider(SetP, "Window Transparency", 0, 0.5, 0, 0.05, function(v)
	S.winTrans = v
	Win.GroupTransparency = v
end, function(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end)

section(SetP, "Kontrol")
local keyBtn
keyBtn = button(SetP, "Toggle Key", "Tombol buka/tutup UI", S.toggleKey.Name, function(b)
	S.rebinding = true
	b.Text = "Tekan tombol..."
end)
do
	local setNotif = toggle(SetP, "Notifikasi", "Tampilkan toast di pojok kanan atas", function(v) S.notif = v end)
	setNotif(true)
	table.remove(setters) -- jangan ikut ter-reset
end

section(SetP, "Sistem")
button(SetP, "Reset Semua Fitur", "Matikan semua toggle & efek", "RESET", function()
	suppress = true
	for _, s in ipairs(setters) do pcall(s, false) end
	suppress = false
	setPreset(1); applyPreset(presets[1])
	Notify("System", "Semua fitur di-reset", "WARN")
end)
button(SetP, "Rejoin Server", "Teleport ulang ke server ini", "REJOIN", function()
	Notify("System", "Rejoining...", "WARN")
	pcall(function() TeleportService:Teleport(game.PlaceId, LP) end)
end)
local confirmT = 0
button(SetP, "Unload NEXUS", "Hapus seluruh UI & kembalikan semuanya", "UNLOAD", function(b)
	if os.clock() - confirmT < 3 then
		Unload()
	else
		confirmT = os.clock()
		b.Text = "YAKIN? KLIK LAGI"
		task.delay(3, function() if b.Parent then b.Text = "UNLOAD" end end)
	end
end, true)

------------------------------------------------------------------
-- ORB (floating button) + OPEN/CLOSE
------------------------------------------------------------------
local Orb = new("TextButton", {
	Name = "Orb", Text = "N", Font = Enum.Font.GothamBlack, TextSize = 20, AutoButtonColor = false,
	Position = UDim2.new(0, 14, 0.5, 40), Size = UDim2.fromOffset(44, 44), BackgroundColor3 = Theme.Panel, ZIndex = 30, Parent = Gui,
}, { corner(100) })
local orbSt = stroke(Theme.Accent, 2); orbSt.Parent = Orb
accent(orbSt, "Color"); accent(Orb, "TextColor3")

local uiOpen = true
local function setOpen(v)
	uiOpen = v
	if v then
		Shell.Visible = true
		tw(Shell, 0.25, { BackgroundTransparency = 0 })
		tw(Win, 0.25, { GroupTransparency = S.winTrans })
	else
		tw(Shell, 0.25, { BackgroundTransparency = 1 })
		tw(Win, 0.25, { GroupTransparency = 1 })
		task.delay(0.27, function() if not uiOpen then Shell.Visible = false end end)
	end
end
draggable(Orb, Orb, function() setOpen(not uiOpen) end)
draggable(Header, Shell)
btnMin.MouseButton1Click:Connect(function() setOpen(false) end)
local closeT = 0
btnClose.MouseButton1Click:Connect(function()
	if os.clock() - closeT < 3 then
		Unload()
	else
		closeT = os.clock()
		Toast("Unload?", "Klik ✕ lagi dalam 3 detik", Theme.Warn)
	end
end)

------------------------------------------------------------------
-- RESPONSIVE LAYOUT
------------------------------------------------------------------
local function relayout()
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local w = math.clamp(vp.X - 20, 300, 620)
	local h = math.clamp(vp.Y - 20, 260, 410)
	Shell.Size = UDim2.fromOffset(w, h)
	local compact = w < 520
	local sw = compact and 46 or 128
	Sidebar.Size = UDim2.new(0, sw, 1, -12)
	Content.Position = UDim2.new(0, sw + 14, 0, 6)
	Content.Size = UDim2.new(1, -(sw + 20), 1, -12)
	for _, b in pairs(tabBtns) do b.label.Visible = not compact end
	pill.Visible = w >= 430
	sub.Visible = w >= 400
	Orb.Visible = true
end
relayout()
bind(workspace:GetPropertyChangedSignal("CurrentCamera"), relayout)
if workspace.CurrentCamera then
	bind(workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"), relayout)
end

------------------------------------------------------------------
-- INPUT
------------------------------------------------------------------
bind(UIS.InputBegan, function(i, gp)
	if S.rebinding and i.UserInputType == Enum.UserInputType.Keyboard then
		if i.KeyCode ~= Enum.KeyCode.Escape then S.toggleKey = i.KeyCode end
		S.rebinding = false
		keyBtn.Text = S.toggleKey.Name
		Notify("Input", "Toggle key: " .. S.toggleKey.Name, "OK")
		return
	end
	if gp then return end
	if i.KeyCode == S.toggleKey then
		setOpen(not uiOpen)
	elseif i.KeyCode == Enum.KeyCode.Z then
		zoomHeld = true
	end
end)
bind(UIS.InputEnded, function(i)
	if i.KeyCode == Enum.KeyCode.Z then zoomHeld = false end
end)

------------------------------------------------------------------
-- MAIN LOOPS
------------------------------------------------------------------
local fps, acc, lastWarn = 60, 0, 0
local function getPing()
	local ok, v = pcall(function() return Stats.Network.ServerStatsItem["Data Ping"]:GetValue() end)
	if ok and v then return math.floor(v) end
	return math.floor(LP:GetNetworkPing() * 1000)
end

bind(RunService.RenderStepped, function(dt)
	fps += (1 / math.max(dt, 1e-4) - fps) * 0.1
	shellGrad.Rotation = (os.clock() * 40) % 360

	-- camera FOV
	local cam = workspace.CurrentCamera
	if cam and (S.fovOn or S.zoomOn or restoring) then
		local target
		if S.zoomOn and zoomHeld then target = S.zoomFov
		elseif S.fovOn then target = S.fov
		else target = defaultFov end
		cam.FieldOfView += (target - cam.FieldOfView) * math.min(1, dt * 10)
		if restoring and not S.fovOn and not S.zoomOn and math.abs(cam.FieldOfView - defaultFov) < 0.2 then
			cam.FieldOfView = defaultFov; restoring = false
		end
	end

	-- radar
	if S.radar then
		sweep.Rotation = (os.clock() * 120) % 360
		local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
		if hrp and cam then
			local look = cam.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude < 0.01 then flat = Vector3.new(0, 0, -1) end
			local base = CFrame.lookAt(Vector3.zero, flat.Unit)
			for _, p in ipairs(Players:GetPlayers()) do
				if p ~= LP then
					local d = dotFor(p)
					local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
					if r then
						local rel = base:VectorToObjectSpace(r.Position - hrp.Position)
						local v = Vector2.new(rel.X, rel.Z) / S.radarRange
						local m = v.Magnitude
						local clamped = m > 1
						if clamped then v = v / m end
						d.Position = UDim2.fromScale(0.5 + v.X * 0.46, 0.5 + v.Y * 0.46)
						d.BackgroundTransparency = clamped and 0.6 or 0
						d.Visible = true
					else
						d.Visible = false
					end
				end
			end
		end
	end

	-- rain
	if S.rain then
		local H = Gui.AbsoluteSize.Y
		for _, c in ipairs(cols) do
			c.y += c.v * dt
			if c.y > H then
				c.y = -260 - math.random(0, 300); c.v = math.random(120, 300); c.l.Text = randStr(16)
			end
			c.l.Position = UDim2.new(c.l.Position.X.Scale, 0, 0, c.y)
		end
	end
end)

bind(RunService.Heartbeat, function(dt)
	acc += dt
	if acc < 0.2 then return end
	acc = 0

	local f = math.floor(fps + 0.5)
	local ping, mem = getPing(), math.floor(Stats:GetTotalMemoryUsageMb())
	local col = (f >= 50 and Theme.Good) or (f >= 30 and Theme.Warn) or Theme.Bad

	pillTxt.Text = f .. " FPS"; pillDot.BackgroundColor3 = col
	cFps.Text = tostring(f); cFps.TextColor3 = col
	cPing.Text = ping .. "ms"; cPing.TextColor3 = (ping < 100 and Theme.Good) or (ping < 200 and Theme.Warn) or Theme.Bad
	cMem.Text = mem .. "MB"
	cPl.Text = #Players:GetPlayers() .. "/" .. Players.MaxPlayers

	table.remove(hist, 1); hist[GN] = f
	for i = 1, GN do bars[i].Size = UDim2.new(1 / GN, -2, math.clamp(hist[i] / 120, 0.04, 1), 0) end

	local t = math.floor(os.clock() - T0)
	iSession(string.format("%02d:%02d:%02d", t // 3600, (t % 3600) // 60, t % 60))
	local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
	if hrp then
		local p = hrp.Position
		iPos(string.format("%d, %d, %d", math.floor(p.X), math.floor(p.Y), math.floor(p.Z)))
	end
	local ct = Lighting.ClockTime
	iClock(string.format("%02d:%02d", math.floor(ct) % 24, math.floor((ct % 1) * 60)))

	if S.nametags then updateTags() end
	if S.hideOthers then setOthersHidden(true) end

	if f < 20 and os.clock() - lastWarn > 8 then
		lastWarn = os.clock()
		Log("FPS rendah terdeteksi: " .. f, "WARN")
	end
end)

------------------------------------------------------------------
-- EVENTS -> LOG
------------------------------------------------------------------
bind(Players.PlayerAdded, function(p) Log("Pemain masuk: " .. p.Name, "INFO") end)
bind(Players.PlayerRemoving, function(p)
	Log("Pemain keluar: " .. p.Name, "INFO")
	if dots[p] then dots[p]:Destroy(); dots[p] = nil end
	if tags[p] then tags[p].gui:Destroy(); tags[p] = nil end
end)
local function hookChar(c)
	Log("Karakter spawn", "OK")
	local h = c:WaitForChild("Humanoid", 5)
	if h then bind(h.Died, function() Log("Karakter mati", "WARN") end) end
	if S.trail then task.wait(0.5); buildTrail(c) end
end
bind(LP.CharacterAdded, hookChar)
if LP.Character then task.spawn(hookChar, LP.Character) end

------------------------------------------------------------------
-- UNLOAD
------------------------------------------------------------------
Unload = function()
	suppress = true
	pcall(setFullbright, false)
	pcall(setOthersHidden, false)
	pcall(clearTags)
	pcall(clearTrail)
	for _, o in ipairs(createdFx) do pcall(function() o:Destroy() end) end
	local cam = workspace.CurrentCamera
	if cam then cam.FieldOfView = defaultFov end
	LP.CameraMaxZoomDistance = defaultMaxZoom
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	Gui:Destroy()
end

------------------------------------------------------------------
-- BOOT SPLASH
------------------------------------------------------------------
selectTab("Dashboard")

local Splash = new("CanvasGroup", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.Bg, BorderSizePixel = 0, ZIndex = 100, Parent = Win })
local sT = txt(Splash, "NEXUS", 38, nil, Enum.Font.GothamBlack, Enum.TextXAlignment.Center)
sT.Position = UDim2.new(0, 0, 0.5, -64); sT.Size = UDim2.new(1, 0, 0, 44); accent(sT, "TextColor3")
local sS = txt(Splash, "booting...", 11, Theme.Dim, Enum.Font.Code, Enum.TextXAlignment.Center)
sS.Position = UDim2.new(0, 0, 0.5, -14); sS.Size = UDim2.new(1, 0, 0, 16)
local sTrack = new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, 14), Size = UDim2.new(0.5, 0, 0, 4), BackgroundColor3 = Theme.Stroke, BorderSizePixel = 0, Parent = Splash }, { corner(2) })
local sFill = new("Frame", { Size = UDim2.fromScale(0, 1), BorderSizePixel = 0, Parent = sTrack }, { corner(2) })
accent(sFill, "BackgroundColor3")

task.spawn(function()
	local steps = { "Initializing core", "Binding input handlers", "Loading visual modules", "Calibrating radar", "Syncing client state", "Ready" }
	for i, s in ipairs(steps) do
		sS.Text = s .. "..."
		Log(s, i == #steps and "OK" or "INFO")
		tw(sFill, 0.2, { Size = UDim2.fromScale(i / #steps, 1) })
		task.wait(0.22)
	end
	task.wait(0.15)
	tw(Splash, 0.35, { GroupTransparency = 1 })
	task.wait(0.4)
	Splash:Destroy()
	Toast("NEXUS ONLINE", "Tekan " .. S.toggleKey.Name .. " atau tap orb N", Theme.Good)
end)
