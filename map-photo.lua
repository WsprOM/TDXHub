--// WSPR MAP PHOTO  (a small tool of its own, not part of Wspr.lua)
--// Run it in a match, before placing towers. It looks straight down on the middle of the map and hides the
--// game's screens, Wspr, health bars and every player. Take the screenshot, then press P: everything comes back.
local PLAYERS, UIS, RUN = game:GetService("Players"), game:GetService("UserInputService"), game:GetService("RunService")
local CAS, LIGHT, SGUI = game:GetService("ContextActionService"), game:GetService("Lighting"), game:GetService("StarterGui")
local LP = PLAYERS.LocalPlayer
local env = typeof(getgenv) == "function" and getgenv() or _G
if env.WsprMapPhoto then pcall(env.WsprMapPhoto) end   -- run twice: the first one stops

local FOV = 20                 -- a narrow lens from far up: walls and buildings hardly lean
local K = Enum.KeyCode
local HELP = "MAP PHOTO\n\nWASD / arrows   move\nMouse wheel or Q / E   zoom\nR   turn 90°\nC   back to the middle\nL   clear fog and brighten, on / off\nX   hide what the mouse points at (a roof, a crane)\nZ   bring the last one back\nShift   move and zoom slowly\n\nH   hide this box, then take your screenshot\nP   finish"
local undo, cons, running = {}, {}, true
local old = {}                 -- [thing] = { property = its value before }

-- change a property and remember what it was
local function set(o, prop, v)
	pcall(function()
		if o[prop] == v then return end
		old[o] = old[o] or {}
		if old[o][prop] == nil then old[o][prop] = { o[prop] } end
		o[prop] = v
	end)
end
local function restore(o, prop)
	local was = old[o] and old[o][prop]
	if was then pcall(function() o[prop] = was[1] end) old[o][prop] = nil end
end

-- ---------- where the map is ----------
-- the middle and size come from where most of its parts are (the outer tenth is left out: far scenery would pull it away)
local function span(list)
	table.sort(list)
	return list[math.max(1, math.floor(#list * 0.1))], list[math.max(1, math.ceil(#list * 0.9))]
end
local function findMap()
	local root = workspace:FindFirstChild("Map") or workspace
	local xs, ys, zs = {}, {}, {}
	for _, p in ipairs(root:GetDescendants()) do
		if p:IsA("BasePart") and p.Transparency < 0.9 and p.Size.X < 1000 and p.Size.Z < 1000 then
			local at = p.Position
			table.insert(xs, at.X) table.insert(ys, at.Y) table.insert(zs, at.Z)
		end
	end
	if #xs < 10 then
		local ch = LP.Character
		local at = ch and ch:GetPivot().Position or Vector3.new(0, 0, 0)
		return at, 200, 200
	end
	local x1, x2 = span(xs)
	local z1, z2 = span(zs)
	table.sort(ys)
	return Vector3.new((x1 + x2) / 2, ys[math.ceil(#ys / 2)], (z1 + z2) / 2), x2 - x1, z2 - z1
end
local mid, sizeX, sizeZ = findMap()
local at, height, turn = mid, 500, 0
local goal = height            -- where the zoom is going: it glides there
local LOW, HIGH = 40, 9000
local function fit()
	local cam = workspace.CurrentCamera
	local aspect = cam.ViewportSize.X / math.max(1, cam.ViewportSize.Y)
	turn = sizeZ > sizeX and 90 or 0       -- the long side goes across the screen
	local long, short = math.max(sizeX, sizeZ), math.min(sizeX, sizeZ)
	at = mid
	height = math.max(100, math.max(short, long / aspect) * 1.25 / 2 / math.tan(math.rad(FOV / 2)))
	goal = height
end
fit()

-- ---------- the help box ----------
local gui = Instance.new("ScreenGui")
gui.Name, gui.IgnoreGuiInset, gui.ResetOnSpawn, gui.DisplayOrder = "WsprMapPhoto", true, false, 9999
local box = Instance.new("TextLabel")
box.AnchorPoint, box.Position = Vector2.new(0, 1), UDim2.new(0, 16, 1, -16)
box.Size, box.AutomaticSize = UDim2.fromOffset(0, 0), Enum.AutomaticSize.XY
box.BackgroundColor3, box.BackgroundTransparency, box.TextColor3 = Color3.fromRGB(14, 15, 22), 0.1, Color3.fromRGB(235, 236, 245)
box.Font, box.TextSize, box.TextXAlignment, box.Text = Enum.Font.GothamMedium, 14, Enum.TextXAlignment.Left, HELP
local pad = Instance.new("UIPadding")
pad.PaddingLeft, pad.PaddingRight, pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 14), UDim.new(0, 14), UDim.new(0, 12), UDim.new(0, 12)
pad.Parent = box
local corner = Instance.new("UICorner")
corner.CornerRadius, corner.Parent = UDim.new(0, 10), box
box.Parent = gui
gui.Parent = LP:WaitForChild("PlayerGui")

-- ---------- hiding ----------
local CORE = {}
for _, t in ipairs({ "PlayerList", "Health", "Backpack", "Chat", "EmotesMenu" }) do
	pcall(function() CORE[t] = SGUI:GetCoreGuiEnabled(Enum.CoreGuiType[t]) end)
end
local function hideScreens()
	for t in pairs(CORE) do pcall(function() SGUI:SetCoreGuiEnabled(Enum.CoreGuiType[t], false) end) end
	local roots = { LP:FindFirstChildOfClass("PlayerGui") }
	pcall(function() table.insert(roots, game:GetService("CoreGui")) end)
	pcall(function() if typeof(gethui) == "function" then table.insert(roots, gethui()) end end)
	for _, r in ipairs(roots) do
		pcall(function()
			for _, g in ipairs(r:GetDescendants()) do
				if g ~= gui and (g:IsA("ScreenGui") or g:IsA("BillboardGui") or g:IsA("Highlight")) then set(g, "Enabled", false) end
			end
		end)
	end
	-- health bars, names and outlines out in the world
	for _, g in ipairs(workspace:GetDescendants()) do
		if g:IsA("BillboardGui") or g:IsA("Highlight") then set(g, "Enabled", false)
		elseif g:IsA("Humanoid") then set(g, "DisplayDistanceType", Enum.HumanoidDisplayDistanceType.None) end
	end
end
-- every frame: the game keeps setting how see-through your character is
local function hidePlayers()
	for _, plr in ipairs(PLAYERS:GetPlayers()) do
		local ch = plr.Character
		if ch then
			for _, d in ipairs(ch:GetDescendants()) do
				if d:IsA("BasePart") or d:IsA("Decal") then set(d, "LocalTransparencyModifier", 1)
				elseif d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") then set(d, "Enabled", false) end
			end
		end
	end
end
local clear = false
local function setClear(on)
	clear = on
	local props = { FogStart = 1e6, FogEnd = 1e6, Brightness = 2.5, Ambient = Color3.fromRGB(150, 150, 150), OutdoorAmbient = Color3.fromRGB(150, 150, 150) }
	for k, v in pairs(props) do if on then set(LIGHT, k, v) else restore(LIGHT, k) end end
	local cam = workspace.CurrentCamera
	for _, holder in ipairs({ LIGHT, cam }) do
		for _, e in ipairs(holder:GetDescendants()) do
			if e:IsA("Atmosphere") then
				for _, k in ipairs({ "Density", "Haze", "Glare" }) do if on then set(e, k, 0) else restore(e, k) end end
			elseif e:IsA("DepthOfFieldEffect") or e:IsA("BlurEffect") or e:IsA("ColorCorrectionEffect") then
				if on then set(e, "Enabled", false) else restore(e, "Enabled") end
			end
		end
	end
end
-- hide one thing the mouse points at (what's hidden already is looked through)
local gone = {}
local function hidePart()
	local cam, m = workspace.CurrentCamera, UIS:GetMouseLocation()
	local ray = cam:ViewportPointToRay(m.X, m.Y)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	local skip = table.clone(gone)
	for _, plr in ipairs(PLAYERS:GetPlayers()) do if plr.Character then table.insert(skip, plr.Character) end end
	for _ = 1, 60 do
		rp.FilterDescendantsInstances = skip
		local hit = workspace:Raycast(ray.Origin, ray.Direction * (height + 5000), rp)
		if not hit or hit.Instance:IsA("Terrain") then return end
		table.insert(skip, hit.Instance)
		if hit.Instance.Transparency < 0.95 then
			table.insert(gone, hit.Instance)
			set(hit.Instance, "LocalTransparencyModifier", 1)
			return
		end
	end
end

-- ---------- finishing ----------
local function stop()
	if not running then return end
	running = false
	env.WsprMapPhoto = nil
	for _, c in ipairs(cons) do pcall(function() c:Disconnect() end) end
	pcall(function() RUN:UnbindFromRenderStep("WsprMapPhoto") end)
	pcall(function() CAS:UnbindAction("WsprMapPhoto") end)
	pcall(function() CAS:UnbindAction("WsprMapPhotoWheel") end)
	for o, props in pairs(old) do for k, was in pairs(props) do pcall(function() o[k] = was[1] end) end end
	for t, on in pairs(CORE) do pcall(function() SGUI:SetCoreGuiEnabled(Enum.CoreGuiType[t], on) end) end
	for _, f in ipairs(undo) do pcall(f) end
	gui:Destroy()
end
env.WsprMapPhoto = stop

-- ---------- the camera ----------
local cam = workspace.CurrentCamera
local camWas = { cam.CameraType, cam.FieldOfView, cam.CFrame }
table.insert(undo, function()
	local c = workspace.CurrentCamera
	c.CFrame, c.FieldOfView, c.CameraType = camWas[3], camWas[2], camWas[1]
end)
-- the keys are the tool's while it runs, so your character stays where it is
CAS:BindActionAtPriority("WsprMapPhoto", function(_, state, input)
	if state == Enum.UserInputState.Begin then
		local k = input.KeyCode
		if k == K.P then stop()
		elseif k == K.H then gui.Enabled = not gui.Enabled
		elseif k == K.R then turn = (turn + 90) % 360
		elseif k == K.C then fit()
		elseif k == K.L then setClear(not clear)
		elseif k == K.X then hidePart()
		elseif k == K.Z then
			local p = table.remove(gone)
			if p then restore(p, "LocalTransparencyModifier") end
		end
	end
	return Enum.ContextActionResult.Sink
end, false, 100000, K.W, K.A, K.S, K.D, K.Up, K.Left, K.Down, K.Right, K.Q, K.E, K.R, K.C, K.L, K.X, K.Z, K.H, K.P, K.Space)
-- the mouse wheel: up is closer. (It's bound as well, so the game doesn't use it for its own camera meanwhile)
pcall(function()
	CAS:BindActionAtPriority("WsprMapPhotoWheel", function() return Enum.ContextActionResult.Sink end, false, 100000, Enum.UserInputType.MouseWheel)
end)
table.insert(cons, UIS.InputChanged:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.MouseWheel then return end
	local fine = UIS:IsKeyDown(K.LeftShift)
	goal = math.clamp(goal * (fine and 0.98 or 0.88) ^ math.clamp(input.Position.Z, -3, 3), LOW, HIGH)
end))
RUN:BindToRenderStep("WsprMapPhoto", Enum.RenderPriority.Last.Value, function(dt)
	local function down(a, b) return (UIS:IsKeyDown(a) or (b and UIS:IsKeyDown(b))) and 1 or 0 end
	local slow = down(K.LeftShift) == 1 and 0.2 or 1
	goal = math.clamp(goal * (1 + (down(K.Q) - down(K.E)) * dt * 0.8 * slow), LOW, HIGH)
	height += (goal - height) * math.min(1, dt * 14)
	if math.abs(goal - height) < goal * 0.0005 then height = goal end   -- there: it stands still for the picture
	local rot = CFrame.Angles(0, math.rad(turn), 0) * CFrame.Angles(-math.pi / 2, 0, 0)
	local step = height * 0.25 * dt * slow
	at += rot.RightVector * (down(K.D, K.Right) - down(K.A, K.Left)) * step + rot.UpVector * (down(K.W, K.Up) - down(K.S, K.Down)) * step
	local c = workspace.CurrentCamera
	c.CameraType, c.FieldOfView = Enum.CameraType.Scriptable, FOV
	c.CFrame = CFrame.new(at + Vector3.new(0, height, 0)) * rot
	c.Focus = CFrame.new(at)
	hidePlayers()
end)
setClear(true)
hideScreens()
-- new health bars and screens the game opens later
task.spawn(function()
	while running do
		task.wait(1)
		if running then hideScreens() end
	end
end)
