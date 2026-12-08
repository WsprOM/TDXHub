--[[
	Wspr  ·  tower HUD and automation for Tower Defense X

	What it does
	  · Lists your towers live (hash, level, health, damage / cash / healing) and lets you inspect any of them.
	  · Auto-replace: a tower of yours that DIES is placed again on the same spot and upgraded back to its old
	    level along the same paths you used. A tower you SELL is left alone unless you ask for it.
	  · Auto-ability: fires every ability that needs no aiming the moment it's ready and affordable.
	  · A status card while the window is hidden, pop-up notifications, floating tags and glow on your towers.

	How the tower list works (stateless - nothing is "bound" to a model, so nothing can be lost)
	  1. Once, Wspr finds the GAME'S OWN tower list: a GetTowers()-style module function,
	     or (via getgc) the table the client keeps its tower objects in.
	  2. Every refresh it reads that list again from scratch: each tower object gives its hash, its current
	     model, its level and whether it's yours. Tower folders are read the same way as a fallback.
	  An upgrade that swaps a model simply appears as the new model on the next refresh.

	Controls:  RightShift = hide / show    End = unload    × top right (click twice) = unload
	           – = minimise    ⛶ = bigger window    drag the top strip, sidebar or a page header to move    Esc = cancel / unfocus
]]

local REPO = "WsprOM/TDXHub"   -- your GitHub repo: name/repo
local VERSION = "1.16.22"   -- bump on every release (major.minor.patch[-alpha|-beta]) and note it in the README changelog
local G = (typeof(getgenv) == "function" and getgenv()) or _G
-- one copy at a time: auto-execute and the copy queued for a teleport can both start Wspr in the same server.
-- The second one to arrive while the first is still starting leaves it alone
do
	local b = G.WsprBooting
	if type(b) == "table" and b.Job == game.JobId and os.clock() - b.T < 40 then
		print("[Wspr] " .. VERSION .. "  ·  already starting, so this copy stopped")
		return
	end
	G.WsprBooting = { T = os.clock(), Job = game.JobId }
end
if G.Wspr and G.Wspr.Unload then pcall(G.Wspr.Unload) end
if G.Eleven and G.Eleven.Unload then pcall(G.Eleven.Unload) end  -- old name
if G.PrismHolo and G.PrismHolo.Unload then pcall(G.PrismHolo.Unload) end  -- old name

-- started from auto-execute or right after a teleport, the game (and you) may not exist yet: wait.
-- Without this LocalPlayer is nil and everything that asks "is this tower mine?" breaks.
if not game:IsLoaded() then game.Loaded:Wait() end
local S = setmetatable({}, { __index = function(t, k) local s = game:GetService(k) rawset(t, k, s) return s end })
while not S.Players.LocalPlayer do S.Players:GetPropertyChangedSignal("LocalPlayer"):Wait() end
local LP = S.Players.LocalPlayer
local Live = { Conns = {}, Alive = true, Start = os.clock() }
local Con, Hash, D, Reg, Tele, App, AR, AB, UQ, SR, VS, AJ, BL, GD = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
local function On(sig, fn) local c = sig:Connect(fn) table.insert(Live.Conns, c) return c end
-- disconnect one and forget it (things that connect again each time they start, like guide mode)
function Live.Drop(c)
	if not c then return end
	pcall(function() c:Disconnect() end)
	for i = #Live.Conns, 1, -1 do if Live.Conns[i] == c then table.remove(Live.Conns, i) end end
end
-- what Wspr costs: its own work each frame (ms) and the requests it sends the game, over the last minute.
-- Shown on the About page and in Copy Report.
local Perf = { Buckets = {}, Cur = { T = 0, Worst = 0, Frames = 0, Sent = 0 }, CurAt = os.clock() }
function Perf.Roll()
	local now = os.clock()
	if now - Perf.CurAt >= 1 then
		table.insert(Perf.Buckets, Perf.Cur)
		if #Perf.Buckets > 60 then table.remove(Perf.Buckets, 1) end
		Perf.Cur = { T = 0, Worst = 0, Frames = 0, Sent = 0 }
		Perf.CurAt = now
	end
end
function Perf.Add(ms, frame)
	Perf.Roll()
	local c = Perf.Cur
	c.T += ms
	if frame then c.Frames += 1 end
	if ms > c.Worst then c.Worst = ms end
end
function Perf.Sent() Perf.Cur.Sent += 1 end
function Perf.Summary()
	local t, frames, worst, sent = 0, 0, 0, 0
	for _, b in ipairs(Perf.Buckets) do
		t += b.T
		frames += b.Frames
		sent += b.Sent
		if b.Worst > worst then worst = b.Worst end
	end
	local secs = #Perf.Buckets
	return { PerFrame = frames > 0 and t / frames or 0, PerSec = secs > 0 and t / secs or 0, Worst = worst, Sent = sent, Secs = secs }
end

--// ==========================================================
--// CONFIG  (saved in Wspr.json in the executor's workspace folder)
--// ==========================================================
local Cfg = {
	ToggleKey = "RightShift", UnloadKey = "End", TowerPics = true, Tags = true, Glow = true, SpyLog = false, AutoReplace = false, ReUpgrade = true, ReplaceSold = false,
	WaveSource = false, PlaceFormat = false, SellFormat = false, AutoAbility = false, AbilityOff = {}, StatusHud = true, HudPos = false, MiniHudPos = false,
	ARSkip = {}, ARMinCash = {}, UQGroups = {}, LoadoutExtra = {}, Pinned = false, WinPos = false, Page = "Overview",
	Theme = "Midnight", Accent = "Iris", UIScale = 1, Toasts = true, Sort = "Hash", Zoomed = false, BigMinimize = false, DevMode = false, UpgradeQueue = true, ChainAbilities = true, ReplayWaves = true, LoadAfterTeleport = true,
	AutoSkip = false, SkipMode = "all", SkipWaves = "", SkipFormat = false,
	ReplaySkips = true, ReplaySkipTiming = true, ReplaySpeed = true, ReplayActs = true, ReplaySkipMissing = true, ReplayCatchUp = true, ReplayGiveUp = 30, ReplayGap = 0, AutoPlay = false, AutoPlayMap = true,
	BattleLog = true, BattleKeep = 20, LastJoin = false, SpeedFormat = false, GuidePos = false, GuideKey = "RightBracket",
	AbilityKeys = {}, AbilityBar = true, AbilityBarPos = false, AimCalls = {}, AimRules = {}, Profile = "Default", Profiles = {},
	LobbyWindow = true, AutoJoin = false, JoinPick = "Matchmaking · Easy", JoinDelay = 10, JoinCalls = false, LobbyPage = "Auto join", JoinMinimize = true, JoinFollowAuto = false, MapVote = false, MapScreen = false, MapVip = false, AutoLobby = false, FarmOn = false, PlayOnce = false, AutoAlso = {}, FarmRun = false, FarmMaxMatches = 0, FarmMaxHours = 0, FarmMaxLosses = 0, FarmWrongMap = "Stay", AutoEquip = true, EquipCall = false, UnequipCall = false, EquipOK = false, InvOpen = false,
}
local DEFAULTS = {}
for k, v in pairs(Cfg) do DEFAULTS[k] = type(v) == "table" and table.clone(v) or v end
-- options whose "off" value is false but whose real value is a table or a string
local FLEX = { MapScreen = "table", PlayOnce = "table", FarmRun = "table", EquipCall = "table", UnequipCall = "table", EquipOK = "table", InvOpen = "table", AbilityBarPos = "table", GuidePos = "table", AutoPlay = "string", LastJoin = "table", SpeedFormat = "table", WaveSource = "string", PlaceFormat = "table", SellFormat = "table", SkipFormat = "table", JoinCalls = "table", HudPos = "table", MiniHudPos = "table", Pinned = "table", WinPos = "table" }
local LISTS = { AbilityOff = true, ARSkip = true, LoadoutExtra = true }
-- options that map a name to a number
local MAPS = { ARMinCash = true }
-- upgrade groups: id ("refractor", "refractor#2"...) -> { Name = "Refractor", Target = { 2, 5 }, First = { 2, 4 } (optional),
-- On = true, Count = 1 (optional: how many towers; none = all the rest) }
local function validGroups(v)
	if type(v) ~= "table" then return false end
	for k, g in pairs(v) do
		if type(k) ~= "string" or type(g) ~= "table" or type(g.Name) ~= "string" or type(g.Target) ~= "table" or type(g.On) ~= "boolean" then return false end
		for i, n in pairs(g.Target) do if type(i) ~= "number" or type(n) ~= "number" then return false end end
		if g.First ~= nil then
			if type(g.First) ~= "table" then return false end
			for i, n in pairs(g.First) do if type(i) ~= "number" or type(n) ~= "number" then return false end end
		end
		if g.Count ~= nil and type(g.Count) ~= "number" then return false end
	end
	return true
end
local Store = { File = "Wspr.json", OldFile = "Eleven.json" }
Store.Can = typeof(writefile) == "function" and typeof(readfile) == "function" and typeof(isfile) == "function"
-- a hand-edited or broken settings file must never break Wspr: only values of the right type are taken
function Store.Accept(k, v)
	local def = DEFAULTS[k]
	if def == nil then return false end
	if FLEX[k] then return v == false or type(v) == FLEX[k] end
	if LISTS[k] then
		if type(v) ~= "table" then return false end
		for i, x in pairs(v) do if type(i) ~= "number" or type(x) ~= "string" then return false end end
		return true
	end
	if k == "UQGroups" then return validGroups(v) end
	if k == "AbilityKeys" then
		-- "EDJ · Encore" -> { K = "F", All = true (optional) }
		if type(v) ~= "table" then return false end
		for name, b in pairs(v) do
			if type(name) ~= "string" or type(b) ~= "table" or type(b.K) ~= "string" or (b.All ~= nil and type(b.All) ~= "boolean") then return false end
		end
		return true
	end
	if k == "AimCalls" then
		-- "Medic · Uber" -> { Remote = "ReplicatedStorage.Remotes.X", Method, N, Args = { {t="self"}, {t="target"}, {t="v",v=1} }, Self, Target }
		if type(v) ~= "table" then return false end
		for name, c in pairs(v) do
			if type(name) ~= "string" or type(c) ~= "table" or type(c.Remote) ~= "string" or type(c.N) ~= "number" or type(c.Args) ~= "table"
				or type(c.Target) ~= "number" then return false end
			for _, x in pairs(c.Args) do if type(x) ~= "table" or type(x.t) ~= "string" then return false end end
		end
		return true
	end
	if k == "Profiles" then
		-- "Voidmare" -> { UQGroups = ..., AutoReplace = true, ... } (each value is checked again when it's loaded)
		if type(v) ~= "table" then return false end
		for name, d in pairs(v) do if type(name) ~= "string" or type(d) ~= "table" then return false end end
		return true
	end
	if k == "AimRules" then
		-- "Medic · Uber" -> { On = true, Targets = { "Phaser", "Refractor" } (first one first), Wave = 0 (from this wave on) }
		if type(v) ~= "table" then return false end
		for name, r in pairs(v) do
			if type(name) ~= "string" or type(r) ~= "table" or type(r.On) ~= "boolean" or type(r.Targets) ~= "table"
				or (r.Wave ~= nil and type(r.Wave) ~= "number") then return false end
			for i, x in pairs(r.Targets) do if type(i) ~= "number" or type(x) ~= "string" then return false end end
		end
		return true
	end
	if MAPS[k] then
		if type(v) ~= "table" then return false end
		for i, x in pairs(v) do if type(i) ~= "string" or type(x) ~= "number" then return false end end
		return true
	end
	return type(v) == type(def)
end
function Store.Load()
	if not Store.Can then return end
	-- rename the old Eleven settings file to Wspr.json (executors have no rename: copy, then delete)
	pcall(function()
		if not isfile(Store.File) and isfile(Store.OldFile) then
			writefile(Store.File, readfile(Store.OldFile))
			if isfile(Store.File) and typeof(delfile) == "function" then delfile(Store.OldFile) end
			Store.Renamed = true
		end
	end)
	local ok, err = pcall(function()
		local file = isfile(Store.File) and Store.File or (isfile(Store.OldFile) and Store.OldFile)
		if file then
			local data = S.HttpService:JSONDecode(readfile(file))
			if type(data) ~= "table" then error("not a settings table") end
			for k, v in pairs(data) do
				if Store.Accept(k, v) then Cfg[k] = v else Store.Skipped = (Store.Skipped or 0) + 1 end
			end
		end
	end)
	if not ok then Store.LoadError = tostring(err) end
end
-- saves are batched: many quick changes (dragging, switching pages) write the file once
function Store.Flush()
	Store.Pending = false
	if not Store.Dirty then return end
	Store.Dirty = false
	if Store.Can then
		-- in the lobby the window shows other pages: keep the match page you were on for next time
		local data = Cfg
		if Live.Lobby and Store.MatchPage then
			data = table.clone(Cfg)
			data.Page = Store.MatchPage
		end
		local ok, err = pcall(function() writefile(Store.File, S.HttpService:JSONEncode(data)) end)
		if not ok then Store.SaveError = tostring(err) end
	end
end
function Store.Save()
	Store.Dirty = true
	if not Store.Pending then
		Store.Pending = true
		task.delay(0.5, Store.Flush)
	end
end
Store.Load()

--// ==========================================================
--// THEME
--// ==========================================================
local function rgb(r, g, b) return Color3.fromRGB(r, g, b) end
local T = {
	-- surfaces, darkest to lightest
	Bg = rgb(14, 15, 20), Side = rgb(18, 19, 25), Card = rgb(24, 25, 33), Raised = rgb(33, 35, 45), Hover = rgb(41, 43, 55),
	Ink = rgb(8, 9, 13), White = Color3.new(1, 1, 1),
	-- text
	Text = rgb(242, 243, 248), Sub = rgb(160, 164, 182), Muted = rgb(108, 112, 132),
	-- states
	Good = rgb(52, 211, 153), Warn = rgb(251, 191, 36), Bad = rgb(248, 113, 113), Info = rgb(56, 189, 248),
	ACCENTS = {
		{ "Iris", rgb(124, 108, 255) }, { "Ocean", rgb(59, 130, 246) }, { "Cyan", rgb(34, 211, 238) }, { "Mint", rgb(45, 212, 167) },
		{ "Lime", rgb(132, 204, 22) }, { "Gold", rgb(232, 170, 20) }, { "Sunset", rgb(255, 138, 76) }, { "Rose", rgb(255, 92, 138) },
	},
	-- colour themes: the surfaces and text. Each one comes with an accent that suits it (you can change the accent after)
	THEMES = {
		{ Name = "Midnight", Accent = "Iris", GlassTop = rgb(20, 21, 30), GlassBottom = rgb(11, 12, 16), Bg = rgb(14, 15, 20), Side = rgb(18, 19, 25), Card = rgb(24, 25, 33), Raised = rgb(33, 35, 45), Hover = rgb(41, 43, 55),
			Ink = rgb(8, 9, 13), Text = rgb(242, 243, 248), Sub = rgb(160, 164, 182), Muted = rgb(108, 112, 132) },
		{ Name = "Graphite", Accent = "Ocean", Bg = rgb(18, 18, 18), Side = rgb(23, 23, 23), Card = rgb(30, 30, 30), Raised = rgb(40, 40, 40), Hover = rgb(50, 50, 50),
			Ink = rgb(10, 10, 10), Text = rgb(240, 240, 240), Sub = rgb(165, 165, 165), Muted = rgb(115, 115, 115) },
		{ Name = "OLED", Accent = "Mint", Bg = rgb(0, 0, 0), Side = rgb(6, 6, 8), Card = rgb(13, 13, 16), Raised = rgb(24, 24, 28), Hover = rgb(34, 34, 40),
			Ink = rgb(0, 0, 1), Text = rgb(245, 245, 250), Sub = rgb(155, 155, 165), Muted = rgb(100, 100, 110) },
		{ Name = "Abyss", Accent = "Cyan", Bg = rgb(10, 16, 28), Side = rgb(13, 21, 36), Card = rgb(18, 28, 46), Raised = rgb(26, 39, 62), Hover = rgb(34, 49, 76),
			Ink = rgb(5, 9, 17), Text = rgb(232, 240, 255), Sub = rgb(146, 166, 198), Muted = rgb(96, 114, 145) },
		{ Name = "Forest", Accent = "Lime", Bg = rgb(12, 20, 16), Side = rgb(15, 25, 20), Card = rgb(20, 33, 27), Raised = rgb(29, 46, 38), Hover = rgb(37, 57, 47),
			Ink = rgb(6, 12, 9), Text = rgb(234, 245, 238), Sub = rgb(150, 177, 162), Muted = rgb(101, 127, 113) },
		{ Name = "Nebula", Accent = "Rose", Bg = rgb(20, 14, 30), Side = rgb(25, 18, 37), Card = rgb(33, 24, 49), Raised = rgb(45, 33, 66), Hover = rgb(56, 42, 80),
			Ink = rgb(12, 8, 19), Text = rgb(244, 238, 255), Sub = rgb(176, 160, 204), Muted = rgb(122, 106, 150) },
		{ Name = "Ember", Accent = "Sunset", Bg = rgb(24, 14, 14), Side = rgb(30, 17, 17), Card = rgb(40, 23, 23), Raised = rgb(54, 32, 31), Hover = rgb(66, 40, 38),
			Ink = rgb(14, 8, 8), Text = rgb(255, 240, 236), Sub = rgb(199, 163, 156), Muted = rgb(143, 110, 104) },
		{ Name = "Mocha", Accent = "Gold", Bg = rgb(26, 21, 18), Side = rgb(32, 26, 22), Card = rgb(42, 34, 29), Raised = rgb(56, 46, 39), Hover = rgb(68, 56, 48),
			Ink = rgb(15, 12, 10), Text = rgb(245, 236, 226), Sub = rgb(190, 172, 155), Muted = rgb(135, 118, 103) },
		-- gradient themes: the window's glass runs from one colour to another (corner to corner), and cards let it show through
		{ Name = "Aurora", Accent = "Mint", Gradient = true, GlassTop = rgb(16, 64, 72), GlassMid = rgb(22, 42, 74), GlassBottom = rgb(48, 22, 78),
			Bg = rgb(16, 22, 34), Side = rgb(14, 27, 37), Card = rgb(22, 32, 48), Raised = rgb(32, 45, 64), Hover = rgb(41, 56, 78),
			Ink = rgb(8, 12, 20), Text = rgb(236, 246, 250), Sub = rgb(152, 178, 196), Muted = rgb(104, 128, 148) },
		{ Name = "Sunset", Accent = "Sunset", Gradient = true, GlassTop = rgb(92, 36, 50), GlassMid = rgb(68, 24, 60), GlassBottom = rgb(30, 18, 54),
			Bg = rgb(30, 16, 30), Side = rgb(37, 18, 35), Card = rgb(46, 24, 42), Raised = rgb(62, 34, 56), Hover = rgb(76, 42, 68),
			Ink = rgb(16, 8, 16), Text = rgb(255, 240, 240), Sub = rgb(208, 166, 178), Muted = rgb(150, 112, 128) },
		{ Name = "Ocean", Accent = "Cyan", Gradient = true, GlassTop = rgb(10, 66, 100), GlassMid = rgb(10, 40, 76), GlassBottom = rgb(8, 20, 48),
			Bg = rgb(10, 22, 40), Side = rgb(10, 27, 47), Card = rgb(16, 34, 58), Raised = rgb(24, 48, 78), Hover = rgb(32, 60, 94),
			Ink = rgb(4, 10, 22), Text = rgb(230, 244, 255), Sub = rgb(140, 176, 206), Muted = rgb(92, 124, 156) },
		{ Name = "Synthwave", Accent = "Rose", Gradient = true, GlassTop = rgb(78, 22, 96), GlassMid = rgb(54, 18, 82), GlassBottom = rgb(22, 14, 58),
			Bg = rgb(24, 14, 40), Side = rgb(29, 16, 47), Card = rgb(38, 22, 60), Raised = rgb(52, 32, 80), Hover = rgb(64, 40, 96),
			Ink = rgb(12, 6, 22), Text = rgb(248, 238, 255), Sub = rgb(190, 162, 216), Muted = rgb(132, 108, 160) },
		{ Name = "Emerald", Accent = "Lime", Gradient = true, GlassTop = rgb(14, 74, 54), GlassMid = rgb(12, 50, 46), GlassBottom = rgb(8, 28, 36),
			Bg = rgb(10, 26, 24), Side = rgb(11, 31, 27), Card = rgb(16, 40, 34), Raised = rgb(24, 54, 46), Hover = rgb(32, 66, 56),
			Ink = rgb(4, 14, 12), Text = rgb(232, 250, 242), Sub = rgb(146, 190, 172), Muted = rgb(98, 138, 122) },
		{ Name = "Inferno", Accent = "Gold", Gradient = true, GlassTop = rgb(100, 42, 16), GlassMid = rgb(72, 22, 20), GlassBottom = rgb(30, 10, 16),
			Bg = rgb(32, 14, 14), Side = rgb(39, 16, 15), Card = rgb(50, 22, 20), Raised = rgb(66, 32, 28), Hover = rgb(80, 40, 34),
			Ink = rgb(18, 6, 6), Text = rgb(255, 242, 232), Sub = rgb(214, 172, 150), Muted = rgb(156, 116, 98) },
		{ Name = "Twilight", Accent = "Ocean", Gradient = true, GlassTop = rgb(36, 42, 100), GlassMid = rgb(46, 32, 86), GlassBottom = rgb(66, 24, 72),
			Bg = rgb(20, 18, 40), Side = rgb(23, 21, 47), Card = rgb(30, 28, 60), Raised = rgb(42, 40, 80), Hover = rgb(52, 50, 96),
			Ink = rgb(10, 8, 22), Text = rgb(240, 240, 255), Sub = rgb(168, 168, 214), Muted = rgb(114, 112, 160) },
		{ Name = "Glacier", Accent = "Iris", Gradient = true, GlassTop = rgb(38, 76, 100), GlassMid = rgb(30, 48, 82), GlassBottom = rgb(26, 24, 60),
			Bg = rgb(18, 24, 40), Side = rgb(19, 28, 46), Card = rgb(26, 36, 58), Raised = rgb(36, 50, 76), Hover = rgb(46, 62, 92),
			Ink = rgb(8, 12, 22), Text = rgb(236, 244, 255), Sub = rgb(160, 180, 210), Muted = rgb(108, 126, 156) },
	},
	Font = Enum.Font.GothamMedium, Regular = Enum.Font.Gotham, Bold = Enum.Font.GothamBold, Black = Enum.Font.GothamBlack, Mono = Enum.Font.Code,
}
T.SURFACE_KEYS = { "Bg", "Side", "Card", "Raised", "Hover", "Ink", "Text", "Sub", "Muted" }
function T.FindTheme(name)
	for _, th in ipairs(T.THEMES) do if th.Name == name then return th end end
	return T.THEMES[1]
end
function T.FindAccent(name)
	for _, a in ipairs(T.ACCENTS) do if a[1] == name then return a end end
	return T.ACCENTS[1]
end
function T.SetTheme(name)
	local th = T.FindTheme(name)
	T.ThemeName = th.Name
	for _, k in ipairs(T.SURFACE_KEYS) do T[k] = th[k] end
	-- older names the engine code uses
	T.Label, T.Sec, T.Ter, T.Dim, T.Faint = T.Text, T.Sub, T.Muted, T.Sub, T.Muted
	if T.Accent then T.AccentLo = T.Accent:Lerp(T.Ink, 0.35) end
	-- the window's glass: a top-to-bottom gradient a little lighter than the background at the top, darker below
	T.GlassTop = th.GlassTop or th.Bg:Lerp(th.Raised, 0.3)
	T.GlassBottom = th.GlassBottom or th.Bg:Lerp(th.Ink, 0.5)
	-- gradient themes: a middle colour, corner-to-corner on the window (side to side on the bar), see-through cards
	T.Gradient = th.Gradient and true or false
	T.GlassMid = th.GlassMid
	T.GlassAngle = th.Gradient and 35 or 90
	T.BarAngle = th.Gradient and 0 or 90
	T.CardAlpha = th.Gradient and 0.2 or 0
end
-- the glass colours as a gradient
function T.GlassSeq(th)
	local a, m, b = T.GlassTop, T.GlassMid, T.GlassBottom
	if th then a, m, b = th.GlassTop or th.Bg, th.GlassMid, th.GlassBottom or th.Ink end
	if m then return ColorSequence.new({ ColorSequenceKeypoint.new(0, a), ColorSequenceKeypoint.new(0.5, m), ColorSequenceKeypoint.new(1, b) }) end
	return ColorSequence.new(a, b)
end
function T.SetAccent(name)
	local pick = T.FindAccent(name)
	T.AccentName, T.Accent = pick[1], pick[2]
	T.AccentHi = T.Accent:Lerp(T.White, 0.18)
	T.AccentLo = T.Accent:Lerp(T.Ink, 0.35)
end
T.SetTheme(Cfg.Theme)
T.SetAccent(Cfg.Accent)
T.Green, T.Yellow, T.Red, T.Cyan, T.Violet = T.Good, T.Warn, T.Bad, T.Info, rgb(167, 139, 250)
do -- Roblox's Builder Sans; Gotham on older clients
	local function pick(name, fallback)
		local ok, f = pcall(function() return Enum.Font[name] end)
		return (ok and f) or fallback
	end
	T.Regular = pick("BuilderSans", T.Regular)
	T.Font = pick("BuilderSansMedium", T.Font)
	T.Bold = pick("BuilderSansBold", T.Bold)
	T.Black = pick("BuilderSansExtraBold", T.Black)
	T.Mono = pick("RobotoMono", T.Mono)
end
-- every hash maps to its own hue (golden-ratio spacing keeps neighbours distinct)
function T.HashColor(h)
	if h == nil then return rgb(120, 126, 160) end
	local n = tonumber(h)
	if not n then
		n = 0
		local s = tostring(h)
		for i = 1, #s do n = (n * 31 + string.byte(s, i)) % 1000003 end
	end
	return Color3.fromHSV((n * 0.61803398875) % 1, 0.55, 1)
end
function T.NameColor(name)
	local n = 0
	local s = string.lower(tostring(name or ""))
	for i = 1, #s do n = (n * 31 + string.byte(s, i)) % 1000003 end
	return Color3.fromHSV((n * 0.61803398875) % 1, 0.5, 0.95)
end
function T.Hex(c) return string.format("#%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5)) end
function T.Logo() -- the brand gradient
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, T.Accent:Lerp(T.White, 0.1)),
		ColorSequenceKeypoint.new(1, Color3.fromHSV((select(1, T.Accent:ToHSV()) + 0.12) % 1, 0.65, 1)),
	})
end

-- theme bindings: properties that follow the accent colour, repainted when you pick another one
local Theme = { Binds = {}, Painters = {} }
function Theme.Bind(inst, prop, fn)
	local b = Theme.Binds[inst]
	if not b then b = {} Theme.Binds[inst] = b end
	b[prop] = fn
	inst[prop] = fn()
	return inst
end
function Theme.Paint(inst, fn) Theme.Painters[inst] = fn fn() return fn end
function Theme.Prune()
	for inst in pairs(Theme.Binds) do if not inst.Parent then Theme.Binds[inst] = nil end end
	for inst in pairs(Theme.Painters) do if not inst.Parent then Theme.Painters[inst] = nil end end
end
function Theme.Apply()
	Theme.Prune()
	for inst, b in pairs(Theme.Binds) do for prop, fn in pairs(b) do pcall(function() inst[prop] = fn() end) end end
	for _, fn in pairs(Theme.Painters) do pcall(fn) end
end
-- change the theme or accent while Wspr is open. change() updates T; then every colour on screen that was one of
-- the old theme colours becomes the matching new one, and the accent bindings repaint.
-- Things that must keep their own colour (theme previews, accent swatches) carry the attribute WsprFixed.
Theme.RECOLOR_KEYS = { "Bg", "Side", "Card", "Raised", "Hover", "Ink", "Text", "Sub", "Muted", "Accent", "AccentHi", "AccentLo" }
Theme.PROPS = {
	GuiObject = { "BackgroundColor3" }, TextLabel = { "TextColor3" }, TextButton = { "TextColor3" }, TextBox = { "TextColor3", "PlaceholderColor3" },
	ScrollingFrame = { "ScrollBarImageColor3" }, UIStroke = { "Color" },
}
function Theme.Recolor(change, roots)
	local old = {}
	for _, k in ipairs(Theme.RECOLOR_KEYS) do old[k] = T[k] end
	change()
	local map, any = {}, false
	for _, k in ipairs(Theme.RECOLOR_KEYS) do
		if old[k] and T[k] and old[k] ~= T[k] then
			map[T.Hex(old[k])] = T[k]
			any = true
		end
	end
	if any then
		local function fix(inst)
			for class, props in pairs(Theme.PROPS) do
				if inst:IsA(class) then
					for _, p in ipairs(props) do
						local okR, c = pcall(function() return inst[p] end)
						local new = okR and typeof(c) == "Color3" and map[T.Hex(c)]
						if new then pcall(function() inst[p] = new end) end
					end
				end
			end
		end
		local function walk(inst)
			if inst:GetAttribute("WsprFixed") then return end
			fix(inst)
			for _, c in ipairs(inst:GetChildren()) do walk(c) end
		end
		for _, r in ipairs(roots or {}) do pcall(walk, r) end
	end
	Theme.Apply()
end

--// ==========================================================
--// UI KIT
--// ==========================================================
local U = {}
function U.New(class, props, kids)
	local o = Instance.new(class)
	local parent = props and props.Parent
	if props then for k, v in pairs(props) do if k ~= "Parent" then o[k] = v end end end
	if kids then for _, c in ipairs(kids) do c.Parent = o end end
	if parent then o.Parent = parent end
	return o
end
-- corners: a sharp, tactical profile. Whatever radius the code asks for maps to three sizes: the window 8px,
-- cards and rows 6px, buttons, inputs and badges 4px. Round things (UDim 1,0) stay round
U.RADIUS = { Window = 8, Card = 6, Inner = 4 }
-- telemetry text (numbers, live readouts, tags): monospace. bold needs the font family (FontFace); without it,
-- the plain mono font
function U.Mono(label, bold)
	label.Font = T.Mono
	if bold then
		pcall(function() label.FontFace = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Bold) end)
	end
	return label
end
function U.Radius(r)
	r = r or 10
	if r >= 14 then return U.RADIUS.Window end
	if r >= 9 then return U.RADIUS.Card end
	if r >= 5 then return U.RADIUS.Inner end
	return r
end
function U.Corner(r) return U.New("UICorner", { CornerRadius = typeof(r) == "UDim" and r or UDim.new(0, U.Radius(r)) }) end
function U.Round(parent, r) U.Corner(r).Parent = parent return parent end
function U.Stroke(tr, col, th)
	return U.New("UIStroke", { Color = col or T.White, Transparency = tr or 0.92, Thickness = th or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end
function U.Pad(t, r, b, l)
	return U.New("UIPadding", { PaddingTop = UDim.new(0, t), PaddingRight = UDim.new(0, r or t), PaddingBottom = UDim.new(0, b or t), PaddingLeft = UDim.new(0, l or r or t) })
end
function U.List(dir, gap, ha, va)
	return U.New("UIListLayout", {
		FillDirection = dir or Enum.FillDirection.Vertical, Padding = UDim.new(0, gap or 6), SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = ha or Enum.HorizontalAlignment.Left, VerticalAlignment = va or Enum.VerticalAlignment.Top,
	})
end
function U.Text(props)
	local class = props.Class or "TextLabel"
	props.Class = nil
	props.BackgroundTransparency = props.BackgroundTransparency or 1
	props.BorderSizePixel = 0
	props.Font = props.Font or T.Font
	props.TextColor3 = props.TextColor3 or T.Text
	props.TextSize = props.TextSize or 13
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	if props.TextTruncate == nil and not props.TextWrapped and not props.AutomaticSize then props.TextTruncate = Enum.TextTruncate.AtEnd end
	if class == "TextButton" then props.AutoButtonColor = false end
	return U.New(class, props)
end
function U.Frame(props)
	props.BorderSizePixel = 0
	if props.BackgroundTransparency == nil and props.BackgroundColor3 == nil then props.BackgroundTransparency = 1 end
	return U.New("Frame", props)
end
function U.Tween(o, t, p, style, dir)
	local ok, tw = pcall(function()
		local tw = S.TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out), p)
		tw:Play()
		return tw
	end)
	if not ok then for k, v in pairs(p) do pcall(function() o[k] = v end) end end
	return ok and tw or nil
end
-- hover and press looks: ease there when animate is set (a short Quad, no overshoot), else set them at once
-- (building a window or repainting a theme). A tween always replaces a running one on the same property
U.HOVER_T = 0.14
function U.Look(o, props, animate)
	if animate then return U.Tween(o, U.HOVER_T, props, Enum.EasingStyle.Quad) end
	for k, v in pairs(props) do o[k] = v end
end
function U.Short(n)
	n = tonumber(n)
	if not n then return "–" end
	local a = math.abs(n)
	if a >= 1e9 then return string.format("%.2fB", n / 1e9) end
	if a >= 1e6 then return string.format("%.2fM", n / 1e6) end
	if a >= 1e4 then return string.format("%.1fk", n / 1e3) end
	if a >= 1e3 then
		local i = math.floor(n + 0.5)
		return string.format("%d,%03d", math.floor(i / 1000), i % 1000)
	end
	return tostring(math.floor(n + 0.5))
end
function U.Plural(n, one, many) return n .. " " .. (n == 1 and one or (many or one .. "s")) end
-- "5000", "12.5k", "$1,200", "2m" -> a number; "" -> 0; anything else -> nil
function U.Money(s)
	local txt = string.lower((string.gsub(tostring(s or ""), "[%s,%$]", "")))
	if txt == "" then return 0 end
	local n, suf = string.match(txt, "^(%d+%.?%d*)([km]?)$")
	n = tonumber(n)
	if not n then return nil end
	return math.floor(n * (suf == "k" and 1000 or (suf == "m" and 1000000 or 1)))
end
function U.Fmt(v)
	local t = typeof(v)
	if t == "number" then
		if v == math.floor(v) then return tostring(v) end
		return string.format("%.2f", v)
	elseif t == "string" then
		return '"' .. (#v > 28 and string.sub(v, 1, 28) .. ".." or v) .. '"'
	elseif t == "Vector3" then
		return string.format("(%d, %d, %d)", v.X, v.Y, v.Z)
	elseif t == "CFrame" then
		return string.format("CF(%d, %d, %d)", v.X, v.Y, v.Z)
	elseif t == "Instance" then
		return v.ClassName .. ":" .. v.Name
	elseif t == "table" then
		local n = 0
		for _ in pairs(v) do n += 1 if n > 99 then break end end
		return "{" .. n .. "}"
	end
	return tostring(v)
end
function U.Esc(s) return (string.gsub(tostring(s), "[<>&\"]", { ["<"] = "&lt;", [">"] = "&gt;", ["&"] = "&amp;", ['"'] = "&quot;" })) end
function U.Copy(s)
	local f = (typeof(setclipboard) == "function" and setclipboard) or (typeof(toclipboard) == "function" and toclipboard)
	if f and pcall(f, s) then
		App.Flash("Copied to clipboard", T.Good)
	else
		print(s)
		App.Flash("No clipboard on this executor - printed to the console (F9)", T.Warn)
	end
end
function U.TextWidth(text, size, font)
	local ok, v = pcall(function() return S.TextService:GetTextSize(text, size, font, Vector2.new(2000, 100)).X end)
	return ok and v or #text * size * 0.55
end
-- how tall text is when it wraps at this width
function U.TextHeight(text, size, font, width)
	local ok, v = pcall(function() return S.TextService:GetTextSize(text, size, font, Vector2.new(width, 10000)).Y end)
	if ok and v then return v end
	return math.ceil(#text * size * 0.55 / math.max(width, 1)) * (size + 3)
end
function U.Safe(label, cb, ...)
	local ok, err = pcall(cb, ...)
	if not ok then Con.Log("WARN", label .. " failed: " .. tostring(err)) end
end
function U.Ago(t)
	local d = math.max(0, os.clock() - t)
	if d < 5 then return "now" end
	if d < 60 then return math.floor(d) .. "s" end
	if d < 3600 then return math.floor(d / 60) .. "m" end
	return math.floor(d / 3600) .. "h"
end

-- where Wspr's windows go: the executor's hidden folder, else CoreGui, else PlayerGui
function App.Parent()
	if typeof(gethui) == "function" then
		local ok, h = pcall(gethui)
		if ok and typeof(h) == "Instance" then return h end
	end
	local probe = Instance.new("Folder")
	local ok = pcall(function() probe.Parent = S.CoreGui end)
	probe:Destroy()
	if ok then return S.CoreGui end
	return LP:WaitForChild("PlayerGui")
end

--// ==========================================================
--// WHERE AM I  (only Tower Defense X, and only in a match)
--// ==========================================================
-- TDX is one Roblox game (universe 3541611379) with a lobby place and match places. Wspr only has work to do
-- in a match: anywhere else it doesn't load, it just says why.
local PLACE = { Universe = 3541611379, Lobby = 9503261072, Match = 11739766412 }
local function Notice(title, msg)
	print("[Wspr] " .. VERSION .. "  ·  " .. msg)
	local shown = pcall(function()
		local host = App.Parent()
		local old = host:FindFirstChild("WsprLobby")
		if old then old:Destroy() end
		local gui = U.New("ScreenGui", { Name = "WsprLobby", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 62 })
		local col = T.Accent
		local f = U.Frame({ Parent = gui, BackgroundColor3 = T.Card, BackgroundTransparency = 0.04, AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 360, 0, 16), Size = UDim2.fromOffset(330, 62), ClipsDescendants = true })
		U.Corner(12).Parent = f
		U.Stroke(0.88).Parent = f
		local logo = U.Frame({ Parent = f, BackgroundColor3 = col, BackgroundTransparency = 0, Position = UDim2.new(0, 14, 0.5, -15), Size = UDim2.fromOffset(30, 30) })
		U.Corner(9).Parent = logo
		U.Text({ Parent = logo, Text = "W", Font = T.Black, TextSize = 14, TextColor3 = T.White, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1) })
		U.Text({ Parent = f, Text = title, Font = T.Bold, TextSize = 13, TextColor3 = T.Text, Position = UDim2.fromOffset(56, 10), Size = UDim2.new(1, -70, 0, 16) })
		U.Text({ Parent = f, Text = msg, Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top,
			Position = UDim2.fromOffset(56, 28), Size = UDim2.new(1, -70, 0, 30) })
		local bar = U.Frame({ Parent = f, BackgroundColor3 = col, BackgroundTransparency = 0.3, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 2) })
		gui.Parent = host
		U.Tween(f, 0.35, { Position = UDim2.new(1, -16, 0, 16) })
		U.Tween(bar, 8, { Size = UDim2.new(0, 0, 0, 2) }, Enum.EasingStyle.Linear)
		task.delay(8, function()
			U.Tween(f, 0.3, { Position = UDim2.new(1, 360, 0, 16) })
			task.wait(0.35)
			gui:Destroy()
		end)
	end)
	if not shown then
		pcall(function() S.StarterGui:SetCore("SendNotification", { Title = "Wspr", Text = msg, Duration = 8 }) end)
	end
end
-- many executors don't run auto-execute again after a teleport (lobby -> match -> lobby), so Wspr asks the
-- executor to start it again in the next place. Once per server; the copy that starts there does the same
App.SOURCE = "https://raw.githubusercontent.com/" .. REPO .. "/main/Wspr.lua"
function App.QueueTeleport()
	if not Cfg.LoadAfterTeleport then return false end
	if G.WsprQueued ~= nil and G.WsprQueued == game.JobId then return true end
	local q
	for _, f in ipairs({
		function() return queue_on_teleport end,
		function() return queueonteleport end,
		function() return syn and syn.queue_on_teleport end,
		function() return fluxus and fluxus.queue_on_teleport end,
	}) do
		local ok, fn = pcall(f)
		if ok and typeof(fn) == "function" then q = fn break end
	end
	if not q then return false end
	local ok, err = pcall(q, 'loadstring(game:HttpGet("' .. App.SOURCE .. '"))()')
	if ok then G.WsprQueued = game.JobId else print("[Wspr] couldn't queue for the next teleport: " .. tostring(err)) end
	return ok
end
if not (game.GameId == PLACE.Universe or game.PlaceId == PLACE.Lobby or game.PlaceId == PLACE.Match) then
	G.WsprBooting = nil
	Notice("Wspr  ·  Not Tower Defense X", "Wspr only runs in Tower Defense X, so it didn't load in this game.")
	return
end
-- in the lobby Wspr opens a smaller window (auto join, strategies, settings) and does no match work.
-- Settings -> Troubleshooting -> "Open in the lobby" off: only a notice, like before
if game.PlaceId == PLACE.Lobby then
	local queued = App.QueueTeleport()
	if not Cfg.LobbyWindow then
		G.WsprBooting = nil
		-- auto-execute and the queued copy can both run here: one notice per server is enough
		if G.WsprLobbyNoticed ~= nil and G.WsprLobbyNoticed == game.JobId then return end
		G.WsprLobbyNoticed = game.JobId
		if queued then
			Notice("Wspr  ·  In the lobby", "Wspr only runs in a match. It will start by itself when you join one.")
		else
			Notice("Wspr  ·  In the lobby", "Wspr only runs in a match, so it didn't load here. Run it again once you're in one.")
		end
		return
	end
	Live.Lobby = true
	Store.MatchPage, Cfg.Page = Cfg.Page, Cfg.LobbyPage
else
	pcall(App.QueueTeleport)   -- back to the lobby after this match, then into the next one
end

-- give your character and the game's own scripts 5 seconds to load in before Wspr starts. A run in the middle
-- of a match (you've been in the server a while) starts straight away.
do
	local okT, up = pcall(time)
	if not (okT and type(up) == "number" and up > 30) then
		print("[Wspr] " .. VERSION .. "  ·  starting in 5 seconds")
		task.wait(5)
	end
	Live.Start = os.clock()
	print("[Wspr] " .. VERSION .. "  ·  starting")
end
-- if something breaks while Wspr starts, say so instead of failing silently (the error itself is in the F9 console)
task.delay(30, function()
	if Live.Alive and not Live.Booted then
		G.WsprBooting = nil
		Notice("Wspr  ·  Didn't start", "Something went wrong while Wspr was starting. Press F9 and look for red lines that mention Wspr.")
	end
end)
--// ==========================================================
--// TOWER GEOMETRY / OWNERSHIP
--// ==========================================================
D.Containers = {}   -- [Instance] = why it was trusted
D.NAMES = {
	towers = true, placedtowers = true, playertowers = true, activetowers = true, towerfolder = true,
	units = true, placedunits = true, defenses = true, defences = true, structures = true,
}
D.NEVER = {
	enemies = true, enemy = true, mobs = true, mob = true, npcs = true, npc = true, zombies = true, bosses = true,
	projectiles = true, bullets = true, effects = true, vfx = true, fx = true, debris = true, ghost = true,
	preview = true, previews = true, placement = true, waypoints = true, nodes = true, path = true, paths = true,
	map = true, lobby = true, lighting = true, terrain = true, camera = true, spawns = true, shop = true,
}
D.BLOCK = { "preview", "ghost", "shop", "display", "enemy", "placement", "spawn", "path" }

function D.Never(i)
	local l = string.lower(i.Name)
	if D.NEVER[l] then return true end
	return string.find(l, "enem", 1, true) ~= nil
end
function D.PlayerByKey(key)
	if key == nil then return nil end
	local s = tostring(key)
	for _, p in ipairs(S.Players:GetPlayers()) do
		if s == p.Name or s == tostring(p.UserId) or s == p.DisplayName then return p end
	end
	return nil
end
function D.Resolve(v)
	if typeof(v) == "Instance" then
		if v:IsA("Player") then return v end
		if v:IsA("Model") then return S.Players:GetPlayerFromCharacter(v) end
		return D.PlayerByKey(v.Name)
	end
	return D.PlayerByKey(v)
end
function D.OwnerWord(k)
	local l = string.lower(k)
	return string.find(l, "owner", 1, true) or string.find(l, "player", 1, true) or string.find(l, "placer", 1, true)
		or string.find(l, "creator", 1, true) or l == "user" or l == "userid"
end
function D.Owner(inst)
	for k, v in pairs(inst:GetAttributes()) do
		if D.OwnerWord(k) then local p = D.Resolve(v) if p then return p end end
	end
	for _, c in ipairs(inst:GetChildren()) do
		if c:IsA("ValueBase") and D.OwnerWord(c.Name) then
			local ok, v = pcall(function() return c.Value end)
			local p = ok and D.Resolve(v)
			if p then return p end
		end
	end
	local a = inst.Parent
	while a and a ~= workspace do
		local p = D.PlayerByKey(a.Name)
		if p then return p end
		a = a.Parent
	end
	return nil
end
function D.HasParts(m) return m:IsA("BasePart") or m:FindFirstChildWhichIsA("BasePart", true) ~= nil end
function D.Pivot(m)
	local ok, cf = pcall(m.GetPivot, m)
	return ok and cf.Position or nil
end
function D.Size(m)
	if m:IsA("BasePart") then return m.Size.Magnitude end
	local ok, s = pcall(m.GetExtentsSize, m)
	return ok and s.Magnitude or 0
end
function D.Candidate(m)
	if not (m:IsA("Model") or m:IsA("BasePart")) then return false end
	if m:IsA("Model") and S.Players:GetPlayerFromCharacter(m) then return false end
	if D.Never(m) or not D.HasParts(m) then return false end
	return D.Size(m) <= 90
end
function D.Grouping(i) -- a per-player sub-folder inside a tower folder
	if not D.PlayerByKey(i.Name) then return false end
	return i:IsA("Folder") or (i:IsA("Model") and not i:FindFirstChildWhichIsA("BasePart"))
end
function D.ContainerLike(i)
	if i == workspace or i:IsA("Folder") or D.Containers[i] then return true end
	if i:IsA("Model") and not i:FindFirstChildWhichIsA("BasePart") then
		local n = 0
		for _, c in ipairs(i:GetChildren()) do
			if c:IsA("Model") then n += 1 if n >= 2 then return true end end
		end
	end
	return false
end
-- climb from any clicked part up to the object that sits directly in a container
function D.TowerFrom(inst)
	if not inst or inst:IsA("Terrain") or not inst:IsDescendantOf(workspace) then return nil end
	local node = inst
	while node.Parent and not D.ContainerLike(node.Parent) do node = node.Parent end
	if not (node:IsA("Model") or node:IsA("BasePart")) then return nil end
	if node:IsA("Model") and S.Players:GetPlayerFromCharacter(node) then return nil end
	return node
end
function D.Learn(container, why)
	if not container or container == workspace or not container:IsDescendantOf(workspace) then return end
	if D.Grouping(container) and container.Parent ~= workspace then
		container = container.Parent   -- towers grouped per player: trust the parent folder
	end
	if not D.Containers[container] then
		D.Containers[container] = why
		Con.Log("SCAN", "tower folder: " .. container:GetFullName() .. "  [" .. why .. "]")
	end
end
function D.PathArray(inst)
	local parts = {}
	local n = inst
	while n and n ~= workspace do table.insert(parts, 1, n.Name) n = n.Parent end
	return parts
end
function D.FromPath(arr)
	local n = workspace
	for _, name in ipairs(arr) do
		n = n:FindFirstChild(name)
		if not n then return nil end
	end
	return n
end
-- finds containers by name and by "most children carry a hash"
function D.Scan()
	for c in pairs(D.Containers) do if not c.Parent then D.Containers[c] = nil end end
	if type(Cfg.Pinned) == "table" then
		local p = D.FromPath(Cfg.Pinned)
		if p then D.Containers[p] = "pinned" end
	end
	local function walk(node, depth)
		for _, c in ipairs(node:GetChildren()) do
			if (c:IsA("Folder") or c:IsA("Model")) and c ~= workspace.CurrentCamera and not D.Never(c)
				and not S.Players:GetPlayerFromCharacter(c) then
				local l = string.lower(c.Name)
				local byName = D.NAMES[l]
				if not byName and c:IsA("Folder") and string.find(l, "tower", 1, true) then
					byName = true
					for _, w in ipairs(D.BLOCK) do if string.find(l, w, 1, true) then byName = false break end end
				end
				if byName then D.Learn(c, "name") end
				local kids = c:GetChildren()
				if not D.Containers[c] and #kids > 0 and #kids <= 400 then
					local models, hashed = 0, 0
					for _, k in ipairs(kids) do
						if k:IsA("Model") then
							models += 1
							if Hash.FromInstance(k) ~= nil and D.HasParts(k) then hashed += 1 end
							if models >= 30 then break end
						end
					end
					if hashed >= 1 and hashed >= models * 0.6 then D.Learn(c, "hash-names") end
				end
				if depth < 3 and D.ContainerLike(c) then walk(c, depth + 1) end
			end
		end
	end
	pcall(walk, workspace, 1)
	for _, tag in ipairs(S.CollectionService:GetAllTags()) do
		if string.find(string.lower(tag), "tower", 1, true) then
			for _, i in ipairs(S.CollectionService:GetTagged(tag)) do
				if i:IsDescendantOf(workspace) and i.Parent then D.Learn(i.Parent, "tag:" .. tag) end
			end
		end
	end
end

--// ==========================================================
--// HASH ENGINE
--// Stateless: nothing is bound to a model. Every refresh the tower list is rebuilt from
--// the game's own data (its tower list / tower objects) plus the tower folders, then filtered.
--// An upgrade that swaps a model simply shows up as the new model on the next refresh.
--// ==========================================================
Hash.Sources = {}        -- module functions like TowerClass.GetTowers()  { Fn, Mod, Name }
Hash.Registries = {}     -- the game's own tower tables, found once with getgc  { T }
Hash.Metas = {}          -- metatables of tower objects (fallback sweep)
Hash.Swept = {}          -- tower objects from the last fallback sweep
Hash.Snap = {}           -- [Model] = { Hash, Src, Mine, Obj }  rebuilt every refresh
Hash.Mine = {}           -- [tostring(hash)] = true, only from the optional remote log
Hash.LastDeep = -math.huge
Hash.Stats = { Spy = "off", Calls = 0, Gc = 0, Module = 0, Registry = 0, Live = 0 }
Hash.KEYS = {
	hash = true, towerhash = true, towerid = true, uid = true, guid = true, id = true, serverid = true,
	netid = true, entityid = true, uniqueid = true, towerindex = true, towerkey = true,
}
Hash.FIELD_KEYS = { "Hash", "hash", "TowerHash", "TowerId", "Id", "ID", "id", "Uid", "UID", "Guid", "GUID", "Index" }
Hash.MODEL_KEYS = { "Character", "Model", "TowerModel", "CharacterModel", "Instance", "Object", "Rig", "Visual", "Tower", "Body" }
Hash.TOWER_WORDS = { "level", "upgrade", "owner", "range", "tower", "target", "ability", "sell", "spawncframe", "placed" }
Hash.ENEMY_WORDS = { "progress", "waypoint", "node", "walk", "reward", "bounty", "enemy", "mob", "pathindex" }
Hash.WATCH = { "tower", "sell", "upgrade", "ability", "target", "query", "place", "skip", "vote", "speed", "timescale", "fastforward",
	"option", "setting", "mode", "pattern", "flight", "action", "toggle", "switch" }

function Hash.KeyLike(name)
	local l = string.lower(name)
	return Hash.KEYS[l] or string.find(l, "hash", 1, true) ~= nil
end
function Hash.Valid(v) return type(v) == "number" or (type(v) == "string" and v ~= "" and #v <= 64) end
function Hash.Looks(v)
	if type(v) == "number" then return true end
	return type(v) == "string" and #v >= 6 and #v <= 64 and string.match(v, "^[%w%-{}_]+$") ~= nil and string.find(v, "%d") ~= nil
end
function Hash.Same(a, b) return a ~= nil and b ~= nil and tostring(a) == tostring(b) end
function Hash.FromInstance(inst)
	for k, v in pairs(inst:GetAttributes()) do
		if Hash.KeyLike(k) and Hash.Valid(v) then return v, "attr:" .. k end
	end
	for _, c in ipairs(inst:GetChildren()) do
		if c:IsA("ValueBase") and Hash.KeyLike(c.Name) then
			local ok, v = pcall(function() return c.Value end)
			if ok and Hash.Valid(v) then return v, "value:" .. c.Name end
		end
	end
	local n = inst.Name
	local num = tonumber(n)
	if num then return num, "name" end
	if #n >= 12 and string.match(n, "^[%x%-{}]+$") and string.find(n, "%d") then return n, "name(guid)" end
	return nil
end
function Hash.Get(m)
	local s = Hash.Snap[m]
	if s and s.Hash ~= nil then return s.Hash, s.Src end
	return Hash.FromInstance(m)
end
function Hash.KeyOf(t)
	for _, k in ipairs(Hash.FIELD_KEYS) do
		local v = rawget(t, k)
		if Hash.Valid(v) then return v, k end
	end
	return nil
end
function Hash.IsWorldModel(v)
	return typeof(v) == "Instance" and v:IsA("Model") and v:IsDescendantOf(workspace) and not S.Players:GetPlayerFromCharacter(v)
end
function Hash.ModelIn(t, depth)
	depth = depth or 0
	for _, k in ipairs(Hash.MODEL_KEYS) do
		local v = rawget(t, k)
		if Hash.IsWorldModel(v) then return v end
		if depth < 1 and type(v) == "table" then
			local m = Hash.ModelIn(v, depth + 1)
			if m then return m end
			for _, fn in ipairs({ "GetCharacterModel", "GetModel" }) do
				local okf, f = pcall(function() return v[fn] end)
				if okf and type(f) == "function" then
					local ok, r = pcall(f, v)
					if ok and Hash.IsWorldModel(r) then return r end
				end
			end
		end
	end
	if depth == 0 then
		local n = 0
		for _, v in next, t do
			n += 1
			if n > 48 then break end
			if Hash.IsWorldModel(v) then return v end
		end
	end
	return nil
end
-- positive = looks like a tower object, negative = looks like an enemy
function Hash.TowerScore(t)
	local s, n = 0, 0
	for k in next, t do
		n += 1
		if n > 64 then break end
		if type(k) == "string" then
			local l = string.lower(k)
			for _, w in ipairs(Hash.TOWER_WORDS) do if string.find(l, w, 1, true) then s += 1 break end end
			for _, w in ipairs(Hash.ENEMY_WORDS) do if string.find(l, w, 1, true) then s -= 2 break end end
		end
	end
	return s
end
-- is this a client tower object? returns its model and hash
function Hash.IsTowerObj(v, needHash, score)
	if type(v) ~= "table" then return nil end
	local ok, h = pcall(Hash.KeyOf, v)
	if not ok then return nil end
	if needHash and h == nil then return nil end
	local okm, m = pcall(Hash.ModelIn, v)
	if not okm or not m then return nil end
	if score then
		local oks, s = pcall(Hash.TowerScore, v)
		if not oks or s <= 0 then return nil end
		local a = m.Parent
		while a and a ~= workspace do
			if D.Never(a) then return nil end
			a = a.Parent
		end
	end
	return m, h
end
function Hash.ObjMine(obj)
	if rawget(obj, "OwnedByLocalPlayer") == true then return true end
	for _, k in ipairs({ "Owner", "OwnerId", "OwnerUserId", "PlayerId", "UserId", "Player", "OwnerName" }) do
		if D.Resolve(rawget(obj, k)) == LP then return true end
	end
	return false
end
function Hash.ObjName(obj)
	for _, k in ipairs({ "Type", "TowerType", "TowerName", "Name", "DisplayName", "UnitName" }) do
		local v = rawget(obj, k)
		if type(v) == "string" and v ~= "" then return v end
	end
	return nil
end
function Hash.ObjLevel(obj)
	for _, k in ipairs({ "Level", "UpgradeLevel", "Tier", "CurrentLevel" }) do
		local v = rawget(obj, k)
		if type(v) == "number" then return tostring(v) end
	end
	for k, v in next, obj do
		if type(k) == "string" and type(v) == "table" and string.find(string.lower(k), "level", 1, true) then
			local okf, f = pcall(function() return v.GetLevelOnPath end)
			if okf and type(f) == "function" then
				local ok1, a = pcall(f, v, 1)
				local ok2, b = pcall(f, v, 2)
				if ok1 and type(a) == "number" then
					return (ok2 and type(b) == "number") and (a .. " | " .. b) or tostring(a)
				end
			end
			for _, lk in ipairs({ "Level", "CurrentLevel" }) do
				local lv = rawget(v, lk)
				if type(lv) == "number" then return tostring(lv) end
			end
			local okg, g = pcall(function() return v.GetLevel end)
			if okg and type(g) == "function" then
				local ok, r = pcall(g, v)
				if ok and type(r) == "number" then return tostring(r) end
			end
		end
	end
	return nil
end

--// ----------------------------------------------------------
--// SNAPSHOT  (runs every refresh; cheap - only reads the tables found by the deep scan)
--// ----------------------------------------------------------
function Hash.Take(out, obj, key, src, score)
	local m, h = Hash.IsTowerObj(obj, false, score)
	if not m or out[m] then return end
	if h == nil and Hash.Valid(key) then h = key end
	local okM, mine = pcall(Hash.ObjMine, obj)
	out[m] = { Hash = h, Src = src, Mine = okM and mine or false, Obj = obj }
end
function Hash.Snapshot()
	local out = {}
	for _, s in ipairs(Hash.Sources) do
		local ok, list = pcall(s.Fn)
		if not (ok and type(list) == "table") then ok, list = pcall(s.Fn, s.Mod) end
		if ok and type(list) == "table" then
			for k, o in pairs(list) do Hash.Take(out, o, k, s.Name, false) end
		end
	end
	for _, r in ipairs(Hash.Registries) do
		for k, o in pairs(r.T) do Hash.Take(out, o, k, "game list", true) end
	end
	for _, o in ipairs(Hash.Swept) do Hash.Take(out, o, nil, "game object", true) end
	local n = 0
	for _ in pairs(out) do n += 1 end
	Hash.Stats.Live = n
	Hash.Snap = out
	return out
end
function Hash.HasList() return #Hash.Sources > 0 or #Hash.Registries > 0 or next(Hash.Metas) ~= nil end

-- fallback when no list table was found: collect live objects that share a tower metatable
function Hash.Sweep()
	if #Hash.Sources > 0 or #Hash.Registries > 0 or next(Hash.Metas) == nil or typeof(getgc) ~= "function" then return end
	local ok, gc = pcall(getgc, true)
	if not (ok and type(gc) == "table") then return end
	local list = {}
	for _, v in ipairs(gc) do
		if type(v) == "table" then
			local okmt, mt = pcall(getmetatable, v)
			if okmt and mt ~= nil and Hash.Metas[mt] then table.insert(list, v) end
		end
	end
	Hash.Swept = list
end

--// ----------------------------------------------------------
--// DEEP SCAN  (runs once, then again only if the game's list goes missing)
--// ----------------------------------------------------------
-- call into the game without ever getting stuck: a module that waits for something while the match loads
-- would otherwise hang the caller forever (that is how the tower-list scan used to die for a whole session)
-- Wspr never starts one of the game's modules itself. A module required before the game's own scripts got
-- to it starts up in Wspr's thread, too early, and the game then gets that half-set-up copy (or "Requested
-- module experienced an error while loading"). That's why running Wspr from auto-execute could stop the match
-- from loading its data. Wspr now only uses modules the game has already loaded.
Hash.LoadedSet, Hash.LoadedAt = nil, -math.huge
function Hash.GameHasLoaded(m)
	if typeof(getloadedmodules) == "function" then
		if os.clock() - Hash.LoadedAt > 2 then
			Hash.LoadedAt = os.clock()
			local ok, list = pcall(getloadedmodules)
			if ok and type(list) == "table" and #list > 0 then
				local set = {}
				for _, x in ipairs(list) do set[x] = true end
				Hash.LoadedSet = set
			end
		end
		if Hash.LoadedSet then return Hash.LoadedSet[m] == true end
	end
	-- the executor can't tell us: give the game's own scripts time to start first
	local okT, t = pcall(time)
	local up = (okT and type(t) == "number") and t or 0
	return up >= 30 and os.clock() - Live.Start >= 5
end
function Hash.Require(m)
	if not (typeof(m) == "Instance" and m:IsA("ModuleScript")) then return false, "not a module" end
	if not Hash.GameHasLoaded(m) then
		Hash.ModuleWait = true
		return false, "the game hasn't loaded it yet"
	end
	return Hash.Timed(3, require, m)
end
function Hash.Timed(secs, fn, ...)
	local args = table.pack(...)
	local res
	task.spawn(function() res = table.pack(pcall(fn, table.unpack(args, 1, args.n))) end)
	local t0 = os.clock()
	while not res and os.clock() - t0 < secs do task.wait(0.05) end
	if not res then return false, "timed out" end
	return table.unpack(res, 1, res.n)
end
function Hash.DeepScanRun(quiet, modulesOnly)
	-- a scan that has been running for a minute is stuck: let a new one start
	if Hash.Scanning and os.clock() - Hash.LastDeep < 60 then return end
	Hash.Scanning = true
	if not modulesOnly then Hash.LastDeep = os.clock() end
	Hash.LastModuleTry = os.clock()
	Hash.ModuleWait = false
	if not quiet then App.Flash("Looking for the game's tower list...", T.Violet) end
	-- 1) client modules that expose GetTowers()-style functions. TDX's own TowerClass first, then any other
	local ps = LP:FindFirstChildOfClass("PlayerScripts")
	if ps then
		local mods = {}
		local tc = ps:FindFirstChild("Client") and ps.Client:FindFirstChild("GameClass")
		tc = tc and tc:FindFirstChild("TowerClass")
		if tc and tc:IsA("ModuleScript") then table.insert(mods, tc) end
		for _, m in ipairs(ps:GetDescendants()) do
			if m ~= tc and m:IsA("ModuleScript") and string.find(string.lower(m.Name), "tower", 1, true) then table.insert(mods, m) end
		end
		for _, m in ipairs(mods) do
			if #Hash.Sources > 0 or not Live.Alive then break end
			do
				local ok, mod = Hash.Require(m)
				if ok and type(mod) == "table" then
					for k, f in pairs(mod) do
						if type(f) == "function" and type(k) == "string" and string.match(string.lower(k), "^get%a*towers$") then
							local ok2, list = Hash.Timed(2, f)
							if not (ok2 and type(list) == "table") then ok2, list = Hash.Timed(2, f, mod) end
							if ok2 and type(list) == "table" then
								local known = false
								for _, s in ipairs(Hash.Sources) do if s.Fn == f then known = true break end end
								if not known then
									table.insert(Hash.Sources, { Fn = f, Mod = mod, Name = "module:" .. m.Name })
									Con.Log("SCAN", "tower list found: " .. m:GetFullName() .. "." .. k .. "()")
								end
								Hash.Stats.Module = #Hash.Sources
							end
						end
					end
				end
			end
		end
	end
	-- 2) getgc: find tower objects, then the game's tables that hold them
	-- (a retry that only waited for the game's tower module skips this if a list was already found)
	if #Hash.Sources == 0 and typeof(getgc) == "function" and not modulesOnly then
		local ok, gc = pcall(getgc, true)
		if ok and type(gc) == "table" then
			local objs, n = {}, 0
			for i, v in ipairs(gc) do
				if type(v) == "table" and Hash.IsTowerObj(v, true, true) then
					objs[v] = true
					n += 1
					local okmt, mt = pcall(getmetatable, v)
					if okmt and type(mt) == "table" then Hash.Metas[mt] = true end
				end
				if i % 5000 == 0 then task.wait() end
				if not Live.Alive then break end
			end
			local regs = {}
			if n > 0 then
				for i, v in ipairs(gc) do
					if type(v) == "table" and not objs[v] and v ~= Hash.Swept and v ~= objs then
						local hits, total = 0, 0
						for _, x in next, v do
							total += 1
							if total > 600 then break end
							if objs[x] then hits += 1 end
						end
						if hits >= 1 and total <= 600 and hits >= total * 0.6 then table.insert(regs, { T = v, Hits = hits }) end
					end
					if i % 5000 == 0 then task.wait() end
					if not Live.Alive then break end
				end
				table.sort(regs, function(a, b) return a.Hits > b.Hits end)
			end
			if #regs > 0 then
				Hash.Registries = {}
				for i = 1, math.min(3, #regs) do table.insert(Hash.Registries, { T = regs[i].T }) end
				Hash.Swept = {}
			elseif n > 0 then
				Hash.Sweep()
			end
			Hash.Stats.Gc = n
			Hash.Stats.Registry = #Hash.Registries
			Con.Log("SCAN", string.format("getgc: %d tower objects, %d game list table(s)%s", n, #Hash.Registries,
				(#regs == 0 and n > 0) and " - using object sweep" or ""))
		end
	elseif typeof(getgc) ~= "function" and #Hash.Sources == 0 then
		Con.Log("INFO", "getgc not available - listing towers from their folders only")
	end
	Hash.Scanning = false
	-- nothing found: look less and less often (15s, 30s, 1 min, then every 2 min), since each look reads the
	-- whole of the game's memory
	if not modulesOnly then Hash.DeepEvery = Hash.HasList() and 15 or math.min(120, (Hash.DeepEvery or 15) * 2) end
	pcall(D.Scan)
	Reg.Dirty = true
	if not quiet then
		App.Flash(Hash.HasList() and "Found the game's tower list" or "No tower list found yet - place a tower and try again", Hash.HasList() and T.Good or T.Warn)
	end
end
function Hash.DeepScan(quiet, modulesOnly)
	if Hash.Scanning and os.clock() - Hash.LastDeep < 60 then return end
	local ok, err = pcall(Hash.DeepScanRun, quiet, modulesOnly)
	if not ok then
		Hash.Scanning = false
		Con.Log("WARN", "tower list search failed: " .. tostring(err))
	end
end

--// ----------------------------------------------------------
--// REMOTE WATCH  (always on when the executor allows it: feeds auto-replace;
--// the Console log of those calls is optional and off by default)
--// ----------------------------------------------------------
function Hash.Watched(remote)
	local l = string.lower(remote.Name)
	for _, w in ipairs(Hash.WATCH) do if string.find(l, w, 1, true) then return true end end
	return false
end
function Hash.FromValue(v)
	if type(v) == "number" then return v end
	if typeof(v) == "Instance" then return (Hash.FromInstance(v)) end
	if type(v) == "table" then
		local h = Hash.KeyOf(v)
		if h ~= nil then return h end
		for _, x in pairs(v) do if type(x) == "number" then return x end end
	end
	return nil
end
function Hash.OnRemote(remote, method, args, res)
	if not Live.Alive then return end
	Hash.Stats.Calls += 1
	local parts = {}
	for i = 1, math.min(args.n or #args, 6) do parts[i] = U.Fmt(args[i]) end
	local line = remote.Name .. "(" .. table.concat(parts, ", ") .. ")"
	if string.find(string.lower(remote.Name), "place", 1, true) then
		local h
		if res then
			local r = {}
			for i = 1, math.min(res.n or #res, 4) do
				r[i] = U.Fmt(res[i])
				if h == nil then h = Hash.FromValue(res[i]) end
			end
			line = line .. "  =>  " .. (#r > 0 and table.concat(r, ", ") or "nil")
		end
		if h ~= nil then Hash.Mine[tostring(h)] = true end
		Con.Log("PLACE", line)
	else
		Con.Log("SPY", line)
		if Hash.Looks(args[1]) then Hash.Mine[tostring(args[1])] = true end
	end
	Reg.Dirty = true
end
function Hash.InstallSpy()
	-- which remotes matter is worked out once per remote, right in the hook: the thousands of other calls a
	-- match makes (chat, effects, input) pass straight through instead of each starting a thread
	local watch = setmetatable({}, { __mode = "k" })
	G.WsprWatch = function(remote)
		if G.WsprTeach or G.WsprJoinWatch or G.WsprSpeedTeach or G.WsprAimTeach or G.WsprEquipTeach then return true end   -- teaching / joining / learning the speed: every call counts
		local w = watch[remote]
		if w == nil then
			local ok, res = pcall(Hash.Watched, remote)
			w = (ok and res) and true or false
			watch[remote] = w
		end
		return w
	end
	G.WsprSpy = function(remote, method, args, res)
		if not G.WsprWatch(remote) then return end   -- a hook left by an older Wspr calls this for every remote
		if not AR.IsOwn(remote, args) then            -- Wspr's own calls are booked where they're sent
			pcall(AR.OnRemote, remote, method, args)   -- sell / place / upgrade bookkeeping for auto-replace
			pcall(VS.OnRemote, remote, method, args)   -- your skip vote: auto skip learns it
			pcall(SR.OnRemoteCall, remote, method, args)   -- skip votes and game speed changes, for recordings
			if G.WsprSpeedTeach then pcall(SR.OnTeachCall, remote, method, args) end
			if G.WsprAimTeach then pcall(AB.OnAimTeachCall, remote, method, args) end   -- learning an aimed ability (Uber)
			if G.WsprTeach then pcall(AJ.OnCall, remote, method, args, res) end
			if G.WsprEquipTeach and App.EQ then pcall(App.EQ.OnCall, remote, method, args) end   -- learning to equip a tower
			if G.WsprJoinWatch and AJ.Seen then AJ.Seen[remote] = { T = os.clock(), Res = res } end
		end
		if Cfg.SpyLog then pcall(Hash.OnRemote, remote, method, args, res) end
	end
	G.WsprCapture = function(remote)
		if G.WsprTeach or G.WsprJoinWatch then return true end   -- what the game hands back can matter (a group id)
		return Cfg.SpyLog and string.find(string.lower(remote.Name), "place", 1, true) ~= nil
	end
	if G.WsprHooked then Hash.Stats.Spy = "armed" return true end
	if typeof(hookmetamethod) ~= "function" or typeof(getnamecallmethod) ~= "function" then
		Hash.Stats.Spy = "unsupported"
		return false
	end
	local old
	local function handler(self, ...)
		local method = getnamecallmethod()
		if (method == "FireServer" or method == "InvokeServer") and typeof(self) == "Instance" then
			local spy, watched = G.WsprSpy, G.WsprWatch
			if spy and watched and watched(self) then
				if method == "InvokeServer" and G.WsprCapture and G.WsprCapture(self) then
					local args = table.pack(...)
					local res = table.pack(old(self, ...))
					task.spawn(spy, self, method, args, res)
					return table.unpack(res, 1, res.n)
				end
				task.spawn(spy, self, method, table.pack(...))
			end
		end
		return old(self, ...)
	end
	local ok, err = pcall(function()
		old = hookmetamethod(game, "__namecall", typeof(newcclosure) == "function" and newcclosure(handler) or handler)
	end)
	if ok then
		G.WsprHooked = true
		Hash.Stats.Spy = "armed"
	else
		Hash.Stats.Spy = "failed"
		Con.Log("WARN", "remote hook failed: " .. tostring(err))
	end
	return ok
end

--// ==========================================================
--// REGISTRY  (rebuilt from scratch every refresh, then filtered)
--// ==========================================================
Reg.List, Reg.Set, Reg.Dirty, Reg.Last = {}, {}, true, -math.huge
Reg.NAME_KEYS = { "TowerName", "TowerType", "UnitName", "Type", "Tower", "DisplayName", "Name" }
Reg.LEVEL_KEYS = { "Level", "UpgradeLevel", "Upgrade", "Tier", "Rank" }

function Reg.Name(m, obj)
	local n = obj and Hash.ObjName(obj)
	if n then return n end
	for _, k in ipairs(Reg.NAME_KEYS) do
		local v = m:GetAttribute(k)
		if type(v) == "string" and v ~= "" then return v end
	end
	for _, k in ipairs(Reg.NAME_KEYS) do
		local c = m:FindFirstChild(k)
		if c and c:IsA("StringValue") and c.Value ~= "" then return c.Value end
	end
	local raw = m.Name
	if not tonumber(raw) and not string.match(raw, "^[%x%-{}]+$") then
		local clean = string.gsub(raw, "[_%s%-]*%d+$", "")
		return clean ~= "" and clean or raw
	end
	for _, c in ipairs(m:GetChildren()) do
		if c:IsA("Model") and not tonumber(c.Name) then return c.Name end
	end
	return "Tower"
end
function Reg.Level(m, obj)
	local l = obj and Hash.ObjLevel(obj)
	if l then return l end
	for _, k in ipairs(Reg.LEVEL_KEYS) do
		local v = m:GetAttribute(k)
		if type(v) == "number" then return tostring(v) end
		local c = m:FindFirstChild(k)
		if c and (c:IsA("IntValue") or c:IsA("NumberValue")) then return tostring(c.Value) end
	end
	return nil
end

-- blacklist (backend only - not shown to users): things in the game's tower folders that are not
-- real towers can be listed here by name and Wspr leaves them out of the list, tags and glow.
Reg.HIDDEN_TYPES = {}   -- e.g. ["Ring"] = true
function Reg.Blocked(e)
	if e.Name and Reg.HIDDEN_TYPES[e.Name] then return "type" end
	return nil
end

function Reg.Entry(m, why, s)
	local h, src
	if s and s.Hash ~= nil then
		h, src = s.Hash, s.Src
	else
		h, src = Hash.FromInstance(m)
		if s then src = s.Src .. (h ~= nil and (" + " .. src) or "") end
	end
	local obj = s and s.Obj
	local owner = D.Owner(m)
	local mine = (s and s.Mine) or owner == LP or (h ~= nil and Hash.Mine[tostring(h)] == true)
	local e = {
		M = m, Hash = h, Src = src or why, Why = why, Obj = obj, Name = Reg.Name(m, obj), Level = Reg.Level(m, obj),
		Owner = owner or (mine and LP) or nil, Mine = mine and true or false, Color = T.HashColor(h),
	}
	e.Blocked = Reg.Blocked(e)
	return e
end
-- rebuild only if the list is older than age (default 0.2s): loops that wait for a tower to show up use this, so
-- they don't rebuild again right after the main loop did
function Reg.Fresh(age)
	if os.clock() - (Reg.Last or 0) >= (age or 0.2) then return Reg.Rebuild() end
end
function Reg.Rebuild()
	Reg.Last = os.clock()
	Reg.Dirty = false
	local snap = Hash.Snapshot()
	local list, seen = {}, {}
	local function add(m, why)
		if m and m.Parent and not seen[m] and m:IsDescendantOf(workspace) then
			seen[m] = true
			table.insert(list, Reg.Entry(m, why, snap[m]))
		end
	end
	local fromList = false
	for m in pairs(snap) do
		fromList = true
		add(m, "game list")
		-- remember where towers live, for when the list is missing. TDX gives every tower its own folder
		-- inside Game.Towers: learn the shared folder once, not one folder per tower
		local p = m.Parent
		if p and not D.Containers[p] and not (p.Parent and D.Containers[p.Parent]) then D.Learn(p, "game list") end
	end
	-- the game's own list is complete (every player's towers): the folder read only adds copies and
	-- pieces of models, so it's the fallback for when the list can't be read
	for c, why in pairs(fromList and {} or D.Containers) do
		if c.Parent then
			for _, ch in ipairs(c:GetChildren()) do
				if D.Grouping(ch) then
					for _, g in ipairs(ch:GetChildren()) do if D.Candidate(g) then add(g, "folder") end end
				elseif D.Candidate(ch) then
					add(ch, "folder")
				end
			end
		end
	end
	table.sort(list, function(a, b)
		local x, y = tonumber(a.Hash), tonumber(b.Hash)
		if x and y then return x < y end
		if x or y then return x ~= nil end
		return a.Name < b.Name
	end)
	Reg.List = list
	Reg.Set = seen
	-- the game's list went missing (new match / rebuilt table) or was never found: look again quietly
	local now = os.clock()
	if not Hash.Scanning then
		-- the game's tower module wasn't loaded yet last time: check again every few seconds (cheap)
		if Hash.ModuleWait and #Hash.Sources == 0 and now - (Hash.LastModuleTry or -math.huge) > 4 then
			task.spawn(Hash.DeepScan, true, true)
		elseif now - Hash.LastDeep > (Hash.DeepEvery or 15) and (typeof(getgc) == "function" or #Hash.Sources == 0) then
			local lost = Hash.HasList() and next(snap) == nil and #list > 0
			local never = not Hash.HasList()
			if lost or never then task.spawn(Hash.DeepScan, true) end
		end
	end
end

--// ==========================================================
--// TELEMETRY (wave / cash / base hp)
--// ==========================================================
Tele.Refs, Tele.LastScan = {}, -math.huge
-- Scans used to read every object in ReplicatedStorage, your player and your screen in one go (tens of
-- thousands in a late match), which froze a frame every few seconds. Now they skip models and parts (tower
-- models, maps, effects: most of the game, and never where a wave or cash number lives), skip Wspr's own
-- windows, and do a slice per frame in the background.
function Tele.Walk(root, fn, maxDepth)
	local seen, t0 = 0, os.clock()
	local function go(node, depth)
		local ok, kids = pcall(node.GetChildren, node)
		if not ok then return end
		for _, c in ipairs(kids) do
			if not Live.Alive then return end
			if not (c:IsA("Model") or c:IsA("BasePart")) and not (depth == 1 and App.Own and App.Own(c)) then
				fn(c)
				seen += 1
				if seen % 600 == 0 then
					Perf.Add((os.clock() - t0) * 1000)
					task.wait()
					t0 = os.clock()
				end
				if depth < maxDepth then go(c, depth + 1) end
			end
		end
	end
	go(root, 1)
	Perf.Add((os.clock() - t0) * 1000)
end
Tele.VALUE_KEYS = {
	basehp = "Hp", basehealth = "Hp", corehealth = "Hp",
	maxbasehp = "Max", maxbasehealth = "Max", cash = "Cash", money = "Cash", gold = "Cash",
}
function Tele.Scan()
	Tele.LastScan = os.clock()
	local refs = {}
	for _, root in ipairs({ S.ReplicatedStorage, LP }) do
		Tele.Walk(root, function(o)
			if o:IsA("ValueBase") then
				local k = Tele.VALUE_KEYS[string.lower(o.Name)]
				if k and not refs[k] then refs[k] = o end
			end
		end, 8)
	end
	local pg = LP:FindFirstChildOfClass("PlayerGui")
	if pg then
		Tele.Walk(pg, function(o)
			if not refs.CashLabel and o:IsA("TextLabel") and o.Text ~= "" and string.match(o.Text, "^%$%s*[%d,%.]+[kKmM]?$") then refs.CashLabel = o end
		end, 14)
	end
	Tele.Refs = refs
end
function Tele.ScanInBackground()
	if Tele.Scanning then return end
	Tele.Scanning = true
	Tele.LastScan = os.clock()
	task.spawn(function()
		pcall(Tele.Scan)
		Tele.Scanning = false
	end)
end
function Tele.Val(k)
	local r = Tele.Refs[k]
	if r and r.Parent then return r.Value end
	return nil
end
-- WAVE: collect every possible source, then trust what's actually on screen.
-- (A value named "Wave" somewhere in the game can be anything - a setting, a lobby stat...)
Tele.WAVE_NAMES = { wave = true, currentwave = true, wavenumber = true, wavenum = true, wavecount = true, round = true, currentround = true }
Tele.WaveCands, Tele.WaveScan = {}, -math.huge
-- names that mean "something about the wave" rather than the wave number itself
Tele.NOT_WAVE = { "reward", "bonus", "cash", "money", "coin", "gold", "income", "time", "timer", "clock", "countdown", "left", "skip", "vote",
	"xp", "exp", "health", "hp", "damage", "kill", "enem", "speed", "max", "total", "best", "record", "high" }
Tele.WAVE_MAX = 999         -- no Tower Defense X mode gets near this; anything bigger is some other number
Tele.WAVE_CONFIRM = 3       -- seconds a jump (more than +2, or going back) must hold before it's believed
function Tele.Visible(gui)
	local o = gui
	while o and not o:IsA("LayerCollector") do
		if o:IsA("GuiObject") and not o.Visible then return false end
		o = o.Parent
	end
	if not o or (o:IsA("ScreenGui") and not o.Enabled) then return false end
	return gui.AbsoluteSize.X > 0 and gui.AbsoluteSize.Y > 0 and gui.TextTransparency < 0.95
end
function Tele.WaveFromText(o)
	local t = string.lower(o.ContentText ~= "" and o.ContentText or o.Text)
	-- "Wave 16", "wave: 16", "Round #16" (whole words only, so "around 1800" doesn't count)
	local n = string.match(t, "%f[%a]wave%s*[:#]?%s*(%d+)") or string.match(t, "%f[%a]round%s*[:#]?%s*(%d+)")
	if n then return tonumber(n) end
	-- a bare number inside something named "wave" (e.g. Frame "Wave" > TextLabel "145" or "145/200"),
	-- but not "WaveReward" / "WaveTimer" / "WaveBonus"...: those hold money or seconds, not the wave
	local function notWave(inst)
		local nm = inst and string.lower(inst.Name) or ""
		for _, bad in ipairs(Tele.NOT_WAVE) do if string.find(nm, bad, 1, true) then return true end end
		return false
	end
	local function waveName(inst)
		return inst ~= nil and string.find(string.lower(inst.Name), "wave", 1, true) ~= nil and not notWave(inst)
	end
	if waveName(o) or (waveName(o.Parent) and not notWave(o)) then
		n = string.match(t, "^%s*(%d+)%s*$") or string.match(t, "^%s*(%d+)%s*/")
		if n then return tonumber(n) end
	end
	return nil
end
function Tele.WaveCandidates()
	local out = {}
	local function attrs(holder)
		for k, v in pairs(holder:GetAttributes()) do
			if Tele.WAVE_NAMES[string.lower(k)] and type(v) == "number" then
				table.insert(out, { Kind = "attr", Inst = holder, Label = holder:GetFullName() .. " @" .. k, Get = function() return holder:GetAttribute(k) end })
			end
		end
	end
	for _, root in ipairs({ workspace, S.ReplicatedStorage, LP }) do
		attrs(root)
		for _, c in ipairs(root:GetChildren()) do if not c:IsA("BasePart") and not c:IsA("Model") then attrs(c) end end
	end
	for _, root in ipairs({ S.ReplicatedStorage, LP }) do
		Tele.Walk(root, function(o)
			if (o:IsA("IntValue") or o:IsA("NumberValue")) and Tele.WAVE_NAMES[string.lower(o.Name)] then
				table.insert(out, { Kind = "value", Inst = o, Label = o:GetFullName(), Get = function() return o.Value end })
			end
		end, 8)
	end
	for _, c in ipairs(workspace:GetChildren()) do
		if (c:IsA("IntValue") or c:IsA("NumberValue")) and Tele.WAVE_NAMES[string.lower(c.Name)] then
			table.insert(out, { Kind = "value", Inst = c, Label = c:GetFullName(), Get = function() return c.Value end })
		end
	end
	local pg = LP:FindFirstChildOfClass("PlayerGui")
	if pg then
		Tele.Walk(pg, function(o)
			if (o:IsA("TextLabel") or o:IsA("TextButton")) and Tele.WaveFromText(o) then
				table.insert(out, { Kind = "screen", Inst = o, Label = o:GetFullName(), Get = function() return Tele.WaveFromText(o) end })
			end
		end, 14)
	end
	return out
end
-- look for wave sources again (yields across frames; the Match page's "Choose source" waits for it)
function Tele.RefreshWaves()
	Tele.WaveScan = os.clock()
	local ok, list = pcall(Tele.WaveCandidates)
	if ok then Tele.WaveCands = list end
end
function Tele.Wave()
	local now = os.clock()
	-- a wave number on your screen that's still there: look again only once a minute
	local u = Tele.WaveUsed
	local good = u and u.Inst.Parent and (u.Kind ~= "screen" or Tele.Visible(u.Inst))
	if not Tele.WaveBusy and now - Tele.WaveScan > (good and 60 or 10) then
		Tele.WaveBusy = true
		Tele.WaveScan = now
		task.spawn(function()
			Tele.RefreshWaves()
			Tele.WaveBusy = false
		end)
	end
	local last = Tele.LastWave
	-- a value that fits: the wave we had, or the next one or two (a skip)
	local function fits(v) return last ~= nil and v >= last and v <= last + 2 end
	local best, bestScore, bestVal
	for _, c in ipairs(Tele.WaveCands) do
		if c.Inst.Parent then
			local ok, v = pcall(c.Get)
			v = ok and tonumber(v) or nil
			if v and (v < 0 or v > Tele.WAVE_MAX or v % 1 ~= 0) then v = nil end
			if v then
				if Cfg.WaveSource and c.Label == Cfg.WaveSource then
					Tele.WaveUsed = c
					Tele.LastWave, Tele.WaveJump = v, nil
					return v
				end
				-- visible text on your screen beats hidden text and loose values
				local score = c.Kind == "screen" and (Tele.Visible(c.Inst) and 3 or -1) or 1
				-- on a tie: the source we used last time, then a value that follows the last wave, then the higher one
				local better = not best or score > bestScore
				if not better and score == bestScore then
					local cu, bu = c == Tele.WaveUsed and fits(v), best == Tele.WaveUsed and fits(bestVal)
					if cu ~= bu then better = cu
					elseif fits(v) ~= fits(bestVal) then better = fits(v)
					else better = v > bestVal end
				end
				if better then best, bestScore, bestVal = c, score, v end
			end
		end
	end
	if bestVal == nil then return last end
	-- waves only go up one at a time: a sudden jump (or a drop) has to stay for a few seconds before it counts
	if last and not fits(bestVal) then
		local j = Tele.WaveJump
		if not (j and j.Value == bestVal) then
			Tele.WaveJump = { Value = bestVal, Since = now }
			return last
		elseif now - j.Since < Tele.WAVE_CONFIRM then
			return last
		end
	end
	Tele.WaveUsed = best
	Tele.LastWave, Tele.WaveJump = bestVal, nil
	return bestVal
end
function Tele.Read()
	local r = Tele.Refs
	local have = (r.Cash and r.Cash.Parent) or (r.CashLabel and r.CashLabel.Parent)
	if os.clock() - Tele.LastScan > (have and 120 or 15) then Tele.ScanInBackground() end
	local wave = Tele.Wave()
	local cash = Tele.Val("Cash") or LP:GetAttribute("Cash") or LP:GetAttribute("Money")
	if cash == nil then
		local ls = LP:FindFirstChild("leaderstats")
		if ls then
			for _, c in ipairs(ls:GetChildren()) do
				local l = string.lower(c.Name)
				if c:IsA("ValueBase") and (string.find(l, "cash", 1, true) or string.find(l, "money", 1, true)) then cash = c.Value break end
			end
		end
	end
	if cash == nil and r.CashLabel and r.CashLabel.Parent then cash = tonumber((string.gsub(r.CashLabel.Text, "[^%d%.]", ""))) end
	local hp, max = tonumber(Tele.Val("Hp")), tonumber(Tele.Val("Max"))
	return wave, cash, hp, max
end

--// ==========================================================
--// CONSOLE (data side)
--// ==========================================================
Con.Lines = {}
Con.COLORS = { SPY = T.Cyan, PLACE = T.Violet, HASH = T.Good, SCAN = T.Warn, WARN = T.Bad, INFO = T.Dim }
function Con.Log(kind, text)
	text = tostring(text)
	print("[Wspr] " .. kind .. "  " .. text)
	table.insert(Con.Lines, { kind, text, os.date("%H:%M:%S") })
	if #Con.Lines > 140 then table.remove(Con.Lines, 1) end
	if Con.Push then pcall(Con.Push, kind, text) end
end
-- the things worth showing you on the Overview page: replacements, deaths, sells, upgrades, abilities, problems
Con.Activity, Con.Rev = {}, 0
function Con.Event(kind, text)
	table.insert(Con.Activity, 1, { Kind = kind, Text = tostring(text), T = os.clock(), Clock = os.date("%H:%M") })
	if #Con.Activity > 40 then table.remove(Con.Activity) end
	Con.Rev += 1
end

--// ==========================================================
--// AUTO-REPLACE
--// When one of YOUR towers disappears Wspr decides why:
--//   sold      -> a sell call was seen around that moment          -> never replaced
--//   upgraded  -> a tower of yours is back on the same spot / hash -> nothing to do
--//   match end -> several of your towers vanished at once          -> nothing to do
--//   died      -> anything else                                     -> replaced if the option is on
--// The placement call is copied from your own last placement, so place one tower by hand
--// after loading Wspr and it learns the game's exact format.
--// ==========================================================
AR.Known = {}                                    -- [Model] = info about one of your towers (strong: a weak table could lose a dead tower before it was judged)
AR.Limbo = {}                                    -- [Model] = towers that left the game's list while their model was still dying / fading out
AR.Gone = setmetatable({}, { __mode = "k" })     -- [Model] = towers already judged gone (a fading model is never "your tower" again)
AR.Targets = {}   -- [tostring(hash)] = { Target, THist } of replacements: an upgrade swaps the model, the hash stays
AR.Ours = setmetatable({}, { __mode = "k" })     -- [Model] = towers Wspr placed as replacements (claimed by exactly one dead tower)
AR.Placing = nil                                 -- the queue entry being placed right now (one at a time)
AR.Pending = {}                                  -- placements seen, waiting for their model
AR.Queue = {}                                    -- towers waiting to be re-placed
AR.Sold = {}                                     -- [tostring(hash)] = time of a sell call
AR.LastSell = -math.huge
AR.Tpl = nil                                     -- learned placement call
AR.UpJobs = {}                                   -- re-upgrades in progress (shown on the Auto-replace page)
AR.Stats = { Replaced = 0, Died = 0, Sold = 0, Upgrades = 0 }
AR.Hist = {}                                     -- [tostring(hash)] = { path, path, ... } from your upgrade clicks
AR.UpTpl = nil                                   -- learned upgrade call

function AR.ParseLevel(s)
	if s == nil then return nil end
	local out = {}
	for n in string.gmatch(tostring(s), "%d+") do table.insert(out, tonumber(n)) end
	return #out > 0 and out or nil
end
function AR.FindByHash(h)
	if h == nil then return nil end
	for _, e in ipairs(Reg.List) do if Hash.Same(e.Hash, h) then return e end end
	return nil
end
-- the upgrade call: learned from your own clicks, else TDX's TowerUpgradeRequest(hash, path)
function AR.DefaultUp()
	local rem = S.ReplicatedStorage:FindFirstChild("Remotes")
	local r = rem and rem:FindFirstChild("TowerUpgradeRequest")
	if not r then
		for _, d in ipairs(S.ReplicatedStorage:GetDescendants()) do
			if (d:IsA("RemoteEvent") or d:IsA("RemoteFunction")) and string.find(string.lower(d.Name), "upgrade", 1, true) then r = d break end
		end
	end
	if not r then return nil end
	return { Remote = r, Method = r:IsA("RemoteFunction") and "InvokeServer" or "FireServer", Args = { n = 2 }, Hash = 1, Path = 2 }
end
function AR.Upgrade(h, path, who)
	local t = AR.UpTpl or AR.DefaultUp()
	if not t or not t.Remote.Parent then return false, "upgrade remote not found" end
	local args = table.clone(t.Args)
	args[t.Hash] = h
	args[t.Path] = path
	-- TDX sends TowerUpgradeRequest(hash, path, levels). The call Wspr learned from may have been a
	-- max-upgrade of several levels: always buy exactly one, so re-upgrading never overshoots the old tower
	local c = t.Path + 1
	if type(args[c]) == "number" or (t.Remote.Name == "TowerUpgradeRequest" and (args.n or 0) < c) then
		args[c] = 1
		if (args.n or 0) < c then args.n = c end
	end
	local fn = t.Method == "InvokeServer" and t.Remote.InvokeServer or t.Remote.FireServer
	Perf.Sent()
	AR.MarkOwn(t.Remote, args, who)
	local res = table.pack(pcall(fn, t.Remote, table.unpack(args, 1, args.n)))
	AR.Own = nil
	return table.unpack(res, 1, res.n)
end
-- Wspr's own remote calls. Whether the remote hook sees them depends on the executor (they aren't namecalls),
-- so bookkeeping for them is done where they're sent, and the hook skips a call that matches the one being sent:
-- otherwise an upgrade would be counted twice, and auto-replace's work would land in a strategy recording
function AR.MarkOwn(remote, args, who)
	AR.Own = { R = remote, A = args, For = who }
end
function AR.IsOwn(remote, args)
	local own = AR.Own
	if not own or own.R ~= remote then return false end
	local n = math.min(tonumber(own.A.n) or 4, 4)
	for i = 1, n do if own.A[i] ~= args[i] then return false end end
	AR.Own = nil
	return true
end
-- the checks TDX runs before it sends an upgrade (UpgradePathClass:UpgradePressed): rebuilding, reviving,
-- an ability in use, and the exact cost of one level with discounts. true, false + why, or nil if the game can't be asked
function AR.UpCheck(obj, name, path)
	if type(obj) ~= "table" then return nil end
	local ok, res, why = pcall(function()
		if obj:IsRebuilding() then return false, "tower is rebuilding" end
		if type(obj.IsReviving) == "function" and obj:IsReviving() then return false, "tower is reviving" end
		if obj.AbilityHandler and not obj.AbilityHandler:CanUpgrade() then return false, "waiting - ability in use" end
		local g = AR.Game()
		local mult = (g and g.GC and type(g.GC.GetTowerCostMultiplier) == "function") and g.GC.GetTowerCostMultiplier(name) or 1
		local cost = obj.LevelHandler:GetLevelUpgradeCost(path, 1, obj.BuffHandler:GetDiscount(), mult, obj:GetDynamicPriceScalingData())
		local w = AR.Wrapper()
		if w and type(cost) == "number" and not w.Stats:HasCash(cost) then
			return false, "waiting for cash ($" .. U.Short(math.ceil(cost - w.Stats:GetCash())) .. " more)"
		end
		return true
	end)
	if not ok then return nil end
	return res, why
end
-- TDX's own modules, for the same checks the game runs before you place a tower:
-- cost = ResourceManager.GetTowerConfig(name).UpgradePathData.BaseLevelData.Cost * GameClass.GetTowerCostMultiplier(name)
-- and PlayerClass.GetLocalPlayerWrapper(): .Stats:HasCash / GetCash / MaxTowersReached, :TowerTypeLimitReached(name)
AR.GameMods, AR.GameModsAt = nil, -math.huge
function AR.Game()
	if AR.GameMods then return AR.GameMods end
	if os.clock() - AR.GameModsAt < 10 then return AR.GamePartial end
	AR.GameModsAt = os.clock()
	local ps = LP:FindFirstChildOfClass("PlayerScripts")
	local client = ps and ps:FindFirstChild("Client")
	local shared = S.ReplicatedStorage:FindFirstChild("TDX_Shared")
	local common = shared and shared:FindFirstChild("Common")
	local function req(parent, name)
		local m = parent and parent:FindFirstChild(name)
		if not (m and m:IsA("ModuleScript")) then return nil end
		local ok, mod = Hash.Require(m)
		return ok and type(mod) == "table" and mod or nil
	end
	local gc = client and client:FindFirstChild("GameClass")
	local g = {
		RM = req(common, "ResourceManager"), Enums = req(common, "Enums"),
		PC = req(client, "PlayerClass"), GC = req(client, "GameClass"), TC = req(gc, "TowerClass"),
		PH = req(common, "PlacementHandler"),
	}
	if not (g.RM or g.PC) then return nil end
	-- keep looking until the match's own modules are there (Wspr can load before the game is set up)
	if g.RM and g.PC then AR.GameMods = g else AR.GamePartial = g end
	return g
end
function AR.Wrapper()
	local g = AR.Game()
	if not (g and g.PC and type(g.PC.GetLocalPlayerWrapper) == "function") then return nil end
	local ok, w = pcall(g.PC.GetLocalPlayerWrapper)
	return ok and type(w) == "table" and w or nil
end
function AR.TowerCost(name)
	local g = AR.Game()
	if not (g and g.RM and type(g.RM.GetTowerConfig) == "function") then return nil end
	local ok, cost = pcall(function() return g.RM.GetTowerConfig(name).UpgradePathData.BaseLevelData.Cost end)
	if not (ok and type(cost) == "number") then return nil end
	if g.GC and type(g.GC.GetTowerCostMultiplier) == "function" then
		local okM, m = pcall(g.GC.GetTowerCostMultiplier, name)
		if okM and type(m) == "number" then cost = cost * m end
	end
	return cost
end
-- your cash straight from the game's own player stats (nil outside a match)
function AR.GameCash()
	local w = AR.Wrapper()
	if w and type(w.Stats) == "table" then
		local ok, c = pcall(function() return w.Stats:GetCash() end)
		if ok and type(c) == "number" then return c end
	end
	return nil
end
function AR.Cash()
	local c = AR.GameCash()
	if c then return c end
	local ok, _, cash = pcall(Tele.Read)
	return ok and tonumber(cash) or nil
end
-- replacements come before re-upgrades: while a tower is being placed or waits for cash, upgrades hold
function AR.PlacingFirst()
	if AR.Placing then return true end
	for _, q in ipairs(AR.Queue) do
		if q.Why and string.find(q.Why, "cash", 1, true) then return true end
	end
	return false
end
-- a re-upgrade is running (one only waiting for your minimum money doesn't count)
function AR.UpBusy()
	for job in pairs(AR.UpJobs) do if not job.Min then return true end end
	return false
end
-- the checks TDX runs before it lets you place a tower. ok, or false + the real reason
function AR.CanPlace(name)
	local w = AR.Wrapper()
	local stats = w and type(w.Stats) == "table" and w.Stats or nil
	local cost = AR.TowerCost(name)
	if cost then
		local enough
		if stats then
			local ok, has = pcall(function() return stats:HasCash(cost) end)
			if ok and type(has) == "boolean" then enough = has end
		end
		local cash = AR.Cash()
		if enough == nil and cash then enough = cash >= cost end
		if enough == false then
			return false, cash and ("needs $" .. U.Short(math.ceil(cost - cash)) .. " more cash") or ("needs $" .. U.Short(cost) .. " cash")
		end
	end
	if stats then
		local ok, full = pcall(function() return stats:MaxTowersReached() end)
		if ok and full == true then return false, "you're at the game's tower limit" end
	end
	if w then
		local ok, lim = pcall(function() return w:TowerTypeLimitReached(name) end)
		if ok and lim == true then return false, "the game's limit for this tower is reached" end
	end
	local g = AR.Game()
	if g and g.RM and g.Enums and g.TC then
		local ok, air = pcall(function()
			local cfg = g.RM.GetTowerConfig(name)
			return cfg.PlacementType == g.Enums.PlacementTypes.Air and not cfg.IgnoreAirPlacementLimit and g.TC.AirTowerLimitReached()
		end)
		if ok and air == true then return false, "the game's air tower limit is reached" end
	end
	return true
end
function AR.MaxLevels(a, b)
	if not a then return b end
	if not b or #a ~= #b then return a end
	local out = {}
	for i = 1, #a do out[i] = math.max(a[i], b[i]) end
	return out
end
-- remember an upgrade Wspr bought, for re-upgrading the tower if it dies (the remote hook skips Wspr's own calls,
-- so this is the only place they're recorded)
function AR.NoteUpgrade(h, path)
	local key = tostring(h)
	AR.Hist[key] = AR.Hist[key] or {}
	table.insert(AR.Hist[key], path)
end
-- bring a freshly re-placed tower back to the old tower's level, following the old upgrade order
function AR.Reupgrade(q, e)
	if not (Cfg.ReUpgrade and e) then return end
	local target, hist = q.Levels, q.Hist
	if not target and (not hist or #hist == 0) then
		Con.Log("INFO", q.Name .. ": no upgrade info from the old tower - leaving it at its base level")
		return
	end
	local h = e.Hash
	if h == nil then
		Con.Log("WARN", q.Name .. ": the new tower has no hash - can't re-upgrade it")
		return
	end
	task.spawn(function()
		local idx, done, refused, misses = 1, 0, 0, 0
		local job = { Name = q.Name, Why = "upgrading", Since = os.clock() }
		AR.UpJobs[job] = true
		-- no time limit: keeps going (and waits for cash) as long as the tower is alive
		while Live.Alive and Cfg.AutoReplace and Cfg.ReUpgrade do
			pcall(Reg.Fresh)
			local cur = AR.FindByHash(h)
			if not cur then
				Con.Log("WARN", q.Name .. " disappeared while re-upgrading")
				break
			end
			if AR.PlacingFirst() then
				job.Why = "waiting - replacing towers first"
				task.wait(1)
			else
				local lv = AR.ParseLevel(cur.Level)
				local path
				if target and lv and #lv == #target then
					-- level-driven: keep going until every path matches the old tower
					local wantHist = hist and hist[idx]
					if wantHist and lv[wantHist] and lv[wantHist] < target[wantHist] then
						path = wantHist
					else
						for p = 1, #target do if lv[p] < target[p] then path = p break end end
					end
					if not path then break end
				elseif hist and hist[idx] then
					path = hist[idx]            -- level unreadable: replay your old clicks in order
				else
					break
				end
				local can, cantWhy = AR.MinCashOk(q.PlaceName, q.Name)
				job.Min = not can   -- waiting for your minimum: other spending carries on meanwhile
				if can then can, cantWhy = AR.UpCheck(cur.Obj, cur.Name, path) end
				if can == false then
					-- below your minimum, or the game would refuse it right now: don't send anything, look again in a second
					job.Why = cantWhy
					task.wait(1)
				else
				local beforeLv, beforeCash = cur.Level, AR.Cash()
				AR.Upgrade(h, path, "reupgrade")
				-- wait for the new level to show (up to 4s). Never send another request meanwhile:
				-- a second one would buy a second level
				local t0 = os.clock()
				repeat
					task.wait(0.3)
					local okL, l = pcall(Hash.ObjLevel, cur.Obj)
				until (okL and l ~= nil and l ~= beforeLv) or os.clock() - t0 > ((type(cur.Obj) == "table" and okL) and 4 or 1.2)
				pcall(Reg.Rebuild)
				local after = AR.FindByHash(h)
				local afterCash = AR.Cash()
				local leveled = after and after.Level ~= nil and after.Level ~= beforeLv
				local paid = beforeCash and afterCash and afterCash < beforeCash
				local unknown = (beforeLv == nil) and (beforeCash == nil)
				-- when the level can be read, only a level change counts: cash can drop for other reasons
				-- (a replacement being placed), and counting that would skip a step of the upgrade path
				local success
				if beforeLv ~= nil and after and after.Level ~= nil then success = leveled else success = leveled or paid or unknown end
				if success then
					job.Why = "upgrading"
					refused, misses = 0, 0
					idx += 1
					done += 1
					AR.Stats.Upgrades += 1
					AR.NoteUpgrade(h, path)
				elseif can then
					-- the game's own checks passed and it still said no: a few tries, then stop instead of
					-- sending the same refused request every two seconds for the rest of the match
					refused += 1
					if refused >= 6 then
						Con.Log("WARN", q.Name .. ": the game refused the upgrade 6 times in a row - stopping the re-upgrade")
						Con.Event("warn", q.Name .. ": re-upgrade stopped - the game kept refusing it")
						break
					end
					job.Why = "the game didn't take the upgrade - trying again"
					task.wait(2)
				else
					misses += 1
					job.Why = "waiting for cash"
					task.wait(math.min(3 + misses, 10))   -- not enough cash yet: try again, a little slower each time
				end
				end
			end
		end
		AR.UpJobs[job] = nil
		if done > 0 then
			Con.Log("HASH", string.format("re-upgraded %s (%d upgrade%s)", q.Name, done, done == 1 and "" or "s"))
			Con.Event("upgraded", string.format("Re-upgraded %s  ·  %s", q.Name, U.Plural(done, "upgrade")))
			App.Flash("Re-upgraded " .. q.Name, T.Green)
		end
	end)
end

--// ----------------------------------------------------------
--// UPGRADE QUEUE
--// ----------------------------------------------------------
-- You line up "this tower to these levels" and Wspr buys one level at a time, the top entry first, the moment
-- the game's own checks pass (cash, rebuilding, ability in use). Replacing dead towers always goes first. The
-- queue lasts for the match (towers get new hashes every match), so it isn't saved.
UQ.List, UQ.Bought = {}, 0
function UQ.Find(h)
	if h == nil then return nil end
	for i, q in ipairs(UQ.List) do if Hash.Same(q.Hash, h) then return q, i end end
	return nil
end
function UQ.Text(t) return table.concat(t, " · ") end
-- add a tower (or change its target). true + "queued" / "updated", or false + why
function UQ.Add(e, target)
	if not (e and e.Hash ~= nil) then return false, "this tower has no hash yet" end
	local lv = AR.ParseLevel(e.Level)
	if not lv then return false, "can't read this tower's level" end
	local want, more = {}, false
	for p = 1, #lv do
		want[p] = math.max(math.floor(tonumber(target[p]) or lv[p]), lv[p])
		if want[p] > lv[p] then more = true end
	end
	if not more then return false, "pick a level above the one it has" end
	local q = UQ.Find(e.Hash)
	if q then
		q.Target, q.Refused, q.Misses, q.Why = want, 0, 0, "waiting"
		return true, "updated"
	end
	table.insert(UQ.List, { Hash = e.Hash, Name = e.Name, Target = want, Why = "waiting", Refused = 0, Misses = 0 })
	return true, "queued"
end
function UQ.Remove(h)
	local _, i = UQ.Find(h)
	if i then table.remove(UQ.List, i) end
end
-- GROUPS: "towers of this type to this level". Saved (tower names stay the same between matches, hashes
-- don't). A type can have several groups (splits), each with How many: e.g. 1 Oil Derrick to 4-0 and the rest
-- to 0-4. Towers join a group in the order you place them and keep it for the match, so a tower never moves
-- to a path it can't take (upgrades are permanent). Every second, a tower below its group's level goes on the
-- queue, after what you queued yourself. A tower you queued by hand is yours for the match: no group takes it.
-- Groups are saved by id: the tower's key for its first group ("oilderrick"), then "oilderrick#2", "#3"...
UQ.GroupSkip = {}   -- [hash] = true: the game refused it or you took it off the queue, so it isn't added back
UQ.Assign = {}      -- [hash] = group id: the group a tower joined this match
UQ.Hand = {}        -- [hash] = true: you queued it yourself
UQ.PATH_MAX = 10
UQ.COUNT_MAX = 20
function UQ.Groups()
	if type(Cfg.UQGroups) ~= "table" then Cfg.UQGroups = {} end
	return Cfg.UQGroups
end
function UQ.GroupNum(id) return tonumber(string.match(tostring(id), "#(%d+)$")) or 1 end
-- the groups of one tower type, as { Id, G }, oldest first
function UQ.TypeGroups(name)
	local key, out = AR.Key(name), {}
	for id, g in pairs(UQ.Groups()) do
		if AR.Key(g.Name) == key then table.insert(out, { Id = id, G = g }) end
	end
	table.sort(out, function(a, b) return UQ.GroupNum(a.Id) < UQ.GroupNum(b.Id) end)
	return out
end
function UQ.GroupWants(g)
	if not (g and g.On and type(g.Target) == "table") then return false end
	for _, n in ipairs(g.Target) do if n > 0 then return true end end
	return false
end
-- "1", "3" or "all the rest"
function UQ.CountText(g)
	local n = tonumber(g and g.Count)
	return n and tostring(n) or "all the rest"
end
-- change a group's levels, "first" step, switch or How many (nil keeps that part; count false = all the rest).
-- Changing a setting never lowers a tower: upgrades are permanent until it's sold or dies. Towers already at
-- or above the new levels just leave the queue.
function UQ.SetGroup(id, name, target, on, first, count)
	id = id or AR.Key(name)
	local g = UQ.Groups()[id] or { Name = name, Target = {}, On = false }
	g.Name = name
	if target then g.Target = target end
	if first then g.First = first end
	if on ~= nil then g.On = on end
	if count == false then g.Count = nil elseif count then g.Count = math.clamp(math.floor(count), 1, UQ.COUNT_MAX) end
	UQ.Groups()[id] = g
	UQ.GroupSkip = {}   -- new levels: towers that stopped before get another go
	Store.Save()
	pcall(UQ.SyncGroups)
	return g
end
-- add another group for a tower type (switched off, 1 tower, no levels yet). Returns its id
function UQ.AddSplit(name)
	local key, groups = AR.Key(name), UQ.Groups()
	if not groups[key] then UQ.SetGroup(key, name, nil, false) end
	local n = 2
	while groups[key .. "#" .. n] do n += 1 end
	local id = key .. "#" .. n
	groups[id] = { Name = name, Target = {}, On = false, Count = 1 }
	Store.Save()
	return id
end
function UQ.RemoveGroup(id)
	UQ.Groups()[id] = nil
	Store.Save()
	pcall(UQ.SyncGroups)
end
-- a tower Wspr can work with right now
function UQ.Live(e)
	return e.Mine and e.Hash ~= nil and e.Name and not e.Blocked and not (AR.Gone and AR.Gone[e.M])
end
-- how many towers are in this group this match, and how many of them are queued
function UQ.GroupCounts(id)
	local placed, queued = 0, 0
	for _, e in ipairs(Reg.List) do
		if e.Mine and e.Hash ~= nil and UQ.Assign[tostring(e.Hash)] == id then
			placed += 1
			if UQ.Find(e.Hash) then queued += 1 end
		end
	end
	return placed, queued
end
-- the "first" step of a group, capped at its goal, or nil when there's none (all 0, or the same as the goal)
function UQ.GroupFirst(g)
	if type(g.First) ~= "table" then return nil end
	local out, any, differs = {}, false, false
	for p = 1, #g.Target do
		out[p] = math.min(tonumber(g.First[p]) or 0, g.Target[p])
		if out[p] > 0 then any = true end
		if out[p] ~= g.Target[p] then differs = true end
	end
	return (any and differs) and out or nil
end
-- is this level below these levels on any path?
function UQ.Below(lv, target)
	for p = 1, #target do if lv[p] and lv[p] < target[p] then return true end end
	return false
end
-- can a tower at this level still end up at these levels (it isn't past them on any path)? base: the lowest
-- level your towers of the type have on each path (at most 1), in case a type starts above 0
function UQ.Fits(lv, target, base)
	for p = 1, #lv do
		if lv[p] > math.max(tonumber(target[p]) or 0, base and base[p] or 0) then return false end
	end
	return true
end
-- what a group's towers aim for right now: its "first" step until every tower in the group has it, then the
-- goal. Returns the levels, and how many towers have the first step / how many count (for the status line)
function UQ.GroupNow(id, g)
	local first = UQ.GroupFirst(g)
	if not first then return g.Target end
	local there, count = 0, 0
	for _, e in ipairs(Reg.List) do
		if UQ.Live(e) and UQ.Assign[tostring(e.Hash)] == id and not UQ.GroupSkip[tostring(e.Hash)] then
			local lv = AR.ParseLevel(e.Level)
			if lv then
				count += 1
				if not UQ.Below(lv, first) then there += 1 end
			end
		end
	end
	return (there < count) and first or g.Target, there, count, first
end
-- put towers in groups: a group with How many fills first, in the order you placed them, then "all the rest".
-- Upgraded towers are placed first, each into a group whose levels it can still reach (that's how Wspr finds
-- them again after a reload). A tower that fits no group is left alone.
function UQ.AssignTowers(groups)
	local present = {}
	for _, e in ipairs(Reg.List) do
		if e.Mine and e.Hash ~= nil then present[tostring(e.Hash)] = true end
	end
	for h in pairs(UQ.Hand) do if not present[h] then UQ.Hand[h] = nil end end
	for _, q in ipairs(UQ.List) do if not q.Group then UQ.Hand[tostring(q.Hash)] = true end end
	for h, id in pairs(UQ.Assign) do
		if not present[h] or UQ.Hand[h] or not UQ.GroupWants(groups[id]) then UQ.Assign[h] = nil end
	end
	-- the groups of each type that are on, counted ones first
	local byKey = {}
	for id, g in pairs(groups) do
		if UQ.GroupWants(g) then
			local key = AR.Key(g.Name)
			byKey[key] = byKey[key] or {}
			table.insert(byKey[key], { Id = id, G = g })
		end
	end
	for key, list in pairs(byKey) do
		table.sort(list, function(a, b)
			local ca, cb = tonumber(a.G.Count) ~= nil, tonumber(b.G.Count) ~= nil
			if ca ~= cb then return ca end
			return UQ.GroupNum(a.Id) < UQ.GroupNum(b.Id)
		end)
		local inGroup, free, base = {}, {}, nil
		for i, e in ipairs(Reg.List) do
			if e.Mine and e.Hash ~= nil and e.Name and AR.Key(e.Name) == key then
				local h = tostring(e.Hash)
				local id = UQ.Assign[h]
				local elv = AR.ParseLevel(e.Level)
				if elv then
					base = base or {}
					for p, n in ipairs(elv) do base[p] = math.min(base[p] or 1, n, 1) end
				end
				if id then
					inGroup[id] = inGroup[id] or {}
					table.insert(inGroup[id], { H = h, I = i, Lv = elv })
				elseif UQ.Live(e) and not UQ.Hand[h] and not UQ.GroupSkip[h] then
					local lv = AR.ParseLevel(e.Level)
					if lv then
						local sum = 0
						for _, n in ipairs(lv) do sum += n end
						table.insert(free, { H = h, Lv = lv, Sum = sum, I = i })
					end
				end
			end
		end
		-- How many was lowered: the last ones placed leave the group (and its queue)
		local count = {}
		for _, x in ipairs(list) do
			local mine = inGroup[x.Id] or {}
			local cap = tonumber(x.G.Count)
			while cap and #mine > cap do
				local h = table.remove(mine).H
				UQ.Assign[h] = nil
				local q = UQ.Find(h)
				if q and q.Group == x.Id then UQ.Remove(h) end
			end
			count[x.Id] = #mine
		end
		table.sort(free, function(a, b)
			if a.Sum ~= b.Sum then return a.Sum > b.Sum end
			return a.I < b.I
		end)
		for _, t in ipairs(free) do
			for _, x in ipairs(list) do
				local cap = tonumber(x.G.Count)
				if (not cap or count[x.Id] < cap) and UQ.Fits(t.Lv, x.G.Target, base) then
					UQ.Assign[t.H] = x.Id
					count[x.Id] += 1
					break
				end
			end
		end
		-- a group with How many that still has room takes towers from "all the rest" that haven't been
		-- upgraded yet (moving those is safe), the first placed first
		local spare = {}
		for _, x in ipairs(list) do
			if not tonumber(x.G.Count) then
				for _, t in ipairs(inGroup[x.Id] or {}) do
					if t.Lv and UQ.Fits(t.Lv, {}, base) then table.insert(spare, t) end
				end
			end
		end
		table.sort(spare, function(a, b) return a.I < b.I end)
		for _, x in ipairs(list) do
			local cap = tonumber(x.G.Count)
			while cap and count[x.Id] < cap and #spare > 0 do
				local t = table.remove(spare, 1)
				local old = UQ.Assign[t.H]
				if old then count[old] = (count[old] or 1) - 1 end
				UQ.Assign[t.H] = x.Id
				count[x.Id] += 1
			end
		end
	end
end
function UQ.SyncGroups()
	local groups = UQ.Groups()
	-- a group that was switched off or removed takes its towers off the queue (your own entries stay)
	for i = #UQ.List, 1, -1 do
		local q = UQ.List[i]
		if q.Group and not UQ.GroupWants(groups[q.Group]) then table.remove(UQ.List, i) end
	end
	UQ.AssignTowers(groups)
	local now = {}
	for id, g in pairs(groups) do if UQ.GroupWants(g) then now[id] = UQ.GroupNow(id, g) end end
	for _, e in ipairs(Reg.List) do
		if UQ.Live(e) then
			local h = tostring(e.Hash)
			local id = UQ.Assign[h]
			local target = id and now[id]
			if target and not UQ.GroupSkip[h] then
				local sig = table.concat(target, "-")
				local q = UQ.Find(e.Hash)
				if not q then
					if UQ.Add(e, target) then
						local nq = UQ.Find(e.Hash)
						if nq then nq.Group, nq.GroupSig = id, sig end
					end
				elseif q.Group and (q.Group ~= id or q.GroupSig ~= sig) then
					-- the levels changed (you edited them, or every tower reached the first step): follow them,
					-- or leave the queue if the tower already has them
					q.Group, q.GroupSig = id, sig
					if not UQ.Add(e, target) then UQ.Remove(e.Hash) end
				end
			end
		end
	end
end
function UQ.Move(i, d)
	local j = i + d
	if UQ.List[i] and UQ.List[j] then UQ.List[i], UQ.List[j] = UQ.List[j], UQ.List[i] end
end
function UQ.Drop(q, why, color, kind)
	UQ.Remove(q.Hash)
	local text = q.Name .. " #" .. tostring(q.Hash) .. " " .. why
	Con.Log("INFO", "upgrade queue: " .. text)
	Con.Event(kind or "info", text)
	if not (q.Group and kind == "upgraded") then App.Flash(text, color or T.Sub) end
end
-- one step for the top entry. Returns how long to wait before the next step
function UQ.Step()
	local q = UQ.List[1]
	if not q then return 0.5 end
	if not Cfg.UpgradeQueue then q.Why = "paused" return 0.5 end
	local cur = AR.FindByHash(q.Hash)
	if not cur then
		UQ.Drop(q, "is gone, so it was taken off the upgrade queue", T.Warn, "warn")
		return 0.2
	end
	if AR.PlacingFirst() or AR.UpBusy() then q.Why = "waiting - auto-replace goes first" return 1 end
	if SR.WantsCash() then q.Why = "waiting - the replay needs the cash first" return 1 end
	local lv = AR.ParseLevel(cur.Level)
	if not lv then q.Why = "can't read its level" return 2 end
	local path
	for p = 1, #q.Target do if lv[p] and lv[p] < q.Target[p] then path = p break end end
	if not path then
		UQ.Drop(q, "reached " .. UQ.Text(q.Target), T.Good, "upgraded")
		return 0.2
	end
	local can, why = AR.UpCheck(cur.Obj, cur.Name, path)
	if can == false then q.Why = why return 0.5 end   -- the game would refuse it: nothing is sent
	q.Why = "buying path " .. path .. " level " .. (lv[path] + 1)
	local before = cur.Level
	AR.Upgrade(q.Hash, path, "queue")
	-- wait for the new level to show before anything else is sent, so one step never buys two levels
	local t0 = os.clock()
	repeat
		task.wait(0.3)
		local okL, l = pcall(Hash.ObjLevel, cur.Obj)
	until not Live.Alive or (okL and l ~= nil and l ~= before) or os.clock() - t0 > ((type(cur.Obj) == "table" and okL) and 4 or 1.2)
	pcall(Reg.Rebuild)
	local after = AR.FindByHash(q.Hash)
	if after and after.Level ~= nil and after.Level ~= before then
		q.Refused, q.Misses = 0, 0
		UQ.Bought += 1
		AR.NoteUpgrade(q.Hash, path)
		pcall(SR.OnUpgrade, q.Hash, path, 1)   -- you queued it, so it's part of your plan
		Con.Log("HASH", string.format("upgrade queue: %s #%s path %d -> %s", q.Name, tostring(q.Hash), path, tostring(after.Level)))
		return 0.1
	end
	if can == true then
		-- the game's own checks passed and it still said no: usually that path is maxed
		q.Refused += 1
		if q.Refused >= 4 then
			if q.Group then UQ.GroupSkip[tostring(q.Hash)] = true end
			UQ.Drop(q, "stopped at " .. tostring(cur.Level) .. ": the game didn't take path " .. path .. " (it may be maxed)", T.Warn, "warn")
			return 0.2
		end
		q.Why = "the game didn't take it - trying again"
		return 2
	end
	-- the game couldn't be asked first: most likely not enough cash yet. Look a little less often each time
	q.Misses += 1
	q.Why = "waiting for cash"
	return math.min(2 + q.Misses, 8)
end
function UQ.Loop()
	task.spawn(function()
		while Live.Alive do
			local ok, err = pcall(UQ.SyncGroups)
			if not ok then Con.Log("WARN", "upgrade groups: " .. tostring(err)) end
			task.wait(1)
		end
	end)
	while Live.Alive do
		local ok, wait = pcall(UQ.Step)
		if not ok then
			Con.Log("WARN", "upgrade queue: " .. tostring(wait))
			wait = 2
		end
		task.wait(type(wait) == "number" and wait or 0.5)
	end
end

--// ----------------------------------------------------------
--// STRATEGY RECORDER
--// ----------------------------------------------------------
-- Records what you do in a match (place, upgrade, sell, skip votes, game speed) with the wave and cash at the
-- time, and saves it. The Record button and the battle log each run a "recorder" of their own at once. Towers
-- are referred to by the step that placed them, never by hash: hashes are new every match, steps aren't.
-- Wspr's own auto-replace work is left out (it puts towers back, it isn't part of your plan). Upgrades bought by
-- the upgrade queue are your plan, so they're kept.
SR.File = "Wspr_strategies.json"
-- SR.M: the recording you start with Record. SR.Rec / SR.Pending are its record and its towers still being matched
-- (the Strategy page shows them). The battle log's recorder is BL.R
SR.Recording, SR.M, SR.Rec, SR.Pending = false, nil, nil, {}
SR.Saved, SR.Loaded = {}, false
--// TDX's MAPS  (from the TDX wiki's Maps page, December 2026): the names the voting boards show. A map name
--// read in the game (a model's name, an attribute) or saved with a strategy is matched to one of these, so
--// "SecretForest", "Map_SecretForest" and "Secret Forest" are the same map, and VIP searches the real name
App.Maps = {
	LIST = {
		-- simple
		"Anchor", "Coastal Defense", "Fort Summit", "Highrise", "Oil Field", "Oil Rig", "Outpost Forge", "Research Base",
		-- easy
		"Ancient Sky Island", "Apocalypse", "Blox Out", "Junction", "Moon Outpost", "R&D", "Singularity", "Treasure Cove",
		-- normal
		"Assembly Line", "Castle Valley", "Chalet", "Danger Beach", "GDI Port City", "Hakurei Shrine", "Headquarters", "Limbo",
		"Military Harbor", "Purgatory", "Route", "Vapor City", "Vinland",
		-- hard
		"Cathedral", "Cow Annoyance", "Dead End Valley", "Gas Station", "Misleading Pond", "Obscure Island", "Scorched Passage",
		"Secret Forest", "SFOTH", "Simulation", "Sorrows Harbor", "Survival 202", "Unforgiving Winter", "Volcanic Mishap", "Winter Fort",
		-- impossible, other
		"Asteroid", "Baseplate", "Blade Works", "Deserted Island", "Tutorial",
		-- nightmare
		"Castellan Reach", "Finality", "Supremacy Prime", "Pacifica Ruins", "G.U.N. Facility",
		-- events
		"Santa's Stronghold", "Baseplate Toilet", "Lava World", "Super Secret Forest", "Toilet City", "The Really Long Map",
		"Western", "Borderlands", "Military Base", "Pond", "Grasslands", "Calamity", "Factorium", "Hellspire", "Ragnarok",
		"Arctic Research Base", "Fortress Snowlyn", "Retro Road", "Cart Ride Into A Zombie", "Evil Obby", "Slime City",
		"Shattered Moon", "Robot Contingency", "Northforge",
		-- removed
		"Carrier",
	},
	-- other ways a map has been called (old names, the wiki's page names)
	ALIAS = { militaryhq = "Military Base", wintercontingency = "Robot Contingency", rnd = "R&D", randd = "R&D", researchanddevelopment = "R&D",
		purgatorymap = "Purgatory", calamitymap = "Calamity", gunfacility = "G.U.N. Facility", santasstronghold = "Santa's Stronghold" },
}
do
	local M = App.Maps
	local function norm(s) return (string.gsub(string.lower(tostring(s or "")), "[^%w]", "")) end
	M.Norm = norm
	M.ByKey = {}
	for _, n in ipairs(M.LIST) do M.ByKey[norm(n)] = n end
	for k, n in pairs(M.ALIAS) do M.ByKey[k] = M.ByKey[k] or n end
	-- one letter off ("Vinlnd"): at most one change between them
	local function nearly(a, b)
		if math.abs(#a - #b) > 1 then return false end
		local i, j, diff = 1, 1, 0
		while i <= #a and j <= #b do
			if string.sub(a, i, i) == string.sub(b, j, j) then i += 1 j += 1
			else
				diff += 1
				if diff > 1 then return false end
				if #a > #b then i += 1 elseif #b > #a then j += 1 else i += 1 j += 1 end
			end
		end
		return diff + (#a - i + 1) + (#b - j + 1) <= 1
	end
	local cache = {}
	-- the wiki's name for a map name from anywhere, or nil when it isn't one of TDX's maps (that Wspr knows)
	function M.Canon(name)
		if type(name) ~= "string" then return nil end
		local k = norm(name)
		if k == "" or k == "unknownmap" then return nil end
		if cache[k] ~= nil then return cache[k] or nil end
		local hit = M.ByKey[k]
		if not hit then
			-- noise around it: "Map_SecretForest", "SecretForestMap", "TDX Chalet"
			local core = k
			for _, w in ipairs({ "map", "tdx", "level", "stage" }) do
				if string.sub(core, 1, #w) == w and #core > #w + 2 then core = string.sub(core, #w + 1) end
				if string.sub(core, -#w) == w and #core > #w + 2 then core = string.sub(core, 1, -#w - 1) end
			end
			hit = M.ByKey[core]
			-- the longest map name inside it, when it's most of it ("SecretForestHard" -> Secret Forest)
			if not hit then
				local best = 0
				for key, n in pairs(M.ByKey) do
					if #key >= 5 and #key > best and #key >= #core * 0.6 and string.find(core, key, 1, true) then hit, best = n, #key end
				end
			end
			-- a typo
			if not hit and #core >= 6 then
				for key, n in pairs(M.ByKey) do if #key >= 6 and nearly(core, key) then hit = n break end end
			end
		end
		cache[k] = hit or false
		return hit
	end
	-- the name to show and to type (the wiki's, else as it was read)
	function M.Display(name) return M.Canon(name) or name end
	-- every way a map's name can be written on a board: its own, the wiki's, its other names
	function M.Keys(name)
		local keys = {}
		if type(name) ~= "string" then return keys end
		keys[norm(name)] = true
		local c = M.Canon(name)
		if c then
			keys[norm(c)] = true
			for k, n in pairs(M.ALIAS) do if n == c then keys[k] = true end end
		end
		keys[""] = nil
		return keys
	end
	-- the same map, however each was written
	function M.Same(a, b)
		if type(a) ~= "string" or type(b) ~= "string" then return false end
		if norm(a) == norm(b) then return true end
		local ca = M.Canon(a)
		return ca ~= nil and ca == M.Canon(b)
	end
end
function SR.MapName()
	local raw = SR.MapNameRaw()
	if raw == "unknown map" then return raw end
	return App.Maps.Display(raw)
end
function SR.MapNameRaw()
	local function str(v) return type(v) == "string" and v ~= "" and v or nil end
	for _, holder in ipairs({ workspace, S.ReplicatedStorage, workspace:FindFirstChild("Game") }) do
		if holder then
			for _, k in ipairs({ "Map", "MapName", "CurrentMap" }) do
				local v = str(holder:GetAttribute(k))
				if v then return v end
				local c = holder:FindFirstChild(k)
				if c and c:IsA("StringValue") and str(c.Value) then return c.Value end
			end
		end
	end
	local m = workspace:FindFirstChild("Map")
	if m then
		local models = {}
		for _, c in ipairs(m:GetChildren()) do if c:IsA("Model") or c:IsA("Folder") then table.insert(models, c) end end
		if #models == 1 then return models[1].Name end
		local v = str(m:GetAttribute("Name"))
		if v then return v end
	end
	return "unknown map"
end
-- the recordings running now: yours (Record) and the battle log
function SR.Recorders()
	local out = {}
	if SR.Recording and SR.M then table.insert(out, SR.M) end
	if BL.R then table.insert(out, BL.R) end
	return out
end
function SR.NewRecorder(rec)
	local R = { Rec = rec, ByHash = {}, Pending = {}, Before = {}, Skips = {}, Rev = 0 }
	for _, e in ipairs(Reg.List) do if e.Hash ~= nil then R.Before[tostring(e.Hash)] = true end end
	return R
end
-- seconds since the wave you're on started (nil when that isn't known)
function SR.WaveSecs()
	local w = tonumber((App.Data or {}).Wave)
	if not (SR.WaveSure and SR.WaveAt and w and w == SR.WaveNow) then return nil end
	return math.floor((os.clock() - SR.WaveAt) * 10 + 0.5) / 10
end
-- a step's seconds into its wave: saved with it, or worked out from a battle's wave log (when each wave began)
function SR.StepWT(rec, s)
	if type(s.WT) == "number" then return s.WT end
	if type(rec) ~= "table" or type(rec.WaveLog) ~= "table" or type(s.T) ~= "number" or type(s.Wave) ~= "number" then return nil end
	for i = #rec.WaveLog, 1, -1 do
		local x = rec.WaveLog[i]
		if type(x) == "table" and x.W == s.Wave and type(x.T) == "number" and x.T <= s.T then
			-- the first wave in the log may have started before the battle log did
			if i == 1 and s.Wave > 1 then return nil end
			return math.floor((s.T - x.T) * 10 + 0.5) / 10
		end
	end
	return nil
end
function SR.Clock(secs)
	secs = math.max(0, math.floor((tonumber(secs) or 0) + 0.5))
	return string.format("%d:%02d", secs // 60, secs % 60)
end
function SR.Add(R, step)
	local d = App.Data or {}
	step.Wave, step.Cash = d.Wave, AR.Cash()
	step.WT = SR.WaveSecs()
	step.T = math.floor((os.clock() - (R.Rec.Started or os.clock())) * 10 + 0.5) / 10
	table.insert(R.Rec.Steps, step)
	step.I = #R.Rec.Steps
	R.Rev += 1
	SR.Rev = (SR.Rev or 0) + 1
	return step
end
function SR.OnPlace(name, raw, rot)
	if type(name) ~= "string" then return end
	local pos = typeof(raw) == "CFrame" and raw.Position or raw
	if typeof(pos) ~= "Vector3" then return end
	for _, R in ipairs(SR.Recorders()) do
		local step = SR.Add(R, { K = "place", Tower = name, Pos = AR.Enc(raw), Rot = rot })
		table.insert(R.Pending, { Step = step.I, Name = name, Pos = pos, T = os.clock() })
	end
end
-- a tower Wspr placed itself (a replay): it's known already, so it's tied to its step straight away
function SR.OnPlaced(e, name, raw, rot)
	if not (e and e.Hash ~= nil) then return end
	for _, R in ipairs(SR.Recorders()) do
		local step = SR.Add(R, { K = "place", Tower = name, Pos = AR.Enc(raw), Rot = rot })
		R.ByHash[tostring(e.Hash)] = step.I
	end
end
function SR.OnUpgrade(h, path, levels)
	for _, R in ipairs(SR.Recorders()) do
		-- a tower that isn't part of this recording (a teammate's, or not matched yet) is left out
		local ref = R.ByHash[tostring(h)]
		if ref then for _ = 1, levels or 1 do SR.Add(R, { K = "upgrade", Ref = ref, Path = path }) end end
	end
end
function SR.OnSell(h)
	for _, R in ipairs(SR.Recorders()) do
		local ref = R.ByHash[tostring(h)]
		if ref then
			SR.Add(R, { K = "sell", Ref = ref })
			R.ByHash[tostring(h)] = nil
		end
	end
end
-- a skip vote (yours or auto skip's), once per wave
function SR.OnSkip(w)
	w = w or tonumber((App.Data or {}).Wave)
	for _, R in ipairs(SR.Recorders()) do
		local key = tostring(w or "?")
		if not R.Skips[key] then
			R.Skips[key] = true
			SR.Add(R, { K = "skip" })
		end
	end
end
-- game speed (1.5x...). A replay sends these calls again, so only calls that are clearly about the game speed are
-- kept, and never one whose remote sounds like buying, trading or anything to do with towers
SR.SPEED_WORDS = { "speed", "timescale", "fastforward" }
SR.NEVER_WORDS = { "buy", "purchase", "trade", "gift", "robux", "shop", "product", "redeem", "code", "spin", "crate", "reward",
	"tower", "place", "upgrade", "sell", "ability", "target", "chat", "report", "kick", "ban", "admin", "teleport" }
-- path: the remote's full name. The call you taught Wspr (Learn game speed) is always a speed call
function SR.SpeedOk(name, args, path)
	local l = string.lower(tostring(name or ""))
	for _, w in ipairs(SR.NEVER_WORDS) do if string.find(l, w, 1, true) then return false end end
	local f = SR.SpeedFmt()
	if f and path and path == f.Choice.Remote then return true end
	local function has(str)
		str = string.lower(str)
		for _, w in ipairs(SR.SPEED_WORDS) do if string.find(str, w, 1, true) then return true end end
		return false
	end
	if has(l) then return true end
	for i = 1, (args.n or #args) do if type(args[i]) == "string" and has(args[i]) then return true end end
	return false
end
-- the vote that follows a speed change: never a buy / trade / tower call, and either the vote you taught Wspr or
-- a call with "vote" (or "speed") in its name
function SR.VoteOk(path, name, args)
	local l = string.lower(tostring(name or ""))
	for _, w in ipairs(SR.NEVER_WORDS) do if string.find(l, w, 1, true) then return false end end
	local f = SR.SpeedFmt()
	if f and f.Vote and path == f.Vote.Remote then return true end
	return string.find(l, "vote", 1, true) ~= nil or SR.SpeedOk(name, args)
end
function SR.EncArgs(args)
	local enc = {}
	for i = 1, (args.n or #args) do
		local e = AR.Enc(args[i])
		if not e then return nil end   -- something that can't be saved (an Instance)
		enc[i] = e
	end
	return enc
end
-- the argument that is the speed you picked (0.5 / 1.5, or text like "1.5x"): its index and the number
function SR.SpeedArg(args)
	for i = 1, (args.n or #args) do
		local v = args[i]
		local n = type(v) == "number" and v or (type(v) == "string" and tonumber(string.match(v, "^%s*(%d*%.?%d+)%s*[xX]?%s*$")) or nil)
		if n and n > 0 and n < 4 and n % 1 ~= 0 then return i, n end   -- 0.5, 1.5 (whole numbers are usually ids)
	end
	return nil
end
-- from the remote hook: skip votes and game speed changes
function SR.OnRemoteCall(remote, method, args)
	local l = string.lower(remote.Name)
	local n = args.n or #args
	local skip = string.find(l, "skip", 1, true) ~= nil
	for i = 1, n do if type(args[i]) == "string" and string.find(string.lower(args[i]), "skip", 1, true) then skip = true end end
	if skip then SR.OnSkip() return end
	if SR.OnAct(remote, method, args) then return end   -- an ability / tower option on one of your towers
	local path = remote:GetFullName()
	local f = SR.SpeedFmt()
	-- your vote for the speed you just picked: the speed step sends that vote itself
	if f and f.Vote and path == f.Vote.Remote and SR.ChoiceAt and os.clock() - SR.ChoiceAt < 30 and not SR.SpeedArg(args) then return end
	if path == SR.SPEED_VOTE.Remote then return end
	if n > 8 or not SR.SpeedOk(remote.Name, args, path) then return end
	local enc = SR.EncArgs(args)
	if not enc then return end
	SR.ChoiceAt = os.clock()
	pcall(BL.OnSpeed, args, path)
	if GD.On then pcall(GD.OnSpeed) end
	local vote = (f and f.Vote) and { Remote = f.Vote.Remote, Method = f.Vote.Method, N = f.Vote.N, Args = f.Vote.Args, Gap = f.Vote.Gap } or nil
	for _, R in ipairs(SR.Recorders()) do
		SR.Add(R, { K = "speed", Remote = path, Method = method, N = n, Args = enc, Vote = vote })
	end
end
-- TDX's own speed calls, built in (seen in solo and party matches at 0.5x and 1.5x), so nothing needs learning:
--   solo:   Remotes.SoloToggleSpeedControl(true, fast)    fast: true = 1.5x, false = 0.5x
--   party:  Remotes.StartSpeedControlVoteRequest(fast)    asks for the vote, then
--           Remotes.SpeedupVoteCast(true)                 your yes vote, about a second later
SR.SPEED_SOLO = "ReplicatedStorage.Remotes.SoloToggleSpeedControl"
SR.SPEED_PARTY = "ReplicatedStorage.Remotes.StartSpeedControlVoteRequest"
SR.SPEED_VOTE = { Remote = "ReplicatedStorage.Remotes.SpeedupVoteCast", Method = "FireServer", N = 1, Args = { { t = "v", v = true } }, Gap = 1 }
-- 1.5 / 0.5 for one of those calls (false: the speed turned off), else nil
function SR.BuiltinSpeed(path, args)
	if path == SR.SPEED_SOLO then
		if args[1] == false then return false end
		if type(args[2]) == "boolean" then return args[2] and 1.5 or 0.5 end
	elseif path == SR.SPEED_PARTY and type(args[1]) == "boolean" then
		return args[1] and 1.5 or 0.5
	end
	return nil
end
-- alone in the match: the speed changes at once (no vote)
function SR.IsSolo()
	return #S.Players:GetPlayers() <= 1
end
-- the value a speed call sets: the speed picked (0.5 / 1.5), else its first number or true / false
function SR.SpeedValue(args, path)
	local known = path and SR.BuiltinSpeed(path, args)
	if known ~= nil then return known end
	local _, picked = SR.SpeedArg(args)
	if picked then return picked end
	for i = 1, (args.n or #args) do
		local v = args[i]
		if type(v) == "number" or type(v) == "boolean" then return v end
	end
	return nil
end
function SR.SpeedText(v)
	if type(v) == "number" then return (string.gsub(string.format("%.2f", v), "%.?0+$", "")) .. "x" end
	if type(v) == "boolean" then return v and "on" or "off" end
	return v == nil and "changed" or tostring(v)
end

--// game speed, learned from you once. TDX: the >>> button (a gamepass), then 0.5x or 1.5x, then everyone votes.
-- While learning, the hook sees every call. Calls sent again and again on their own (camera, ping...) and anything
-- about buying, trading or towers are left out. What's kept: the call that carries 0.5 / 1.5 (the choice), and the
-- call after it (the vote: one named "vote" first, then one that says true / yes, then the next one). Saved in
-- Wspr.json. A speed change you record afterwards sends the vote too, after the same short wait you took.
SR.SpeedTeach = nil
SR.TEACH_NOISE = { "mouse", "camera", "ping", "heartbeat", "replicat", "input", "analytics", "sound", "anim", "render", "character", "jump", "walk", "music", "cursor", "hover", "skip" }
function SR.SpeedFmt()
	local f = Cfg.SpeedFormat
	if type(f) == "table" and type(f.Choice) == "table" and type(f.Choice.Remote) == "string" then return f end
	return nil
end
function SR.StartSpeedTeach()
	if Live.Lobby then return false, "join a match first: the speed button is in matches" end
	if not AR.Hooked() then return false, "learning needs the remote hook, and this executor doesn't have one" end
	SR.SpeedTeach = { Since = os.clock(), Until = os.clock() + 60, Calls = {}, Count = {} }
	G.WsprSpeedTeach = true
	Con.Log("INFO", "learn game speed: watching every call for up to 60s")
	return true
end
function SR.OnTeachCall(remote, method, args)
	local t = SR.SpeedTeach
	if not t then return end
	local path = remote:GetFullName()
	t.Count[path] = (t.Count[path] or 0) + 1
	if #t.Calls >= 80 then return end
	local copy = { n = args.n or #args }
	for i = 1, copy.n do copy[i] = args[i] end
	table.insert(t.Calls, { Remote = remote, Path = path, Method = method, Args = copy, T = os.clock() })
end
-- "ChangeSpeed(1.5)"
function SR.CallText(c)
	local parts = {}
	for i = 1, math.min(tonumber(c.N) or 0, 4) do
		local e = type(c.Args) == "table" and (c.Args[i] or c.Args[tostring(i)])
		parts[i] = type(e) == "table" and U.Fmt(AR.Dec(e)) or "nil"
	end
	return tostring(c.Name or string.match(tostring(c.Remote), "([^%.]+)$") or "?") .. "(" .. table.concat(parts, ", ") .. ")"
end
-- stop learning and work out the choice and the vote. true + the format, or false + why
function SR.FinishSpeedTeach()
	local t = SR.SpeedTeach
	SR.SpeedTeach, G.WsprSpeedTeach = nil, nil
	if not t then return false, "not learning" end
	local calls = {}
	for _, c in ipairs(t.Calls) do
		local l = string.lower(c.Remote.Name)
		local bad = (t.Count[c.Path] or 0) >= 4 or (c.Args.n or 0) > 8 or not SR.EncArgs(c.Args)
		for _, w in ipairs(SR.NEVER_WORDS) do if string.find(l, w, 1, true) then bad = true end end
		for _, w in ipairs(SR.TEACH_NOISE) do if string.find(l, w, 1, true) then bad = true end end
		if not bad then table.insert(calls, c) end
	end
	local choice, ci, value
	for i, c in ipairs(calls) do
		local idx, v = SR.SpeedArg(c.Args)
		if idx then choice, ci, value = c, i, v break end
	end
	if not choice then
		for i, c in ipairs(calls) do if SR.SpeedOk(c.Remote.Name, c.Args) then choice, ci = c, i break end end
	end
	if not choice then
		Con.Log("INFO", "learn game speed: saw " .. #t.Calls .. " calls, none of them picking a speed")
		if #t.Calls == 0 then return false, "no call was sent. While it's learning: press >>>, pick 0.5x or 1.5x, then vote." end
		return false, "none of the calls picked 0.5x or 1.5x (do you have the speed gamepass?)"
	end
	local vote
	for pass = 1, 3 do
		for i = ci + 1, #calls do
			local c = calls[i]
			if not vote and not (c.Path == choice.Path and SR.SpeedArg(c.Args)) then
				local yes = false
				for j = 1, (c.Args.n or 0) do
					local v = c.Args[j]
					if v == true or (type(v) == "string" and string.lower(v) == "yes") then yes = true end
				end
				if (pass == 1 and string.find(string.lower(c.Remote.Name), "vote", 1, true)) or (pass == 2 and yes) or pass == 3 then vote = c end
			end
		end
		if vote then break end
	end
	local fmt = {
		Learned = os.date("%Y-%m-%d %H:%M"),
		Choice = { Remote = choice.Path, Name = choice.Remote.Name, Method = choice.Method, N = choice.Args.n or 0, Args = SR.EncArgs(choice.Args), Value = value },
	}
	if vote then
		fmt.Vote = { Remote = vote.Path, Name = vote.Remote.Name, Method = vote.Method, N = vote.Args.n or 0, Args = SR.EncArgs(vote.Args),
			Gap = math.floor(math.clamp(vote.T - choice.T, 0.5, 5) * 10 + 0.5) / 10 }
	end
	Cfg.SpeedFormat = fmt
	Store.Save()
	Con.Log("INFO", "learned game speed: " .. SR.CallText(fmt.Choice) .. (vote and ("  then the vote  " .. SR.CallText(fmt.Vote)) or "  (no vote seen)"))
	Con.Event("info", "Learned the game speed" .. (vote and " and its vote" or ""))
	return true, fmt
end
-- twice a second: learning stops by itself after 60 seconds
function SR.TeachTick()
	local t = SR.SpeedTeach
	if t and os.clock() > t.Until then
		local ok, res = SR.FinishSpeedTeach()
		App.Flash(ok and ("Learned the game speed" .. (res.Vote and " and the vote" or " (no vote seen - press Learn again and vote too)")) or ("Didn't learn the game speed: " .. tostring(res)), ok and T.Good or T.Warn)
	end
end
function SR.SpeedStatus()
	local t = SR.SpeedTeach
	if t then
		return string.format("Learning (%ds left): press >>>, pick 0.5x or 1.5x, then vote. Press Done when you've voted.", math.max(0, math.ceil(t.Until - os.clock())))
	end
	local f = SR.SpeedFmt()
	if not f then return "Built in for TDX: solo and party 0.5x / 1.5x (and the party vote) work with no learning (you need the speed gamepass). Learn only if the game changes its speed button." end
	return "Learned " .. tostring(f.Learned) .. ": " .. SR.CallText(f.Choice) .. (f.Vote and ("  then the vote  " .. SR.CallText(f.Vote)) or "  (no vote seen: press Learn again and vote too)")
end
-- a tower auto-replace put back gets a new hash: keep it tied to the same step
function SR.Remap(old, new)
	for _, R in ipairs(SR.Recorders()) do
		local ref = R.ByHash[tostring(old)]
		if ref then
			R.ByHash[tostring(old)] = nil
			R.ByHash[tostring(new)] = ref
		end
	end
	if SR.OnRemap then SR.OnRemap(old, new) end
	if GD.On then pcall(GD.OnRemap, old, new) end
end
-- tie each recorded placement to the tower that appeared for it (same type, same spot, just placed)
function SR.Track()
	local now = os.clock()
	for _, R in ipairs(SR.Recorders()) do
		for i = #R.Pending, 1, -1 do
			local p = R.Pending[i]
			if now - p.T > 15 then
				table.remove(R.Pending, i)
				if R == SR.M then Con.Log("WARN", "strategy recorder: no tower appeared for step " .. p.Step .. " (" .. p.Name .. ")") end
			else
				for _, e in ipairs(Reg.List) do
					if e.Mine and e.Hash ~= nil and not R.ByHash[tostring(e.Hash)] and not R.Before[tostring(e.Hash)] then
						local pos = D.Pivot(e.M)
						if pos and AR.Flat(pos, p.Pos) < 4 and (AR.Key(e.Name) == AR.Key(p.Name) or AR.Flat(pos, p.Pos) < 1.5) then
							R.ByHash[tostring(e.Hash)] = p.Step
							table.remove(R.Pending, i)
							break
						end
					end
				end
			end
		end
	end
end
-- towers you already have become the first steps, so a recording started mid-match still replays whole
function SR.TakeStart(R)
	local have = 0
	for _, e in ipairs(Reg.List) do
		if e.Mine and e.Hash ~= nil and not e.Blocked then
			local k = AR.Known[e.M]
			local raw = (k and k.Raw) or (k and k.PlacePos) or AR.Ground(e.M) or D.Pivot(e.M)
			if raw then
				local step = SR.Add(R, { K = "place", Tower = (k and k.PlaceName) or e.Name, Pos = AR.Enc(raw), Rot = k and k.Rot or nil, Start = true })
				R.ByHash[tostring(e.Hash)] = step.I
				local lv = AR.ParseLevel(e.Level)
				for p, n in ipairs(lv or {}) do
					for _ = 1, n do SR.Add(R, { K = "upgrade", Ref = step.I, Path = p, Start = true }) end
				end
				have += 1
			end
		end
	end
	return have
end
-- the loadout you're playing with (kept with a strategy, so equipping can put all of it back)
function SR.LoadoutNow()
	local out = {}
	if AR.LoadoutFrom == "not found yet" or AR.LoadoutFrom == "not scanned yet" then return out end
	local extra = {}
	for _, n in ipairs(Cfg.LoadoutExtra or {}) do extra[AR.Key(n)] = true end
	for _, n in ipairs(AR.Loadout) do if type(n) == "string" and not extra[AR.Key(n)] and #out < 10 then table.insert(out, n) end end
	return out
end
function SR.Start()
	if SR.Recording then return end
	pcall(Reg.Rebuild)
	local rec = { Version = 1, Map = SR.MapName(), Place = game.PlaceId, Started = os.clock(), Created = os.date("%Y-%m-%d %H:%M"), Steps = {}, Loadout = SR.LoadoutNow() }
	SR.M = SR.NewRecorder(rec)
	SR.Rec, SR.Pending = rec, SR.M.Pending
	SR.Recording = true
	local have = SR.TakeStart(SR.M)
	Con.Log("INFO", "strategy recorder: started on " .. rec.Map .. (have > 0 and (" with " .. have .. " towers already placed") or ""))
	return have
end
function SR.Stop(name)
	if not SR.Recording then return nil end
	SR.Recording = false
	local rec = SR.Rec
	SR.Rec, SR.M, SR.Pending = nil, nil, {}
	if not rec or #rec.Steps == 0 then return nil end
	rec.Started = nil
	if type(rec.Loadout) ~= "table" or #rec.Loadout == 0 then rec.Loadout = SR.LoadoutNow() end
	rec.Mode = rec.Mode or BL.ModeNow()
	rec.Join = rec.Join or BL.JoinNow()
	local waves = 0
	for _, s in ipairs(rec.Steps) do if type(s.Wave) == "number" and s.Wave > waves then waves = s.Wave end end
	rec.Waves = waves
	rec.Name = (name and name ~= "") and name or (rec.Map .. "  ·  " .. rec.Created)
	SR.Load()
	table.insert(SR.Saved, 1, rec)
	SR.Write()
	Con.Event("info", "Saved strategy " .. rec.Name .. "  ·  " .. #rec.Steps .. " steps")
	return rec
end
function SR.Load()
	if SR.Loaded then return end
	SR.Loaded = true
	pcall(function()
		if Store.Can and not isfile(SR.File) and isfile("Eleven_strategies.json") then writefile(SR.File, readfile("Eleven_strategies.json")) end
	end)
	if not (Store.Can and isfile(SR.File)) then return end
	local ok, data = pcall(function() return S.HttpService:JSONDecode(readfile(SR.File)) end)
	if ok and type(data) == "table" and type(data.Strategies) == "table" then
		for _, r in ipairs(data.Strategies) do
			if type(r) == "table" and type(r.Steps) == "table" and type(r.Name) == "string" then table.insert(SR.Saved, r) end
		end
	elseif not ok then
		Con.Log("WARN", "couldn't read " .. SR.File .. ": " .. tostring(data))
	end
end
function SR.Write()
	if not Store.Can then return false end
	local ok, err = pcall(function() writefile(SR.File, S.HttpService:JSONEncode({ Version = 1, Strategies = SR.Saved })) end)
	if not ok then Con.Log("WARN", "couldn't save " .. SR.File .. ": " .. tostring(err)) end
	return ok
end
-- a name no saved strategy has yet: "name", else "name (2)", "name (3)"...
function SR.FreeName(base)
	SR.Load()
	local name, n, taken = base, 1, true
	while taken do
		taken = false
		for _, r in ipairs(SR.Saved) do if r.Name == name then taken = true break end end
		if taken then n += 1 name = base .. " (" .. n .. ")" end
	end
	return name
end
-- the match ending (you get teleported out) is the usual way a recording ends, so it's saved as it goes:
-- every 10 seconds while something changed, as "(auto-saved)". Stopping replaces it with the finished one.
function SR.Autosave()
	if not SR.Recording or not SR.Rec or #SR.Rec.Steps == 0 then return end
	if SR.Rev == SR.AutoRev or os.clock() - (SR.AutoAt or 0) < 10 then return end
	SR.AutoRev, SR.AutoAt = SR.Rev, os.clock()
	SR.Load()
	local snap = table.clone(SR.Rec)
	snap.Started = nil
	snap.Name = snap.Map .. "  ·  " .. snap.Created .. "  (auto-saved)"
	snap.Unfinished = true
	local list = { snap }
	for _, r in ipairs(SR.Saved) do table.insert(list, r) end
	if Store.Can then pcall(function() writefile(SR.File, S.HttpService:JSONEncode({ Version = 1, Strategies = list })) end) end
end
function SR.Delete(rec)
	local i = table.find(SR.Saved, rec)
	if i then table.remove(SR.Saved, i) SR.Write() end
end
-- TOWER ACTIONS: abilities and tower options you click (an Aviator's flight path, targeting, an ability) are
-- recorded as "act" steps: the call the game was sent, with the tower swapped for "this step's tower". A
-- replay sends the same call to the tower that step placed. Only calls that carry one of your towers count,
-- never anything about buying, trading, chat or moderation, and never place / upgrade / sell (steps of their own)
SR.ACT_NEVER = { "buy", "purchase", "trade", "gift", "robux", "shop", "product", "redeem", "code", "spin", "crate", "reward",
	"chat", "report", "kick", "ban", "admin", "teleport", "place", "upgrade", "sell", "skip", "speed", "timescale", "vote" }
function SR.ActOk(name)
	local l = string.lower(tostring(name or ""))
	for _, w in ipairs(SR.ACT_NEVER) do if string.find(l, w, 1, true) then return false end end
	return true
end
-- the argument that is one of your towers: its index, the tower's hash, and whether it's the model itself.
-- A small whole number only counts as the first argument (it could be a choice like "2" otherwise)
function SR.TowerArg(args)
	for i = 1, math.min(args.n or #args, 8) do
		local v = args[i]
		if typeof(v) == "Instance" then
			for _, e in ipairs(Reg.List) do
				if e.Mine and e.Hash ~= nil and e.M and (e.M == v) then return i, tostring(e.Hash), true end
			end
		elseif (type(v) == "string" or type(v) == "number") and (type(v) == "string" or i == 1 or math.abs(v) >= 100) then
			local e = AR.FindByHash(v)
			if e and e.Mine then return i, tostring(e.Hash), false end
		end
	end
	return nil
end
-- "FlightPattern Figure8" from the call's plain values (the tower left out)
function SR.ActLabel(name, args, idx)
	local parts = {}
	for i = 1, math.min(args.n or #args, 8) do
		local v = args[i]
		if i ~= idx then
			if type(v) == "string" and #v <= 30 then table.insert(parts, v)
			elseif type(v) == "number" or type(v) == "boolean" then table.insert(parts, tostring(v))
			elseif typeof(v) == "Vector3" or typeof(v) == "CFrame" then table.insert(parts, "(a spot)") end
		end
	end
	return string.sub(tostring(name) .. (#parts > 0 and ("  " .. table.concat(parts, " ")) or ""), 1, 80)
end
-- a call from the hook (or a replay): true when it was a tower action, so nothing else looks at it
function SR.OnAct(remote, method, args, fromReplay)
	if not SR.ActOk(remote.Name) then return false end
	local n = args.n or #args
	if n == 0 or n > 8 then return false end
	local idx, h, model = SR.TowerArg(args)
	if not idx then return false end
	if GD.On and not fromReplay then pcall(GD.OnAct, h, remote:GetFullName()) end
	-- Wspr's own auto abilities aren't part of your plan (auto ability does them again on replay)
	local at = not fromReplay and AB.AutoFired[h]
	if at and os.clock() - at < 1.5 then return true end
	local enc = {}
	for i = 1, n do
		if i == idx then
			enc[i] = { t = "tower" }
		else
			local x = AR.Enc(args[i])
			if not x then
				Con.Log("INFO", "not recorded: " .. remote.Name .. " (argument " .. i .. " can't be saved)")
				return true
			end
			enc[i] = x
		end
	end
	local label = SR.ActLabel(remote.Name, args, idx)
	local any = false
	for _, R in ipairs(SR.Recorders()) do
		local ref = R.ByHash[h]
		if ref then
			SR.Add(R, { K = "act", Ref = ref, Remote = remote:GetFullName(), Method = method, N = n, Args = enc, Idx = idx, Model = model or nil, Label = label })
			any = true
		end
	end
	if any and not fromReplay then Con.Log("INFO", "recorded tower action: " .. label) end
	return true
end
-- the ability of a step's tower that the call names (by one of its text values), so a replay can wait for it
function SR.ActAbility(e, s)
	local hnd = type(e.Obj) == "table" and rawget(e.Obj, "AbilityHandler")
	local abs = type(hnd) == "table" and rawget(hnd, "Abilities")
	if type(abs) ~= "table" then return nil end
	local want = {}
	for i = 1, math.min(tonumber(s.N) or 0, 8) do
		local x = type(s.Args) == "table" and (s.Args[i] or s.Args[tostring(i)])
		if type(x) == "table" and x.t == "v" and type(x.v) == "string" then want[AR.Key(x.v)] = true end
	end
	for key, ab in pairs(abs) do
		if type(ab) == "table" then
			for _, nm in ipairs({ key, rawget(ab, "Name"), rawget(ab, "DisplayName") }) do
				if type(nm) == "string" and want[AR.Key(nm)] then return ab, tostring(rawget(ab, "DisplayName") or nm) end
			end
		end
	end
	return nil
end
function SR.SendAct(s, e, h)
	local inst = game
	for part in string.gmatch(tostring(s.Remote or ""), "[^%.]+") do inst = inst and inst:FindFirstChild(part) end
	if not (inst and inst ~= game and (inst:IsA("RemoteEvent") or inst:IsA("RemoteFunction"))) then return false, "that call isn't in this game" end
	if not SR.ActOk(inst.Name) then return false, "that isn't a tower action" end
	local n, idx = math.clamp(tonumber(s.N) or 0, 0, 8), tonumber(s.Idx)
	local args = { n = n }
	for i = 1, n do
		if i == idx then
			args[i] = s.Model and e.M or h
		else
			local x = type(s.Args) == "table" and (s.Args[i] or s.Args[tostring(i)])
			if type(x) == "table" then args[i] = AR.Dec(x) end
		end
	end
	if not idx or args[idx] == nil then return false, "its tower can't be found" end
	local method = inst:IsA("RemoteFunction") and "InvokeServer" or "FireServer"
	pcall(SR.OnAct, inst, method, args, true)   -- the battle log keeps it (Wspr's own calls skip the hook)
	task.spawn(function()
		Perf.Sent()
		AR.MarkOwn(inst, args, "replay")
		local ok, err = pcall(inst[method], inst, table.unpack(args, 1, n))
		AR.Own = nil
		if not ok then Con.Log("WARN", "replay: " .. tostring(s.Label or inst.Name) .. ": " .. tostring(err)) end
	end)
	return true
end
function SR.DoAct(P, s, cur)
	if not Cfg.ReplayActs then return SR.SkipStep(P, "repeating abilities and tower options is off", true) end
	local e, h = SR.StepTower(P, s, cur)
	if not e then
		if h == "wait" then P.Why = "waiting for its tower to be put back" return 1 end
		P.Gone[s.Ref] = true
		return SR.SkipStep(P, "its tower (step " .. s.Ref .. ") is gone")
	end
	-- an ability on cooldown: wait for it (up to 20 seconds, then send it anyway)
	local ab, abName = SR.ActAbility(e, s)
	if ab and not AB.Ready(ab) and os.clock() - cur.Since < 20 then
		P.Why = "waiting for " .. tostring(abName) .. " to be ready"
		return 0.5
	end
	local ok, why = SR.SendAct(s, e, h)
	if not ok then return SR.SkipStep(P, why, true) end
	P.Why = tostring(e.Name) .. ": " .. tostring(s.Label or "tower action")
	return SR.NextStep(P)
end
-- "Place Farm", "Upgrade Farm (step 3) path 1", "Sell Farm (step 3)", "Vote to skip the wave", "Game speed: 1.5x"
function SR.Describe(rec, s)
	local function towerOf(ref) local p = rec.Steps[ref] return p and p.Tower or "?" end
	if s.K == "place" then return "Place " .. tostring(s.Tower) end
	if s.K == "upgrade" then return "Upgrade " .. towerOf(s.Ref) .. " (step " .. tostring(s.Ref) .. ")  path " .. tostring(s.Path) end
	if s.K == "sell" then return "Sell " .. towerOf(s.Ref) .. " (step " .. tostring(s.Ref) .. ")" end
	if s.K == "skip" then return "Vote to skip the wave" end
	if s.K == "act" then return towerOf(s.Ref) .. " (step " .. tostring(s.Ref) .. "): " .. tostring(s.Label or "tower action") end
	if s.K == "speed" then
		local args = { n = tonumber(s.N) or 0 }
		for i = 1, args.n do local e = type(s.Args) == "table" and (s.Args[i] or s.Args[tostring(i)]) if type(e) == "table" then args[i] = AR.Dec(e) end end
		return "Game speed: " .. SR.SpeedText(SR.SpeedValue(args, s.Remote)) .. ((type(s.Vote) == "table" or s.Remote == SR.SPEED_PARTY) and "  (and vote)" or "")
	end
	return tostring(s.K)
end

--// ----------------------------------------------------------
--// STRATEGY REPLAY
--// ----------------------------------------------------------
-- Plays a saved strategy back in the order it was recorded, one step at a time. A step waits for its wave (when
-- following the waves) and for the game's own checks (cash, tower limits, the spot), then is sent once and
-- checked: a placement counts once its tower shows up, an upgrade once the level changes, a sell once the tower
-- is gone. Each tower placed is tied to the step that placed it, so later steps find it by step, never by hash.
-- A step that can't be done is skipped after a while, along with the later steps for the same tower.
SR.Play = nil
function SR.Playing()
	local P = SR.Play
	return P ~= nil and (P.State == "running" or P.State == "paused")
end
-- the running replay's next place / upgrade is waiting for cash: the upgrade queue holds so it doesn't spend it
-- first (auto-replace still goes before both). Paused or stopped replays don't hold anything
function SR.WantsCash()
	local P = SR.Play
	return P ~= nil and P.State == "running" and P.CashAt ~= nil
end
function SR.MapDiffers(rec)
	local now = SR.MapName()
	return rec.Map ~= nil and rec.Map ~= "unknown map" and now ~= "unknown map" and not App.Maps.Same(rec.Map, now), now
end
function SR.Begin(rec)
	if SR.Playing() then return false, "a replay is already running" end
	if GD.On then pcall(GD.Stop) end   -- the replay does the steps itself
	if SR.Recording then return false, "stop recording first" end
	if type(rec) ~= "table" or type(rec.Steps) ~= "table" or #rec.Steps == 0 then return false, "this strategy has no steps" end
	if not (AR.Tpl or AR.DefaultTpl()) then return false, "Wspr doesn't know how to place towers here yet: place one tower by hand first" end
	SR.Play = {
		Rec = rec, I = 1, Map = {}, Bound = {}, Want = {}, Skipped = {}, Gone = {}, Later = {}, Done = 0, SkipCount = 0, Placed = 0,
		State = "running", Started = os.clock(), Why = "starting", LimitHit = {}, Missing = {},
	}
	SR.PlayRev = (SR.PlayRev or 0) + 1
	-- started partway (or after a restart): the towers you already have count as the first place steps of their kind
	if Cfg.ReplayCatchUp then
		local okC, n = pcall(SR.CatchUp, SR.Play)
		if okC and n > 0 then
			Con.Log("INFO", "replay: using " .. U.Plural(n, "tower") .. " you already have")
			App.Flash("Replay: using " .. U.Plural(n, "tower") .. " you already have. Steps they've done are passed.", T.Good)
		end
	end
	Con.Log("INFO", "replay: started " .. rec.Name .. " (" .. #rec.Steps .. " steps, " .. (Cfg.ReplayWaves and "following the waves" or "as fast as cash allows") .. ")")
	Con.Event("info", "Replaying " .. rec.Name)
	return true
end
-- pair the towers you have now with the strategy's place steps of the same kind: the first steps of that kind,
-- each with your nearest tower of it (not only one on the exact spot). Their upgrades already bought pass at once
function SR.CatchUp(P)
	local byType, n = {}, 0
	for _, e in ipairs(Reg.List) do
		if e.Mine and e.Hash ~= nil and e.Name and e.M and not AR.Gone[e.M] and not AR.Limbo[e.M] and not P.Bound[tostring(e.Hash)] then
			local k = AR.Key(e.Name)
			byType[k] = byType[k] or {}
			table.insert(byType[k], { E = e, P = D.Pivot(e.M) })
		end
	end
	for k, free in pairs(byType) do
		local open = {}
		for i, st in ipairs(P.Rec.Steps) do
			if #open >= #free then break end
			if st.K == "place" and AR.Key(st.Tower) == k then
				local raw = type(st.Pos) == "table" and AR.Dec(st.Pos)
				local pos = typeof(raw) == "CFrame" and raw.Position or raw
				if typeof(pos) == "Vector3" then table.insert(open, { I = i, S = st, Pos = pos, Raw = raw }) end
			end
		end
		local left = {}
		for i, x in ipairs(open) do left[i] = x end
		for _ = 1, #open do
			local bi, bj, bd = nil, nil, math.huge
			for i, x in pairs(left) do
				for j, f in pairs(free) do
					local d = f.P and AR.Flat(f.P, x.Pos) or 1e6
					if d < bd then bi, bj, bd = i, j, d end
				end
			end
			if not bi then break end
			local x, f = left[bi], free[bj]
			SR.Bind(P, x.I, f.E, x.Raw, x.S, false)
			left[bi], free[bj] = nil, nil
			n += 1
		end
	end
	return n
end
function SR.Pause()
	local P = SR.Play
	if P and P.State == "running" then P.State, P.Why = "paused", "paused" SR.PlayRev = (SR.PlayRev or 0) + 1 end
end
function SR.Resume()
	local P = SR.Play
	if P and P.State == "paused" then P.State, P.Why = "running", "resuming" SR.PlayRev = (SR.PlayRev or 0) + 1 end
end
function SR.Halt()
	local P = SR.Play
	if not SR.Playing() then return end
	P.State, P.Why = "stopped", "stopped at step " .. P.I .. " of " .. #P.Rec.Steps
	SR.PlayRev = (SR.PlayRev or 0) + 1
	Con.Log("INFO", "replay: " .. P.Why)
	Con.Event("info", "Stopped replaying " .. P.Rec.Name .. " at step " .. P.I .. " of " .. #P.Rec.Steps)
end
function SR.NextStep(P)
	P.Done += 1
	P.I += 1
	P.Cur = nil
	P.CashAt = nil
	SR.PlayRev = (SR.PlayRev or 0) + 1
	local gap = tonumber(Cfg.ReplayGap) or 0
	return gap > 0 and gap or 0.05
end
-- how long a step may keep failing before it's skipped (Replay settings; 0 = never)
function SR.GiveUp()
	local g = tonumber(Cfg.ReplayGiveUp) or 30
	return g > 0 and g or math.huge
end
function SR.InLoadout(name)
	if #AR.Loadout == 0 then return true end   -- not found yet: can't tell
	for _, n in ipairs(AR.Loadout) do if AR.Key(n) == AR.Key(name) then return true end end
	return false
end
-- quiet: the later steps of a tower that was skipped or is gone (one notice for the tower is enough)
function SR.SkipStep(P, why, quiet)
	local s = P.Rec.Steps[P.I]
	P.Skipped[P.I] = why
	P.SkipCount += 1
	local text = "skipped step " .. P.I .. " (" .. (s and SR.Describe(P.Rec, s) or "?") .. "): " .. why
	Con.Log("INFO", "replay: " .. text)
	if not quiet then
		Con.Event("warn", "Replay " .. text)
		App.Flash("Replay " .. text, T.Warn)
	end
	P.I += 1
	P.Cur = nil
	P.CashAt = nil
	SR.PlayRev = (SR.PlayRev or 0) + 1
	return 0.05
end
-- a tower of yours of this type standing on the spot that no step has claimed yet
function SR.FreeTowerAt(P, pos, name, radius)
	local best, bd
	for _, e in ipairs(Reg.List) do
		if e.Mine and e.Hash ~= nil and not P.Bound[tostring(e.Hash)] and not AR.Gone[e.M] and not AR.Limbo[e.M] then
			local p = D.Pivot(e.M)
			local d = p and AR.Flat(p, pos)
			if d and d < (radius or 1.5) and (AR.Key(e.Name) == AR.Key(name) or d < 1) and (not bd or d < bd) then best, bd = e, d end
		end
	end
	return best
end
-- tie a tower to the step that placed it. placed: Wspr placed it, so hand auto-replace the exact spot too
function SR.Bind(P, i, e, raw, s, placed)
	P.Map[i] = e.Hash
	P.Bound[tostring(e.Hash)] = i
	local lv = AR.ParseLevel(e.Level)
	local want = {}
	for p = 1, (lv and #lv or 2) do want[p] = 0 end
	P.Want[i] = want
	if placed then
		local k = AR.Known[e.M]
		if not k then
			k = { M = e.M }
			AR.Known[e.M] = k
		end
		k.PlaceName, k.Raw, k.PlacePos, k.Rot = s.Tower, raw, (typeof(raw) == "CFrame" and raw.Position or raw), s.Rot
	end
end
-- auto-replace put a tower back: it has a new hash but it's still the same step
function SR.OnRemap(old, new)
	local P = SR.Play
	if not P then return end
	local i = P.Bound[tostring(old)]
	if i then
		P.Bound[tostring(old)] = nil
		P.Bound[tostring(new)] = i
		P.Map[i] = new
	end
end
function SR.BeingReplaced(h)
	if AR.Placing and Hash.Same(AR.Placing.OldHash, h) then return true end
	for _, q in ipairs(AR.Queue) do if Hash.Same(q.OldHash, h) then return true end end
	return false
end
-- the step's tower, or nil + what to do: "wait" (auto-replace is putting it back) or "gone"
function SR.StepTower(P, s, cur)
	local h = P.Map[s.Ref]
	if h == nil then return nil, "gone" end
	local e = AR.FindByHash(h)
	if e then return e, h end
	if SR.BeingReplaced(h) then cur.Since = os.clock() return nil, "wait" end
	-- it may have just died: give auto-replace a moment to notice before writing it off
	if Cfg.AutoReplace and os.clock() - cur.Since < 15 then return nil, "wait" end
	return nil, "gone"
end
function SR.DoPlace(P, s, cur)
	local raw = AR.Dec(s.Pos)
	local pos = typeof(raw) == "CFrame" and raw.Position or raw
	if typeof(pos) ~= "Vector3" then return SR.SkipStep(P, "no spot was saved for it") end
	-- a tower you already had was given this step when the replay started: nothing to place
	if P.Map[P.I] ~= nil then
		if AR.FindByHash(P.Map[P.I]) or SR.BeingReplaced(P.Map[P.I]) then return SR.NextStep(P) end
		P.Bound[tostring(P.Map[P.I])], P.Map[P.I] = nil, nil   -- it's gone since: place it as recorded
	end
	-- already standing there (you placed it, it showed up late, or you restarted the replay): use it
	local have = SR.FreeTowerAt(P, pos, s.Tower)
	if have then
		SR.Bind(P, P.I, have, raw, s, cur.Sent)
		if cur.Sent then
			P.Placed += 1
			pcall(SR.OnPlaced, have, s.Tower, raw, s.Rot)
		end
		return SR.NextStep(P)
	end
	if Cfg.ReplaySkipMissing and not cur.Sent and not SR.InLoadout(s.Tower) then
		local k = AR.Key(s.Tower)
		local quiet = P.Missing[k]   -- one notice per tower is enough
		P.Missing[k] = true
		return SR.SkipStep(P, s.Tower .. " isn't in your loadout", quiet)
	end
	if cur.Hold and os.clock() < cur.Hold then P.Why = "placed, waiting for it to show up" return 0.5 end
	if cur.Sent and cur.Tries >= 3 then return SR.SkipStep(P, "the game took it but the tower never showed up") end
	local ok, why = AR.CanPlace(s.Tower)
	local lk = AR.Key(s.Tower)
	if not ok and why and string.find(why, "limit", 1, true) then
		-- the game's limit (your team already has the most of it, or the tower limit): skipped after a few
		-- seconds, with its upgrades. More of that kind are skipped at once while the limit holds
		cur.LimitAt = cur.LimitAt or os.clock()
		if P.LimitHit[lk] or os.clock() - cur.LimitAt >= 4 then
			local quiet = P.LimitHit[lk]
			P.LimitHit[lk] = true
			return SR.SkipStep(P, why, quiet)
		end
		P.Why = why .. " - skipping it in " .. math.ceil(4 - (os.clock() - cur.LimitAt)) .. "s"
		return 0.5
	end
	if ok then P.LimitHit[lk] = nil end
	if not ok then
		if string.find(why, "cash", 1, true) then
			cur.Since = os.clock()   -- waiting for cash never counts towards giving up
			P.CashAt = os.clock()    -- and the upgrade queue holds until it's placed
			P.Why = why
			return 0.5
		end
		if os.clock() - cur.Since > SR.GiveUp() then return SR.SkipStep(P, why) end
		P.Why = why
		return 1
	end
	local q = { Name = s.Tower, PlaceName = s.Tower, Raw = raw, Pos = pos, Rot = s.Rot, For = "replay" }
	if AR.SpotOk(q, AR.Spot(q)) == false then
		if os.clock() - cur.Since > SR.GiveUp() then return SR.SkipStep(P, "its spot stayed blocked") end
		P.Why = "spot taken - waiting for it to clear"
		return 1
	end
	cur.Tries += 1
	P.CashAt = nil
	P.Why = "placing " .. s.Tower
	local before = AR.Snapshot()
	local tpl = AR.Tpl or AR.DefaultTpl()
	local okP, res = AR.Place(q)
	if okP and tpl and tpl.Method == "FireServer" then res = true end   -- a RemoteEvent never answers
	local t0, placed = os.clock(), nil
	repeat
		task.wait(0.25)
		pcall(Reg.Fresh)
		placed = AR.NewNear(pos, before, 2.5, s.Tower) or SR.FreeTowerAt(P, pos, s.Tower, 1)
	until placed or not Live.Alive or os.clock() - t0 > ((okP and res) and 6 or 1.5)
	if placed then
		SR.Bind(P, P.I, placed, raw, s, true)
		P.Placed += 1
		pcall(SR.OnPlaced, placed, s.Tower, raw, s.Rot)
		return SR.NextStep(P)
	end
	if okP and res then
		-- the game said yes: give the tower time to show up before ever placing again (no doubles)
		cur.Sent, cur.Hold = true, os.clock() + 10
		P.Why = "placed, waiting for it to show up"
		return 0.5
	end
	cur.Refused += 1
	if cur.Refused >= 3 then return SR.SkipStep(P, okP and "the game refused it 3 times" or ("error: " .. tostring(res))) end
	P.Why = "the game refused it - trying again"
	return 2
end
function SR.DoUpgrade(P, s, cur)
	local e, h = SR.StepTower(P, s, cur)
	if not e then
		if h == "wait" then P.Why = "waiting for its tower to be put back" return 1 end
		P.Gone[s.Ref] = true
		return SR.SkipStep(P, "its tower (step " .. s.Ref .. ") is gone")
	end
	local lv = AR.ParseLevel(e.Level)
	if not lv then
		if os.clock() - cur.Since > 20 then return SR.SkipStep(P, "can't read its level") end
		P.Why = "can't read its level"
		return 1
	end
	local want = P.Want[s.Ref] or {}
	P.Want[s.Ref] = want
	local target = (want[s.Path] or 0) + 1
	-- it already has this level (you bought it, the upgrade queue did, or auto-replace re-upgraded it): done
	if (lv[s.Path] or 0) >= target then
		want[s.Path] = target
		return SR.NextStep(P)
	end
	local can, why = AR.UpCheck(e.Obj, e.Name, s.Path)
	if can == false then
		if string.find(string.lower(tostring(why)), "cash", 1, true) then P.CashAt = os.clock() end
		P.Why = why
		return 0.5
	end
	P.CashAt = nil
	P.Why = "upgrading " .. e.Name .. " path " .. s.Path
	local before = e.Level
	AR.Upgrade(h, s.Path, "replay")
	local t0 = os.clock()
	repeat
		task.wait(0.3)
		local okL, l = pcall(Hash.ObjLevel, e.Obj)
	until not Live.Alive or (okL and l ~= nil and l ~= before) or os.clock() - t0 > ((type(e.Obj) == "table" and okL) and 4 or 1.2)
	pcall(Reg.Rebuild)
	local after = AR.FindByHash(h)
	if after and after.Level ~= nil and after.Level ~= before then
		AR.NoteUpgrade(h, s.Path)
		pcall(SR.OnUpgrade, h, s.Path, 1)
		local lv2 = AR.ParseLevel(after.Level)
		if lv2 and (lv2[s.Path] or 0) >= target then
			want[s.Path] = target
			return SR.NextStep(P)
		end
		return 0.1
	end
	if can == true then
		cur.Refused += 1
		if cur.Refused >= 4 then return SR.SkipStep(P, "the game didn't take path " .. s.Path .. " (it may be maxed)") end
		P.Why = "the game didn't take it - trying again"
		return 2
	end
	cur.Misses += 1
	P.CashAt = os.clock()
	P.Why = "waiting for cash"
	return math.min(2 + cur.Misses, 8)
end
function SR.DoSell(P, s, cur)
	local e, h = SR.StepTower(P, s, cur)
	if not e then
		if h == "wait" then P.Why = "waiting for its tower to be put back" return 1 end
		return SR.NextStep(P)   -- already gone: nothing to sell
	end
	if cur.Tries >= 3 then return SR.SkipStep(P, "the game didn't sell it") end
	cur.Tries += 1
	P.Why = "selling " .. e.Name
	local okS, err = AR.Sell(h, "replay")
	if not okS then return SR.SkipStep(P, tostring(err)) end
	local t0 = os.clock()
	repeat
		task.wait(0.25)
		pcall(Reg.Fresh)
	until not AR.FindByHash(h) or not Live.Alive or os.clock() - t0 > 4
	if not AR.FindByHash(h) then
		pcall(SR.OnSell, h)
		P.Bound[tostring(h)] = nil
		P.Map[s.Ref] = nil
		return SR.NextStep(P)
	end
	P.Why = "the game didn't sell it yet - trying again"
	return 2
end
-- vote to skip this wave, unless auto skip does the voting or you / Wspr already voted
function SR.SendSkip(w)
	if not Cfg.ReplaySkips or Cfg.AutoSkip then return end
	if w and (VS.Done[w] or VS.YouVoted[w]) then return end
	VS.Send(w)
	if w then VS.Done[w] = true end
end
-- send a recorded game speed call again (only ever a game speed call, see SR.SpeedOk). true + the speed, or false + why
function SR.SendSpeed(s)
	if not Cfg.ReplaySpeed then return true, "off" end
	local args = { n = math.clamp(tonumber(s.N) or 0, 0, 8) }
	for i = 1, args.n do
		local e = type(s.Args) == "table" and (s.Args[i] or s.Args[tostring(i)])
		if type(e) == "table" then args[i] = AR.Dec(e) end
	end
	-- recorded in solo, played in a party (or the other way): use that mode's call for the same speed
	local path, switched = tostring(s.Remote or ""), false
	local speed = SR.BuiltinSpeed(path, args)
	if type(speed) == "number" then
		if SR.IsSolo() and path == SR.SPEED_PARTY then
			path, args, switched = SR.SPEED_SOLO, { n = 2, true, speed > 1 }, true
		elseif not SR.IsSolo() and path == SR.SPEED_SOLO then
			path, args, switched = SR.SPEED_PARTY, { n = 1, speed > 1 }, true
		end
	end
	local inst = game
	for part in string.gmatch(path, "[^%.]+") do inst = inst and inst:FindFirstChild(part) end
	if not (inst and inst ~= game and (inst:IsA("RemoteEvent") or inst:IsA("RemoteFunction"))) then return false, "the game speed call isn't in this game" end
	if not SR.SpeedOk(inst.Name, args, inst:GetFullName()) then return false, "that isn't a game speed call" end
	local method = inst:IsA("RemoteFunction") and "InvokeServer" or "FireServer"
	pcall(SR.OnRemoteCall, inst, method, args)   -- the battle log keeps it (Wspr's own calls skip the hook)
	-- then vote for it: the vote saved with the step, else the one you taught Wspr for this call
	local f = SR.SpeedFmt()
	local vote = (not switched and type(s.Vote) == "table" and s.Vote) or (f and f.Vote and path == f.Choice.Remote and f.Vote)
		or (path == SR.SPEED_PARTY and SR.SPEED_VOTE) or nil
	if vote then task.delay(math.clamp(tonumber(vote.Gap) or 1.5, 0.5, 5), function() if Live.Alive then pcall(SR.SendVote, vote) end end) end
	task.spawn(function()
		Perf.Sent()
		AR.MarkOwn(inst, args, "replay")
		local ok, err = pcall(inst[method], inst, table.unpack(args, 1, args.n))
		AR.Own = nil
		if not ok then Con.Log("WARN", "replay: game speed: " .. tostring(err)) end
	end)
	return true, SR.SpeedText(SR.SpeedValue(args, path)) .. (switched and (SR.IsSolo() and " (solo)" or " (party vote)") or "")
end
-- vote for a speed change (the call saved with it)
function SR.SendVote(v)
	local inst = game
	for part in string.gmatch(tostring(v.Remote or ""), "[^%.]+") do inst = inst and inst:FindFirstChild(part) end
	if not (inst and inst ~= game and (inst:IsA("RemoteEvent") or inst:IsA("RemoteFunction"))) then return false end
	local args = { n = math.clamp(tonumber(v.N) or 0, 0, 8) }
	for i = 1, args.n do
		local e = type(v.Args) == "table" and (v.Args[i] or v.Args[tostring(i)])
		if type(e) == "table" then args[i] = AR.Dec(e) end
	end
	if not SR.VoteOk(inst:GetFullName(), inst.Name, args) then return false end
	local method = inst:IsA("RemoteFunction") and "InvokeServer" or "FireServer"
	Perf.Sent()
	AR.MarkOwn(inst, args, "replay")
	local ok, err = pcall(inst[method], inst, table.unpack(args, 1, args.n))
	AR.Own = nil
	if not ok then Con.Log("WARN", "replay: speed vote: " .. tostring(err)) end
	return ok
end
-- a recorded skip vote: once the game's skip vote is open (when it shows one)
-- the moment a skip vote was recorded at, in this match: when that many seconds of its wave have passed.
-- nil: go when the vote opens (no timing saved, or the wave's start wasn't seen)
function SR.SkipDue(rec, s)
	local wt = SR.StepWT(rec, s)
	local w = tonumber((App.Data or {}).Wave)
	if not (wt and wt > 0 and SR.WaveSure and SR.WaveAt and w and w == s.Wave and w == SR.WaveNow) then return nil end
	return SR.WaveAt + wt
end
function SR.DoSkip(P, s, cur)
	local due = Cfg.ReplaySkipTiming and SR.SkipDue(P.Rec, s)
	if due and os.clock() < due then
		cur.Since = os.clock()
		P.Why = "skip vote in " .. math.ceil(due - os.clock()) .. "s (" .. SR.Clock(SR.StepWT(P.Rec, s)) .. " into the wave, like the recording)"
		return 0.25
	end
	local w = tonumber((App.Data or {}).Wave)
	if Cfg.ReplaySkips and not Cfg.AutoSkip and not (w and (VS.Done[w] or VS.YouVoted[w])) then
		local okP, prompts = pcall(VS.Prompts)
		if okP and #prompts > 0 and not VS.PromptUp(prompts) and os.clock() - cur.Since < 25 then
			P.Why = "waiting for the skip vote"
			return 0.5
		end
	end
	SR.SendSkip(w)
	return SR.NextStep(P)
end
function SR.DoSpeed(P, s)
	local ok, res = SR.SendSpeed(s)
	if not ok then return SR.SkipStep(P, res, true) end
	P.Why = "game speed " .. res
	return SR.NextStep(P)
end
-- not following the waves: skip votes and speed changes that weren't due yet wait here, so the steps after them
-- carry on. Each one goes once its wave comes (a skip vote only on its own wave: a passed one is dropped)
function SR.RunLater(P)
	if not P.Later or #P.Later == 0 then return end
	local w = tonumber((App.Data or {}).Wave)
	if not w then return end
	local keep = {}
	for _, idx in ipairs(P.Later) do
		local st = P.Rec.Steps[idx]
		local due = st and st.K == "skip" and Cfg.ReplaySkipTiming and SR.SkipDue(P.Rec, st)
		if due and os.clock() < due then
			table.insert(keep, idx)   -- its moment in the wave hasn't come yet
		elseif st and type(st.Wave) == "number" and w >= st.Wave then
			if st.K == "speed" then pcall(SR.SendSpeed, st) elseif w == st.Wave then pcall(SR.SendSkip, w) end
		elseif st then
			table.insert(keep, idx)
		end
	end
	P.Later = keep
end
-- one step. Returns how long to wait before the next one
function SR.PlayStep()
	local P = SR.Play
	if not P or P.State ~= "running" then return 0.5 end
	-- started in the voting room: the steps wait for the map (looked at until it's ready once, then never again).
	-- Ready: out of the room, and the map is known or a wave is counting. A map Wspr can't name doesn't hold it
	-- forever: after 3 minutes out of the room it goes anyway
	if not P.MapReady then
		local okU, up = pcall(App.MV.ScreenUp)
		if okU and up then
			P.OutAt = nil
			P.Why = "waiting for the map - still in the voting room"
			return 1
		end
		P.OutAt = P.OutAt or os.clock()
		local okM, mapName = pcall(SR.MapName)
		local known = (okM and mapName ~= "unknown map") or tonumber((App.Data or {}).Wave) ~= nil
		if not known and os.clock() - P.OutAt < 180 then
			P.Why = "waiting for the map to load"
			return 1
		end
		P.MapReady = true
		if P.Cur then P.Cur.Since = os.clock() end
	end
	pcall(SR.RunLater, P)
	local rec = P.Rec
	local s = rec.Steps[P.I]
	if not s and P.Later and #P.Later > 0 then
		local nxt = rec.Steps[P.Later[1]]
		P.Why = "every step done - a skip vote / speed change is waiting for wave " .. tostring(nxt and nxt.Wave or "?")
		return 0.5
	end
	if not s then
		P.State, P.Why = "done", "finished"
		SR.PlayRev = (SR.PlayRev or 0) + 1
		local text = "Finished replaying " .. rec.Name .. "  ·  " .. U.Plural(P.Done, "step") .. (P.SkipCount > 0 and (", " .. P.SkipCount .. " skipped") or "")
		Con.Log("INFO", "replay: " .. text)
		Con.Event("info", text)
		App.Flash(text, T.Good)
		return 0.5
	end
	local cur = P.Cur
	if not cur or cur.I ~= P.I then
		cur = { I = P.I, Since = os.clock(), Tries = 0, Refused = 0, Misses = 0 }
		P.Cur = cur
	end
	if s.K == "upgrade" or s.K == "sell" or s.K == "act" then
		if type(s.Ref) ~= "number" or P.Skipped[s.Ref] or P.Gone[s.Ref] then return SR.SkipStep(P, "its tower (step " .. tostring(s.Ref) .. ") isn't there", true) end
	end
	-- skip votes and game speed always wait for their own wave (even when not following the waves), and a skip
	-- vote whose wave has passed is dropped: voting now would skip a different wave
	if s.K == "skip" or s.K == "speed" then
		local w = tonumber((App.Data or {}).Wave)
		if type(s.Wave) == "number" and not s.Start and w then
			if w < s.Wave then
				if not Cfg.ReplayWaves then
					table.insert(P.Later, P.I)   -- not following the waves: it waits on the side, the next steps go on
					P.I += 1
					P.Cur = nil
					SR.PlayRev = (SR.PlayRev or 0) + 1
					return 0.05
				end
				cur.Since = os.clock()
				P.Why = "waiting for wave " .. s.Wave
				return 0.5
			end
			if s.K == "skip" and w > s.Wave then return SR.SkipStep(P, "its wave has passed", true) end
		end
		if s.K == "skip" then return SR.DoSkip(P, s, cur) end
		return SR.DoSpeed(P, s)
	end
	-- replacing dead towers comes first
	if AR.PlacingFirst() or AR.UpBusy() then P.Why = "waiting - auto-replace goes first" return 1 end
	-- following the waves: nothing before the wave it was done in. Towers you already had when the recording
	-- started were placed before that wave, so they go as soon as you can afford them
	if Cfg.ReplayWaves and not s.Start and type(s.Wave) == "number" then
		local w = tonumber((App.Data or {}).Wave)
		if w and w < s.Wave then
			cur.Since = os.clock()
			P.Why = "waiting for wave " .. s.Wave
			return 0.5
		end
	end
	if s.K == "place" then return SR.DoPlace(P, s, cur) end
	if s.K == "upgrade" then return SR.DoUpgrade(P, s, cur) end
	if s.K == "sell" then return SR.DoSell(P, s, cur) end
	if s.K == "act" then return SR.DoAct(P, s, cur) end
	return SR.SkipStep(P, "unknown step type " .. tostring(s.K), true)
end
-- AUTO-PLAY: the strategy you marked Auto starts by itself when a match starts (only on its own map, if set)
-- Play pressed in the lobby: that strategy, for the next match only (its mode was joined, its map is voted for).
-- Stale after 15 minutes, so a join that never happened doesn't play it some later day
function SR.OnceName()
	local o = Cfg.PlayOnce
	if type(o) ~= "table" or type(o.Name) ~= "string" then return nil end
	if os.time() - (tonumber(o.At) or 0) > 900 then return nil end
	return o.Name
end
-- the strategy this match is for: Play from the lobby first, else the first Auto one
function SR.FarmName()
	return SR.OnceName() or (Cfg.AutoPlay or nil)
end
-- THE FARM SET: Auto can be on several strategies, one per map. Cfg.AutoPlay is the first (its mode is the one
-- auto join joins), Cfg.AutoAlso the others. In the voting room Wspr votes for any of their maps on the boards
-- (fewer CHANGE MAPS), and the match plays the one for the map that loaded
function SR.AutoNames()
	local out = {}
	if type(Cfg.AutoPlay) == "string" then table.insert(out, Cfg.AutoPlay) end
	for _, n in ipairs(type(Cfg.AutoAlso) == "table" and Cfg.AutoAlso or {}) do
		if type(n) == "string" and not table.find(out, n) then table.insert(out, n) end
	end
	return out
end
function SR.IsAuto(name) return table.find(SR.AutoNames(), name) ~= nil end
function SR.ByName(name)
	SR.Load()
	for _, r in ipairs(SR.Saved) do if r.Name == name then return r end end
	return nil
end
-- Auto on / off for one strategy: on adds it at the end (the first stays first); off takes it out
function SR.SetAuto(name, on)
	local names = SR.AutoNames()
	local i = table.find(names, name)
	if on and not i then table.insert(names, name) elseif not on and i then table.remove(names, i) end
	Cfg.AutoPlay = names[1] or false
	Cfg.AutoAlso = { table.unpack(names, 2) }
	Store.Save()
end
-- the difficulty a strategy was played on ("Easy"), nil when it doesn't say
function SR.ModeOfRec(r)
	local m = (type(r.Join) == "string" and r.Join) or (type(r.Mode) == "string" and r.Mode ~= "" and r.Mode) or nil
	return m and AJ.ModeOf(m) or nil
end
function SR.KnowsMap(r) return type(r.Map) == "string" and r.Map ~= "" and r.Map ~= "unknown map" end
-- the strategies that fit this match: Play from the lobby is the only one; else the Auto ones played on the
-- difficulty auto join joined (one that doesn't say fits any; none fitting: all of them)
function SR.MatchRecs(once)
	once = once or SR.OnceName()
	local recs = {}
	for _, n in ipairs(once and { once } or SR.AutoNames()) do
		local r = SR.ByName(n)
		if r then table.insert(recs, r) end
	end
	if once or #recs < 2 then return recs end
	local joined = BL.JoinNow()
	local want = joined and AJ.ModeOf(joined) or nil
	if not want then return recs end
	local out = {}
	for _, r in ipairs(recs) do
		local m = SR.ModeOfRec(r)
		if not m or m == want then table.insert(out, r) end
	end
	return #out > 0 and out or recs
end
function SR.AutoPlayLoop()
	local t0 = os.clock()
	while Live.Alive and os.clock() - t0 < 60 do
		task.wait(2)
		if not SR.FarmName() or SR.Playing() or SR.Recording then return end
		if App.MV.Pending() or App.MV.ScreenUp() then t0 = os.clock() continue end   -- still in the voting room: wait for the map
		local now = SR.MapName()
		-- wait for the map to be known (up to 20s) so the map check means something
		if now ~= "unknown map" or os.clock() - t0 > 20 then
			local onceName = SR.OnceName()
			if onceName then Cfg.PlayOnce = false Store.Save() end   -- once: this match only
			local once = onceName ~= nil
			local recs = SR.MatchRecs(onceName)
			if #recs == 0 then Con.Log("WARN", "auto-play: no saved strategy is called " .. tostring(onceName or Cfg.AutoPlay)) return end
			-- the one for this map; on an unknown map the first; on another map none (unless the map check is off)
			local rec
			if now ~= "unknown map" then
				for _, r in ipairs(recs) do if SR.KnowsMap(r) and App.Maps.Same(r.Map, now) then rec = r break end end
				if not rec then for _, r in ipairs(recs) do if not SR.KnowsMap(r) then rec = r break end end end
			end
			if not rec and (now == "unknown map" or not Cfg.AutoPlayMap) then rec = recs[1] end
			if not rec then
				local maps = {}
				for _, r in ipairs(recs) do table.insert(maps, tostring(r.Map)) end
				Con.Event("info", (#recs == 1 and ("Auto-play: " .. recs[1].Name .. " is for " .. maps[1]) or ("Auto-play: no Auto strategy is for " .. now .. " (" .. table.concat(maps, ", ") .. ")"))
					.. ", this is " .. now .. " - not playing")
				if Cfg.FarmOn and not once then U.Safe("farm wrong map", App.FarmWrongMap, now) end
				return
			end
			local ok, why = SR.Begin(rec)
			if ok then
				App.Flash((once and "Play: replaying " or "Auto-play: replaying ") .. rec.Name, T.Good)
			else
				Con.Log("WARN", "auto-play: " .. tostring(why))
			end
			return
		end
	end
end
function SR.PlayLoop()
	while Live.Alive do
		local ok, wait = pcall(SR.PlayStep)
		if not ok then
			Con.Log("WARN", "replay: " .. tostring(wait))
			wait = 2
		end
		task.wait(type(wait) == "number" and wait or 0.5)
	end
end

--// ----------------------------------------------------------
--// SHARING STRATEGIES  (a code you copy, a friend pastes)
--// ----------------------------------------------------------
-- "WSPR1:" + base64 of a compact JSON copy of the strategy. Importing checks every step before anything is
-- saved: a code is someone else's text, so only the fields a strategy needs are kept, with sane values.
SR.CODE_PREFIX = "WSPR1:"
SR.B64CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
function SR.B64(s)
	local A, out = SR.B64CHARS, {}
	for i = 1, #s, 3 do
		local a, b, c = string.byte(s, i, i + 2)
		local n = a * 65536 + (b or 0) * 256 + (c or 0)
		local c1, c2, c3, c4 = n // 262144 % 64, n // 4096 % 64, n // 64 % 64, n % 64
		out[#out + 1] = string.sub(A, c1 + 1, c1 + 1) .. string.sub(A, c2 + 1, c2 + 1) .. (b and string.sub(A, c3 + 1, c3 + 1) or "=") .. (c and string.sub(A, c4 + 1, c4 + 1) or "=")
	end
	return table.concat(out)
end
function SR.UnB64(s)
	local map = {}
	for i = 1, 64 do map[string.sub(SR.B64CHARS, i, i)] = i - 1 end
	s = string.gsub(s, "[^%w%+/]", "")
	local out = {}
	for i = 1, #s, 4 do
		local n1, n2 = map[string.sub(s, i, i)], map[string.sub(s, i + 1, i + 1)]
		if not (n1 and n2) then return nil end
		local n3, n4 = map[string.sub(s, i + 2, i + 2)], map[string.sub(s, i + 3, i + 3)]
		local n = n1 * 262144 + n2 * 4096 + (n3 or 0) * 64 + (n4 or 0)
		out[#out + 1] = string.char(n // 65536 % 256)
		if n3 then out[#out + 1] = string.char(n // 256 % 256) end
		if n4 then out[#out + 1] = string.char(n % 256) end
	end
	return table.concat(out)
end
local function round(x, d) local m = 10 ^ d return math.floor(x * m + 0.5) / m end
function SR.Export(rec)
	local steps = {}
	for _, s in ipairs(rec.Steps) do
		local w = type(s.Wave) == "number" and s.Wave or -1
		if s.K == "place" then
			local p = s.Pos or {}
			local pos
			if p.t == "cf" and type(p.c) == "table" then
				pos = {}
				for i, v in ipairs(p.c) do pos[i] = round(v, 4) end
			else
				pos = { round(p.x or 0, 3), round(p.y or 0, 3), round(p.z or 0, 3) }
			end
			table.insert(steps, { "p", s.Tower, pos, type(s.Rot) == "number" and s.Rot or false, w, s.Start and 1 or 0 })
		elseif s.K == "upgrade" then
			table.insert(steps, { "u", s.Ref, s.Path, w, s.Start and 1 or 0 })
		elseif s.K == "sell" then
			table.insert(steps, { "s", s.Ref, w })
		elseif s.K == "skip" then
			local wt = SR.StepWT(rec, s)
			table.insert(steps, { "k", w, wt and (math.floor(wt * 10 + 0.5) / 10) or false })
		elseif s.K == "speed" then
			local args = {}
			for i = 1, tonumber(s.N) or 0 do args[i] = (type(s.Args) == "table" and (s.Args[i] or s.Args[tostring(i)])) or { t = "nil" } end
			local vote = false
			if type(s.Vote) == "table" then
				local va = {}
				for i = 1, tonumber(s.Vote.N) or 0 do va[i] = (type(s.Vote.Args) == "table" and (s.Vote.Args[i] or s.Vote.Args[tostring(i)])) or { t = "nil" } end
				vote = { s.Vote.Remote, s.Vote.Method, tonumber(s.Vote.N) or 0, va, tonumber(s.Vote.Gap) or 1.5 }
			end
			table.insert(steps, { "x", s.Remote, s.Method, tonumber(s.N) or 0, args, w, vote })
		elseif s.K == "act" then
			local args = {}
			for i = 1, tonumber(s.N) or 0 do args[i] = (type(s.Args) == "table" and (s.Args[i] or s.Args[tostring(i)])) or { t = "nil" } end
			table.insert(steps, { "a", s.Ref, s.Remote, s.Method, tonumber(s.N) or 0, args, tonumber(s.Idx) or 1, w, s.Model and 1 or 0, s.Label or "" })
		end
	end
	local data = { v = 1, n = rec.Name, m = rec.Map, o = rec.Mode, j = rec.Join, l = type(rec.Loadout) == "table" and rec.Loadout or nil, w = rec.Waves or 0, c = rec.Created or "", s = steps }
	return SR.CODE_PREFIX .. SR.B64(S.HttpService:JSONEncode(data))
end
-- a code -> a strategy ready to save, or nil + why
function SR.Decode(code)
	code = tostring(code or "")
	local at = string.find(code, SR.CODE_PREFIX, 1, true)
	if not at then return nil, "that isn't an Wspr strategy code (they start with " .. SR.CODE_PREFIX .. ")" end
	local raw = SR.UnB64(string.sub(code, at + #SR.CODE_PREFIX))
	if not raw then return nil, "the code is damaged (was all of it copied?)" end
	local ok, data = pcall(function() return S.HttpService:JSONDecode(raw) end)
	if not ok or type(data) ~= "table" then return nil, "the code is damaged (was all of it copied?)" end
	if data.v ~= 1 then return nil, "this code is from a newer Wspr - update Wspr first" end
	if type(data.s) ~= "table" or #data.s == 0 then return nil, "the code has no steps" end
	if #data.s > 5000 then return nil, "the code has too many steps" end
	local function num(v) return type(v) == "number" and v == v and math.abs(v) < 1e7 end
	local function text(v, max)
		if type(v) ~= "string" then return nil end
		v = string.gsub(v, "[%c]", "")
		return string.sub(v, 1, max)
	end
	local rec = { Version = 1, Steps = {}, Imported = true }
	rec.Name = text(data.n, 60) or "Imported strategy"
	if rec.Name == "" then rec.Name = "Imported strategy" end
	rec.Map = text(data.m, 60) or "unknown map"
	rec.Created = text(data.c, 20) or ""
	rec.Mode = text(data.o, 60)
	rec.Join = text(data.j, 60)
	if type(data.l) == "table" then
		rec.Loadout = {}
		for _, x in ipairs(data.l) do
			local t = text(x, 40)
			if t and t ~= "" and #rec.Loadout < 10 then table.insert(rec.Loadout, t) end
		end
	end
	for i, a in ipairs(data.s) do
		if type(a) ~= "table" then return nil, "step " .. i .. " is damaged" end
		local k = a[1]
		local wv = a[(k == "s" and 3) or (k == "p" and 5) or (k == "k" and 2) or (k == "x" and 6) or (k == "a" and 8) or 4]
		local wave = (num(wv) and wv >= 0) and wv or nil
		local s
		if k == "p" then
			local name, pos = text(a[2], 60), a[3]
			if not name or name == "" or type(pos) ~= "table" then return nil, "step " .. i .. " is damaged" end
			local enc
			if #pos == 3 and num(pos[1]) and num(pos[2]) and num(pos[3]) then
				enc = { t = "v3", x = pos[1], y = pos[2], z = pos[3] }
			elseif #pos == 12 then
				for j = 1, 12 do if not num(pos[j]) then return nil, "step " .. i .. " is damaged" end end
				enc = { t = "cf", c = { table.unpack(pos, 1, 12) } }
			else
				return nil, "step " .. i .. " is damaged"
			end
			s = { K = "place", Tower = name, Pos = enc, Rot = num(a[4]) and a[4] or nil, Start = a[6] == 1 or nil }
		elseif k == "u" or k == "s" then
			local ref = a[2]
			if not (num(ref) and ref % 1 == 0 and ref >= 1 and ref < i and rec.Steps[ref] and rec.Steps[ref].K == "place") then return nil, "step " .. i .. " points at a tower that isn't there" end
			if k == "u" then
				local path = a[3]
				if not (num(path) and path % 1 == 0 and path >= 1 and path <= 3) then return nil, "step " .. i .. " is damaged" end
				s = { K = "upgrade", Ref = ref, Path = path, Start = a[5] == 1 or nil }
			else
				s = { K = "sell", Ref = ref }
			end
		elseif k == "k" then
			s = { K = "skip", WT = (num(a[3]) and a[3] >= 0 and a[3] <= 3600) and a[3] or nil }
		elseif k == "a" then
			-- a tower action: plain values, spots, and "the tower" in one place; never a buying or chat call
			local ref, remote, method, n, args, idx = a[2], text(a[3], 200), a[4], a[5], a[6], a[7]
			if not (num(ref) and ref % 1 == 0 and ref >= 1 and ref < i and rec.Steps[ref] and rec.Steps[ref].K == "place") then return nil, "step " .. i .. " points at a tower that isn't there" end
			if not remote or (method ~= "FireServer" and method ~= "InvokeServer") or not (num(n) and n % 1 == 0 and n >= 1 and n <= 8)
				or type(args) ~= "table" or not (num(idx) and idx % 1 == 0 and idx >= 1 and idx <= n) then return nil, "step " .. i .. " is damaged" end
			if not SR.ActOk(string.match(remote, "([^%.]+)$") or remote) then return nil, "step " .. i .. " isn't a tower action" end
			local clean = {}
			for j = 1, n do
				local e = args[j]
				if type(e) ~= "table" then return nil, "step " .. i .. " is damaged" end
				if j == idx then
					if e.t ~= "tower" then return nil, "step " .. i .. " is damaged" end
					clean[j] = { t = "tower" }
				elseif e.t == "nil" then
					clean[j] = { t = "nil" }
				elseif e.t == "v" and ((type(e.v) == "number" and num(e.v)) or type(e.v) == "boolean" or (type(e.v) == "string" and #e.v <= 60)) then
					clean[j] = { t = "v", v = e.v }
				elseif e.t == "v3" and num(e.x) and num(e.y) and num(e.z) then
					clean[j] = { t = "v3", x = e.x, y = e.y, z = e.z }
				elseif e.t == "cf" and type(e.c) == "table" and #e.c == 12 then
					for q = 1, 12 do if not num(e.c[q]) then return nil, "step " .. i .. " is damaged" end end
					clean[j] = { t = "cf", c = { table.unpack(e.c, 1, 12) } }
				else
					return nil, "step " .. i .. " is damaged"
				end
			end
			s = { K = "act", Ref = ref, Remote = remote, Method = method, N = n, Args = clean, Idx = idx, Model = a[9] == 1 or nil, Label = text(a[10], 80) }
		elseif k == "x" then
			-- a game speed call: only plain values, and only a call that's clearly about the game speed
			-- a call: its remote, method and plain-value arguments, or nil
			local function call(remote, method, n, args)
				remote = text(remote, 200)
				if not remote or (method ~= "FireServer" and method ~= "InvokeServer") or not (num(n) and n % 1 == 0 and n >= 0 and n <= 8) or type(args) ~= "table" then return nil end
				local clean, raw = {}, { n = n }
				for j = 1, n do
					local e = args[j]
					if type(e) ~= "table" then return nil end
					if e.t == "nil" then
						clean[j] = { t = "nil" }
					elseif e.t == "v" and ((type(e.v) == "number" and num(e.v)) or type(e.v) == "boolean" or (type(e.v) == "string" and #e.v <= 60)) then
						clean[j] = { t = "v", v = e.v }
						raw[j] = e.v
					else
						return nil
					end
				end
				return remote, method, n, clean, raw
			end
			local remote, method, n, clean, raw = call(a[2], a[3], a[4], a[5])
			if not remote then return nil, "step " .. i .. " is damaged" end
			if not SR.SpeedOk(string.match(remote, "([^%.]+)$") or remote, raw, remote) then return nil, "step " .. i .. " isn't a game speed change" end
			s = { K = "speed", Remote = remote, Method = method, N = n, Args = clean }
			local v = a[7]
			if type(v) == "table" then
				local vr, vm, vn, vc, vraw = call(v[1], v[2], v[3], v[4])
				if not vr then return nil, "step " .. i .. " is damaged" end
				if not SR.VoteOk(vr, string.match(vr, "([^%.]+)$") or vr, vraw) then return nil, "step " .. i .. " has a vote that isn't a vote" end
				s.Vote = { Remote = vr, Method = vm, N = vn, Args = vc, Gap = (num(v[5]) and math.clamp(v[5], 0.5, 5)) or 1.5 }
			end
		else
			return nil, "step " .. i .. " is damaged"
		end
		s.Wave, s.I = wave, i
		rec.Steps[i] = s
	end
	local waves = 0
	for _, s in ipairs(rec.Steps) do if s.Wave and s.Wave > waves then waves = s.Wave end end
	rec.Waves = waves
	return rec
end
function SR.Import(code)
	local rec, why = SR.Decode(code)
	if not rec then return nil, why end
	SR.Load()
	-- the same strategy imported twice, or a name you already use: keep both, numbered
	local base, n, taken = rec.Name, 1, true
	while taken do
		taken = false
		for _, r in ipairs(SR.Saved) do if r.Name == rec.Name then taken = true break end end
		if taken then n += 1 rec.Name = base .. " (" .. n .. ")" end
	end
	table.insert(SR.Saved, 1, rec)
	SR.Write()
	Con.Event("info", "Imported strategy " .. rec.Name .. "  ·  " .. #rec.Steps .. " steps")
	return rec
end

--// ----------------------------------------------------------
--// BATTLE LOG  (every match, recorded by itself)
--// ----------------------------------------------------------
-- From the moment Wspr loads in a match: the map, the mode, the date, how long it ran, your loadout, the game
-- speed, every wave (with your cash and base health), every place / upgrade / sell (yours, the upgrade queue's and
-- a replay's), skip votes, and how it ended. The match being played is saved to Wspr_battle_now.json every few
-- seconds (a match usually ends with a teleport, with no warning); the next time Wspr loads, it's filed with the
-- others in Wspr_battles.json, which keeps the last few. Any battle can be saved as a strategy, then played back
-- or shared as a code like any other.
BL.File, BL.NowFile = "Wspr_battles.json", "Wspr_battle_now.json"
BL.R, BL.List, BL.Loaded = nil, {}, false
BL.MODE_KEYS = { gamemode = "mode", mode = "mode", modename = "mode", currentmode = "mode", difficulty = "diff", currentdifficulty = "diff", difficultyname = "diff" }
BL.WIN = { ["victory"] = true, ["you win"] = true, ["you won"] = true, ["mission complete"] = true, ["triumph"] = true, ["match complete"] = true, ["game complete"] = true, ["match won"] = true }
BL.LOSE = { ["defeat"] = true, ["game over"] = true, ["you lose"] = true, ["you lost"] = true, ["mission failed"] = true, ["match lost"] = true, ["base destroyed"] = true }
-- the mode / difficulty: what the game exposes, else what auto join joined a few minutes ago
function BL.ModeNow()
	local found = {}
	local function look(k, v)
		local kind = BL.MODE_KEYS[string.lower(tostring(k))]
		if kind and type(v) == "string" and v ~= "" and #v < 60 and not found[kind] then found[kind] = v end
	end
	for _, holder in ipairs({ workspace, S.ReplicatedStorage, workspace:FindFirstChild("Game") or false, S.ReplicatedStorage:FindFirstChild("GameState") or false }) do
		if holder then
			for k, v in pairs(holder:GetAttributes()) do look(k, v) end
			for _, c in ipairs(holder:GetChildren()) do if c:IsA("StringValue") then look(c.Name, c.Value) end end
		end
	end
	if found.mode and found.diff and found.mode ~= found.diff then return found.mode .. " · " .. found.diff end
	if found.mode or found.diff then return found.mode or found.diff end
	local j = Cfg.LastJoin
	if type(j) == "table" and type(j.Pick) == "string" and tonumber(j.At) and os.time() - j.At < 600 then return j.Pick end
	return nil
end
-- how this match was joined, when Wspr's auto join did it in the last 15 minutes: "Matchmaking · Easy",
-- "Party · Elite", "Survival · Easy" (Solo). Saved with strategies, so Auto in the lobby joins the same way
function BL.JoinNow()
	local j = Cfg.LastJoin
	if type(j) == "table" and type(j.Pick) == "string" and tonumber(j.At) and os.time() - j.At < 900 then return j.Pick end
	return nil
end
-- the game speed, when the game shows it as an attribute (otherwise it's known from your speed clicks)
function BL.SpeedNow()
	for _, holder in ipairs({ workspace, S.ReplicatedStorage, workspace:FindFirstChild("Game") or false }) do
		if holder then
			for k, v in pairs(holder:GetAttributes()) do
				local l = string.lower(k)
				if (string.find(l, "speed", 1, true) or string.find(l, "timescale", 1, true)) and (type(v) == "number" or type(v) == "boolean") then return v end
			end
		end
	end
	return nil
end
function BL.Secs() return BL.R and math.floor((os.clock() - BL.R.Rec.Started) * 10 + 0.5) / 10 or 0 end
function BL.OnSpeed(args, path)
	local R = BL.R
	if not R then return end
	local v = SR.SpeedValue(args, path)
	table.insert(R.Rec.SpeedLog, { V = v, T = BL.Secs(), W = (App.Data or {}).Wave })
	if v ~= nil then R.LastSpeed = v end
	R.Rev += 1
end
-- the game's victory / defeat screen
function BL.FindResult()
	local pg = LP:FindFirstChildOfClass("PlayerGui")
	if not pg then return nil end
	local res
	Tele.Walk(pg, function(o)
		if not res and (o:IsA("TextLabel") or o:IsA("TextButton")) and o.Text ~= "" and #o.Text < 40 then
			local t = string.lower(o.ContentText ~= "" and o.ContentText or o.Text)
			t = string.gsub(string.gsub(string.gsub(t, "[^%a ]", ""), "^%s+", ""), "%s+$", "")
			if (BL.WIN[t] or BL.LOSE[t]) and Tele.Visible(o) then res = BL.WIN[t] and "won" or "lost" end
		end
	end, 12)
	return res
end
function BL.Valid(b) return type(b) == "table" and type(b.Steps) == "table" and type(b.Id) == "string" end
function BL.Trim()
	local keep = math.clamp(tonumber(Cfg.BattleKeep) or 20, 1, 100)
	while #BL.List > keep do table.remove(BL.List) end
end
function BL.WriteList()
	if not Store.Can then return false end
	BL.Trim()
	local ok, err = pcall(function() writefile(BL.File, S.HttpService:JSONEncode({ Version = 1, Battles = BL.List })) end)
	if not ok then Con.Log("WARN", "couldn't save " .. BL.File .. ": " .. tostring(err)) end
	return ok
end
function BL.ClearNow()
	pcall(function()
		if isfile(BL.NowFile) then
			if typeof(delfile) == "function" then delfile(BL.NowFile) else writefile(BL.NowFile, "") end
		end
	end)
end
-- the saved battles, plus the one the last Wspr was recording when the match ended
function BL.Load()
	if BL.Loaded then return end
	BL.Loaded = true
	if not Store.Can then return end
	if isfile(BL.File) then
		local ok, data = pcall(function() return S.HttpService:JSONDecode(readfile(BL.File)) end)
		if ok and type(data) == "table" and type(data.Battles) == "table" then
			for _, b in ipairs(data.Battles) do if BL.Valid(b) then table.insert(BL.List, b) end end
		elseif not ok then
			Con.Log("WARN", "couldn't read " .. BL.File .. ": " .. tostring(data))
		end
	end
	local okN, b = pcall(function() return isfile(BL.NowFile) and S.HttpService:JSONDecode(readfile(BL.NowFile)) end)
	if okN and BL.Valid(b) and not (BL.R and BL.R.Rec.Id == b.Id) then
		local dup = false
		for _, x in ipairs(BL.List) do if x.Id == b.Id then dup = true end end
		if not dup and (#b.Steps > 0 or (type(b.WaveLog) == "table" and #b.WaveLog > 0)) then
			table.insert(BL.List, 1, b)
			BL.WriteList()
		end
	end
	if okN and b then BL.ClearNow() end
end
-- the battle being recorded, ready to save (a shallow copy without the clock it started at)
function BL.Snapshot()
	local snap = table.clone(BL.R.Rec)
	snap.Started = nil
	return snap
end
function BL.SaveNow()
	if not (BL.R and Store.Can) then return false end
	local ok, err = pcall(function() writefile(BL.NowFile, S.HttpService:JSONEncode(BL.Snapshot())) end)
	if not ok then Con.Log("WARN", "couldn't save " .. BL.NowFile .. ": " .. tostring(err)) end
	return ok
end
function BL.Begin()
	if BL.R or not Cfg.BattleLog or Live.Lobby then return end
	BL.Load()
	pcall(Reg.Rebuild)
	local rec = {
		Version = 1, Battle = true, Id = os.date("%Y%m%d%H%M%S") .. "-" .. tostring(math.random(1000, 9999)),
		Map = SR.MapName(), Mode = BL.ModeNow(), Join = BL.JoinNow(), Place = game.PlaceId, Started = os.clock(), Created = os.date("%Y-%m-%d %H:%M"),
		Steps = {}, WaveLog = {}, SpeedLog = {}, Loadout = table.clone(AR.Loadout), Players = #S.Players:GetPlayers(), Waves = 0, Duration = 0,
	}
	BL.R = SR.NewRecorder(rec)
	local have = SR.TakeStart(BL.R)
	Con.Log("INFO", "battle log: recording this match on " .. rec.Map .. (have > 0 and (" (" .. have .. " towers already placed)") or ""))
end
-- stop recording this match (the switch was turned off) and file it with the others
function BL.Finish()
	local R = BL.R
	if not R then return end
	local snap = BL.Snapshot()
	BL.R = nil
	BL.Load()
	if #snap.Steps > 0 or #snap.WaveLog > 0 then
		table.insert(BL.List, 1, snap)
		BL.WriteList()
	end
	BL.ClearNow()
end
-- twice a second from the main loop (does its work once a second)
function BL.Tick()
	local R = BL.R
	if not R then
		if Cfg.BattleLog and Live.Booted and not Live.Lobby then BL.Begin() end
		return
	end
	local now = os.clock()
	if now - (BL.TickAt or 0) < 1 then return end
	BL.TickAt = now
	local rec = R.Rec
	if rec.Map == "unknown map" then rec.Map = SR.MapName() end
	if not rec.Mode then rec.Mode = BL.ModeNow() end
	if not rec.Join then rec.Join = BL.JoinNow() end
	if #rec.Loadout == 0 and #AR.Loadout > 0 then rec.Loadout = table.clone(AR.Loadout) end
	local d = App.Data or {}
	local w, secs = tonumber(d.Wave), BL.Secs()
	if w and w ~= R.LastWave then
		R.LastWave = w
		table.insert(rec.WaveLog, { W = w, T = secs, Cash = AR.Cash(), Hp = d.Hp, Max = d.Max })
		if w > (rec.Waves or 0) then rec.Waves = w end
		R.Rev += 1
	end
	local sp = BL.SpeedNow()
	if sp ~= nil and sp ~= R.LastSpeed then
		R.LastSpeed = sp
		table.insert(rec.SpeedLog, { V = sp, T = secs, W = w })
		R.Rev += 1
	end
	rec.Duration, rec.Hp, rec.Max, rec.Cash = secs, d.Hp, d.Max, AR.Cash()
	if not rec.Result and w and now - (BL.ResultAt or 0) > 5 and not BL.Looking then
		BL.ResultAt, BL.Looking = now, true
		task.spawn(function()
			local ok, res = pcall(BL.FindResult)
			BL.Looking = false
			if ok and res and BL.R == R then
				rec.Result = res
				R.Rev += 1
				Con.Event("info", "Battle " .. res .. " at wave " .. tostring(rec.Waves))
				BL.SaveNow()
			end
		end)
	end
	-- save it every 10 seconds while something changed (the duration alone doesn't count)
	if R.Rev ~= R.SavedRev and now - (BL.SavedAt or 0) > 10 then
		R.SavedRev, BL.SavedAt = R.Rev, now
		BL.SaveNow()
	end
end
-- every battle: the one being recorded first, then the saved ones (newest first)
function BL.All()
	BL.Load()
	local out = {}
	if BL.R then table.insert(out, BL.R.Rec) end
	for _, b in ipairs(BL.List) do table.insert(out, b) end
	return out
end
function BL.Delete(b)
	local i = table.find(BL.List, b)
	if i then table.remove(BL.List, i) BL.WriteList() end
end
function BL.Title(b) return tostring(b.Map or "unknown map") .. (b.Mode and ("  ·  " .. b.Mode) or "") end
function BL.Clock(secs)
	secs = math.floor(tonumber(secs) or 0)
	if secs >= 3600 then return string.format("%d:%02d:%02d", secs // 3600, secs // 60 % 60, secs % 60) end
	return string.format("%d:%02d", secs // 60, secs % 60)
end
function BL.Counts(b)
	local c = { place = 0, upgrade = 0, sell = 0, skip = 0, speed = 0, act = 0 }
	for _, st in ipairs(b.Steps or {}) do if c[st.K] then c[st.K] += 1 end end
	return c
end
function BL.Summary(b)
	local c = BL.Counts(b)
	local parts = { tostring(b.Created or "?"), BL.Clock(b.Duration), "wave " .. tostring(b.Waves or "?") }
	if b.Result then table.insert(parts, b.Result) end
	table.insert(parts, string.format("%s, %s, %s", U.Plural(c.place, "tower"), U.Plural(c.upgrade, "upgrade"), U.Plural(c.sell, "sell")) .. (c.act > 0 and (", " .. U.Plural(c.act, "ability", "abilities")) or ""))
	local sp = type(b.SpeedLog) == "table" and b.SpeedLog[#b.SpeedLog]
	if sp then table.insert(parts, "speed " .. SR.SpeedText(sp.V)) end
	return table.concat(parts, "  ·  ")
end
-- a battle -> a saved strategy (every place, upgrade, sell, skip vote and speed change, in order)
function BL.ToStrategy(b)
	local steps = {}
	for i, st in ipairs(b.Steps or {}) do
		steps[i] = table.clone(st)
		if st.K == "skip" and steps[i].WT == nil then steps[i].WT = SR.StepWT(b, st) end
	end
	if #steps == 0 then return nil, "nothing was placed, upgraded or sold in this battle" end
	local waves = 0
	for _, st in ipairs(steps) do if type(st.Wave) == "number" and st.Wave > waves then waves = st.Wave end end
	local rec = { Version = 1, Map = b.Map, Mode = b.Mode, Join = b.Join, Place = b.Place, Created = b.Created, Steps = steps, Waves = waves, FromBattle = true,
		Loadout = type(b.Loadout) == "table" and table.clone(b.Loadout) or nil }
	rec.Name = SR.FreeName(BL.Title(b) .. "  ·  " .. tostring(b.Created or ""))
	table.insert(SR.Saved, 1, rec)
	SR.Write()
	Con.Event("info", "Saved a battle as the strategy " .. rec.Name)
	return rec
end
-- a code for a battle, the same kind as a strategy's
function BL.Export(b)
	local rec = table.clone(b)
	rec.Name = BL.Title(b) .. "  ·  " .. tostring(b.Created or "")
	return SR.Export(rec)
end

--// ----------------------------------------------------------
--// AUTO SKIP  (votes to skip waves for you)
--// ----------------------------------------------------------
-- Three ways: every wave, only the waves you list, or every wave except the ones you list. "The wave" is the wave
-- number on your screen when the skip vote comes up. When the game shows a skip button, Wspr votes the moment it
-- appears; with no button found it votes a few seconds into the wave, and twice more 10s apart in case the vote
-- wasn't open yet. The vote itself is learned from your own click on the game's skip button (kept in Wspr.json);
-- until then Wspr tries the game's remote with "skip" in its name.
VS.Votes, VS.Done, VS.YouVoted, VS.Why = 0, {}, {}, "off"
VS.MODES = { "all", "only", "except" }
-- "1-10, 15, 30+" -> { {1,10}, {15,15}, {30,inf} }, plus the bits that weren't understood
function VS.Parse(str)
	local ranges, bad = {}, {}
	local s = string.gsub(tostring(str or ""), "%s*%-%s*", "-")
	for tok in string.gmatch(s, "[^,;%s]+") do
		local a, b = string.match(tok, "^(%d+)%-(%d+)$")
		local one = string.match(tok, "^(%d+)$")
		local up = string.match(tok, "^(%d+)%+$")
		if a then
			a, b = tonumber(a), tonumber(b)
			if a > b then a, b = b, a end
			table.insert(ranges, { a, b })
		elseif one then
			table.insert(ranges, { tonumber(one), tonumber(one) })
		elseif up then
			table.insert(ranges, { tonumber(up), math.huge })
		else
			table.insert(bad, tok)
		end
	end
	table.sort(ranges, function(x, y) return x[1] < y[1] end)
	return ranges, bad
end
function VS.Text(ranges)
	local out = {}
	for _, r in ipairs(ranges) do
		if r[2] == math.huge then table.insert(out, r[1] .. "+")
		elseif r[1] == r[2] then table.insert(out, tostring(r[1]))
		else table.insert(out, r[1] .. "-" .. r[2]) end
	end
	return table.concat(out, ", ")
end
function VS.Listed(w)
	local ranges = VS.Parse(Cfg.SkipWaves)
	for _, r in ipairs(ranges) do if w >= r[1] and w <= r[2] then return true end end
	return false
end
-- should wave w be skipped?
function VS.Wants(w)
	local mode = Cfg.SkipMode
	if mode == "only" then return w ~= nil and VS.Listed(w) end
	if mode == "except" then return w ~= nil and not VS.Listed(w) end
	return true
end
-- the skip buttons / panels on your screen (anything named or labelled "skip" in the game's own GUI)
function VS.Prompts()
	local now = os.clock()
	if VS.PromptList and now - (VS.PromptAt or 0) < (#VS.PromptList > 0 and 15 or 5) then return VS.PromptList end
	VS.PromptAt = now
	local out = {}
	local pg = LP:FindFirstChildOfClass("PlayerGui")
	if pg then
		for _, d in ipairs(pg:GetDescendants()) do
			if d:IsA("GuiObject") then
				local hit = string.find(string.lower(d.Name), "skip", 1, true) ~= nil
				if not hit and (d:IsA("TextLabel") or d:IsA("TextButton")) then
					local ok, t = pcall(function() return d.Text end)
					hit = ok and type(t) == "string" and #t < 40 and string.find(string.lower(t), "skip", 1, true) ~= nil
				end
				if hit then table.insert(out, d) end
			end
		end
	end
	VS.PromptList = out
	return out
end
function VS.Shown(gui)
	if not gui.Parent then return false end
	local o = gui
	while o and not o:IsA("LayerCollector") do
		if o:IsA("GuiObject") and not o.Visible then return false end
		o = o.Parent
	end
	if not o or (o:IsA("ScreenGui") and not o.Enabled) then return false end
	return gui.AbsoluteSize.X > 0 and gui.AbsoluteSize.Y > 0
end
function VS.PromptUp(list)
	for _, g in ipairs(list) do if VS.Shown(g) then return true end end
	return false
end
-- the skip vote call: learned from your click, else a remote with "skip" in its name (no arguments)
function VS.Call()
	local t = VS.Tpl
	if t and t.Remote.Parent then return t, "learned from your click" end
	local fmt = Cfg.SkipFormat
	if type(fmt) == "table" and type(fmt.Remote) == "string" then
		local inst = game
		for part in string.gmatch(fmt.Remote, "[^%.]+") do inst = inst and inst:FindFirstChild(part) end
		if inst and (inst:IsA("RemoteFunction") or inst:IsA("RemoteEvent")) then
			local args = { n = tonumber(fmt.N) or 0 }
			for i = 1, args.n do
				local e = type(fmt.Args) == "table" and (fmt.Args[i] or fmt.Args[tostring(i)])
				if type(e) == "table" then args[i] = AR.Dec(e) end
			end
			VS.Tpl = { Remote = inst, Method = fmt.Method, Args = args }
			return VS.Tpl, "learned from your click"
		end
	end
	local now = os.clock()
	if not VS.GuessAt or now - VS.GuessAt > 30 or (VS.Guess and not VS.Guess.Remote.Parent) then
		VS.GuessAt, VS.Guess = now, nil
		local rem = S.ReplicatedStorage:FindFirstChild("Remotes")
		for _, d in ipairs((rem or S.ReplicatedStorage):GetDescendants()) do
			if (d:IsA("RemoteEvent") or d:IsA("RemoteFunction")) and string.find(string.lower(d.Name), "skip", 1, true) then
				VS.Guess = { Remote = d, Method = d:IsA("RemoteFunction") and "InvokeServer" or "FireServer", Args = { n = 0 } }
				break
			end
		end
	end
	if VS.Guess then return VS.Guess, "guessed: " .. VS.Guess.Remote.Name end
	return nil, "not found"
end
-- from the remote hook: you clicked the game's skip button. Learn the call, and don't vote again this wave
function VS.OnRemote(remote, method, args)
	local hit = string.find(string.lower(remote.Name), "skip", 1, true) ~= nil
	local n = args.n or #args
	if not hit then
		for i = 1, n do
			local v = args[i]
			if type(v) == "string" and string.find(string.lower(v), "skip", 1, true) then hit = true break end
		end
	end
	if not hit then return end
	local copy, enc, saveable = { n = n }, {}, true
	for i = 1, n do
		copy[i] = args[i]
		enc[i] = AR.Enc(args[i])
		if typeof(args[i]) == "Instance" then saveable = false end
	end
	local first = VS.Tpl == nil
	VS.Tpl = { Remote = remote, Method = method, Args = copy }
	local w = tonumber((App.Data or {}).Wave)
	if w then VS.YouVoted[w] = true end
	if first then Con.Log("INFO", "auto skip learned the skip vote from " .. remote.Name) end
	local sig = remote:GetFullName() .. "|" .. method .. "|" .. n
	if saveable and sig ~= VS.Sig then
		VS.Sig = sig
		Cfg.SkipFormat = { Remote = remote:GetFullName(), Method = method, N = n, Args = enc }
		Store.Save()
	end
end
function VS.Send(w)
	local t, from = VS.Call()
	if not t then
		VS.Why = "no skip vote found yet - press the game's skip button once"
		return false
	end
	local args = table.clone(t.Args)
	local fn = t.Method == "InvokeServer" and t.Remote.InvokeServer or t.Remote.FireServer
	VS.Votes += 1
	VS.Last = w
	pcall(SR.OnSkip, w)
	VS.Why = w and ("voted to skip wave " .. w) or "voted to skip"
	Con.Log("INFO", "auto skip: voted to skip wave " .. tostring(w) .. " (" .. from .. ")")
	task.spawn(function()
		Perf.Sent()
		AR.MarkOwn(t.Remote, args, "skip")
		local ok, err = pcall(fn, t.Remote, table.unpack(args, 1, args.n or 0))
		AR.Own = nil
		if not ok then Con.Log("WARN", "auto skip: " .. tostring(err)) end
	end)
	return true
end
-- called every tick (twice a second)
function VS.Step()
	if not Cfg.AutoSkip then VS.Why = "off" return end
	local w = tonumber((App.Data or {}).Wave)
	if w == nil and Cfg.SkipMode ~= "all" then VS.Why = "can't read the wave number" return end
	local now = os.clock()
	if w ~= VS.Wave then VS.Wave, VS.WaveAt, VS.Tries, VS.PromptWas = w, now, 0, false end
	if w and not VS.Wants(w) then VS.Why = "not skipping wave " .. w return end
	if (w and (VS.Done[w] or VS.YouVoted[w])) then VS.Why = "voted to skip wave " .. w return end
	local prompts = VS.Prompts()
	if #prompts > 0 then
		local up = VS.PromptUp(prompts)
		if up and not VS.PromptWas then
			if VS.Send(w) and w then VS.Done[w] = true end
		elseif not up then
			VS.Why = "waiting for the skip vote" .. (w and (" (wave " .. w .. ")") or "")
		end
		VS.PromptWas = up
		return
	end
	-- no skip button on screen to go by: a few seconds into the wave, then twice more
	if VS.Tries < 3 and now - VS.WaveAt >= 3 + VS.Tries * 10 then
		VS.Tries += 1
		VS.Send(w)
		if VS.Tries >= 3 and w then VS.Done[w] = true end
	elseif VS.Tries == 0 then
		VS.Why = "voting in a moment" .. (w and (" (wave " .. w .. ")") or "")
	end
end

--// ----------------------------------------------------------
--// AUTO JOIN  (lobby)
--// ----------------------------------------------------------
-- Wspr never clicks through the game's menus. You teach it once: pick what you're about to join, press Teach,
-- and do it by hand. While teaching, the remote hook sees every call the game sends.
--  * Play Solo (Survival · Easy): the one call that starts the match is kept, as before.
--  * Play Group (Matchmaking · Easy, Party · Easy): taught step by step - PLAY GROUP, the Matchmaking / Party tab,
--    Change mode, the mode, Start Game. Each step keeps the button you pressed and the calls the game sent for it.
--    Joining presses the same buttons (it finds the Party tab or the Elite row by their text, so one teach covers
--    the others) and only sends a step's calls itself when the press didn't make the game send them. A value the
--    game handed back earlier (a group id) is filled in fresh each time, and your own name / UserId are saved as
--    "you", so a taught join works for anyone.
-- What you taught can be copied as a code (WSPRJOIN1:...). Codes pasted into AJ.BUILTIN ship with Wspr, so
-- players don't have to teach anything.
AJ.DIFFS = { "Easy", "Intermediate", "Elite", "Expert" }
AJ.PRESETS = { "Survival · Easy", "Survival · Intermediate", "Survival · Elite", "Survival · Expert" }   -- Play Solo
AJ.WAYS = { "Matchmaking", "Party", "Solo" }
AJ.MODES = { "Easy", "Intermediate", "Elite", "Expert", "Tower Battles Part 2" }   -- Play Group -> Change mode
AJ.WAIT = { Matchmaking = 180, Party = 30, Solo = 30 }    -- seconds without a teleport before trying again
AJ.TEACH = { Matchmaking = 120, Party = 120, Solo = 60 }  -- seconds to do it by hand
AJ.Teaching, AJ.Why, AJ.Tries = nil, "off", 0
AJ.GOOD = { "play", "solo", "start", "queue", "match", "join", "teleport", "game", "mode", "lobby", "party", "elevator", "difficulty", "group", "create", "host", "ready", "begin" }
-- never part of a join, and never sent again: noise, and anything that spends, gives or invites
-- (a word ending in $ only matches that whole word: "log$" is Log or Logs, never Logic)
AJ.BAD = { "chat", "mouse", "camera", "input", "ping$", "analytic", "sound", "setting", "emote$", "animation", "replicat", "heartbeat", "log$",
	"purchase", "buy$", "shop", "gift", "trade", "redeem", "robux", "product", "gamepass", "invite", "kick", "report", "reward", "claim", "daily", "spin$", "crate" }
-- undoes a join: left out of a taught run
AJ.STOP = { "leave", "cancel", "quit", "exit", "decline", "close", "stop" }
AJ.PREFIX = "WSPRJOIN1:"
AJ.BUILTIN = {}   -- WSPRJOIN1 codes built into Wspr, so players can join without teaching
AJ.Built = {}

-- "Matchmaking · Easy" -> "Matchmaking"; anything else is Play Solo
function AJ.WayOf(label)
	label = tostring(label or "")
	for _, w in ipairs({ "Matchmaking", "Party" }) do
		local pre = w .. " · "
		if string.sub(label, 1, #pre) == pre then return w end
	end
	return "Solo"
end
-- "Matchmaking · Easy" -> "Easy", "Survival · Elite" -> "Elite"
function AJ.ModeOf(label)
	label = tostring(label or "")
	local way = AJ.WayOf(label)
	if way ~= "Solo" then return string.sub(label, #(way .. " · ") + 1) end
	local last = label
	for seg in string.gmatch(label, "[^·]+") do last = seg end
	return (string.gsub(last, "^%s*(.-)%s*$", "%1"))
end
function AJ.LabelFor(way, mode)
	mode = tostring(mode or "Easy")
	if way == "Solo" then return table.find(AJ.DIFFS, mode) and ("Survival · " .. mode) or mode end
	return way .. " · " .. mode
end
-- the rows the Auto join page lists for a way: the usual ones, then anything else taught (or built in) for it
function AJ.Labels(way)
	local out, seen = {}, {}
	if way == "Solo" then
		for _, l in ipairs(AJ.PRESETS) do table.insert(out, l) seen[l] = true end
	else
		for _, m in ipairs(AJ.MODES) do local l = way .. " · " .. m table.insert(out, l) seen[l] = true end
	end
	local extra = {}
	for l in pairs(AJ.Calls()) do if not seen[l] and AJ.WayOf(l) == way then table.insert(extra, l) end end
	table.sort(extra)
	for _, l in ipairs(extra) do table.insert(out, l) end
	return out
end

-- any value a remote call can carry, as JSON (tables nested up to 4 deep, instances by path). You (your player,
-- name and UserId) are saved as "you", and a value an earlier call handed back (refs) as "what call N returned".
function AJ.Enc(v, depth, refs)
	depth = depth or 0
	local t = typeof(v)
	if t == "Instance" and v == LP then return { t = "me" } end
	if t == "number" and v == LP.UserId and v >= 1000 then return { t = "myid" } end
	if t == "string" and v == LP.Name then return { t = "myname" } end
	if refs and (t == "string" or t == "number") and refs[v] then return refs[v] end
	if t == "table" then
		if depth >= 4 then return nil end
		local out = {}
		for k, x in pairs(v) do
			local ek, ex = AJ.Enc(k, depth + 1), AJ.Enc(x, depth + 1, refs)
			if not (ek and ex) then return nil end
			table.insert(out, { ek, ex })
		end
		return { t = "tbl", k = out }
	end
	if t == "Instance" then return { t = "inst", p = v:GetFullName() } end
	if t == "EnumItem" then return { t = "enum", e = tostring(v) } end
	return AR.Enc(v)
end
-- ctx: what each earlier call of this run returned (for refs)
function AJ.Dec(e, ctx)
	if type(e) ~= "table" then return nil end
	if e.t == "nil" then return nil end
	if e.t == "me" then return LP end
	if e.t == "myid" then return LP.UserId end
	if e.t == "myname" then return LP.Name end
	if e.t == "ref" then
		local r = ctx and ctx[tonumber(e.s) or 0]
		if e.k ~= nil then r = type(r) == "table" and r[AJ.Dec(e.k)] or nil end
		return r
	end
	if e.t == "tbl" then
		local out = {}
		for _, kv in ipairs(e.k or {}) do
			local k = AJ.Dec(kv[1], ctx)
			if k ~= nil then out[k] = AJ.Dec(kv[2], ctx) end
		end
		return out
	end
	if e.t == "inst" then
		local inst = game
		for part in string.gmatch(tostring(e.p), "[^%.]+") do inst = inst and inst:FindFirstChild(part) end
		return inst
	end
	if e.t == "enum" then
		local ok, v = pcall(function()
			local _, kind, item = string.match(e.e, "^(Enum)%.([%w_]+)%.([%w_]+)$")
			return Enum[kind][item]
		end)
		return ok and v or nil
	end
	return AR.Dec(e)
end
function AJ.EncArgs(args, refs)
	local enc = {}
	for i = 1, args.n or #args do
		local e = AJ.Enc(args[i], 0, refs)
		if e == nil and args[i] ~= nil then return nil end
		enc[i] = e or { t = "nil" }
	end
	return enc
end
function AJ.ArgsOf(s, ctx)
	local args = { n = tonumber(s.N) or 0 }
	for i = 1, args.n do
		local e = type(s.Args) == "table" and (s.Args[i] or s.Args[tostring(i)])
		args[i] = AJ.Dec(e, ctx)
	end
	return args
end

-- what you taught (Wspr.json)
function AJ.Mine() return type(Cfg.JoinCalls) == "table" and Cfg.JoinCalls or {} end
-- what Wspr knows: built in, then yours on top. One you worked out never hides one taught by hand.
function AJ.Calls()
	local out = {}
	for k, v in pairs(AJ.Built) do out[k] = v end
	for k, v in pairs(AJ.Mine()) do
		local b = out[k]
		if not (type(v) == "table" and v.From and b and not b.From) then out[k] = v end
	end
	return out
end
function AJ.FindRemote(path)
	local inst = game
	for part in string.gmatch(tostring(path), "[^%.]+") do inst = inst and inst:FindFirstChild(part) end
	if inst and (inst:IsA("RemoteFunction") or inst:IsA("RemoteEvent")) then return inst end
	return nil
end
-- a saved join, ready to send: a list of { Remote, Method, N, Args (saved), Gap }, or nil + why
function AJ.Get(label)
	local c = AJ.Calls()[label]
	if type(c) ~= "table" then return nil, "not taught yet" end
	if c.Guided then
		if type(c.Stages) ~= "table" or #c.Stages == 0 then return nil, "not taught yet" end
		return c.Stages, c
	end
	local list = type(c.Steps) == "table" and c.Steps or { c }
	if #list == 0 or type(list[1].Remote) ~= "string" then return nil, "not taught yet" end
	local steps = {}
	for i, s in ipairs(list) do
		local inst = AJ.FindRemote(s.Remote)
		if not inst then return nil, "the game's remote " .. tostring(s.Remote) .. " isn't there any more - teach it again" end
		steps[i] = { Remote = inst, Method = s.Method, N = s.N, Args = s.Args, Gap = tonumber(s.Gap) or 0 }
	end
	return steps, c
end

-- "Survival · Easy" -> { "survival", "easy" }
function AJ.Words(label)
	local out = {}
	for w in string.gmatch(string.lower(tostring(label or "")), "[%w]+") do if #w > 2 then table.insert(out, w) end end
	return out
end
-- the strings a call carries (inside tables too)
function AJ.Strings(v, out, depth)
	out, depth = out or {}, depth or 0
	if type(v) == "string" then table.insert(out, string.lower(v))
	elseif type(v) == "table" and depth < 4 then
		for k, x in pairs(v) do
			AJ.Strings(k, out, depth + 1)
			AJ.Strings(x, out, depth + 1)
		end
	end
	return out
end
-- "PlaySoloGame" -> { "play", "solo", "game" }, so "log" can't match "soLOGame"
function AJ.Tokens(name)
	name = string.gsub(tostring(name), "(%l)(%u)", "%1 %2")
	name = string.gsub(name, "(%u)(%u%l)", "%1 %2")
	local out = {}
	for t in string.gmatch(string.lower(name), "%a+") do table.insert(out, t) end
	return out
end
function AJ.HasWord(name, words)
	for _, t in ipairs(AJ.Tokens(name)) do
		for _, w in ipairs(words) do
			local whole = string.match(w, "^(.-)%$$")
			if whole then
				if t == whole or t == whole .. "s" then return true end
			elseif string.sub(t, 1, #w) == w then return true end
		end
	end
	return false
end
-- how much a call looks like "start this match"
function AJ.Score(call, label)
	if AJ.HasWord(call.Remote.Name, AJ.BAD) then return -100 end
	local name = string.lower(call.Remote.Name)
	local score = 0
	for _, w in ipairs(AJ.GOOD) do if string.find(name, w, 1, true) then score += 3 break end end
	local strs = AJ.Strings(call.Args)
	for _, w in ipairs(AJ.Words(label)) do
		for _, s in ipairs(strs) do
			if string.find(s, w, 1, true) then score += 10 break end
		end
	end
	return score
end
-- opts.Events: the mode is on the Events tab (one more step)
function AJ.Teach(label, opts)
	if not AR.Hooked() then return false, "teaching needs the remote hook, and this executor doesn't have one" end
	label = tostring(label or "")
	if label == "" then return false, "pick what you're about to join first" end
	-- a copy of what was there, so Cancel can put it back
	local snap = {}
	for k, v in pairs(AJ.Mine()) do snap[k] = v end
	local t = { Label = label, Way = AJ.WayOf(label), Started = os.clock(), Calls = {}, Best = nil, Snap = snap }
	if t.Way ~= "Solo" then
		t.Guided, t.Cur, t.Pre, t.LastAct, t.Stages = true, 1, {}, os.clock(), {}
		t.Events = opts and opts.Events and true or false
		for i, st in ipairs(AJ.StagesFor(t.Events)) do t.Stages[i] = { Key = st.Key, Calls = {} } end
	end
	AJ.Teaching = t
	G.WsprTeach = true
	Con.Log("INFO", "auto join: watching for " .. label)
	return true
end
function AJ.StopTeach()
	local t = AJ.Teaching
	AJ.Teaching = nil
	G.WsprTeach = nil
	return t
end
-- Cancel while teaching: nothing from this try is kept
function AJ.AbortTeach()
	local t = AJ.StopTeach()
	if t and t.Snap then
		Cfg.JoinCalls = next(t.Snap) and t.Snap or false
		Store.Save()
		AJ.Rev = (AJ.Rev or 0) + 1
	end
	return t
end
-- every remote call the game sends while teaching (from the hook; res is what an InvokeServer returned)
function AJ.OnCall(remote, method, args, res)
	local t = AJ.Teaching
	if not t or #t.Calls > 400 then return end
	local copy = { n = args.n or #args }
	for i = 1, copy.n do copy[i] = args[i] end
	local call = { Remote = remote, Method = method, Args = copy, T = os.clock() }
	if method == "InvokeServer" and type(res) == "table" then call.Res = res end
	call.Score = AJ.Score(call, t.Label)
	call.Stop = AJ.HasWord(remote.Name, AJ.STOP)
	table.insert(t.Calls, call)
	if t.Guided then
		-- a call belongs to the button pressed just before it
		if call.Score > -100 and not call.Stop then
			local k = math.min(t.Cur - 1, #t.Stages)
			table.insert(k >= 1 and t.Stages[k].Calls or t.Pre, call)
		end
		return
	end
	if t.Way == "Solo" then
		if call.Score >= 3 and (not t.Best or call.Score >= t.BestScore) then
			t.Best, t.BestScore = call, call.Score
			AJ.Learn(t.Label, call, call.Score)
		end
	elseif call.Score >= 3 and not call.Stop then
		AJ.SaveRun(t)   -- now: a party can teleport any moment
	end
end

-- swap one word in a string, matching its case ("Easy" -> "Elite", "easy" -> "elite", "EasyMode" -> "EliteMode").
-- exact: only when the whole string is that word.
function AJ.SwapStr(s, from, to, exact)
	local ls, lf = string.lower(s), string.lower(from)
	local function cased(seg)
		if seg == string.upper(seg) and seg ~= string.lower(seg) then return string.upper(to) end
		if seg == string.lower(seg) then return string.lower(to) end
		return to
	end
	if ls == lf then return cased(s), true end
	if exact then return s, false end
	local i, j = string.find(ls, lf, 1, true)
	if not i then return s, false end
	local before, after, first = string.sub(s, i - 1, i - 1), string.sub(s, j + 1, j + 1), string.sub(s, i, i)
	local okB = i == 1 or not string.match(before, "%a") or (string.match(first, "%u") ~= nil and string.match(before, "%l") ~= nil)
	local okA = j == #s or not string.match(after, "%a") or string.match(after, "%u") ~= nil
	if not (okB and okA) then return s, false end
	return string.sub(s, 1, i - 1) .. cased(string.sub(s, i, j)) .. string.sub(s, j + 1), true
end
-- swaps: { { from, to, exact }, ... } applied to every string inside v
function AJ.SwapDeep(v, swaps, depth)
	depth = depth or 0
	if type(v) == "string" then
		local any = false
		for _, sw in ipairs(swaps) do
			local nv, hit = AJ.SwapStr(v, sw[1], sw[2], sw[3])
			v = nv
			any = any or hit
		end
		return v, any
	end
	if type(v) == "table" and depth < 4 then
		local out, any = {}, false
		for k, x in pairs(v) do
			local nx, hit = AJ.SwapDeep(x, swaps, depth + 1)
			out[k] = nx
			any = any or hit
		end
		return out, any
	end
	return v, false
end
-- the old single-word swap (Play Solo): whole strings only
function AJ.Swap(v, from, to, depth)
	return AJ.SwapDeep(v, { { from, to, true } }, depth)
end

--// Play Solo: one call
function AJ.Save(label, remote, method, args, extra)
	local enc = AJ.EncArgs(args)
	if not enc then return false end
	local calls = AJ.Mine()
	local c = { Remote = remote:GetFullName(), Method = method, N = args.n or #args, Args = enc, At = os.date("%Y-%m-%d %H:%M") }
	for k, v in pairs(extra or {}) do c[k] = v end
	calls[label] = c
	Cfg.JoinCalls = calls
	return true
end
function AJ.Learn(label, call, score)
	if not AJ.Save(label, call.Remote, call.Method, call.Args, { Score = score }) then
		Con.Log("WARN", "auto join: couldn't save the call from " .. call.Remote.Name)
		return
	end
	-- the difficulty is in the call as text: work out the others from it (marked as worked out, not taught)
	local derived = 0
	for _, from in ipairs(AJ.DIFFS) do
		local strs = AJ.Strings(call.Args)
		if table.find(strs, string.lower(from)) then
			for _, to in ipairs(AJ.DIFFS) do
				if to ~= from then
					local newLabel = string.gsub(label, from, to)
					local existing, built = AJ.Mine()[newLabel], AJ.Built[newLabel]
					if newLabel ~= label and not (existing and not existing.From) and not (built and not built.From) then
						local args = { n = call.Args.n }
						for i = 1, call.Args.n do args[i] = (AJ.Swap(call.Args[i], from, to)) end
						if AJ.Save(newLabel, call.Remote, call.Method, args, { From = label }) then derived += 1 end
					end
				end
			end
			break
		end
	end
	Store.Save()
	pcall(Store.Flush)   -- now: the teleport may come any moment
	Con.Log("INFO", "auto join: learned " .. label .. " from " .. call.Remote.Name .. (derived > 0 and (" (+" .. derived .. " worked out)") or ""))
	Con.Event("info", "Auto join learned " .. label)
	AJ.Rev = (AJ.Rev or 0) + 1
end

--// Play Group: a run of calls
function AJ.Key(c)
	local ok, s = pcall(function() return S.HttpService:JSONEncode(AJ.EncArgs(c.Args) or {}) end)
	return c.Remote:GetFullName() .. "|" .. tostring(c.Method) .. "|" .. (ok and s or tostring(c.T))
end
-- the calls worth sending again, in order: no noise (bad names, remotes the game calls all the time), nothing
-- that undoes a join, no double presses. nil when nothing looked like starting a match.
function AJ.Build(t)
	local count = {}
	for _, c in ipairs(t.Calls) do count[c.Remote] = (count[c.Remote] or 0) + 1 end
	local steps, good, lastKey = {}, 0, nil
	for _, c in ipairs(t.Calls) do
		if c.Score > -100 and not c.Stop and count[c.Remote] <= 8 then
			local key = AJ.Key(c)
			if key ~= lastKey then
				table.insert(steps, c)
				lastKey = key
				if c.Score >= 3 then good += 1 end
			end
		end
	end
	if good == 0 then return nil end
	-- too long: drop the calls that look least like a join first
	while #steps > 12 do
		local drop = 1
		for i, c in ipairs(steps) do if c.Score < 3 then drop = i break end end
		table.remove(steps, drop)
	end
	return steps
end
-- an id the game handed back (long text, or a big number), not a mode name or a yes/no
function AJ.IdLike(v)
	if type(v) == "string" then
		if #v < 6 or #v > 200 then return false end
		local l = string.lower(v)
		for _, w in ipairs(AJ.MODES) do if l == string.lower(w) then return false end end
		for _, w in ipairs(AJ.WAYS) do if l == string.lower(w) then return false end end
		return true
	end
	return type(v) == "number" and v == v and math.abs(v) >= 1000 and math.abs(v) < 1e15
end
function AJ.RefsFrom(res, i, refs)
	local r = type(res) == "table" and res[1]
	if r == nil then return end
	if AJ.IdLike(r) then refs[r] = { t = "ref", s = i } return end
	if type(r) == "table" then
		local n = 0
		for k, x in pairs(r) do
			n += 1
			if n > 30 then break end
			if (type(k) == "string" or type(k) == "number") and AJ.IdLike(x) then refs[x] = { t = "ref", s = i, k = AJ.Enc(k) } end
		end
	end
end
function AJ.SaveSteps(label, steps, swaps, extra)
	local refs, out, prevT = {}, {}, nil
	for i, c in ipairs(steps) do
		local args = c.Args
		if swaps then
			local copy = { n = args.n }
			for k = 1, args.n do copy[k] = (AJ.SwapDeep(args[k], swaps)) end
			args = copy
		end
		local enc = AJ.EncArgs(args, refs)
		if not enc then return false end
		local gap = prevT and math.clamp(c.T - prevT, 0.3, 2) or 0
		prevT = c.T
		out[i] = { Remote = c.Remote:GetFullName(), Method = c.Method, N = args.n, Args = enc, Gap = math.floor(gap * 10 + 0.5) / 10 }
		if c.Res then AJ.RefsFrom(c.Res, i, refs) end
	end
	local mine = AJ.Mine()
	local e = { Steps = out, At = os.date("%Y-%m-%d %H:%M"), Way = AJ.WayOf(label) }
	for k, v in pairs(extra or {}) do e[k] = v end
	mine[label] = e
	Cfg.JoinCalls = mine
	return true
end
function AJ.Hits(steps, word, exact)
	for _, c in ipairs(steps) do
		for k = 1, c.Args.n do
			local _, hit = AJ.SwapDeep(c.Args[k], { { word, word, exact } })
			if hit then return true end
		end
	end
	return false
end
-- the mode (and Matchmaking / Party) is in the calls as text: work out the others from it
function AJ.DeriveSteps(label, steps)
	local way, mode = AJ.WayOf(label), AJ.ModeOf(label)
	local other = way == "Matchmaking" and "Party" or "Matchmaking"
	local modeHit = table.find(AJ.DIFFS, mode) ~= nil and AJ.Hits(steps, mode, false)
	local wayHit = AJ.Hits(steps, way, true)
	local mine, built, n = AJ.Mine(), AJ.Built, 0
	local function try(newLabel, swaps)
		if newLabel == label then return end
		local m, b = mine[newLabel], built[newLabel]
		if (m and not m.From) or (b and not b.From) then return end   -- taught by hand or built in: keep it
		if AJ.SaveSteps(newLabel, steps, swaps, { From = label }) then n += 1 end
	end
	if modeHit then
		for _, d in ipairs(AJ.DIFFS) do if d ~= mode then try(way .. " · " .. d, { { mode, d } }) end end
	end
	if wayHit then
		try(other .. " · " .. mode, { { way, other, true } })
		if modeHit then
			for _, d in ipairs(AJ.DIFFS) do if d ~= mode then try(other .. " · " .. d, { { way, other, true }, { mode, d } }) end end
		end
	end
	return n
end
function AJ.SaveRun(t, final)
	local steps = AJ.Build(t)
	if not steps then return false end
	if not AJ.SaveSteps(t.Label, steps, nil, nil) then
		Con.Log("WARN", "auto join: couldn't save what the game sent for " .. t.Label)
		return false
	end
	t.Derived = AJ.DeriveSteps(t.Label, steps)
	t.Saved, t.Steps = true, #steps
	Store.Save()
	pcall(Store.Flush)
	AJ.Rev = (AJ.Rev or 0) + 1
	if final then
		Con.Log("INFO", "auto join: learned " .. t.Label .. " (" .. #steps .. " calls" .. (t.Derived > 0 and (", +" .. t.Derived .. " worked out") or "") .. ")")
		Con.Event("info", "Auto join learned " .. t.Label)
	end
	return true
end
--// Play Group, step by step
AJ.STAGES = {
	{ Key = "open", Say = "press PLAY GROUP" },
	{ Key = "tab", Say = "pick the %s tab" },
	{ Key = "change", Say = "press Change mode" },
	{ Key = "mode", Say = "pick %s" },
	{ Key = "start", Say = "press Start Game" },
}
-- a mode from the Events tab (past event modes): one more step, after Change mode
AJ.EVENTS_STAGE = { Key = "events", Say = "pick the EVENTS tab" }
-- the steps for one teach
function AJ.StagesFor(events)
	local out = {}
	for _, st in ipairs(AJ.STAGES) do
		table.insert(out, st)
		if events and st.Key == "change" then table.insert(out, AJ.EVENTS_STAGE) end
	end
	return out
end
-- is this join one from the Events tab?
function AJ.IsEvent(label)
	local c = AJ.Calls()[label]
	if type(c) ~= "table" or type(c.Stages) ~= "table" then return false end
	for _, st in ipairs(c.Stages) do if type(st) == "table" and st.Key == "events" then return true end end
	return false
end
function AJ.StageSay(st, label)
	local spec
	for _, s in ipairs(AJ.STAGES) do if s.Key == st.Key then spec = s end end
	if st.Key == AJ.EVENTS_STAGE.Key then spec = AJ.EVENTS_STAGE end
	if not spec then return tostring(st.Key) end
	if st.Key == "tab" then return string.format(spec.Say, string.upper(AJ.WayOf(label))) end
	if st.Key == "mode" then return string.format(spec.Say, AJ.ModeOf(label)) end
	return spec.Say
end
function AJ.Short(text)
	text = tostring(text or "")
	local first = string.match(text, "^([^·]+)") or text
	first = string.gsub(first, "^%s*(.-)%s*$", "%1")
	if #first > 24 then first = string.sub(first, 1, 22) .. ".." end
	return first ~= "" and first or "a button"
end
-- the text on a button and inside it: "Easy · Map Voting"
function AJ.TextOf(b)
	local out = {}
	local function add(v)
		local s = string.gsub(tostring(v or ""), "<[^>]+>", "")
		s = string.gsub(s, "^%s*(.-)%s*$", "%1")
		if s ~= "" and #out < 6 and not table.find(out, s) then table.insert(out, s) end
	end
	if b:IsA("TextButton") or b:IsA("TextLabel") then add(b.Text) end
	for _, d in ipairs(b:GetDescendants()) do
		if #out >= 6 then break end
		if d:IsA("TextLabel") or d:IsA("TextButton") then add(d.Text) end
	end
	return table.concat(out, " · ")
end
-- 2: one piece of the text is the word ("PARTY", "Elite · Map Voting"), 1: the word is in it, 0: no
function AJ.TextScore(text, want)
	want = string.lower(tostring(want or ""))
	if want == "" then return 0 end
	for seg in string.gmatch(tostring(text), "[^·]+") do
		if string.lower((string.gsub(seg, "^%s*(.-)%s*$", "%1"))) == want then return 2 end
	end
	local _, hit = AJ.SwapStr(tostring(text), want, want, false)
	return hit and 1 or 0
end
-- where a button is, from PlayerGui down, and what it says
function AJ.ButtonId(b)
	local pg = LP:FindFirstChildOfClass("PlayerGui")
	local names, cur = {}, b
	while cur and cur ~= pg and cur ~= game do
		table.insert(names, 1, cur.Name)
		cur = cur.Parent
	end
	if not pg or cur ~= pg then return nil end
	return { Path = names, Text = AJ.TextOf(b) }
end
-- the game's button under the mouse (never Wspr's own window: that's not in PlayerGui)
function AJ.ButtonAt(pos)
	local pg = LP:FindFirstChildOfClass("PlayerGui")
	if not pg then return nil end
	local ok, list = pcall(function() return pg:GetGuiObjectsAtPosition(pos.X, pos.Y) end)
	if not ok or type(list) ~= "table" then return nil end
	for _, o in ipairs(list) do
		local cur = o
		while cur and cur ~= pg do
			if cur:IsA("GuiButton") then return cur end
			cur = cur.Parent
		end
	end
	return nil
end
-- find a taught button again. want: the text it must have (the tab or mode being joined) - then it may be a
-- different button next to the taught one (the Party tab beside Matchmaking, the Elite row below Easy).
function AJ.FindButton(id, want)
	local pg = LP:FindFirstChildOfClass("PlayerGui")
	if not (pg and type(id) == "table" and type(id.Path) == "table" and #id.Path > 0) then return nil end
	local names = id.Path
	local level = { pg }
	for i = 1, #names - 1 do
		local nxt = {}
		for _, inst in ipairs(level) do
			for _, c in ipairs(inst:GetChildren()) do if c.Name == names[i] then table.insert(nxt, c) end end
		end
		level = nxt
		if #level == 0 then break end
	end
	local same = {}
	for _, parent in ipairs(level) do
		for _, c in ipairs(parent:GetChildren()) do
			if c.Name == names[#names] and c:IsA("GuiButton") then table.insert(same, c) end
		end
	end
	local function best(list)
		local top, topScore = nil, 0
		for _, b in ipairs(list) do
			local sc = AJ.TextScore(AJ.TextOf(b), want)
			if sc > topScore then top, topScore = b, sc end
			if sc == 2 then break end
		end
		return top
	end
	if want then
		local b = best(same)
		if b then return b end
		for _, parent in ipairs(level) do
			for _, root in ipairs({ parent, parent.Parent }) do
				if root and root ~= pg.Parent and root ~= game then
					local list = {}
					for _, d in ipairs(root:GetDescendants()) do if d:IsA("GuiButton") then table.insert(list, d) end end
					b = best(list)
					if b then return b end
				end
			end
		end
		return nil   -- never guess: the wrong tab or mode is worse than none
	end
	if #same == 1 then return same[1] end
	for _, b in ipairs(same) do if AJ.TextOf(b) == id.Text then return b end end
	if same[1] then return same[1] end
	-- the menu was rebuilt under other names: the same text anywhere
	if type(id.Text) == "string" and id.Text ~= "" then
		local n = 0
		for _, d in ipairs(pg:GetDescendants()) do
			n += 1
			if n > 20000 then break end
			if d:IsA("GuiButton") and AJ.TextOf(d) == id.Text then return d end
		end
	end
	return nil
end
-- press a game button: its own click handlers, or a real click where it is on screen
function AJ.Press(b)
	local fired = 0
	local function fire(sig)
		local ok, conns = pcall(getconnections, b[sig])
		if not ok or type(conns) ~= "table" then return end
		for _, c in ipairs(conns) do
			local okF = pcall(function()
				if type(c.Fire) == "function" then c:Fire()
				elseif type(c.Function) == "function" then task.spawn(c.Function) end
			end)
			if okF then fired += 1 end
		end
	end
	if typeof(getconnections) == "function" then
		fire("Activated")
		fire("MouseButton1Click")
		if fired == 0 then fire("MouseButton1Down") fire("MouseButton1Up") end
	end
	if fired == 0 and typeof(firesignal) == "function" then
		if pcall(firesignal, b.MouseButton1Click) then fired += 1 end
		pcall(firesignal, b.Activated)
	end
	if fired == 0 then
		local ok = pcall(function()
			local vim = game:GetService("VirtualInputManager")
			local p, sz = b.AbsolutePosition, b.AbsoluteSize
			local inset = S.GuiService:GetGuiInset()
			local x, y = p.X + sz.X / 2, p.Y + sz.Y / 2 + inset.Y
			vim:SendMouseButtonEvent(x, y, 0, true, game, 1)
			task.wait(0.05)
			vim:SendMouseButtonEvent(x, y, 0, false, game, 1)
		end)
		if ok then fired += 1 end
	end
	if fired > 0 then Perf.Sent() end
	return fired > 0
end
-- a click while teaching (from UserInputService)
function AJ.OnClick(pos)
	local t = AJ.Teaching
	if not (t and t.Guided) then return end
	if App.OverWspr and App.OverWspr(pos) then return end
	local b = AJ.ButtonAt(pos)
	if b then AJ.TeachClick(b) end
end
function AJ.TeachClick(b)
	local t = AJ.Teaching
	if not (t and t.Guided) or t.Cur > #t.Stages then return false end
	local now = os.clock()
	if t.LastBtn == b and now - (t.LastClick or 0) < 0.5 then return false end   -- a double click
	local id = AJ.ButtonId(b)
	if not id then return false end
	t.LastBtn, t.LastClick, t.LastAct = b, now, now
	-- a button that acts on mouse down sends its call a moment before Wspr sees the click: it's this step's
	local from = t.Cur > 1 and t.Stages[t.Cur - 1].Calls or t.Pre
	local st = t.Stages[t.Cur]
	for i = #from, 1, -1 do
		if from[i].T >= now - 0.15 then table.insert(st.Calls, 1, table.remove(from, i)) end
	end
	st.Button, st.Done = id, true
	Con.Log("INFO", "auto join: step " .. t.Cur .. " is " .. AJ.Short(id.Text) .. " (" .. table.concat(id.Path, ".") .. ")")
	t.Cur += 1
	if t.Cur > #t.Stages then t.FinishAt = now + 1.5 end   -- Start Game's call comes right after the press
	AJ.SaveGuided(t)   -- now: a party can teleport any moment
	AJ.Rev = (AJ.Rev or 0) + 1
	return true
end
function AJ.SkipStage()
	local t = AJ.Teaching
	if not (t and t.Guided) or t.Cur > #t.Stages then return false end
	t.Stages[t.Cur].Done, t.Stages[t.Cur].Skipped = true, true
	t.Cur += 1
	t.LastAct = os.clock()
	if t.Cur > #t.Stages then t.FinishAt = os.clock() + 1.5 end
	AJ.Rev = (AJ.Rev or 0) + 1
	return true
end
-- a step's calls without noise (remotes the game calls all the time) or double presses
function AJ.CleanCalls(t, list)
	local count = {}
	for _, c in ipairs(t.Calls) do count[c.Remote] = (count[c.Remote] or 0) + 1 end
	local out, lastKey = {}, nil
	for _, c in ipairs(list) do
		if count[c.Remote] <= 8 then
			local key = AJ.Key(c)
			if key ~= lastKey then table.insert(out, c) lastKey = key end
		end
	end
	return out
end
function AJ.SaveGuidedEntry(label, stages, swaps, extra)
	local refs, gi, out, prevT = {}, 0, {}, nil
	for i, st in ipairs(stages) do
		local calls = {}
		for _, c in ipairs(st.Calls) do
			gi += 1
			local args = c.Args
			if swaps then
				local copy = { n = args.n }
				for k = 1, args.n do copy[k] = (AJ.SwapDeep(args[k], swaps)) end
				args = copy
			end
			local enc = AJ.EncArgs(args, refs)
			if not enc then return false end
			local gap = prevT and math.clamp(c.T - prevT, 0.3, 2) or 0
			prevT = c.T
			table.insert(calls, { Remote = c.Remote:GetFullName(), Method = c.Method, N = args.n, Args = enc, Gap = math.floor(gap * 10 + 0.5) / 10 })
			if c.Res then AJ.RefsFrom(c.Res, gi, refs) end
		end
		out[i] = { Key = st.Key, Button = st.Button, Calls = calls, Skipped = st.Skipped or nil }
	end
	local mine = AJ.Mine()
	local e = { Guided = true, Stages = out, At = os.date("%Y-%m-%d %H:%M"), Way = AJ.WayOf(label) }
	for k, v in pairs(extra or {}) do e[k] = v end
	mine[label] = e
	Cfg.JoinCalls = mine
	return true
end
-- the other modes and the other tab, from one teach. The buttons are found by their text when joining; the calls
-- are swapped when they name the mode / tab. When no call names it, a derived join presses buttons only (sending
-- the taught calls would pick the taught mode).
function AJ.DeriveGuided(label, stages)
	local flat = {}
	for _, st in ipairs(stages) do for _, c in ipairs(st.Calls) do table.insert(flat, c) end end
	local way, mode = AJ.WayOf(label), AJ.ModeOf(label)
	local other = way == "Matchmaking" and "Party" or "Matchmaking"
	local modeHit = AJ.Hits(flat, mode, table.find(AJ.DIFFS, mode) == nil)
	local wayHit = AJ.Hits(flat, way, true)
	local mine, built, n = AJ.Mine(), AJ.Built, 0
	local function try(newWay, newMode)
		local newLabel = newWay .. " · " .. newMode
		if newLabel == label then return end
		local m, b = mine[newLabel], built[newLabel]
		if (m and not m.From) or (b and not b.From) then return end   -- taught by hand or built in: keep it
		local swaps, sure = {}, true
		if newWay ~= way then
			if wayHit then table.insert(swaps, { way, newWay, true }) else sure = false end
		end
		if newMode ~= mode then
			if modeHit and table.find(AJ.DIFFS, mode) and table.find(AJ.DIFFS, newMode) then table.insert(swaps, { mode, newMode }) else sure = false end
		end
		local extra = { From = label }
		if not sure then extra.ButtonsOnly = true end
		if AJ.SaveGuidedEntry(newLabel, stages, #swaps > 0 and swaps or nil, extra) then n += 1 end
	end
	local events = false
	for _, st in ipairs(stages) do if st.Key == "events" then events = true end end
	if events then
		try(other, mode)
		return n
	end
	for _, w in ipairs({ way, other }) do
		for _, m in ipairs(AJ.MODES) do try(w, m) end
		if not table.find(AJ.MODES, mode) then try(w, mode) end
	end
	return n
end
function AJ.SaveGuided(t, final)
	local stages, any = {}, false
	for i, st in ipairs(t.Stages) do
		stages[i] = { Key = st.Key, Button = st.Button, Calls = AJ.CleanCalls(t, st.Calls), Skipped = st.Skipped }
		if st.Button or #stages[i].Calls > 0 then any = true end
	end
	if not any then return false end
	if not AJ.SaveGuidedEntry(t.Label, stages, nil, nil) then
		Con.Log("WARN", "auto join: couldn't save " .. t.Label)
		return false
	end
	if final then t.Derived = AJ.DeriveGuided(t.Label, stages) end
	t.Saved = true
	Store.Save()
	pcall(Store.Flush)
	AJ.Rev = (AJ.Rev or 0) + 1
	if final then
		Con.Log("INFO", "auto join: learned " .. t.Label .. " step by step" .. ((t.Derived or 0) > 0 and (" (+" .. t.Derived .. " worked out)") or ""))
		Con.Event("info", "Auto join learned " .. t.Label)
	end
	return true
end
-- joining: press each taught button; if a step's calls don't follow, send them
function AJ.RunGuided(entry, label, run)
	local way, mode = AJ.WayOf(label), AJ.ModeOf(label)
	local ctx, gi = {}, 0
	AJ.Seen = {}
	G.WsprJoinWatch = true
	for si, st in ipairs(entry.Stages) do
		if AJ.Run ~= run or not Live.Alive then break end
		AJ.Doing = "step " .. si .. " of " .. #entry.Stages .. ": " .. AJ.StageSay(st, label)
		local calls = {}
		for _, s in ipairs(type(st.Calls) == "table" and st.Calls or {}) do
			gi += 1
			table.insert(calls, { I = gi, S = s, Remote = AJ.FindRemote(s.Remote) })
		end
		local want = (st.Key == "tab" and way) or (st.Key == "mode" and mode) or nil
		local done = false
		if type(st.Button) == "table" then
			local btn = AJ.FindButton(st.Button, want)
			if not btn then
				Con.Log("WARN", "auto join: couldn't find the button to " .. AJ.StageSay(st, label))
			else
				if App.PressMark then pcall(App.PressMark, btn) end
				local t0 = os.clock()
				if AJ.Press(btn) then
					if #calls > 0 then
						local deadline = t0 + 2
						repeat task.wait(0.1) until AJ.SawAny(calls, t0, ctx) or os.clock() > deadline
						done = AJ.SawAny(calls, t0, ctx)
						if not done then Con.Log("INFO", "auto join: pressing " .. AJ.Short(st.Button.Text) .. " didn't send anything - sending it myself") end
					else
						task.wait(0.8)   -- a menu opening
						done = true
					end
				end
			end
		end
		if not done and #calls > 0 and not entry.ButtonsOnly then
			for k, c in ipairs(calls) do
				if k > 1 then task.wait(math.max(0.3, tonumber(c.S.Gap) or 0.3)) end
				if AJ.Run ~= run or not Live.Alive then break end
				if c.Remote then
					local args = AJ.ArgsOf(c.S, ctx)
					local fn = c.S.Method == "InvokeServer" and c.Remote.InvokeServer or c.Remote.FireServer
					Perf.Sent()
					AR.MarkOwn(c.Remote, args, "join")
					local out = table.pack(pcall(fn, c.Remote, table.unpack(args, 1, args.n)))
					AR.Own = nil
					if out[1] then ctx[c.I] = out[2] else Con.Log("WARN", "auto join: " .. c.Remote.Name .. ": " .. tostring(out[2])) end
				end
			end
			task.wait(0.5)
		end
	end
	if AJ.Run == run then AJ.Doing = nil end
	G.WsprJoinWatch = nil
end
-- did the game send one of these calls after t0? (what it got back fills in later calls)
function AJ.SawAny(calls, t0, ctx)
	local any = false
	for _, c in ipairs(calls) do
		local seen = c.Remote and AJ.Seen and AJ.Seen[c.Remote]
		if seen and seen.T >= t0 then
			any = true
			if seen.Res then ctx[c.I] = seen.Res[1] end
		end
	end
	return any
end

-- Done, the teleport, or the time running out: keep what was seen
function AJ.Finish()
	local t = AJ.StopTeach()
	if not t then return false end
	if t.Way == "Solo" then return t.Best ~= nil, t end
	if t.Guided then
		local ok = AJ.SaveGuided(t, true)
		if not ok and t.Snap then Cfg.JoinCalls = next(t.Snap) and t.Snap or false Store.Save() end
		return ok, t
	end
	return AJ.SaveRun(t, true), t
end

function AJ.Forget(label)
	local calls = AJ.Mine()
	calls[label] = nil
	for k, c in pairs(calls) do if type(c) == "table" and c.From == label then calls[k] = nil end end
	Cfg.JoinCalls = next(calls) and calls or false
	Store.Save()
	AJ.Rev = (AJ.Rev or 0) + 1
end
-- one saved value, for people: "Easy", 12, {...}, you
function AJ.Show(e)
	if type(e) ~= "table" then return "nil" end
	if e.t == "ref" then return "<from call " .. tostring(e.s) .. ">" end
	if e.t == "me" or e.t == "myname" then return "you" end
	if e.t == "myid" then return "your UserId" end
	if e.t == "tbl" then return "{...}" end
	local v = AJ.Dec(e)
	local t = typeof(v)
	if t == "string" then return '"' .. v .. '"' end
	if t == "Instance" then return v.Name end
	return tostring(v)
end
-- "Remotes.PlaySolo:InvokeServer("Survival", "Easy")"
function AJ.ShowCall(s)
	local parts = {}
	for i = 1, tonumber(s.N) or 0 do table.insert(parts, AJ.Show(type(s.Args) == "table" and (s.Args[i] or s.Args[tostring(i)]) or nil)) end
	local short = string.match(tostring(s.Remote), "[^%.]+%.[^%.]+$") or tostring(s.Remote)
	return short .. ":" .. tostring(s.Method) .. "(" .. table.concat(parts, ", ") .. ")"
end
function AJ.Describe(label)
	local c = AJ.Calls()[label]
	if type(c) ~= "table" then return "not taught yet" end
	if c.Guided and type(c.Stages) == "table" then
		local bits = {}
		for _, st in ipairs(c.Stages) do
			local b = type(st.Button) == "table" and AJ.Short(st.Button.Text) or nil
			local n = type(st.Calls) == "table" and #st.Calls or 0
			table.insert(bits, (b or (n > 0 and "a call" or "skipped")) .. (b and n > 0 and " (+call)" or ""))
		end
		return table.concat(bits, ", ")
	end
	if type(c.Steps) == "table" then
		local bits = {}
		for _, s in ipairs(c.Steps) do table.insert(bits, AJ.ShowCall(s)) end
		return #c.Steps .. (#c.Steps == 1 and " call: " or " calls: ") .. table.concat(bits, ", ")
	end
	return AJ.ShowCall(c)
end
function AJ.Join(label)
	local steps, why = AJ.Get(label)
	if not steps then return false, why end
	AJ.Sent, AJ.SentLabel = os.clock(), label
	Cfg.LastJoin = { Pick = label, At = os.time() }   -- the battle log uses it as the mode when the game doesn't say
	Store.Save()
	AJ.Tries += 1
	AJ.Why = AJ.WayOf(label) == "Matchmaking" and "looking for players" or "sent - waiting for the teleport"
	local noun = type(steps[1]) == "table" and steps[1].Key and " step" or " call"
	Con.Log("INFO", "auto join: joining " .. label .. " (try " .. AJ.Tries .. ", " .. #steps .. noun .. (#steps == 1 and ")" or "s)"))
	local run = (AJ.Run or 0) + 1
	AJ.Run = run
	AJ.Doing = nil
	if App.JoinStarted then pcall(App.JoinStarted) end   -- fold the window into the bar to watch
	local _, entry = AJ.Get(label)
	if entry and entry.Guided then
		task.spawn(function()
			local ok, err = pcall(AJ.RunGuided, entry, label, run)
			G.WsprJoinWatch = nil
			if AJ.Run == run then AJ.Doing = nil end
			if not ok then Con.Log("WARN", "auto join: " .. tostring(err)) end
		end)
		return true
	end
	task.spawn(function()
		local res = {}
		for i, s in ipairs(steps) do
			if i > 1 then
				task.wait(s.Gap > 0 and s.Gap or 0.3)
				if AJ.Run ~= run then return end   -- cancelled, or a newer try took over
			end
			local args = AJ.ArgsOf(s, res)
			local fn = s.Method == "InvokeServer" and s.Remote.InvokeServer or s.Remote.FireServer
			Perf.Sent()
			AR.MarkOwn(s.Remote, args, "join")
			local out = table.pack(pcall(fn, s.Remote, table.unpack(args, 1, args.n)))
			AR.Own = nil
			if out[1] then res[i] = out[2] else Con.Log("WARN", "auto join: call " .. i .. " (" .. s.Remote.Name .. "): " .. tostring(out[2])) end
		end
	end)
	return true
end
-- what auto join joins: what you picked, or (Follow the Auto-play strategy) that strategy's mode, the way you picked
function AJ.Target()
	local name = SR.OnceName() or (Cfg.JoinFollowAuto and Cfg.AutoPlay)   -- Play from the lobby always follows its strategy
	if not name then return Cfg.JoinPick end
	SR.Load()
	local mode, join
	for _, r in ipairs(SR.Saved) do if r.Name == name then mode, join = r.Mode, r.Join end end
	if type(join) == "string" and AJ.Get(join) then return join end   -- Matchmaking / Party / Solo as it was played
	if type(mode) ~= "string" or mode == "" then return Cfg.JoinPick end
	if AJ.Get(mode) and AJ.WayOf(mode) == AJ.WayOf(Cfg.JoinPick) then return mode end
	local label = AJ.LabelFor(AJ.WayOf(Cfg.JoinPick), AJ.ModeOf(mode))
	return AJ.Get(label) and label or Cfg.JoinPick
end
function AJ.Reset()
	AJ.CountFrom, AJ.Sent, AJ.Tries, AJ.Cancelled, AJ.StopWhy = os.clock(), nil, 0, false, nil
end
function AJ.Cancel()
	AJ.Cancelled, AJ.StopWhy = true, nil
	AJ.Run = (AJ.Run or 0) + 1   -- a run that's still sending its calls stops
	AJ.Why = "cancelled"
	AJ.Doing = nil
end
function AJ.OnTeleport(state)
	local n = typeof(state) == "EnumItem" and state.Name or tostring(state)
	if n == "Started" or n == "WaitingForServer" or n == "InProgress" then
		AJ.Teleporting = true
		local t = AJ.Teaching
		if t then
			if t.Guided or t.Way ~= "Solo" then
				local ok = AJ.Finish()
				Con.Log("INFO", "auto join: teleporting while teaching " .. t.Label .. (ok and (" - saved " .. tostring(t.Steps) .. " calls") or " - nothing looked like a join"))
			else
				pcall(Store.Flush)
				Con.Log("INFO", "auto join: teleporting while teaching " .. t.Label .. (t.Best and (" - saved " .. t.Best.Remote.Name) or " - nothing looked like a join call"))
			end
		end
	elseif n == "Failed" then
		AJ.Teleporting = false
	end
end
-- "m:ss"
function AJ.Clock(s)
	s = math.max(0, math.ceil(s))
	return string.format("%d:%02d", s // 60, s % 60)
end
-- twice a second in the lobby
function AJ.Step()
	local now = os.clock()
	local t = AJ.Teaching
	if t and t.Guided then
		local left = math.ceil(120 - (now - t.LastAct))
		if t.FinishAt and now >= t.FinishAt then
			local ok = AJ.Finish()
			App.Flash(ok and ("Learned " .. t.Label .. ". Press Join now to try it.") or "Didn't get anything to save. Press Teach and try again.", ok and T.Good or T.Warn)
			AJ.Rev = (AJ.Rev or 0) + 1
			pcall(App.TeachDone)
		elseif left <= 0 then
			AJ.AbortTeach()
			App.Flash("Teaching stopped: nothing pressed for two minutes. Press Teach to start again.", T.Warn)
			pcall(App.TeachDone)
		elseif t.Cur <= #t.Stages then
			AJ.Why = "step " .. t.Cur .. " of " .. #t.Stages .. ": " .. AJ.StageSay(t.Stages[t.Cur], t.Label) .. " (" .. left .. "s)"
		else
			AJ.Why = "got it - saving..."
		end
		return
	end
	if t then
		local left = math.ceil((AJ.TEACH[t.Way] or 60) - (now - t.Started))
		if left <= 0 then
			local ok = AJ.Finish()
			if ok then
				App.Flash("Learned " .. t.Label .. ". Press Join now to use it.", T.Good)
			else
				App.Flash("Didn't see anything that starts a match. Press Teach and try again.", T.Warn)
			end
			AJ.Rev = (AJ.Rev or 0) + 1
		elseif t.Way == "Solo" then
			AJ.Why = t.Best and ("learned " .. t.Label .. " - waiting for the teleport (" .. left .. "s)") or ("watching - do it now in the game's menus (" .. left .. "s left)")
		elseif t.Saved then
			AJ.Why = "got " .. t.Steps .. (t.Steps == 1 and " call" or " calls") .. " - press Done once you've pressed Start Game (" .. left .. "s)"
		else
			AJ.Why = "watching - Play Group, " .. t.Way .. ", Change mode, " .. AJ.ModeOf(t.Label) .. ", Start Game (" .. left .. "s left)"
		end
		return
	end
	if AJ.Teleporting then AJ.Why = "teleporting..." return end
	if App.EQ and App.EQ.Busy then AJ.Why = "equipping the strategy's towers first" return end
	local label = AJ.Target()
	local way = AJ.WayOf(label)
	local wait = AJ.WAIT[way] or 30
	if AJ.Sent and not AJ.Cancelled then
		local left = wait - (now - AJ.Sent)
		if left > 0 or not Cfg.AutoJoin then
			local what = way == "Matchmaking" and "looking for players" or "sent - waiting for the teleport"
			AJ.Why = what .. (Cfg.AutoJoin and left > 0 and (" (try " .. AJ.Tries .. " of 3, next in " .. AJ.Clock(left) .. ")") or "")
			if not Cfg.AutoJoin then return end
		end
	end
	if not Cfg.AutoJoin then AJ.Why = "off" return end
	local ok, why = AJ.Get(label)
	if not ok then AJ.Why = label .. ": " .. tostring(why) return end
	if AJ.Cancelled then AJ.Why = AJ.StopWhy or "cancelled - press Join now, or switch auto join off and on" return end
	AJ.CountFrom = AJ.CountFrom or now
	if AJ.Sent == nil then
		local left = (tonumber(Cfg.JoinDelay) or 10) - (now - AJ.CountFrom)
		if left > 0 then AJ.Why = "joining " .. label .. " in " .. math.ceil(left) .. "s" return end
		AJ.Join(label)
	elseif now - AJ.Sent > wait then
		if AJ.Tries >= 3 then
			AJ.Cancelled = true
			AJ.StopWhy = "stopped - the game didn't teleport after 3 tries"
			AJ.Why = AJ.StopWhy
			Con.Event("warn", "Auto join stopped: the game didn't teleport after 3 tries. Teach it again?")
			App.Flash("Auto join stopped: the game didn't teleport after 3 tries. Try teaching it again.", T.Warn)
			return
		end
		AJ.Join(label)
	end
end

--// sharing what you taught: a code, and codes built into Wspr
function AJ.CheckCall(s)
	if type(s) ~= "table" or type(s.Remote) ~= "string" or #s.Remote > 300 then return false end
	if s.Method ~= "FireServer" and s.Method ~= "InvokeServer" then return false end
	local n = tonumber(s.N)
	return n ~= nil and n >= 0 and n <= 20 and type(s.Args) == "table"
end
function AJ.CheckButton(b)
	if b == nil then return true end
	if type(b) ~= "table" or type(b.Path) ~= "table" or #b.Path == 0 or #b.Path > 40 then return false end
	for _, n in ipairs(b.Path) do if type(n) ~= "string" or #n > 100 then return false end end
	return b.Text == nil or (type(b.Text) == "string" and #b.Text <= 400)
end
function AJ.CheckEntry(e)
	if type(e) ~= "table" then return false end
	if e.Guided then
		if type(e.Stages) ~= "table" or #e.Stages == 0 or #e.Stages > 10 then return false end
		for _, st in ipairs(e.Stages) do
			if type(st) ~= "table" or type(st.Key) ~= "string" or not AJ.CheckButton(st.Button) then return false end
			if st.Calls ~= nil then
				if type(st.Calls) ~= "table" or #st.Calls > 20 then return false end
				for _, c in ipairs(st.Calls) do if not AJ.CheckCall(c) then return false end end
			end
		end
		return true
	end
	if e.Steps ~= nil then
		if type(e.Steps) ~= "table" or #e.Steps == 0 or #e.Steps > 20 then return false end
		for _, s in ipairs(e.Steps) do if not AJ.CheckCall(s) then return false end end
		return true
	end
	return AJ.CheckCall(e)
end
function AJ.Export()
	local mine = {}
	for k, v in pairs(AJ.Mine()) do if type(v) == "table" then mine[k] = v end end
	if not next(mine) then return nil, "nothing taught yet" end
	local ok, json = pcall(function() return S.HttpService:JSONEncode({ v = 1, c = mine }) end)
	if not ok then return nil, "couldn't make the code" end
	return AJ.PREFIX .. SR.B64(json)
end
-- a code -> { label = entry }, count; or nil + why
function AJ.Decode(code)
	code = tostring(code or "")
	local at = string.find(code, AJ.PREFIX, 1, true)
	if not at then return nil, "that isn't an auto join code (they start with " .. AJ.PREFIX .. ")" end
	local raw = SR.UnB64(string.sub(code, at + #AJ.PREFIX))
	if not raw then return nil, "the code is damaged (was all of it copied?)" end
	local ok, data = pcall(function() return S.HttpService:JSONDecode(raw) end)
	if not ok or type(data) ~= "table" then return nil, "the code is damaged (was all of it copied?)" end
	if data.v ~= 1 then return nil, "this code is from a newer Wspr - update Wspr first" end
	if type(data.c) ~= "table" then return nil, "the code has nothing in it" end
	local out, n = {}, 0
	for label, e in pairs(data.c) do
		if type(label) ~= "string" or #label > 80 or not AJ.CheckEntry(e) then
			return nil, '"' .. tostring(label) .. '" in the code is damaged'
		end
		out[label], n = e, n + 1
	end
	if n == 0 then return nil, "the code has nothing in it" end
	return out, n
end
function AJ.Import(code)
	local got, n = AJ.Decode(code)
	if not got then return false, n end
	local mine = AJ.Mine()
	for label, e in pairs(got) do e.Built = nil mine[label] = e end
	Cfg.JoinCalls = mine
	Store.Save()
	AJ.Rev = (AJ.Rev or 0) + 1
	return true, n
end
function AJ.LoadBuiltIn()
	AJ.Built = {}
	for _, code in ipairs(AJ.BUILTIN) do
		local got = AJ.Decode(code)
		if got then for label, e in pairs(got) do e.Built = true AJ.Built[label] = e end end
	end
end
pcall(AJ.LoadBuiltIn)

function AR.Flat(a, b) return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude end
function AR.Hooked() return Hash.Stats.Spy == "armed" end
-- the ground under a tower, as the game measures it (PlacementHandler.GetGroundHeight); the bottom of
-- the model is only a fallback - it can sit a little under the ground, and the game refuses those spots
function AR.Ground(m)
	local p = D.Pivot(m)
	local g = AR.Game()
	if p and g and g.PH and type(g.PH.GetGroundHeight) == "function" then
		local okG, v = pcall(g.PH.GetGroundHeight, p)
		if okG and typeof(v) == "Vector3" then return v end
	end
	local ok, cf, size = pcall(function()
		if m:IsA("Model") then return m:GetBoundingBox() end
		return m.CFrame, m.Size
	end)
	if ok and cf and size then return Vector3.new(cf.Position.X, cf.Position.Y - size.Y / 2, cf.Position.Z) end
	return D.Pivot(m)
end
function Hash.Health(obj, m)
	if obj then
		for _, k in ipairs({ "Health", "HP", "CurrentHealth" }) do
			local v = rawget(obj, k)
			if type(v) == "number" then return v, rawget(obj, "MaxHealth") end
		end
		for k, v in next, obj do
			if type(k) == "string" and type(v) == "table" and string.find(string.lower(k), "health", 1, true) then
				local okf, f = pcall(function() return v.GetHealth end)
				if okf and type(f) == "function" then
					local ok, hp = pcall(f, v)
					if ok and type(hp) == "number" then
						local max
						local okm, mf = pcall(function() return v.GetMaxHealth end)
						if okm and type(mf) == "function" then
							local ok2, mx = pcall(mf, v)
							if ok2 and type(mx) == "number" then max = mx end
						end
						return hp, max
					end
				end
				local hv = rawget(v, "Health") or rawget(v, "CurrentHealth")
				if type(hv) == "number" then return hv, rawget(v, "MaxHealth") end
			end
		end
	end
	if m then
		local a = m:GetAttribute("Health") or m:GetAttribute("HP")
		if type(a) == "number" then return a, m:GetAttribute("MaxHealth") end
		local hum = m:FindFirstChildOfClass("Humanoid")
		if hum then return hum.Health, hum.MaxHealth end
	end
	return nil
end

-- called from the remote hook (cheap; only sell + place calls matter here)
function AR.OnRemote(remote, method, args)
	if AR.IsOwn(remote, args) then return end
	local l = string.lower(remote.Name)
	local now = os.clock()
	if string.find(l, "upgrade", 1, true) then
		local hIdx, pIdx
		local n = args.n or #args
		for i = 1, n do
			if not hIdx and Hash.Looks(args[i]) then
				hIdx = i
			elseif hIdx and not pIdx and type(args[i]) == "number" and args[i] >= 1 and args[i] <= 3 then
				pIdx = i
			end
		end
		if hIdx and pIdx then
			local copy = { n = n }
			for i = 1, n do copy[i] = args[i] end
			if not AR.UpTpl then Con.Log("INFO", "auto-replace learned the upgrade format from " .. remote.Name) end
			AR.UpTpl = { Remote = remote, Method = method, Args = copy, Hash = hIdx, Path = pIdx }
			local key = tostring(args[hIdx])
			AR.Hist[key] = AR.Hist[key] or {}
			-- a max-upgrade buys several levels in one call (the number after the path): count each one
			local levels = tonumber(args[pIdx + 1])
			levels = levels and math.clamp(math.floor(levels), 1, 10) or 1
			for _ = 1, levels do table.insert(AR.Hist[key], args[pIdx]) end
			pcall(SR.OnUpgrade, args[hIdx], args[pIdx], levels)
		end
		return
	end
	if string.find(l, "sell", 1, true) then
		if Hash.Looks(args[1]) then
			pcall(SR.OnSell, args[1])
			pcall(AR.LearnSell, remote, method, args)
			AR.Sold[tostring(args[1])] = now
		else
			AR.LastSell = now   -- sell call without a recognisable hash: fall back to timing
		end
	elseif string.find(l, "place", 1, true) then
		local n = args.n or #args
		local nameIdx, posIdx, timeIdx, rotIdx
		for i = 1, n do
			local v = args[i]
			if not nameIdx and type(v) == "string" then
				nameIdx = i
			elseif not posIdx and (typeof(v) == "Vector3" or typeof(v) == "CFrame") then
				posIdx = i
			elseif type(v) == "number" then
				if not posIdx and not timeIdx then timeIdx = i elseif posIdx and not rotIdx then rotIdx = i end
			end
		end
		if not (nameIdx and posIdx) then return end
		local copy = { n = n }
		for i = 1, n do copy[i] = args[i] end
		local first = AR.Tpl == nil
		AR.Tpl = { Args = copy, Name = nameIdx, Pos = posIdx, Time = timeIdx, Rot = rotIdx, Remote = remote, Method = method }
		if timeIdx then AR.TimeOffset = copy[timeIdx] - os.clock() end
		AR.TplSaved = false
		if first then
			Con.Log("INFO", "auto-replace learned the placement format from " .. remote.Name)
			Con.Event("info", "Auto-replace learned how to place towers")
		end
		pcall(AR.SaveTpl)
		local raw = copy[posIdx]
		pcall(SR.OnPlace, copy[nameIdx], raw, rotIdx and copy[rotIdx] or nil)
		table.insert(AR.Pending, {
			Name = copy[nameIdx], Raw = raw, Pos = typeof(raw) == "CFrame" and raw.Position or raw,
			Rot = rotIdx and copy[rotIdx] or nil, T = now,
		})
	end
end

-- remember the placement format between loads (saved in Wspr.json).
-- TDX sends PlaceTower:InvokeServer(os.clock(), towerName, position, rotation): the first
-- argument is just the client clock, so a saved format stays valid in later sessions.
function AR.Enc(v)
	local t = typeof(v)
	if v == nil then return { t = "nil" } end
	if t == "number" or t == "string" or t == "boolean" then return { t = "v", v = v } end
	if t == "Vector3" then return { t = "v3", x = v.X, y = v.Y, z = v.Z } end
	if t == "CFrame" then return { t = "cf", c = { v:GetComponents() } } end
	return nil
end
function AR.Dec(e)
	if e.t == "v" then return e.v end
	if e.t == "v3" then return Vector3.new(e.x, e.y, e.z) end
	if e.t == "cf" then return CFrame.new(table.unpack(e.c)) end
	return nil
end
function AR.SaveTpl()
	local tpl = AR.Tpl
	if not tpl or not tpl.Remote then return end
	-- only a clock-based time argument can be reused later (offset ~0 means it is os.clock())
	if tpl.Time and math.abs(AR.TimeOffset or 0) > 1 then return end
	local args = {}
	for i = 1, tpl.Args.n do
		local e = AR.Enc(tpl.Args[i])
		if not e then return end
		args[i] = e
	end
	local fmt = {
		Remote = tpl.Remote:GetFullName(), Method = tpl.Method, N = tpl.Args.n,
		Name = tpl.Name, Pos = tpl.Pos, Time = tpl.Time or 0, Rot = tpl.Rot or 0, Args = args,
	}
	local sig = table.concat({ fmt.Remote, fmt.Method, fmt.N, fmt.Name, fmt.Pos, fmt.Time, fmt.Rot }, "|")
	if sig == AR.TplSig then return end
	AR.TplSig = sig
	Cfg.PlaceFormat = fmt
	Store.Save()
end
function AR.LoadTpl()
	local fmt = Cfg.PlaceFormat
	if type(fmt) ~= "table" or type(fmt.Remote) ~= "string" or type(fmt.Args) ~= "table" then return false end
	local inst = game
	for part in string.gmatch(fmt.Remote, "[^%.]+") do
		inst = inst and inst:FindFirstChild(part)
	end
	if not (inst and (inst:IsA("RemoteFunction") or inst:IsA("RemoteEvent"))) then return false end
	local args = { n = fmt.N }
	for i = 1, fmt.N do
		local e = fmt.Args[i] or fmt.Args[tostring(i)]
		if type(e) ~= "table" then return false end
		args[i] = AR.Dec(e)
	end
	AR.Tpl = {
		Args = args, Name = fmt.Name, Pos = fmt.Pos, Time = (fmt.Time or 0) > 0 and fmt.Time or nil,
		Rot = (fmt.Rot or 0) > 0 and fmt.Rot or nil, Remote = inst, Method = fmt.Method,
	}
	AR.TimeOffset = 0
	AR.TplSaved = true
	AR.TplSig = table.concat({ fmt.Remote, fmt.Method, fmt.N, fmt.Name, fmt.Pos, fmt.Time or 0, fmt.Rot or 0 }, "|")
	return true
end

-- runs after every list rebuild
function AR.Track()
	local now = os.clock()
	local current = {}
	for i = #AR.Pending, 1, -1 do if now - AR.Pending[i].T > 8 then table.remove(AR.Pending, i) end end
	local listOk = Hash.Stats.Live > 0
	for _, e in ipairs(Reg.List) do
		-- a model written off as gone that the game lists alive again (it rebuilt): track it again
		if AR.Gone[e.M] and type(e.Obj) == "table" then
			local okA, alive = pcall(rawget, e.Obj, "IsAlive")
			local okD, dead = pcall(rawget, e.Obj, "Destroyed")
			if okA and alive == true and not (okD and dead == true) then AR.Gone[e.M] = nil end
		end
		-- a model the game's tower list no longer points at (an old upgrade model or a dying tower fading out
		-- in the folder) is not a live tower, even though it still stands there
		local stale = listOk and e.Obj == nil and (AR.Known[e.M] ~= nil and AR.Known[e.M].Obj ~= nil or AR.Limbo[e.M] ~= nil)
		if e.Mine and not AR.Gone[e.M] and not stale then
			current[e.M] = true
			local pos = D.Pivot(e.M)
			local k = AR.Known[e.M]
			if not k and AR.Limbo[e.M] then
				-- it dropped out of the list for a moment but it's back: not dead
				k = AR.Limbo[e.M]
				AR.Limbo[e.M] = nil
				k.Left, k.Before = nil, nil
				AR.Known[e.M] = k
			end
			if not k then
				k = {}
				AR.Known[e.M] = k
				-- adopt the exact placement (name / spot / rotation) of your recent PlaceTower call for this
				-- tower: the nearest one of the same type (a call for a neighbouring tower never counts)
				local bi, bd
				if pos then
					for i, p in ipairs(AR.Pending) do
						local d = AR.Flat(p.Pos, pos)
						if d < 4 and (AR.Key(p.Name) == AR.Key(e.Name) or d < 1.5) and (not bd or d < bd) then bi, bd = i, d end
					end
				end
				if bi then
					local p = table.remove(AR.Pending, bi)
					k.PlaceName, k.Raw, k.PlacePos, k.Rot = p.Name, p.Raw, p.Pos, p.Rot
				end
			end
			k.M = e.M
			-- never lose what the game told us: a folder-only read has no hash and a rougher name
			if e.Obj ~= nil or not k.Name then k.Name = e.Name end
			if e.Hash ~= nil then k.Hash = e.Hash end
			-- a replacement keeps the old tower's target and stays claimed even after an upgrade swapped its model
			local tg = k.Hash ~= nil and AR.Targets[tostring(k.Hash)]
			if tg then
				k.Target, k.THist = k.Target or tg.Target, k.THist or tg.THist
				AR.Ours[e.M] = true
			end
			k.Pos = pos or k.Pos
			k.PlacePos = k.PlacePos or AR.Ground(e.M)
			k.PlaceName = k.PlaceName or e.Name
			if e.Level then k.Level = e.Level end
			local okH, hp, max = pcall(Hash.Health, e.Obj, e.M)
			if okH and hp then k.Hp, k.Max = hp, max end
			if type(e.Obj) == "table" then
				k.Obj = e.Obj
				-- TDX keeps a dead tower around (IsAlive = false) while it plays its death, or while it waits to rebuild
				local okA, alive = pcall(rawget, e.Obj, "IsAlive")
				if okA and alive == false then
					k.DeadAt = k.DeadAt or now
					local okR, rb = pcall(rawget, e.Obj, "CanRebuild")
					k.Rebuilds = okR and rb == true
				elseif okA and alive == true then
					k.DeadAt, k.Rebuilds = nil, nil
				end
			end
		end
	end
	local gone = {}
	for m, k in pairs(AR.Known) do
		if not current[m] then
			AR.Known[m] = nil
			k.Left = now
			k.Before = current   -- your towers that already existed when this one left
			-- TDX takes a tower off its list first and lets the model play its death / fade out for a while,
			-- so a model that's still there doesn't mean the tower is alive: wait for it in limbo
			if AR.IsGone(m, k) then table.insert(gone, k) else AR.Limbo[m] = k end
		end
	end
	for m, k in pairs(AR.Limbo) do
		if AR.IsGone(m, k) then
			AR.Limbo[m] = nil
			table.insert(gone, k)
		elseif now - (k.Left or now) > 30 then
			-- still standing 30s after leaving the list and the game never said it died: not a death.
			-- If the game's list still doesn't have it, it's a leftover model: stop tracking it (it comes back if listed)
			AR.Limbo[m] = nil
			if listOk then AR.Gone[m] = true end
		end
	end
	for _, k in ipairs(gone) do if k.M then AR.Gone[k.M] = true end end
	if next(current) == nil and #gone + AR.Count(AR.Limbo) >= 3 then
		-- every tower you have vanished at once. Ones the game showed dying are still replaced;
		-- if none of them died, the match ended (or you left) and nothing is replaced
		local died = {}
		for _, k in ipairs(gone) do if k.DeadAt then table.insert(died, k) end end
		if #died == 0 then
			table.clear(AR.Limbo)
			AR.Queue = {}
			Con.Log("INFO", "all " .. #gone .. " of your towers vanished at once without dying (match end?) - not replacing")
			return
		end
		gone = died
	end
	for _, k in ipairs(gone) do
		k.Gone = k.Left or now   -- when it left the list, so a sell just before still matches
		k.Before = k.Before or current
		task.delay(2.5, AR.Judge, k)
	end
end
function AR.Count(t)
	local n = 0
	for _ in pairs(t) do n += 1 end
	return n
end
-- a tower that left the game's list is really gone once its model is destroyed, or once TDX
-- has destroyed the tower itself (Destroyed = true), or it was last seen dead with no rebuild coming
function AR.IsGone(m, k)
	if not (m.Parent and m:IsDescendantOf(workspace)) then return true end
	local obj = k.Obj
	if type(obj) == "table" then
		local okA, alive = pcall(rawget, obj, "IsAlive")
		if okA and alive == false then
			k.DeadAt = k.DeadAt or os.clock()
			local okR, rb = pcall(rawget, obj, "CanRebuild")
			k.Rebuilds = okR and rb == true
		end
		local ok, d = pcall(rawget, obj, "Destroyed")
		if ok and d == true then return true end
	end
	return k.DeadAt ~= nil and not k.Rebuilds
end
function AR.Judge(k)
	if not Live.Alive or not k.Pos then return end
	-- 1) sold by you? (replaced anyway only when "Replace towers I sell" is on)
	local sold = k.Hash ~= nil and AR.Sold[tostring(k.Hash)]
	-- a tower the game showed as dead wasn't sold, even if you sold something else around then
	local wasSold = (sold and math.abs(sold - k.Gone) < 5) or (k.DeadAt == nil and math.abs(AR.LastSell - k.Gone) < 3)
	if wasSold then
		AR.Stats.Sold += 1
		if not (Cfg.AutoReplace and Cfg.ReplaceSold) then
			if k.Hash ~= nil then AR.Hist[tostring(k.Hash)] = nil end
			Con.Log("INFO", k.Name .. " was sold - not replacing")
			Con.Event("sold", k.Name .. " was sold")
			return
		end
	end
	-- 2) upgraded / swapped model? TDX gives every tower a hash and keeps it through upgrades, so with a hash only the hash counts:
	-- a tower placed next to it (say, another dead tower's replacement) is never mistaken for it
	local swapped
	if k.Hash ~= nil then
		for _, e in ipairs(Reg.List) do
			if e.Mine and e.M ~= k.M and not AR.Gone[e.M] and Hash.Same(e.Hash, k.Hash) then swapped = e break end
		end
	else
		swapped = AR.NewNear(k.Pos, k.Before, 2, k.Name)
	end
	-- towers can't overlap, so a live tower of yours standing right on that spot means nothing is missing
	-- (an upgrade that swapped the model in the same moment, or a hash Wspr couldn't read)
	swapped = swapped or AR.Occupant(k.Pos, 1.5, k.M)
	if swapped then
		local nk = AR.Known[swapped.M]
		if nk then
			nk.PlaceName, nk.Raw, nk.PlacePos, nk.Rot = k.PlaceName, k.Raw, k.PlacePos, k.Rot
			nk.Target, nk.THist = nk.Target or k.Target, nk.THist or k.THist
		end
		if AR.Ours[k.M] then AR.Ours[swapped.M] = true end
		return
	end
	-- 3) died. Without the hook we can't see sells, so require evidence of death (low health)
	if not Cfg.AutoReplace then
		if k.DeadAt then Con.Event("died", k.Name .. " died") end
		return
	end
	local lowHp = k.DeadAt ~= nil or (k.Hp ~= nil and k.Max ~= nil and k.Max > 0 and k.Hp <= k.Max * 0.05)
	if not wasSold and not AR.Hooked() and not lowHp and not Cfg.ReplaceSold then
		Con.Log("WARN", k.Name .. " disappeared, but this executor can't show sells - not replacing to be safe")
		return
	end
	local how = wasSold and "was sold" or "died"
	if not wasSold then AR.Stats.Died += 1 end
	if not AR.Allowed(k.PlaceName) or not AR.Allowed(k.Name) then
		Con.Log("INFO", k.Name .. " " .. how .. " - turned off in your loadout list, not replacing")
		return
	end
	if not AR.TowerAllowed(k.Hash) then
		Con.Log("INFO", k.Name .. " #" .. tostring(k.Hash) .. " " .. how .. " - switched off for this tower, not replacing")
		Con.Event("info", k.Name .. " " .. how .. "  ·  not replaced (switched off for this tower)")
		return
	end
	if not AR.Tpl then
		Con.Log("WARN", k.Name .. " " .. how .. " - place one tower by hand so auto-replace can learn the placement format")
		Con.Event("warn", k.Name .. " " .. how .. "  ·  place one tower by hand so auto-replace learns how")
		App.Flash(k.Name .. " " .. how .. ". Place one tower by hand once so auto-replace can learn how.", T.Yellow)
		return
	end
	local spot = k.PlacePos or k.Pos
	for _, q in ipairs(AR.Queue) do
		if AR.Key(q.Name) == AR.Key(k.Name) and AR.Flat(q.Pos, spot) < 1 then return end   -- already waiting
	end
	-- a replacement that dies again keeps the old tower's full target, not the level it had climbed back to
	local hist = k.THist or (k.Hash ~= nil and AR.Hist[tostring(k.Hash)]) or nil
	table.insert(AR.Queue, {
		Name = k.Name, PlaceName = k.PlaceName, Pos = spot, Raw = k.Raw, Rot = k.Rot,
		Since = os.clock(), Next = 0, Tries = 0, Before = k.Before or AR.Snapshot(), Old = k.M, OldHash = k.Hash,
		Levels = AR.MaxLevels(AR.ParseLevel(k.Level), k.Target), Hist = hist and table.clone(hist) or nil,
	})
	Con.Log("PLACE", k.Name .. " " .. how .. " - queued for replacement")
	Con.Event(wasSold and "sold" or "died", k.Name .. " " .. how .. "  ·  replacing it")
	App.Flash(k.Name .. " " .. how .. " - replacing it", T.Yellow)
end
function AR.NewNear(pos, before, radius, name)
	local best, bd
	for _, e in ipairs(Reg.List) do
		if e.Mine and not (before and before[e.M]) and not AR.Ours[e.M] and not AR.Gone[e.M]
			and (name == nil or AR.Key(e.Name) == AR.Key(name)) then
			local p = D.Pivot(e.M)
			local d = p and AR.Flat(p, pos)
			if d and d < radius and (not bd or d < bd) then best, bd = e, d end
		end
	end
	return best
end
-- the tower a queue entry produced: a new tower of yours of the same type, nearest to the spot
function AR.FindPlaced(q, before, radius)
	return AR.NewNear(q.Pos, before, radius, q.Name) or (AR.Key(q.PlaceName) ~= AR.Key(q.Name) and AR.NewNear(q.Pos, before, radius, q.PlaceName)) or nil
end
-- a queue entry got its tower: claim it, hand it this spot's placement info and the old target, re-upgrade
function AR.Adopt(q, e, how)
	local idx = table.find(AR.Queue, q)
	if idx then table.remove(AR.Queue, idx) end
	AR.Ours[e.M] = true
	local k = AR.Known[e.M]
	if not k then
		k = { M = e.M }
		AR.Known[e.M] = k
	end
	k.PlaceName, k.Raw, k.PlacePos, k.Rot = q.PlaceName, q.Raw, q.Pos, q.Rot
	k.Target, k.THist = q.Levels, q.Hist
	if e.Hash ~= nil then AR.Targets[tostring(e.Hash)] = { Target = q.Levels, THist = q.Hist } end
	if q.OldHash ~= nil and e.Hash ~= nil then pcall(SR.Remap, q.OldHash, e.Hash) end
	AR.Stats.Replaced += 1
	Con.Log("HASH", "replaced " .. q.Name .. (how and (" (" .. how .. ")") or ""))
	Con.Event("replaced", "Replaced " .. q.Name)
	App.Flash("Replaced " .. q.Name, T.Green)
	-- an entry you cleared from the waiting list while it was being placed keeps its tower, without spending more
	if not q.Cancelled then AR.Reupgrade(q, e) end
end
-- a live tower of yours on this spot (not a model fading out, not one written off as gone)
function AR.Occupant(pos, radius, skip)
	if not pos then return nil end
	local listOk = Hash.Stats.Live > 0
	local best, bd
	for _, e in ipairs(Reg.List) do
		if e.Mine and e.M ~= skip and not AR.Gone[e.M] and not AR.Limbo[e.M] and (e.Obj ~= nil or not listOk) then
			local p = D.Pivot(e.M)
			local d = p and AR.Flat(p, pos)
			if d and d < radius and (not bd or d < bd) then best, bd = e, d end
		end
	end
	return best
end
function AR.Snapshot()
	local set = {}
	for _, e in ipairs(Reg.List) do if e.Mine then set[e.M] = true end end
	return set
end
function AR.Occupied(pos)
	for _, e in ipairs(Reg.List) do
		local p = D.Pivot(e.M)
		if p and AR.Flat(p, pos) < 2.5 then return e end
	end
	return nil
end
-- where to place: the exact spot you clicked when Wspr saw it, else the game's own ground height there
function AR.Spot(q)
	if typeof(q.Raw) == "Vector3" then return q.Raw end
	if typeof(q.Raw) == "CFrame" then return q.Raw.Position end
	local g = AR.Game()
	if g and g.PH and type(g.PH.GetGroundHeight) == "function" then
		local ok, v = pcall(g.PH.GetGroundHeight, q.Pos)
		if ok and typeof(v) == "Vector3" then return v end
	end
	return q.Pos
end
-- the game's own placement check (PlacementHandler.Check, the one the server runs): true / false, nil if it can't be asked
function AR.SpotOk(q, pos)
	local g = AR.Game()
	if not (g and g.PH and g.RM and type(g.PH.Check) == "function") then return nil end
	local ok, res = pcall(function() return g.PH.Check(pos, g.RM.GetTowerConfig(q.PlaceName)) end)
	if ok then return res == true end
	return nil
end
-- TDX's own placement call, PlaceTower:InvokeServer(os.clock(), towerName, position, rotation). Only replay falls
-- back on it, when no placement has been seen yet (auto-replace waits to learn the real one from you)
function AR.DefaultTpl()
	local rem = S.ReplicatedStorage:FindFirstChild("Remotes")
	local r = rem and rem:FindFirstChild("PlaceTower")
	if not (r and (r:IsA("RemoteFunction") or r:IsA("RemoteEvent"))) then return nil end
	return { Remote = r, Method = r:IsA("RemoteFunction") and "InvokeServer" or "FireServer", Args = { n = 4, 0, "", Vector3.zero, 0 }, Time = 1, Name = 2, Pos = 3, Rot = 4 }
end
-- the sell call: learned from your own sells (and kept in Wspr.json), else the game's remote with "sell" in its name
function AR.SellCall()
	local t = AR.SellTpl
	if t and t.Remote.Parent then return t end
	local fmt = Cfg.SellFormat
	if type(fmt) == "table" and type(fmt.Remote) == "string" then
		local inst = game
		for part in string.gmatch(fmt.Remote, "[^%.]+") do inst = inst and inst:FindFirstChild(part) end
		if inst and (inst:IsA("RemoteFunction") or inst:IsA("RemoteEvent")) then
			local args = { n = tonumber(fmt.N) or 1 }
			for i = 1, args.n do
				local e = type(fmt.Args) == "table" and (fmt.Args[i] or fmt.Args[tostring(i)])
				if type(e) == "table" then args[i] = AR.Dec(e) end
			end
			AR.SellTpl = { Remote = inst, Method = fmt.Method, Args = args, Hash = tonumber(fmt.Hash) or 1 }
			return AR.SellTpl
		end
	end
	local rem = S.ReplicatedStorage:FindFirstChild("Remotes")
	local r = rem and rem:FindFirstChild("SellTower")
	if not r then
		for _, d in ipairs((rem or S.ReplicatedStorage):GetDescendants()) do
			if (d:IsA("RemoteEvent") or d:IsA("RemoteFunction")) and string.find(string.lower(d.Name), "sell", 1, true) then r = d break end
		end
	end
	if not r then return nil end
	return { Remote = r, Method = r:IsA("RemoteFunction") and "InvokeServer" or "FireServer", Args = { n = 1 }, Hash = 1 }
end
function AR.LearnSell(remote, method, args)
	local n = args.n or #args
	local copy, enc = { n = n }, {}
	for i = 1, n do
		copy[i] = args[i]
		enc[i] = AR.Enc(args[i])
	end
	AR.SellTpl = { Remote = remote, Method = method, Args = copy, Hash = 1 }
	local sig = remote:GetFullName() .. "|" .. method .. "|" .. n
	if sig ~= AR.SellSig then
		AR.SellSig = sig
		Cfg.SellFormat = { Remote = remote:GetFullName(), Method = method, N = n, Hash = 1, Args = enc }
		Store.Save()
	end
end
-- sell one of your towers (auto-replace is told first, so it never puts a sold tower back)
function AR.Sell(h, who)
	local t = AR.SellCall()
	if not t then return false, "sell remote not found" end
	local args = table.clone(t.Args)
	args[t.Hash] = h
	if (args.n or 0) < t.Hash then args.n = t.Hash end
	AR.Sold[tostring(h)] = os.clock()
	local fn = t.Method == "InvokeServer" and t.Remote.InvokeServer or t.Remote.FireServer
	Perf.Sent()
	AR.MarkOwn(t.Remote, args, who)
	local res = table.pack(pcall(fn, t.Remote, table.unpack(args, 1, args.n)))
	AR.Own = nil
	return table.unpack(res, 1, res.n)
end
function AR.Place(q)
	local tpl = AR.Tpl or (q.For == "replay" and AR.DefaultTpl()) or nil
	local r = tpl and tpl.Remote
	if not r or not r.Parent then return false, "placement remote missing" end
	local args = table.clone(tpl.Args)
	args[tpl.Name] = q.PlaceName
	local spot = AR.Spot(q)
	if typeof(tpl.Args[tpl.Pos]) == "CFrame" then
		args[tpl.Pos] = (typeof(q.Raw) == "CFrame" and q.Raw) or CFrame.new(spot)
	else
		args[tpl.Pos] = spot
	end
	if tpl.Time then args[tpl.Time] = os.clock() + (AR.TimeOffset or 0) end
	if tpl.Rot and q.Rot ~= nil then args[tpl.Rot] = q.Rot end
	local fn = tpl.Method == "InvokeServer" and r.InvokeServer or r.FireServer
	Perf.Sent()
	AR.MarkOwn(r, args, q.For or "replace")
	local res = table.pack(pcall(fn, r, table.unpack(args, 1, args.n)))
	AR.Own = nil
	return table.unpack(res, 1, res.n)
end
-- runs once a second. Replacements go one at a time, oldest first, so two placements can never
-- be mixed up, and each one waits for the game's own checks (cash, tower limits) before it is sent.
-- Nothing is ever dropped for taking too long: an entry only leaves the queue when its tower is back,
-- when you put a different tower on that spot, when you switch it off, or when auto-replace is turned off.
function AR.Step()
	if not Cfg.AutoReplace then
		if #AR.Queue > 0 then AR.Queue = {} end
		return
	end
	-- while a placement is in flight its new tower isn't claimed yet: don't let another entry take it
	if AR.Placing then return end
	for i = #AR.Queue, 1, -1 do
		local q = AR.Queue[i]
		do
			if not AR.Allowed(q.PlaceName) or not AR.Allowed(q.Name) or not AR.TowerAllowed(q.OldHash) then
				table.remove(AR.Queue, i)
				Con.Log("INFO", "dropped " .. q.Name .. " from the replace queue (switched off)")
			else
				-- the same tower is back on its spot (a slow answer from an earlier try, or you placed it): done
				local back = AR.FindPlaced(q, q.Before, 2.5)
				if back then
					AR.Adopt(q, back, "it showed up")
				else
					-- something of yours already stands on the spot (the tower never really died, or you put
					-- another one there): nothing to place
					local other = AR.Occupant(q.Pos, 1.5)
					if other then
						table.remove(AR.Queue, i)
						Con.Log("INFO", other.Name .. " is standing where " .. q.Name .. " was - not replacing it")
					end
				end
			end
		end
	end
	local now = os.clock()
	for _, q in ipairs(AR.Queue) do
		if now >= q.Next then
			-- the dead tower's model still stands there playing its death (the game won't let anything be
			-- placed on it): wait until it's gone, up to 10s
			local old = q.Old
			if old and old.Parent and old:IsDescendantOf(workspace) and now - q.Since < 10 then
				q.Why = "waiting for its death animation"
			elseif AR.SpotOk(q, AR.Spot(q)) == false then
				-- the game's own check says no (another tower overlaps it, or its model hasn't cleared):
				-- don't send anything, look again next second
				q.Why = "spot taken - waiting for it to clear"
			else
				-- your minimum money for this tower type first, then the game's own checks
				local ok, why = AR.MinCashOk(q.PlaceName, q.Name)
				if ok then ok, why = AR.CanPlace(q.PlaceName) end
				if ok then
					AR.Placing = q
					task.spawn(AR.PlaceOne, q)
					return
				end
				q.Why = why
			end
		end
	end
end
function AR.PlaceOne(q)
	local ok, err = pcall(function()
		if not (Live.Alive and Cfg.AutoReplace) or q.Cancelled then return end
		q.Tries += 1
		local before = AR.Snapshot()
		local isEvent = AR.Tpl and AR.Tpl.Method == "FireServer"
		local answered, okP, res = false, nil, nil
		task.spawn(function()
			okP, res = AR.Place(q)
			-- a RemoteEvent never answers: count a call that went out as accepted and wait for the tower to show up
			if okP and isEvent then res = true end
			answered = true
		end)
		-- wait for the game's answer (up to 10s) and for the new tower to show up
		local t0, placed = os.clock(), nil
		while true do
			task.wait(0.25)
			pcall(Reg.Fresh)
			placed = AR.FindPlaced(q, before, 2.5)
			if placed then break end
			local waited = os.clock() - t0
			if answered and not (okP and res) then break end
			if answered and waited > 5 then break end
			if waited > 10 then break end
		end
		if placed then
			AR.Placing = nil   -- done placing: its re-upgrade can start straight away
			AR.Adopt(q, placed)
			return
		end
		local why
		if not answered then
			why = "no answer from the game yet"
		elseif not okP then
			why = "error: " .. tostring(res)
		elseif res then
			why = "placed, waiting for it to show up"
		else
			local can, reason = AR.CanPlace(q.PlaceName)
			why = can and "the game refused it (spot blocked?)" or reason
			if can then
				-- the game's own checks pass and it still says no: usually the old tower's model is still
				-- playing its death there. Only a live tower of yours on the spot ends the entry; otherwise
				-- keep trying, a little slower each time (never forgotten)
				q.Refused = (q.Refused or 0) + 1
				local blocker = AR.Occupant(q.Pos, 1.5)
				if blocker then
					local idx = table.find(AR.Queue, q)
					if idx then table.remove(AR.Queue, idx) end
					Con.Log("INFO", blocker.Name .. " is standing where " .. q.Name .. " was - not replacing it")
					return
				end
				why = "spot still blocked - trying again"
			end
		end
		q.Why = why
		-- the game said yes but the tower hasn't shown up: give it time before placing again (no doubles)
		q.Next = os.clock() + ((answered and okP and res) and 20 or (q.Refused and math.min(2 + q.Refused, 8)) or (q.Tries <= 2 and 1.5 or 3))
		if q.Tries == 1 then Con.Log("INFO", "couldn't replace " .. q.Name .. " yet (" .. why .. ") - will keep trying") end
	end)
	AR.Placing = nil
	if not ok then
		q.Why = "error: " .. tostring(err)
		q.Next = os.clock() + 3
		Con.Log("WARN", "auto-replace placement: " .. tostring(err))
	end
end

--// ----------------------------------------------------------
--// MAP VOTE  (the voting room after joining a mode, same server as the map: 4 map cards with Vote, Ready, a vote for new maps, and for VIP a
--// button to choose any map with a search box). Taught once by pressing those buttons while Wspr watches. Then, with
--// a strategy set to Auto-play, Wspr votes for that strategy's map: on a card already -> vote + Ready; else VIP:
--// choose it, search it, pick it (it lands on the left card) -> vote + Ready; else vote for new maps and look again
--// ----------------------------------------------------------
App.MV = { Rerolls = 0, MAX_REROLL = 150, Why = nil }   -- CHANGE MAPS has no limit in the game: 150 is only a stop for a map name that never matches
do
local MV = App.MV
MV.STAGES = {
	{ Key = "Change", Say = "press CHANGE MAPS (Skip if none)" },
	{ Key = "Choose", Say = "press [VIP] OVERRIDE MAP (Skip if no VIP)" },
	{ Key = "Search", Say = "click the map search box", Box = true },
	{ Key = "Pick", Say = "click a map in the list" },
	{ Key = "Vote", Say = "vote for a map: press E at its screen, or click Vote" },
	{ Key = "Ready", Say = "Ready: click it or press E" },
}
function MV.Taught() return type(Cfg.MapScreen) == "table" and Cfg.MapScreen or nil end
-- "Crossroads", "Cross-roads " -> "crossroads"
function MV.Norm(s) return (string.gsub(string.lower(tostring(s or "")), "[^%w]", "")) end
-- the maps Wspr votes for: the strategy Play was pressed on in the lobby, else the Auto ones (first one first)
function MV.Targets()
	local out, seen = {}, {}
	for _, r in ipairs(SR.MatchRecs()) do
		local shown = SR.KnowsMap(r) and App.Maps.Display(r.Map)
		if shown and not seen[MV.Norm(shown)] then
			seen[MV.Norm(shown)] = true
			table.insert(out, shown)   -- the name the boards show (and VIP types)
		end
	end
	return out
end
-- the map VIP chooses, and the one named when there's only one: the first
function MV.Target() return MV.Targets()[1] end
-- "Crossroads isn't" / "none of your 3 maps is" (... on the boards): for the bar and the console
function MV.SayMaps(maps) return #maps == 1 and (tostring(maps[1]) .. " isn't") or ("none of your " .. #maps .. " maps is") end
-- every piece of text in a frame (its own name too), for finding the map's name on a card
function MV.Texts(inst)
	local out = { inst.Name }
	if inst:IsA("TextLabel") or inst:IsA("TextButton") then table.insert(out, inst.Text) end
	if inst:IsA("ProximityPrompt") then table.insert(out, inst.ObjectText) table.insert(out, inst.ActionText) end
	for _, d in ipairs(inst:GetDescendants()) do
		if #out >= 40 then break end
		if d:IsA("TextLabel") or d:IsA("TextButton") then table.insert(out, d.Text)
		elseif d:IsA("ProximityPrompt") then table.insert(out, d.ObjectText) end
	end
	return out
end
function MV.Has(inst, map)
	local want = App.Maps.Keys(map)
	if next(want) == nil then return false end
	for _, t in ipairs(MV.Texts(inst)) do
		local plain = string.gsub(tostring(t), "<[^>]+>", "")
		if want[MV.Norm(plain)] then return true end
	end
	return false
end
-- the game's things at a taught path (any class)
function MV.Walk(id, depth)
	local pg = LP:FindFirstChildOfClass("PlayerGui")
	if not (pg and type(id) == "table" and type(id.Path) == "table" and #id.Path > 0) then return {} end
	local level = { pg }
	for i = 1, depth or #id.Path do
		local nxt = {}
		for _, inst in ipairs(level) do
			for _, c in ipairs(inst:GetChildren()) do if c.Name == id.Path[i] then table.insert(nxt, c) end end
		end
		level = nxt
		if #level == 0 then break end
	end
	return level
end
-- the map screens in the world: an E press (a ProximityPrompt) is saved by its place under workspace and its words
function MV.PromptId(p)
	local names, cur = {}, p
	while cur and cur ~= workspace and cur ~= game do
		table.insert(names, 1, cur.Name)
		cur = cur.Parent
	end
	if cur ~= workspace then return nil end
	return { Prompt = true, Path = names, Name = p.Name, Action = p.ActionText, Text = "E: " .. tostring(p.ActionText) .. (p.ObjectText ~= "" and (" " .. p.ObjectText) or "") }
end
-- the taught prompt and the ones like it (the other map screens). deep: search the whole world (slow: now and then)
function MV.Prompts(id, deep)
	local base
	local level = { workspace }
	for i = 1, #id.Path do
		local nxt = {}
		for _, inst in ipairs(level) do
			for _, c in ipairs(inst:GetChildren()) do if c.Name == id.Path[i] then table.insert(nxt, c) end end
		end
		level = nxt
		if #level == 0 then break end
	end
	for _, o in ipairs(level) do if o:IsA("ProximityPrompt") then base = o break end end
	local all = {}
	if base then
		local root = base.Parent
		for _ = 1, 6 do
			if not root or root == game then break end
			all = {}
			for _, d in ipairs(root:GetDescendants()) do
				if d:IsA("ProximityPrompt") and d.Name == base.Name and d.ActionText == base.ActionText then table.insert(all, d) end
			end
			if #all >= 2 or root == workspace then break end
			root = root.Parent
		end
		if #all == 0 then all = { base } end
	elseif deep then
		for _, d in ipairs(workspace:GetDescendants()) do
			if d:IsA("ProximityPrompt") and d.Name == id.Name and d.ActionText == id.Action then table.insert(all, d) end
		end
	end
	local on = {}
	for _, p in ipairs(all) do if p.Enabled and p:IsDescendantOf(workspace) and MV.Near(p) then table.insert(on, p) end end
	return on
end
-- your character is near this (the voting room and the map are in the same server: once you're moved onto the
-- map, the room's screens are far away). No character yet: counts as near
function MV.Near(x, radius)
	local char = LP.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then return true end
	local at = x
	if at and at:IsA("ProximityPrompt") then at = at.Parent end
	local pos
	if at and at:IsA("BasePart") then pos = at.Position
	elseif at and at:IsA("Attachment") then pos = at.WorldPosition
	elseif at and at:IsA("Model") then local okP, cf = pcall(function() return at:GetPivot() end) pos = okP and cf.Position or nil end
	if not pos then return true end
	return (pos - root.Position).Magnitude <= (radius or 250)
end
-- a button on screen, or a prompt that can be used
function MV.Live(x)
	if not x then return false end
	if x:IsA("ProximityPrompt") then return x.Enabled and x:IsDescendantOf(workspace) and MV.Near(x) end
	return VS.Shown(x)
end
-- press it: a button's click, or a prompt's E (held as long as it asks)
-- walk your character up to a prompt until it's in reach (the room's E only works up close). true once in reach
function MV.WalkTo(p)
	local char = LP.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local at = p.Parent
	local pos = at and ((at:IsA("BasePart") and at.Position) or (at:IsA("Attachment") and at.WorldPosition)) or nil
	if not (hum and root and pos) then return true end
	local reach = math.max(4, (tonumber(p.MaxActivationDistance) or 10) - 2)
	local function dist() return (pos - root.Position).Magnitude end
	if dist() <= reach then return true end
	MV.Why = "walking to the board"
	local t0 = os.clock()
	while Live.Alive and dist() > reach and os.clock() - t0 < 10 do
		-- the floor point in front of the board, on your side of it
		local flat = Vector3.new(pos.X, root.Position.Y, pos.Z)
		local dir = root.Position - flat
		local stand = dir.Magnitude > 0.1 and (flat + dir.Unit * math.min(reach * 0.5, 4)) or flat
		hum:MoveTo(stand)
		task.wait(0.3)
	end
	return dist() <= reach
end
function MV.Act(x)
	if x:IsA("ProximityPrompt") then
		if not MV.WalkTo(x) then Con.Log("INFO", "map vote: couldn't get close enough to the board - pressing E anyway") end
		if typeof(fireproximityprompt) == "function" and pcall(fireproximityprompt, x) then Perf.Sent() return true end
		local ok = pcall(function()
			x:InputHoldBegin()
			task.wait((tonumber(x.HoldDuration) or 0) + 0.05)
			x:InputHoldEnd()
		end)
		if ok then Perf.Sent() end
		return ok
	end
	return MV.Click(x)
end
-- one taught thing again: a button or a prompt
function MV.FindOne(id, deep, words)
	if type(id) == "table" then
		if id.Prompt then return MV.Prompts(id, deep)[1] end
		local b = AJ.FindButton(id)
		if b then return b end
	end
	return words and MV.ByWords(words) or nil
end
-- a button on screen by its words, whatever the counter or icon next to them: "changemaps" finds
-- "🔁 CHANGE MAPS [0/1]", "overridemap" finds "[VIP] OVERRIDE MAP"
function MV.ByWords(words)
	local pg = LP:FindFirstChildOfClass("PlayerGui")
	if not pg then return nil end
	local n = 0
	for _, d in ipairs(pg:GetDescendants()) do
		n += 1
		if n > 20000 then break end
		if d:IsA("GuiButton") and string.find(MV.Norm(AJ.TextOf(d)), words, 1, true) and VS.Shown(d) then return d end
	end
	return nil
end
-- "[1/4]" on a button: votes so far, and how many players
function MV.Count(b)
	local have, need = string.match(AJ.TextOf(b), "(%d+)%s*/%s*(%d+)")
	return tonumber(have), tonumber(need)
end
-- what you vote with in the voting room: the cards' Vote buttons, or the map screens' prompts
function MV.Voters(id, deep)
	if type(id) == "table" and id.Prompt then return MV.Prompts(id, deep) end
	return MV.Cards(id, deep)
end
-- the Vote buttons of the map cards on screen (the taught one and the ones like it next to it)
-- the taught button by its path only (cheap enough to look twice a second)
function MV.Quick(id)
	local first
	for _, o in ipairs(MV.Walk(id)) do
		if o:IsA("GuiButton") then
			if AJ.TextOf(o) == id.Text then return o end
			first = first or o
		end
	end
	return first
end
-- deep: also search the whole screen by its text (slow: only now and then)
function MV.Cards(id, deep)
	local base = MV.Quick(id) or (deep and AJ.FindButton(id)) or nil
	if not base then return {} end
	local name, all = base.Name, {}
	local root = base.Parent
	for _ = 1, 5 do
		if not root then break end
		all = {}
		for _, d in ipairs(root:GetDescendants()) do if d.Name == name and d:IsA("GuiButton") then table.insert(all, d) end end
		if #all >= 2 then break end
		root = root.Parent
	end
	if #all < 2 then all = { base } end
	local shown = {}
	for _, b in ipairs(all) do if VS.Shown(b) then table.insert(shown, b) end end
	return shown
end
-- the card a Vote button belongs to: the biggest frame around it that holds no other Vote button
function MV.CardOf(b, all)
	local card, cur = b, b.Parent
	for _ = 1, (#all >= 2 and 5 or 2) do   -- one card only: don't climb into the frame that holds every map
		if not cur or cur == workspace or cur:IsA("LayerCollector") then break end
		for _, o in ipairs(all) do if o ~= b and o:IsDescendantOf(cur) then return card end end
		card, cur = cur, cur.Parent
	end
	return card
end
function MV.Click(b)
	if App.PressMark then pcall(App.PressMark, b) end
	return AJ.Press(b)
end
-- the map is on a card: vote for it, then Ready
-- the room's board showing this map (the 4 boards: a map picture, its NAME in big letters, the difficulty,
-- VOTES: n), and the E prompt that votes for it. The name is drawn by a SurfaceGui on the board (in the world, or
-- in your PlayerGui pointed at the board). Only boards near you count. The E is the one CLOSEST to the board
-- with the name: the first E under a shared folder can be the next board's
function MV.PromptPos(p)
	local at = p.Parent
	if at and at:IsA("BasePart") then return at.Position end
	if at and at:IsA("Attachment") then return at.WorldPosition end
	if at and at:IsA("Model") then local ok, cf = pcall(function() return at:GetPivot() end) return ok and cf.Position or nil end
	return nil
end
function MV.Board(map)
	local want = App.Maps.Keys(map)
	if next(want) == nil then return nil end
	local boards, prompts = {}, {}
	for _, root in ipairs({ LP:FindFirstChildOfClass("PlayerGui"), workspace }) do
		if root then
			local n = 0
			for _, d in ipairs(root:GetDescendants()) do
				n += 1
				if n > 60000 then break end
				if d:IsA("ProximityPrompt") then
					if d.Enabled and root == workspace and MV.Near(d) then
						local pos = MV.PromptPos(d)
						if pos then table.insert(prompts, { P = d, Pos = pos }) end
					end
				elseif (d:IsA("TextLabel") or d:IsA("TextButton")) and want[MV.Norm((string.gsub(d.Text, "<[^>]+>", "")))] then
					local sg = d:FindFirstAncestorOfClass("SurfaceGui") or d:FindFirstAncestorOfClass("BillboardGui")
					local part = sg and (sg.Adornee or sg.Parent)
					if part and part:IsA("BasePart") and MV.Near(part) and not table.find(boards, part) then table.insert(boards, part) end
				end
			end
		end
	end
	if #boards == 0 then return nil end
	-- the room's vote prompts say so ("Vote"): when some do, only those
	local votes = {}
	for _, q in ipairs(prompts) do
		if string.find(MV.Norm(q.P.ActionText .. " " .. q.P.ObjectText), "vote", 1, true) then table.insert(votes, q) end
	end
	if #votes > 0 then prompts = votes end
	local best, bestPart, bestD = nil, boards[1], math.huge
	for _, part in ipairs(boards) do
		for _, q in ipairs(prompts) do
			local d = (q.Pos - part.Position).Magnitude
			if d < bestD then best, bestPart, bestD = q.P, part, d end
		end
	end
	if best then Con.Log("INFO", string.format("map vote: %s's board -> the E %.1f studs from it (%s)", map, bestD, best:GetFullName())) end
	return best, bestPart
end
-- a short glow on the board Wspr votes on, so you can see it
function MV.Glow(part)
	if not part then return end
	pcall(function()
		local h = Instance.new("Highlight")
		h.Adornee = part:FindFirstAncestorOfClass("Model") or part
		h.FillColor, h.OutlineColor = T.Accent, T.Accent
		h.FillTransparency, h.OutlineTransparency = 0.7, 0
		h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		h.Parent = workspace.CurrentCamera
		task.delay(1.4, function() h:Destroy() end)
	end)
end
-- the map is on a board / card: vote for it, then Ready
function MV.VoteFor(map, taught)
	local pick, part
	if taught.Vote then
		local all = MV.Voters(taught.Vote, true)
		for _, b in ipairs(all) do
			if MV.Has(b, map) or MV.Has(MV.CardOf(b, all), map) then pick = b break end
		end
	end
	if not pick then pick, part = MV.Board(map) end
	if not pick then
		if part then MV.Why = "found " .. map .. "'s board but no E to vote with - teach the vote (Map vote, Teach)" end
		return false
	end
	MV.Why = "voting for " .. map
	MV.Glow(part or (pick:IsA("ProximityPrompt") and pick.Parent or nil))
	MV.Act(pick)
	task.wait(0.8)
	local ready = MV.FindOne(taught.Ready, true, "ready")
	if MV.Live(ready) then MV.Act(ready) else ready = nil end
	MV.Voted = true
	MV.Why = "voted for " .. map .. (ready and " and pressed Ready" or "")
	Con.Log("INFO", "map vote: " .. MV.Why)
	Con.Event("info", "Map vote: " .. MV.Why)
	return true
end
-- type into the game's search box (its filter runs on the text changing, or on Enter)
function MV.Type(box, text)
	pcall(function() box:CaptureFocus() end)
	box.Text = text
	task.wait(0.15)
	pcall(function() box:ReleaseFocus(true) end)
end
function MV.FindBox(id)
	if type(id) == "table" then
		for _, o in ipairs(MV.Walk(id)) do if o:IsA("TextBox") then return o end end
	end
	-- not taught or renamed: the search box on screen (OVERRIDE MAP just opened it)
	local pg = LP:FindFirstChildOfClass("PlayerGui")
	for _, d in ipairs(pg and pg:GetDescendants() or {}) do if d:IsA("TextBox") and VS.Shown(d) then return d end end
	return nil
end
-- the map in the VIP list: a button on screen whose name or text is the map's name, exactly
function MV.FindPick(id, map)
	local roots = {}
	if type(id) == "table" and type(id.Path) == "table" then roots = MV.Walk(id, #id.Path - 1) end
	if #roots == 0 then roots = { LP:FindFirstChildOfClass("PlayerGui") } end
	for _, r in ipairs(roots) do
		for _, root in ipairs({ r, r.Parent }) do
			if root and root ~= game then
				for _, d in ipairs(root:GetDescendants()) do
					if d:IsA("GuiButton") and VS.Shown(d) and (App.Maps.Keys(map)[MV.Norm(d.Name)] or MV.Has(d, map)) then return d end
				end
			end
		end
	end
	return nil
end
-- VIP: OVERRIDE MAP, search it, pick it. true once it's picked (then it's on the left board)
function MV.Vip(map, taught)
	local c = MV.FindOne(taught.Choose, true, "overridemap")
	if not MV.Live(c) then return false, "OVERRIDE MAP isn't on screen" end
	MV.Why = "VIP: choosing " .. map
	MV.Act(c)
	task.wait(0.9)
	local box = MV.FindBox(taught.Search)
	if box then MV.Type(box, map) task.wait(0.9) end
	local p = MV.FindPick(taught.Pick, map)
	if not p then return false, map .. " isn't in the OVERRIDE MAP list" end
	MV.Click(p)
	task.wait(1.5)
	return true
end
-- VIP is used only while "I have VIP" is on (teaching OVERRIDE MAP switches it on; switched off, the normal way
-- is used even with OVERRIDE MAP taught). Without VIP the button may offer to buy it, so Wspr never presses it then
function MV.HasVip() return Cfg.MapVip == true end
-- which of the maps is on a board near you (the first one in the list that is): one look through the boards
function MV.OnBoards(maps, taught)
	if taught.Vote then
		local all = MV.Voters(taught.Vote, true)
		for _, map in ipairs(maps) do
			for _, b in ipairs(all) do if MV.Has(b, map) or MV.Has(MV.CardOf(b, all), map) then return map end end
		end
	end
	if #maps == 1 then return maps[1] end   -- the vote looks for its board itself
	local want, seen = {}, {}
	for _, m in ipairs(maps) do for k in pairs(App.Maps.Keys(m)) do want[k] = want[k] or m end end
	for _, root in ipairs({ LP:FindFirstChildOfClass("PlayerGui"), workspace }) do
		if root then
			local n = 0
			for _, d in ipairs(root:GetDescendants()) do
				n += 1
				if n > 60000 then break end
				if d:IsA("TextLabel") or d:IsA("TextButton") then
					local t = MV.Norm((string.gsub(d.Text, "<[^>]+>", "")))
					if want[t] and not seen[t] then
						local sg = d:FindFirstAncestorOfClass("SurfaceGui") or d:FindFirstAncestorOfClass("BillboardGui")
						local part = sg and (sg.Adornee or sg.Parent)
						if part and part:IsA("BasePart") and MV.Near(part) then seen[want[t]] = true end
					end
				end
			end
		end
	end
	for _, m in ipairs(maps) do if seen[m] then return m end end
	return nil
end
function MV.Run(maps, taught)
	if type(maps) ~= "table" then maps = { maps } end
	local map = maps[1]
	local on = MV.OnBoards(maps, taught)
	if on and #maps > 1 then Con.Log("INFO", "map vote: " .. on .. " is on the boards (one of your " .. #maps .. " maps)") end
	if on and MV.VoteFor(on, taught) then return end
	if MV.HasVip(taught) and not MV.TriedVip then
		MV.TriedVip = true
		local ok, why = MV.Vip(map, taught)
		if ok and MV.VoteFor(map, taught) then return end
		Con.Log("INFO", "map vote: VIP didn't work (" .. tostring(why or "it didn't show on a board") .. ")")
	end
	if MV.Rerolls < MV.MAX_REROLL then
		local b = MV.FindOne(taught.Change, true, "changemaps")
		-- with others in the match, new maps need everyone's vote: once Wspr's vote is in and they haven't
		-- voted, pressing again would only take it back
		local have, need = nil, nil
		if b then have, need = MV.Count(b) end
		if MV.Rerolls > 0 and need and need > 1 and have and have < need then
			MV.Voted = true
			MV.Why = MV.SayMaps(maps) .. " on the boards - new maps need everyone's vote (" .. have .. "/" .. need .. ")"
			Con.Event("warn", "Map vote: " .. MV.Why)
			return
		end
		if MV.Live(b) then
			MV.Rerolls += 1
			MV.Why = MV.SayMaps(maps) .. " on the boards - CHANGE MAPS (" .. MV.Rerolls .. ")"
			MV.SeenAt = os.clock()   -- still working on it: the 4-minute stop counts from the last new set
			MV.Act(b)
			task.wait(3)   -- the new boards come in
			return
		end
	end
	MV.Voted = true   -- nothing else to try: leave the vote to the players (auto-play won't start on another map)
	MV.Why = MV.SayMaps(maps) .. " on the boards" .. (MV.Rerolls > 0 and (" after " .. U.Plural(MV.Rerolls, "new set")) or "") .. " - not voting"
		.. (MV.Rerolls >= MV.MAX_REROLL and " (does the strategy's map name match the board's?)" or "")
	Con.Event("warn", "Map vote: " .. MV.Why)
end
-- the room's own signs, untaught: the MAP VOTING title, CHANGE MAPS, OVERRIDE MAP (a second's answer is reused)
function MV.RoomSigns()
	local now = os.clock()
	if MV.SignAt and now - MV.SignAt < 1 then return MV.SignWas end
	MV.SignAt = now
	local found = MV.ByWords("changemaps") or MV.ByWords("overridemap")
	if not found then
		local pg = LP:FindFirstChildOfClass("PlayerGui")
		local n = 0
		for _, d in ipairs(pg and pg:GetDescendants() or {}) do
			n += 1
			if n > 20000 then break end
			if d:IsA("TextLabel") and MV.Norm(d.Text) == "mapvoting" and VS.Shown(d) then found = d break end
		end
	end
	MV.SignWas = found ~= nil
	return MV.SignWas
end
-- you're in the voting room (joined a mode, the map isn't up yet): nothing in the match has started, so a replay
-- must not place anything. Known from the room's signs, or the taught vote's screens near you
function MV.ScreenUp()
	if Live.Lobby then return false end
	if MV.Up and not MV.Done then return true end
	local taught = MV.Taught()
	if taught and taught.Vote and #MV.Voters(taught.Vote, false) > 0 then return true end
	return MV.RoomSigns()
end
-- in the voting room and Wspr is (or will be) voting there: auto-play waits for the map
function MV.Pending()
	return (Cfg.MapVote or SR.OnceName() ~= nil) and MV.Up and not MV.Done and true or false
end
-- twice a second in a match
function MV.Step()
	if MV.Teaching then MV.TeachTick() return end
	if Live.Lobby or MV.Done or not (Cfg.MapVote or SR.OnceName()) then MV.Up = false return end   -- Play from the lobby always votes
	local taught = MV.Taught() or {}
	local deep = os.clock() - (MV.DeepAt or 0) > 4
	if deep then MV.DeepAt = os.clock() end
	local up = taught.Vote ~= nil and #MV.Voters(taught.Vote, deep) > 0
	if not up then up = MV.RoomSigns() end
	if not up then
		MV.Up = false
		if MV.Seen then
			MV.Done, MV.Why = true, MV.Voted and MV.Why or "left the voting room"
			-- the vote folded the window: bring it back for the match
			if MV.Min then MV.Min = nil if App.Minimized then App.Restore() end end
		elseif os.clock() - Live.Start > 120 then
			MV.Done, MV.Why = true, "no voting room this match"
		else
			MV.Why = "waiting for the voting room"
		end
		return
	end
	-- stuck in the voting room (a party that never votes): stop after 4 minutes so auto-play isn't held forever
	MV.SeenAt = MV.SeenAt or os.clock()
	if os.clock() - MV.SeenAt > 240 then
		MV.Done, MV.Up = true, false
		MV.Why = MV.Voted and MV.Why or "still in the voting room after 4 minutes - stopped"
		if MV.Min then MV.Min = nil if App.Minimized then App.Restore() end end
		return
	end
	MV.Seen, MV.Up = true, true
	local maps = MV.Targets()
	if #maps == 0 then MV.Why = "no map to pick: set a strategy that knows its map to Auto" return end
	-- watch it vote from the bar (Minimise while joining, on the Auto join page)
	if not MV.MinTried then
		MV.MinTried = true
		if Cfg.JoinMinimize ~= false and not App.Minimized and App.Root.Enabled and App.Holder.Visible then MV.Min = true App.Minimize() end
	end
	if MV.Busy or MV.Voted then return end
	MV.Busy = true
	task.spawn(function()
		local ok, err = pcall(MV.Run, maps, taught)
		MV.Busy = false
		if not ok then Con.Log("WARN", "map vote: " .. tostring(err)) MV.Voted = true MV.Why = "error - see the log" end
	end)
end
function MV.Status()
	if not Cfg.MapVote then return "Off." end
	local maps = MV.Targets()
	if #maps == 0 then return "No map to pick: set a strategy that knows its map to Auto." end
	local which = #maps == 1 and maps[1] or ("any of " .. table.concat(maps, ", ") .. " (the first one with VIP)")
	return (MV.Why and (MV.Why .. ".") or ("Votes for " .. which .. " in the next voting room.")) .. (MV.HasVip() and "  VIP: on." or "")
end

-- teaching: press each thing in the voting room while Wspr watches (Skip what you don't have)
function MV.StartTeach()
	if Live.Lobby then return false, "Join a mode first: the voting room comes after the teleport. Open this page there." end
	local st = {}
	for _, s in ipairs(MV.STAGES) do table.insert(st, { Key = s.Key, Say = s.Say, Box = s.Box }) end
	MV.Teaching = { Cur = 1, Stages = st, LastAct = os.clock() }
	MV.Why = "step 1 of " .. #st .. ": " .. st[1].Say
	if not App.Minimized then App.TeachMin = true App.Minimize() end
	return true
end
function MV.EndTeach()
	MV.Teaching = nil
	MV.Why = nil
	if App.TeachMin then
		App.TeachMin = nil
		if App.Minimized then App.Restore() end
	end
	pcall(App.Go, "Teach")
end
function MV.CancelTeach()
	if not MV.Teaching then return end
	MV.EndTeach()
	App.Flash("Stopped teaching the map vote. Nothing from this try was kept.", T.Sub)
end
function MV.Finish()
	local t = MV.Teaching
	local out = {}
	for _, st in ipairs(t.Stages) do if st.Id then out[st.Key] = st.Id end end
	if not out.Vote then
		MV.EndTeach()
		App.Flash("Didn't get the Vote button, so nothing was kept. Press Teach and try again.", T.Warn)
		return
	end
	Cfg.MapScreen = out
	Store.Save()
	pcall(Store.Flush)
	local n = 0
	for _ in pairs(out) do n += 1 end
	Con.Log("INFO", "map vote: learned the voting room (" .. n .. " of " .. #t.Stages .. " buttons)")
	MV.EndTeach()
	if out.Choose and not Cfg.MapVip then App.SetOption("MapVip", true) end   -- you pressed OVERRIDE MAP: you have VIP
	App.Flash("Learned the map vote" .. (out.Choose and " with VIP choose (I have VIP is on)" or "") .. ". Switch on Vote for its map on the Strategy page.", T.Good)
end
function MV.Advance()
	local t = MV.Teaching
	t.Cur += 1
	t.LastAct = os.clock()
	-- no VIP: the search box and the list come with it
	if t.Stages[2].Skipped and t.Cur <= 4 then
		while t.Cur <= 4 do t.Stages[t.Cur].Skipped = true t.Cur += 1 end
	end
	if t.Cur > #t.Stages then MV.Finish() end
end
function MV.SkipStage()
	local t = MV.Teaching
	if not t or t.Cur > #t.Stages then return end
	t.Stages[t.Cur].Skipped = true
	MV.Advance()
end
function MV.OnClick(pos)
	local t = MV.Teaching
	if not t or t.Cur > #t.Stages then return end
	if App.OverWspr and App.OverWspr(pos) then return end
	local st = t.Stages[t.Cur]
	local hit
	if st.Box then
		local pg = LP:FindFirstChildOfClass("PlayerGui")
		local ok, list = pcall(function() return pg:GetGuiObjectsAtPosition(pos.X, pos.Y) end)
		for _, o in ipairs(ok and list or {}) do
			if o:IsA("TextBox") then hit = o break end
		end
	else
		hit = AJ.ButtonAt(pos)
	end
	if not hit then return end
	local now = os.clock()
	if t.LastHit == hit and now - (t.LastClick or 0) < 0.5 then return end
	local id = AJ.ButtonId(hit)
	if not id then return end
	t.LastHit, t.LastClick = hit, now
	st.Id = id
	Con.Log("INFO", "map vote: " .. st.Key .. " is " .. AJ.Short(id.Text) .. " (" .. table.concat(id.Path, ".") .. ")")
	MV.Advance()
end
function MV.OnPrompt(p)
	local t = MV.Teaching
	if not t or t.Cur > #t.Stages then return end
	local st = t.Stages[t.Cur]
	if st.Box or st.Key == "Pick" or st.Key == "Choose" then return end
	local id = MV.PromptId(p)
	if not id then return end
	t.LastHit, t.LastClick = p, os.clock()
	st.Id = id
	Con.Log("INFO", "map vote: " .. st.Key .. " is " .. id.Text .. " (workspace." .. table.concat(id.Path, ".") .. ")")
	MV.Advance()
end
function MV.TeachTick()
	local t = MV.Teaching
	local left = math.ceil(120 - (os.clock() - t.LastAct))
	if left <= 0 then
		MV.EndTeach()
		App.Flash("Teaching stopped: nothing pressed for two minutes. Press Teach to start again.", T.Warn)
		return
	end
	if t.Cur <= #t.Stages then MV.Why = "step " .. t.Cur .. "/" .. #t.Stages .. ": " .. t.Stages[t.Cur].Say .. " (" .. left .. "s)" end
end
end

--// ----------------------------------------------------------
--// MATCH END  (the result screen: save the battle, then RETURN TO LOBBY)
--// ----------------------------------------------------------
-- A lobby button on screen counts only on an end screen: a result word (Victory, Defeat, Game over...), words
-- around it that only an end screen has (rewards, waves survived...), a parent named like one, or the base at 0.
-- So the lobby button of a settings menu you opened mid-match is never pressed. Then the battle log is saved,
-- the replay stops, and with "Back to lobby after the match" on Wspr presses it after 5s, so auto join goes again
App.End = {
	LOBBY = { "returntolobby", "backtolobby", "returntothelobby", "backtothelobby", "gotolobby", "lobby" },
	NAMES = { "result", "gameover", "victory", "defeat", "reward", "summary", "complete", "endscreen", "endgame", "gameend", "matchend", "matchover", "finish", "postgame" },
	WORDS = { "victory", "defeat", "gameover", "youwin", "youwon", "youlose", "youlost", "missionfailed", "missioncomplete", "matchcomplete", "triumph", "rewards", "wavessurvived", "wavesurvived", "wavesreached", "wavereached", "timeplayed", "matchsummary" },
	WAIT = 5, TRIES = 5,
}
do
	local E = App.End
	-- the game's lobby button, when one is on screen (one look through your screen: "return to lobby" first)
	function E.Button()
		local pg = LP:FindFirstChildOfClass("PlayerGui")
		if not pg then return nil end
		local best, rank, n = nil, math.huge, 0
		for _, d in ipairs(pg:GetDescendants()) do
			n += 1
			if n > 20000 then break end
			if d:IsA("GuiButton") then
				local t = App.MV.Norm(AJ.TextOf(d))
				if string.find(t, "lobby", 1, true) then
					for i, w in ipairs(E.LOBBY) do
						if i < rank and string.find(t, w, 1, true) and VS.Shown(d) then best, rank = d, i break end
					end
				end
			end
		end
		return best
	end
	-- the button is on an end screen: a parent named like one, or end-screen words in the same panel
	function E.OnEndScreen(b)
		local o, top = b.Parent, nil
		while o and not o:IsA("LayerCollector") and not o:IsA("PlayerGui") do
			local n = App.MV.Norm(o.Name)
			for _, k in ipairs(E.NAMES) do if string.find(n, k, 1, true) then return true, "panel " .. o.Name end end
			top = o
			o = o.Parent
		end
		if not top then return false end
		local n = 0
		for _, d in ipairs(top:GetDescendants()) do
			n += 1
			if n > 4000 then break end
			if d:IsA("TextLabel") and d.Text ~= "" and VS.Shown(d) then
				local t = App.MV.Norm(d.ContentText ~= "" and d.ContentText or d.Text)
				for _, k in ipairs(E.WORDS) do if string.find(t, k, 1, true) then return true, "\"" .. string.sub(d.ContentText ~= "" and d.ContentText or d.Text, 1, 30) .. "\"" end end
			end
		end
		return false
	end
	function E.Reset()
		E.SeenAt, E.Why, E.Pressed, E.Tries, E.Told, E.GoneAt, E.TeleAt, E.ToldAgain = nil, nil, nil, nil, nil, nil, nil, nil
	end
	-- once a second in a match (from App.Tick)
	function E.Step()
		local now = os.clock()
		if now - (E.CheckAt or 0) < 1 then return end
		E.CheckAt = now
		if App.MV.Pending() or App.MV.ScreenUp() then return end   -- the voting room isn't the end
		local b = E.Button()
		if not b then
			if E.Pressed then
				-- pressed and the button went: the teleport to the lobby is on its way
				E.GoneAt = E.GoneAt or now
				E.Why = "going back to the lobby..."
				if now - E.GoneAt > 30 then E.Reset() end   -- no teleport after all (a new match here?): start over
			elseif E.SeenAt then
				E.Reset()
			end
			return
		end
		E.GoneAt = nil
		if not E.SeenAt then
			local res = BL.FindResult()
			local hp = App.Data and tonumber(App.Data.Hp)
			local over, sign = res ~= nil, res
			if not over then over, sign = E.OnEndScreen(b) end
			if not over and hp and hp <= 0 then over, sign = true, "base at 0" end
			if not over then
				if E.Odd ~= b then
					E.Odd = b
					Con.Log("INFO", "match end: a lobby button is on screen (" .. b:GetFullName() .. ") but nothing says the match is over - not pressing it")
				end
				return
			end
			E.SeenAt, E.Tries = now, 0
			Con.Event("info", "The match is over (" .. tostring(sign) .. ")" .. (Cfg.AutoLobby and " - back to the lobby in " .. E.WAIT .. "s" or ""))
			Con.Log("INFO", "match end: " .. tostring(sign) .. ", lobby button " .. b:GetFullName())
			if BL.R and res and not BL.R.Rec.Result then
				BL.R.Rec.Result = res
				BL.R.Rev += 1
			end
			pcall(BL.SaveNow)
			if SR.Playing() then pcall(SR.Halt) end
			U.Safe("farm count", App.FarmMatchOver, res or (sign == "base at 0" and "lost" or nil))
		end
		if not Cfg.AutoLobby then
			E.Why = "match over (Back to lobby is off)"
			return
		end
		local left = E.WAIT - (now - E.SeenAt)
		if left > 0 then
			E.Why = "back to the lobby in " .. math.ceil(left) .. "s"
			return
		end
		if E.Tries >= E.TRIES then
			-- the button doesn't take Wspr's press: go the way Settings' Go to lobby goes (a teleport to the lobby)
			if not E.Told then
				E.Told = true
				Con.Event("warn", "Back to lobby: " .. AJ.TextOf(b) .. " didn't take Wspr's press - teleporting to the lobby instead")
				App.GoLobby(AJ.TextOf(b) .. " didn't take the press")
				E.TeleAt = now
			end
			E.Why = now - (E.TeleAt or now) < 30 and "teleporting to the lobby..." or ("couldn't leave: press " .. AJ.TextOf(b) .. " yourself")
			if now - (E.TeleAt or now) >= 30 and not E.ToldAgain then
				E.ToldAgain = true
				App.Flash("Couldn't leave the match: press " .. AJ.TextOf(b) .. " yourself.", T.Warn)
			end
			return
		end
		if now - (E.Pressed or -math.huge) < 4 then return end
		E.Tries += 1
		E.Pressed = now
		E.Why = "pressing " .. AJ.TextOf(b) .. (E.Tries > 1 and (" (try " .. E.Tries .. ")") or "")
		if E.Tries == 1 then App.Flash("Match over: back to the lobby", T.Good) end
		pcall(BL.SaveNow)
		pcall(Store.Flush)
		task.spawn(App.MV.Click, b)
	end
end

--// ----------------------------------------------------------
--// EQUIP  (the strategy's towers into your loadout, in the lobby)
--// ----------------------------------------------------------
-- Two ways. The inventory, untaught: the backpack button opens INVENTORY, the Towers tab, the Search box takes
-- the tower's name, and the Equip button under its card puts it in (Unequip, in red, takes one out to make room).
-- Or a call learned once from you (faster, no window): press Learn, then equip any tower by hand. The call that
-- carried that tower's name just before it showed up in your loadout is kept (Cfg.EquipCall), with the tower (and
-- its slot, when the call names one) left open; one that took a tower out first is kept too (Cfg.UnequipCall).
-- Before the farm or Play joins, the missing towers go in, in the place of towers none of the strategies uses
App.EQ = { TEACH_SECS = 90 }
do
	local EQ, MV = App.EQ, App.MV
	function EQ.Learned() return type(Cfg.EquipCall) == "table" and type(Cfg.EquipCall.Remote) == "string" end
	-- slot -> tower name (false: empty), when the game keeps the slots on you (LoadoutSlot1..n)
	function EQ.Slots()
		local slots, n = {}, 0
		for k, v in pairs(LP:GetAttributes()) do
			local i = tonumber(string.match(k, "^LoadoutSlot(%d+)$"))
			if i then
				slots[i] = (type(v) == "string" and v ~= "") and v or false
				n = math.max(n, i)
			end
		end
		return n > 0 and slots or nil, n
	end
	function EQ.SlotOf(name, slots)
		slots = slots or EQ.Slots()
		if not slots then return nil end
		for i, v in pairs(slots) do if v and AR.Key(v) == AR.Key(name) then return i end end
		return nil
	end
	function EQ.Has(name)
		local key = AR.Key(name)
		for _, n in ipairs(AR.Loadout) do if AR.Key(n) == key then return true end end
		return false
	end
	-- a value of the call, as JSON, with the tower (and its slot) left open
	function EQ.Tpl(v, name, slot, depth)
		depth = depth or 0
		if type(v) == "string" and AR.Key(v) == AR.Key(name) then return { t = "eqtower" } end
		if type(v) == "number" and slot then
			if v == slot then return { t = "eqslot", o = 0 } end
			if v >= 1 and v == slot - 1 then return { t = "eqslot", o = -1 } end
		end
		if type(v) == "table" then
			if depth >= 4 then return nil end
			local out = {}
			for k, x in pairs(v) do
				local ek, ex = AJ.Enc(k, depth + 1), EQ.Tpl(x, name, slot, depth + 1)
				if not (ek and ex) then return nil end
				table.insert(out, { ek, ex })
			end
			return { t = "tbl", k = out }
		end
		return AJ.Enc(v, depth)
	end
	function EQ.Dec(e, name, slot)
		if type(e) ~= "table" then return nil end
		if e.t == "eqtower" then return name end
		if e.t == "eqslot" then return slot and (slot + (tonumber(e.o) or 0)) or nil end
		if e.t == "tbl" then
			local out = {}
			for _, kv in ipairs(e.k or {}) do
				local k = AJ.Dec(kv[1])
				if k ~= nil then out[k] = EQ.Dec(kv[2], name, slot) end
			end
			return out
		end
		return AJ.Dec(e)
	end
	function EQ.Send(c, name, slot)
		local remote = AJ.FindRemote(c.Remote)
		if not remote then return false, "the game's remote " .. tostring(c.Remote) .. " isn't there any more - learn it again" end
		if c.Slot and not slot then return false, "no slot to put it in" end
		local args = { n = tonumber(c.N) or 0 }
		for i = 1, args.n do args[i] = EQ.Dec(type(c.Args) == "table" and (c.Args[i] or c.Args[tostring(i)]) or nil, name, slot) end
		local ok, err = pcall(function()
			if c.Method == "InvokeServer" then remote:InvokeServer(table.unpack(args, 1, args.n)) else remote:FireServer(table.unpack(args, 1, args.n)) end
		end)
		if ok then Perf.Sent() end
		return ok, err
	end
	-- learning ------------------------------------------------------------
	function EQ.StartTeach()
		if not Live.Lobby then return false, "Learn this in the lobby (that's where you equip towers)" end
		if not AR.Hooked() then return false, "learning needs the remote hook, and this executor doesn't have one" end
		AR.ScanLoadout()
		if not EQ.Readable() then return false, "the lobby keeps your loadout inside the inventory, so there's no call to learn here. You don't need it: Wspr equips through your inventory" end
		local before = {}
		for _, n in ipairs(AR.Loadout) do before[AR.Key(n)] = n end
		for _, n in ipairs(Cfg.LoadoutExtra or {}) do before[AR.Key(n)] = nil end   -- names you added by hand aren't equipped
		EQ.Teaching = { Started = os.clock(), Calls = {}, Before = before, Slots = EQ.Slots() }
		G.WsprEquipTeach = true
		EQ.Why = "equip any tower by hand now (" .. EQ.TEACH_SECS .. "s)"
		Con.Log("INFO", "equip: watching for a tower you equip")
		return true
	end
	function EQ.StopTeach(why)
		EQ.Teaching = nil
		G.WsprEquipTeach = nil
		EQ.Why = why
	end
	function EQ.OnCall(remote, method, args)
		local t = EQ.Teaching
		if not t or #t.Calls > 300 then return end
		local copy = { n = args.n or #args }
		for i = 1, copy.n do copy[i] = args[i] end
		table.insert(t.Calls, { Remote = remote, Method = method, Args = copy, T = os.clock(), Strs = AJ.Strings(copy) })
	end
	-- the latest call that carried this tower's name
	function EQ.CallWith(t, name)
		local key = AR.Key(name)
		for i = #t.Calls, 1, -1 do
			local c = t.Calls[i]
			for _, str in ipairs(c.Strs) do if AR.Key(str) == key then return c end end
		end
		return nil
	end
	function EQ.Keep(c, name, slot)
		local enc = {}
		for i = 1, c.Args.n do
			local e = EQ.Tpl(c.Args[i], name, slot)
			if e == nil and c.Args[i] ~= nil then return nil end
			enc[i] = e or { t = "nil" }
		end
		local okJ, js = pcall(function() return S.HttpService:JSONEncode(enc) end)
		if not okJ then return nil end
		return { Remote = c.Remote:GetFullName(), Name = c.Remote.Name, Method = c.Method, N = c.Args.n, Args = enc, Slot = string.find(js, "eqslot", 1, true) ~= nil }
	end
	-- twice a second in the lobby while learning: a tower that went in (or came out) of your loadout
	function EQ.TeachTick()
		local t = EQ.Teaching
		if not t then return end
		local now = os.clock()
		local left = math.ceil(EQ.TEACH_SECS - (now - t.Started))
		if left <= 0 then
			EQ.StopTeach("nothing was equipped - press Learn and try again")
			App.Flash("Equip: nothing was equipped in " .. EQ.TEACH_SECS .. "s. Press Learn and try again.", T.Warn)
			return
		end
		EQ.Why = "equip any tower by hand now (" .. left .. "s)"
		if now - (t.ScanAt or 0) < 1 then return end
		t.ScanAt = now
		AR.ScanLoadout()
		local nowSet, added = {}, nil
		for _, n in ipairs(AR.Loadout) do
			nowSet[AR.Key(n)] = true
			if not added and not t.Before[AR.Key(n)] and not table.find(Cfg.LoadoutExtra or {}, n) then added = n end
		end
		if not t.Removed then
			for k, n in pairs(t.Before) do
				if not nowSet[k] then
					-- taken out first, to make room: that call is learned too
					t.Removed = n
					local c = EQ.CallWith(t, n)
					if c then t.UnCall, t.Unequip = c, EQ.Keep(c, n, EQ.SlotOf(n, t.Slots)) end
					break
				end
			end
		end
		if not added then return end
		local c = EQ.CallWith(t, added)
		if not c then
			EQ.StopTeach("saw " .. added .. " go in, but no call to the game carried its name")
			App.Flash("Equip: " .. added .. " went in, but Wspr didn't see a call with its name, so it can't equip towers in this game.", T.Warn)
			return
		end
		local keep = EQ.Keep(c, added, EQ.SlotOf(added))
		if not keep then
			EQ.StopTeach("couldn't save the call - try again")
			return
		end
		Cfg.EquipCall = keep
		Cfg.UnequipCall = (t.Unequip and t.UnCall ~= c) and t.Unequip or false
		Store.Save()
		pcall(Store.Flush)
		Con.Log("INFO", "equip: learned " .. keep.Remote .. " (" .. keep.Method .. ", " .. keep.N .. " args" .. (keep.Slot and ", with the slot" or "") .. ")"
			.. (Cfg.UnequipCall and (", and taking a tower out with " .. Cfg.UnequipCall.Remote) or ""))
		EQ.StopTeach(nil)
		App.Flash("Learned equipping (" .. keep.Name .. "). Auto and Play now equip a strategy's missing towers first.", T.Good)
	end
	-- the inventory window ----------------------------------------------------
	EQ.OPEN = { "inventory", "backpack", "bag" }
	-- the INVENTORY window when it's open: its ScreenGui
	-- a GuiObject's middle is on the screen (a window can slide away instead of hiding)
	function EQ.OnScreen(g)
		local vp = App.Root.AbsoluteSize
		local c = g.AbsolutePosition + g.AbsoluteSize / 2
		return c.X >= 0 and c.Y >= -60 and c.X <= vp.X and c.Y <= vp.Y
	end
	-- an object again by its path from PlayerGui (the first shown one of that name at the end)
	function EQ.ByPath(path)
		local level = { LP:FindFirstChildOfClass("PlayerGui") }
		for _, name in ipairs(path) do
			local nxt = {}
			for _, inst in ipairs(level) do
				for _, c in ipairs(inst:GetChildren()) do if c.Name == name then table.insert(nxt, c) end end
			end
			level = nxt
			if #level == 0 then return nil end
		end
		for _, o in ipairs(level) do if o:IsA("GuiObject") and VS.Shown(o) then return o end end
		return level[1]
	end
	-- the game's big windows on screen now (more than half the screen each way), to see which one a click opened
	function EQ.BigWindows()
		local pg = LP:FindFirstChildOfClass("PlayerGui")
		local out = {}
		if not pg then return out end
		local vp = App.Root.AbsoluteSize
		for _, sg in ipairs(pg:GetChildren()) do
			if sg:IsA("LayerCollector") and sg.Enabled then
				local n = 0
				for _, d in ipairs(sg:GetDescendants()) do
					n += 1
					if n > 60000 then break end
					if d:IsA("GuiObject") and d.Visible and d.AbsoluteSize.X > vp.X * 0.45 and d.AbsoluteSize.Y > vp.Y * 0.45 and VS.Shown(d) and EQ.OnScreen(d) then out[d] = true end
				end
			end
		end
		return out
	end
	-- the biggest one that wasn't there before
	function EQ.NewWindow(before)
		local best, area = nil, 0
		for g in pairs(EQ.BigWindows()) do
			if not before[g] then
				local a = g.AbsoluteSize.X * g.AbsoluteSize.Y
				if a > area or (a == area and best and best:IsDescendantOf(g)) then best, area = g, a end
			end
		end
		return best
	end
	-- the inventory window when it's open (its ScreenGui): the window you taught, else its words on screen
	-- (INVENTORY, Current loadout, or a Search box with Equip / Unequip buttons), looked for in every screen of the game
	function EQ.InvRoot()
		local pg = LP:FindFirstChildOfClass("PlayerGui")
		if not pg then return nil end
		local id = Cfg.InvOpen
		if type(id) == "table" and type(id.Win) == "table" then
			local w = EQ.ByPath(id.Win)
			if w and w:IsA("GuiObject") and VS.Shown(w) and EQ.OnScreen(w) then return w:FindFirstAncestorOfClass("LayerCollector") or w end
			return nil
		end
		for _, sg in ipairs(pg:GetChildren()) do
			if sg:IsA("LayerCollector") and sg.Enabled then
				local n, search, equip = 0, false, false
				for _, d in ipairs(sg:GetDescendants()) do
					n += 1
					if n > 60000 then break end
					if d:IsA("TextLabel") or d:IsA("TextButton") then
						local t = MV.Norm(string.gsub(d.ContentText ~= "" and d.ContentText or d.Text, "<[^>]+>", ""))
						if (t == "inventory" or t == "currentloadout") and VS.Shown(d) and EQ.OnScreen(d) then return sg end
						if (t == "equip" or t == "unequip") and not equip and VS.Shown(d) and EQ.OnScreen(d) then equip = true end
					elseif d:IsA("TextBox") and not search and string.find(string.lower(d.PlaceholderText), "search", 1, true) and VS.Shown(d) and EQ.OnScreen(d) then
						search = true
					end
					if search and equip then return sg end
				end
			end
		end
		return nil
	end
	-- the backpack button: named like it (or sitting in a frame that is), or saying it
	function EQ.OpenButton()
		local pg = LP:FindFirstChildOfClass("PlayerGui")
		if not pg then return nil end
		local n = 0
		for _, d in ipairs(pg:GetDescendants()) do
			n += 1
			if n > 80000 then break end
			if d:IsA("GuiButton") and VS.Shown(d) then
				local nm, pn, tx = MV.Norm(d.Name), d.Parent and MV.Norm(d.Parent.Name) or "", MV.Norm(AJ.TextOf(d))
				for _, w in ipairs(EQ.OPEN) do
					if string.find(nm, w, 1, true) or tx == w or (pn ~= "" and string.find(pn, w, 1, true) and #tx < 12) then return d end
				end
			end
		end
		return nil
	end
	-- a shown button in the window whose words are exactly these ("towers", "equip", "unequip")
	function EQ.ButtonSaying(root, words)
		local n = 0
		for _, d in ipairs(root:GetDescendants()) do
			n += 1
			if n > 80000 then break end
			if d:IsA("GuiButton") and MV.Norm(AJ.TextOf(d)) == words and VS.Shown(d) then return d end
		end
		return nil
	end
	function EQ.Search(root, text)
		local box
		local n = 0
		for _, d in ipairs(root:GetDescendants()) do
			n += 1
			if n > 80000 then break end
			if d:IsA("TextBox") and VS.Shown(d) then
				if string.find(string.lower(d.PlaceholderText), "search", 1, true) then box = d break end
				box = box or d
			end
		end
		if not box then return false end
		MV.Type(box, text)
		task.wait(1)   -- the list filters
		return true
	end
	-- the Equip / Unequip button under a tower's card: the one nearest below its name. The button, and true when
	-- it says Unequip (the tower is in your loadout already)
	-- the words a label shows (rich text tags out)
	function EQ.Plain(d)
		local t = d.ContentText ~= "" and d.ContentText or d.Text
		return (string.gsub(t, "<[^>]+>", ""))
	end
	-- every Equip / Unequip on screen: the word (At, where it is) and what to press for it (B). The word's own
	-- button when it has one; a button around it only when that's about the word's size (the card itself can be a
	-- button: pressing it opens the tower, not Equip), else the word itself (pressed where it is on screen)
	function EQ.Targets(root)
		local out = {}
		local n = 0
		for _, d in ipairs(root:GetDescendants()) do
			n += 1
			if n > 80000 then break end
			if (d:IsA("TextLabel") or d:IsA("TextButton")) and VS.Shown(d) then
				local t = MV.Norm(EQ.Plain(d))
				if t == "equip" or t == "unequip" then
					local b = d:IsA("GuiButton") and d or nil
					if not b then
						local up = d:FindFirstAncestorWhichIsA("GuiButton")
						if up and up.AbsoluteSize.Y <= d.AbsoluteSize.Y * 3 + 24 and up.AbsoluteSize.X <= d.AbsoluteSize.X * 4 + 60 then b = up end
					end
					table.insert(out, { B = b or d, At = d, Un = t == "unequip" })
				end
			end
		end
		return out
	end
	-- the labels showing this tower's name
	function EQ.NameLabels(root, name)
		local want = MV.Norm(name)
		local out = {}
		local n = 0
		for _, d in ipairs(root:GetDescendants()) do
			n += 1
			if n > 80000 then break end
			if (d:IsA("TextLabel") or d:IsA("TextButton")) and MV.Norm(EQ.Plain(d)) == want and VS.Shown(d) then table.insert(out, d) end
		end
		return out
	end
	-- the Equip / Unequip under a tower's card: the one nearest below (or beside) its name. What to press, whether
	-- it says Unequip (in your loadout already), and how many names / buttons were seen (for the console)
	function EQ.CardButton(root, name)
		local labels, targets = EQ.NameLabels(root, name), EQ.Targets(root)
		local best, bestD = nil, math.huge
		for _, l in ipairs(labels) do
			local lc = l.AbsolutePosition + l.AbsoluteSize / 2
			for _, tg in ipairs(targets) do
				local bc = tg.At.AbsolutePosition + tg.At.AbsoluteSize / 2
				if bc.Y >= lc.Y - 8 then
					local d = (bc - lc).Magnitude
					if d < bestD then best, bestD = tg, d end
				end
			end
		end
		if not best then return nil, nil, #labels, #targets end
		return best.B, best.Un, #labels, #targets
	end
	-- open the inventory on its Towers tab (yours or Wspr's press). The window's ScreenGui, and whether Wspr opened it
	-- teaching the button that opens the inventory (your loadout in the lobby): the next thing you click
	function EQ.TeachOpen()
		if not Live.Lobby then return false, "teach this in the lobby" end
		if EQ.InvRoot() then return false, "close the inventory first, then press Teach" end
		EQ.OpenTeaching = { Started = os.clock(), Before = EQ.BigWindows(), BeforeAt = os.clock() }
		EQ.OpenFolded = false
		if not App.Minimized and App.Root.Enabled and App.Holder.Visible then App.Minimize() EQ.OpenFolded = true end
		return true
	end
	function EQ.EndOpenTeach(msg, col)
		EQ.OpenTeaching = nil
		if EQ.OpenFolded and App.Minimized then App.Restore() end
		EQ.OpenFolded = false
		if msg then App.Flash(msg, col or T.Sub) end
		pcall(App.PageUpdate.Strategy)
	end
	-- what's under the mouse: the game's button, else the topmost thing of the game's there (the loadout bar
	-- can be a picture that opens the inventory)
	function EQ.ThingAt(pos)
		local b = AJ.ButtonAt(pos)
		if b then return b end
		local pg = LP:FindFirstChildOfClass("PlayerGui")
		local ok, list = pcall(function() return pg:GetGuiObjectsAtPosition(pos.X, pos.Y) end)
		for _, o in ipairs(ok and list or {}) do if o:IsA("GuiObject") and VS.Shown(o) then return o end end
		return nil
	end
	function EQ.OnOpenClick(pos)
		local t = EQ.OpenTeaching
		if not t or t.Id then return end
		if App.OverWspr and App.OverWspr(pos) then return end
		local hit = EQ.ThingAt(pos)
		local id = hit and AJ.ButtonId(hit)
		if not id then return end
		id.Button = hit:IsA("GuiButton")
		t.Id, t.At = id, os.clock()
		Con.Log("INFO", "equip: the inventory opens with " .. (id.Text ~= "" and AJ.Short(id.Text) or hit.ClassName) .. " (" .. table.concat(id.Path, ".") .. ")")
	end
	-- twice a second while teaching: saved once the inventory shows up after your click
	function EQ.OpenTick()
		local t = EQ.OpenTeaching
		if not t then return end
		if not t.Id then
			if os.clock() - t.Started > 60 then EQ.EndOpenTeach("Nothing clicked in a minute: press Teach and try again.", T.Warn) return end
			-- what's on screen before your click, kept fresh (so the window your click opens stands out)
			if os.clock() - (t.BeforeAt or 0) > 1 then t.Before, t.BeforeAt = EQ.BigWindows(), os.clock() end
			return
		end
		-- your click opened a big window (the inventory): learned, with that window, so Wspr knows when it's open
		local win = EQ.NewWindow(t.Before or {})
		local words = not win and EQ.InvRoot()
		if win or words then
			local id = t.Id
			if win then
				local wid = AJ.ButtonId(win)
				id.Win = wid and wid.Path or nil
				Con.Log("INFO", "equip: the inventory window is " .. (wid and table.concat(wid.Path, ".") or win:GetFullName()))
			end
			Cfg.InvOpen = id
			Store.Save()
			pcall(Store.Flush)
			EQ.EndOpenTeach("Learned how to open your inventory. Wspr presses it to equip towers (you can close the inventory now).", T.Good)
		elseif os.clock() - t.At > 4 then
			-- that click didn't open it: wait for the next one
			Con.Log("INFO", "equip: that didn't open the inventory - waiting for the next click")
			t.Id, t.At = nil, nil
			t.Started = os.clock()
			t.Note = "That click didn't open the inventory - try again."
			App.Flash("That click didn't open the inventory: click your loadout (or whatever opens it)", T.Warn)
		end
	end
	-- the taught opener again, by its path (a button, or the picture you clicked)
	function EQ.Opener()
		local id = Cfg.InvOpen
		if type(id) ~= "table" or type(id.Path) ~= "table" then return nil end
		if id.Button ~= false then
			local b = AJ.FindButton(id)
			if b then return b end
		end
		return EQ.ByPath(id.Path)
	end
	function EQ.Open()
		local root = EQ.InvRoot()
		local opened = false
		if not root then
			local b = EQ.Opener() or EQ.OpenButton()
			if b then
				MV.Click(b)
				opened = true
				for _ = 1, 8 do
					task.wait(0.4)
					root = EQ.InvRoot()
					if root then break end
				end
			end
			if not root then
				App.Flash("Open your inventory: Wspr equips the strategy's towers there. Teach it the button once (Strategy page, Inventory button) and it opens it itself.", T.Accent)
				EQ.Why = "waiting for you to open the inventory"
				for _ = 1, 40 do
					task.wait(0.5)
					root = EQ.InvRoot()
					if root then break end
				end
			end
		end
		if not root then return nil end
		local tab = EQ.ButtonSaying(root, "towers")
		if tab then MV.Click(tab) task.wait(0.5) end
		return root, opened
	end
	function EQ.Close(root, opened)
		EQ.Search(root, "")
		if not opened then return end
		local n = 0
		for _, d in ipairs(root:GetDescendants()) do
			n += 1
			if n > 80000 then break end
			if d:IsA("GuiButton") and VS.Shown(d) then
				local nm, tx = MV.Norm(d.Name), MV.Norm(AJ.TextOf(d))
				if string.find(nm, "close", 1, true) or string.find(nm, "exit", 1, true) or tx == "x" or tx == "close" then MV.Click(d) task.wait(0.4) return end
			end
		end
		if EQ.InvRoot() then
			local b = EQ.Opener() or EQ.OpenButton()   -- the opener again closes it
			if b then MV.Click(b) end
		end
	end
	-- labels that are never a tower's name on a card
	EQ.NOT_NAMES = { equip = true, unequip = true, pvp = true, xpvp = true, featured = true, event = true, beginner = true, intermediate = true,
		advanced = true, nightmare = true, towers = true, includeunowned = true, currentloadout = true, inventory = true, search = true }
	-- your loadout, read off the window: the cards whose button says Unequip, by the name just above it
	function EQ.InvLoadout(root)
		EQ.Search(root, "")
		local labels, uns = {}, {}
		local n = 0
		for _, d in ipairs(root:GetDescendants()) do
			n += 1
			if n > 80000 then break end
			if d:IsA("TextLabel") and VS.Shown(d) then
				local t = MV.Norm(EQ.Plain(d))
				if #t > 1 and not EQ.NOT_NAMES[t] then table.insert(labels, d) end
			end
		end
		for _, tg in ipairs(EQ.Targets(root)) do if tg.Un then table.insert(uns, tg.At) end end
		local out = {}
		for _, b in ipairs(uns) do
			local bc = b.AbsolutePosition + b.AbsoluteSize / 2
			local best, bestD = nil, math.huge
			for _, l in ipairs(labels) do
				local lc = l.AbsolutePosition + l.AbsoluteSize / 2
				if lc.Y < bc.Y and math.abs(lc.X - bc.X) < math.max(b.AbsoluteSize.X, 40) then
					local dd = (bc - lc).Magnitude
					if dd < bestD then best, bestD = l, dd end
				end
			end
			if best and not table.find(out, EQ.Plain(best)) then table.insert(out, EQ.Plain(best)) end
		end
		return out
	end
	-- the card's button says Unequip now (the game took it), within about 2.5s
	function EQ.GuiIn(root, name)
		for _ = 1, 6 do
			task.wait(0.4)
			local _, un = EQ.CardButton(root, name)
			if un then return true end
		end
		AR.ScanLoadout()
		return EQ.Readable() and EQ.Has(name)
	end
	-- one tower through the window: search it; Unequip already: it's in. Equip; full -> Unequip a tower none of
	-- the strategies uses, then Equip again. ok, why, the tower it replaced, and whether it was in already
	function EQ.GuiOne(root, name, needKey)
		if not EQ.Search(root, name) then Con.Log("INFO", "equip: no Search box in the inventory - looking through the whole list") end
		local b, un, nl, nt = EQ.CardButton(root, name)
		Con.Log("INFO", "equip: " .. name .. ": " .. tostring(nl) .. " name label(s), " .. tostring(nt) .. " Equip/Unequip on screen -> "
			.. (b and ((un and "it says Unequip (in already)" or "pressing Equip") .. " (" .. b.ClassName .. " " .. b.Name .. ")") or "no card"))
		if not b then return false, (nl or 0) == 0 and "its card isn't in your inventory (not owned, or another name?)" or "no Equip button by its card" end
		if un then return true, nil, nil, true end
		MV.Click(b)
		if EQ.GuiIn(root, name) then return true end
		local spare
		for _, nm in ipairs(EQ.InvLoadout(root)) do if not needKey[AR.Key(nm)] then spare = nm end end
		if not spare and EQ.Readable() then spare = EQ.Spare(needKey) end
		if not spare then return false, "every slot holds a tower the strategies use" end
		EQ.Search(root, spare)
		local sb, sun = EQ.CardButton(root, spare)
		if not (sb and sun) then return false, "couldn't find " .. spare .. "'s Unequip to make room" end
		MV.Click(sb)
		task.wait(1)
		AR.ScanLoadout()
		EQ.Search(root, name)
		b = EQ.CardButton(root, name)
		if not b then return false, "lost its card after making room" end
		MV.Click(b)
		if EQ.GuiIn(root, name) then return true, nil, spare end
		return false, "didn't go in"
	end
	-- equipping ---------------------------------------------------------------
	-- the towers these strategies place (the first strategy's first)
	-- best first: every tower the strategies place (must: the replay needs them), then the rest of the loadout the
	-- first one was played with (the whole loadout back, as far as the slots go)
	function EQ.Needed(recs)
		local out, seen, must = {}, {}, {}
		local function add(n, m)
			if type(n) ~= "string" or n == "" or seen[AR.Key(n)] then return end
			seen[AR.Key(n)] = true
			table.insert(out, n)
			if m then must[AR.Key(n)] = true end
		end
		for _, r in ipairs(recs) do
			for _, st in ipairs(type(r.Steps) == "table" and r.Steps or {}) do
				if st.K == "place" then add(st.Tower, true) end
			end
		end
		local first = recs[1]
		for _, n in ipairs(first and type(first.Loadout) == "table" and first.Loadout or {}) do add(n, false) end
		return out, must
	end
	function EQ.AutoRecs()
		local out = {}
		for _, n in ipairs(SR.AutoNames()) do
			local r = SR.ByName(n)
			if r then table.insert(out, r) end
		end
		return out
	end
	function EQ.Missing(recs)
		local out = {}
		for _, n in ipairs(EQ.Needed(recs)) do if not EQ.Has(n) then table.insert(out, n) end end
		return out
	end
	-- your loadout can be read outside the inventory (in a match it can; TDX's lobby keeps it in the inventory)
	function EQ.Readable()
		local from = AR.LoadoutFrom
		return #AR.Loadout > 0 and from ~= "not found yet" and from ~= "not scanned yet" and from ~= "towers you've placed"
	end
	-- will Fix have work to do? Unreadable: maybe - the inventory tells
	function EQ.WillFix(recs)
		if not (Cfg.AutoEquip and Live.Lobby) then return false end
		if #EQ.Needed(recs) == 0 then return false end
		if AR.LoadoutFrom == "not scanned yet" then AR.ScanLoadout() end
		if EQ.Readable() then return #EQ.Missing(recs) > 0 end
		return true
	end
	function EQ.WaitFor(name, secs)
		local t0 = os.clock()
		repeat
			task.wait(0.5)
			AR.ScanLoadout()
			if EQ.Has(name) then return true end
		until os.clock() - t0 > secs
		return false
	end
	-- a tower in your loadout that none of the strategies uses (the last one), to make room
	function EQ.Spare(needKey)
		local extra = {}
		for _, n in ipairs(Cfg.LoadoutExtra or {}) do extra[AR.Key(n)] = true end
		for i = #AR.Loadout, 1, -1 do
			local n = AR.Loadout[i]
			if not needKey[AR.Key(n)] and not extra[AR.Key(n)] then return n end
		end
		return nil
	end
	-- equip what's missing (yields a few seconds; auto join waits). true / false, and what it did
	function EQ.Fix(recs)
		if EQ.Busy then return false, "already equipping" end
		EQ.Busy = true
		local ok, a, b = pcall(EQ.FixRun, recs)
		EQ.Busy = false
		if not ok then Con.Log("WARN", "equip: " .. tostring(a)) return false, "Equip failed: " .. tostring(a) end
		return a, b
	end
	function EQ.FixRun(recs)
		AR.ScanLoadout()
		local need, must = EQ.Needed(recs)
		local needKey = {}
		for _, n in ipairs(need) do needKey[AR.Key(n)] = true end
		-- what may not be taken out to make room for a tower: the placed towers, and the loadout towers before it
		local prot = table.clone(must)
		-- your loadout readable here: only what's missing. Not (the lobby keeps it in the inventory): every tower,
		-- and each card's Equip / Unequip says whether it's in
		local readable = EQ.Readable()
		local missing = readable and EQ.Missing(recs) or need
		if #missing == 0 then EQ.MarkOK(recs) return true, "All the towers are equipped." end
		local done, failed, had = {}, {}, 0
		if not (EQ.Learned() and readable) then
			-- through the inventory window (folds Wspr into its bar meanwhile, so the window is in view)
			local folded = false
			if Cfg.JoinMinimize ~= false and not App.Minimized and App.Root.Enabled and App.Holder.Visible then App.Minimize() folded = true end
			local root, opened = EQ.Open()
			if not root then
				if folded and App.Minimized then App.Restore() end
				EQ.Why = nil
				return false, "Couldn't open the inventory, so " .. table.concat(missing, ", ") .. (#missing == 1 and " isn't" or " aren't") .. " equipped: the replay skips " .. (#missing == 1 and "it." or "them.")
			end
			for _, name in ipairs(missing) do
				EQ.Why = "equipping " .. name
				prot[AR.Key(name)] = true
				local okP, okG, why, spare, wasIn = pcall(EQ.GuiOne, root, name, prot)
				if not okP then okG, why = false, "error: " .. tostring(okG) end
				if okG and wasIn then
					had += 1
				elseif okG then
					table.insert(done, name)
					Con.Log("INFO", "equip: " .. name .. (spare and (" in place of " .. spare) or "") .. " (inventory)")
				elseif must[AR.Key(name)] then
					table.insert(failed, name .. " (" .. tostring(why) .. ")")
					Con.Log("WARN", "equip: " .. name .. ": " .. tostring(why))
				else
					-- only the rest of the loadout: the replay doesn't need it
					Con.Log("INFO", "equip: " .. name .. " (from the strategy's loadout, not placed): " .. tostring(why))
				end
			end
			EQ.Close(root, opened)
			if folded and App.Minimized then App.Restore() end
		end
		local c, u = Cfg.EquipCall, (type(Cfg.UnequipCall) == "table" and Cfg.UnequipCall or nil)
		for _, name in ipairs((EQ.Learned() and readable) and missing or {}) do
			EQ.Why = "equipping " .. name
			local slots, n = EQ.Slots()
			local slot, old
			if slots then
				for i = 1, n do if not slots[i] then slot = i break end end   -- an empty slot first
				if not slot then
					for i = n, 1, -1 do if slots[i] and not needKey[AR.Key(slots[i])] then slot, old = i, slots[i] break end end
				end
			end
			if slots and not slot then
				table.insert(failed, name)
				Con.Log("INFO", "equip: no slot left for " .. name .. " (every slot holds a tower the strategies use)")
				continue
			end
			local okS, err = EQ.Send(c, name, slot)
			local got = okS and EQ.WaitFor(name, 2.5)
			if not got and u then
				-- the game wants the old tower out first
				local out = old or EQ.Spare(needKey)
				if out then
					local outSlot = slot or EQ.SlotOf(out)
					EQ.Send(u, out, outSlot)
					task.wait(0.8)
					okS, err = EQ.Send(c, name, slot or outSlot)
					got = okS and EQ.WaitFor(name, 2.5)
				end
			end
			if got then
				table.insert(done, name)
				Con.Log("INFO", "equip: " .. name .. (old and (" in place of " .. old) or "") .. (slot and (" (slot " .. slot .. ")") or ""))
			else
				table.insert(failed, name)
				Con.Log("WARN", "equip: " .. name .. " didn't go in" .. (err and (" (" .. tostring(err) .. ")") or ""))
			end
		end
		EQ.Why = nil
		if #failed == 0 then EQ.MarkOK(recs) end
		if #done == 0 and #failed == 0 then return true, "All the towers are equipped." end
		local said = (#done > 0 and ("Equipped " .. table.concat(done, ", ") .. ".") or "")
			.. (#failed > 0 and ((#done > 0 and " " or "") .. "Couldn't equip " .. table.concat(failed, ", ") .. ": the replay skips " .. (#failed == 1 and "it." or "them.")) or "")
		return #failed == 0, said
	end
	-- the towers these strategies need, as one key (to know a check was already done for them)
	function EQ.Sig(recs)
		local keys = {}
		for _, n in ipairs(EQ.Needed(recs)) do table.insert(keys, AR.Key(n)) end
		table.sort(keys)
		return table.concat(keys, ",")
	end
	function EQ.MarkOK(recs)
		Cfg.EquipOK = { Sig = EQ.Sig(recs), At = os.time() }
		Store.Save()
	end
	-- checked in the inventory for the same towers in the last 12 hours (the farm's lobby visits skip it then)
	function EQ.RecentlyOK(recs)
		local ok = Cfg.EquipOK
		return type(ok) == "table" and ok.Sig == EQ.Sig(recs) and os.time() - (tonumber(ok.At) or 0) < 43200
	end
	function EQ.Report(ok, said)
		if not said or said == "" then return end
		App.Flash(said, ok and T.Good or T.Warn)
		Con.Event(ok and "info" or "warn", "Equip: " .. said)
	end
	-- the Strategy page's line
	function EQ.Status()
		if EQ.Teaching then return "Equip: " .. tostring(EQ.Why) end
		if EQ.OpenTeaching then return "Equip: click what opens your inventory (" .. math.max(0, math.ceil(60 - (os.clock() - EQ.OpenTeaching.Started))) .. "s)" end
		if not EQ.Learned() then
			local id = Cfg.InvOpen
			return "Equip: through your inventory (Search, Equip / Unequip). Opens it with "
				.. (type(id) == "table" and ("what you taught (" .. AJ.Short(id.Text ~= "" and id.Text or id.Path[#id.Path]) .. ")") or "a backpack button if it finds one - teach the button if it doesn't open")
				.. (Cfg.AutoEquip and "." or ". Off.") .. (EQ.Why and ("  " .. EQ.Why) or "")
		end
		local c = Cfg.EquipCall
		return "Equip: learned (" .. tostring(c.Name or c.Remote) .. (c.Slot and ", picks the slot" or "") .. (type(Cfg.UnequipCall) == "table" and ", takes a tower out when it must" or "") .. ")."
			.. (Cfg.AutoEquip and "" or " Off.") .. (EQ.Why and ("  " .. EQ.Why) or "")
	end
end

--// ----------------------------------------------------------
--// LOADOUT  (which towers you brought, and which of them auto-replace may re-place)
--// Sources, best first: your player data in memory -> folders/values on you -> the hotbar
--// on your screen -> towers you've placed this match. Names you add by hand are kept too.
--// ----------------------------------------------------------
AR.Loadout, AR.LoadoutFrom, AR.LoadoutScanAt = {}, "not scanned yet", -math.huge
AR.LOADOUT_KEYS = { loadout = true, equipped = true, equippedtowers = true, towerloadout = true, hotbar = true, deck = true, slots = true, towerslots = true, equippedunits = true }
function AR.Key(name) return (string.gsub(string.lower(tostring(name or "")), "[^%w]", "")) end
function AR.Allowed(name)
	local key = AR.Key(name)
	for _, n in ipairs(Cfg.ARSkip) do if AR.Key(n) == key then return false end end
	return true
end
function AR.SetAllowed(name, on)
	local key = AR.Key(name)
	for i = #Cfg.ARSkip, 1, -1 do if AR.Key(Cfg.ARSkip[i]) == key then table.remove(Cfg.ARSkip, i) end end
	if not on then table.insert(Cfg.ARSkip, name) end
	Store.Save()
	App.LoadoutCountSig, App.ARChooseSig = nil, nil
end
-- one tower switched off by hand (this match only: hashes are new every match): it isn't put back when it dies
AR.NoReplace = {}
function AR.TowerAllowed(h)
	return not (h ~= nil and AR.NoReplace[tostring(h)])
end
function AR.SetTowerAllowed(h, on)
	if h == nil then return end
	AR.NoReplace[tostring(h)] = (not on) or nil
	App.ARChooseSig = nil
end
-- the money you want to have before Wspr replaces (or re-upgrades) a tower of this type. nil = no minimum
function AR.MinCash(name)
	local v = type(Cfg.ARMinCash) == "table" and tonumber(Cfg.ARMinCash[AR.Key(name)]) or nil
	return (v and v > 0) and v or nil
end
function AR.SetMinCash(name, amount)
	if type(Cfg.ARMinCash) ~= "table" then Cfg.ARMinCash = {} end
	amount = tonumber(amount)
	Cfg.ARMinCash[AR.Key(name)] = (amount and amount > 0) and math.floor(amount) or nil
	Store.Save()
end
-- true, or false + why while you have less money than the minimum set for these tower names.
-- (the reason never says "cash", so a tower waiting for its minimum doesn't hold up other spending)
function AR.MinCashOk(...)
	local min = 0
	for i = 1, select("#", ...) do
		local n = select(i, ...)
		if n ~= nil then min = math.max(min, AR.MinCash(n) or 0) end
	end
	if min <= 0 then return true end
	local have = AR.Cash()
	if not have then return false, "can't read your money (minimum $" .. U.Short(min) .. ")" end
	if have < min then return false, "waiting until you have $" .. U.Short(min) .. " (your minimum)" end
	return true
end
-- every tower name the game could mean: tower model folders, towers on the map, objects in memory
function AR.KnownNames()
	local known = {}
	local function add(n) if type(n) == "string" and n ~= "" and #n < 40 then known[AR.Key(n)] = n end end
	-- the game's tower folders are found once (ReplicatedStorage is huge), then just read
	local fresh = AR.TowerFolders ~= nil
	for _, f in ipairs(AR.TowerFolders or {}) do if not f.Parent then fresh = false end end
	if not fresh then
		local list = {}
		Tele.Walk(S.ReplicatedStorage, function(o)
			if o:IsA("Folder") and string.match(string.lower(o.Name), "^towers?$") then table.insert(list, o) end
		end, 6)
		AR.TowerFolders = list
	end
	for _, o in ipairs(AR.TowerFolders) do
		local kids = o:GetChildren()
		if #kids >= 2 and #kids <= 300 then for _, c in ipairs(kids) do add(c.Name) end end
	end
	for _, e in ipairs(Reg.List) do add(e.Name) end
	for _, k in pairs(AR.Known) do add(k.PlaceName) add(k.Name) end
	for _, n in ipairs(Cfg.LoadoutExtra) do add(n) end
	return known
end
-- a table that looks like a loadout: 1-10 tower names (strings, or small tables with a name)
function AR.ReadSlots(t, known, needKnown)
	local names, total, hits = {}, 0, 0
	for _, v in next, t do
		total += 1
		if total > 12 then return nil end
		local n = v
		if type(v) == "table" then
			n = rawget(v, "Name") or rawget(v, "Tower") or rawget(v, "TowerName") or rawget(v, "Type") or rawget(v, "Id")
		elseif typeof(v) == "Instance" and v:IsA("StringValue") then
			n = v.Value
		end
		if type(n) == "string" and n ~= "" and #n < 40 then
			table.insert(names, n)
			if known[AR.Key(n)] then hits += 1 end
		end
	end
	if #names == 0 then return nil end
	if needKnown and hits < math.max(1, math.ceil(#names / 2)) then return nil end
	return names, hits
end
function AR.LoadoutFromMemory(known)
	if typeof(getgc) ~= "function" then return nil end
	-- a full memory walk is heavy: at most once a minute unless you press Refresh
	if AR.MemAt and os.clock() - AR.MemAt < 60 then return AR.MemLast end
	AR.MemAt = os.clock()
	local ok, gc = pcall(getgc, true)
	if not (ok and type(gc) == "table") then return nil end
	local best, bestScore
	for i, v in ipairs(gc) do
		if type(v) == "table" then
			for k, slots in next, v do
				if type(k) == "string" and type(slots) == "table" and AR.LOADOUT_KEYS[string.lower(k)] then
					local names, hits = AR.ReadSlots(slots, known, true)
					if names then
						-- prefer the table that belongs to you (other players' loadouts can be in memory too)
						local mine = rawget(v, "Player") == LP or rawget(v, "UserId") == LP.UserId or rawget(v, "Owner") == LP
						local score = hits + (mine and 100 or 0)
						if not best or score > bestScore then best, bestScore = names, score end
					end
				end
			end
		end
		if i % 2000 == 0 then task.wait() end
		if not Live.Alive then return nil end
	end
	AR.MemLast = best
	return best
end
-- TDX keeps each player's loadout on their Player as attributes: LoadoutSlot1 = "Refractor", LoadoutSlot2 = "EDJ", ...
-- (set when they join, before any tower is placed; LoadoutLoaded turns true once they are filled in)
function AR.LoadoutFromSlots(plr)
	local slots = {}
	for k, v in pairs((plr or LP):GetAttributes()) do
		local i = tonumber(string.match(k, "^LoadoutSlot(%d+)$"))
		if i and type(v) == "string" and v ~= "" then table.insert(slots, { I = i, Name = v }) end
	end
	if #slots == 0 then return nil end
	table.sort(slots, function(a, b) return a.I < b.I end)
	local names = {}
	for _, x in ipairs(slots) do table.insert(names, x.Name) end
	return names
end
function AR.LoadoutFromPlayer(known, plr)
	plr = plr or LP
	for _, o in ipairs(plr:GetDescendants()) do
		if not o:IsDescendantOf(plr:FindFirstChildOfClass("PlayerGui") or o) and AR.LOADOUT_KEYS[string.lower(o.Name)] then
			if o:IsA("StringValue") and o.Value ~= "" then
				local okj, arr = pcall(function() return S.HttpService:JSONDecode(o.Value) end)
				local names = okj and type(arr) == "table" and AR.ReadSlots(arr, known, false)
				if names then return names end
			elseif #o:GetChildren() > 0 then
				local names = {}
				for _, c in ipairs(o:GetChildren()) do
					local n = (c:IsA("StringValue") and c.Value ~= "" and c.Value) or c.Name
					table.insert(names, n)
				end
				if #names <= 10 then return names end
			end
		end
	end
	for k, v in pairs(plr:GetAttributes()) do
		if AR.LOADOUT_KEYS[string.lower(k)] and type(v) == "string" then
			local okj, arr = pcall(function() return S.HttpService:JSONDecode(v) end)
			local names = okj and type(arr) == "table" and AR.ReadSlots(arr, known, false)
			if names then return names end
			names = {}
			for n in string.gmatch(v, "[^,;|]+") do table.insert(names, (string.gsub(n, "^%s*(.-)%s*$", "%1"))) end
			if #names > 0 and #names <= 10 then return names end
		end
	end
	return nil
end
-- the tower buttons on your screen: buttons whose name or text is a known tower name
function AR.LoadoutFromScreen(known)
	local pg = LP:FindFirstChildOfClass("PlayerGui")
	if not pg or next(known) == nil then return nil end
	local found, seen = {}, {}
	for _, b in ipairs(pg:GetDescendants()) do
		if b:IsA("GuiButton") and not App.Own(b) and Tele.Visible(b) then
			local hit = known[AR.Key(b.Name)]
			if not hit then
				for _, d in ipairs(b:GetDescendants()) do
					if d:IsA("TextLabel") then hit = known[AR.Key(d.ContentText)] or known[AR.Key(d.Name)] end
					if hit then break end
				end
			end
			if hit and not seen[AR.Key(hit)] then
				seen[AR.Key(hit)] = true
				table.insert(found, { Name = hit, X = b.AbsolutePosition.X })
			end
		end
	end
	if #found == 0 or #found > 10 then return nil end
	table.sort(found, function(a, b) return a.X < b.X end)
	local names = {}
	for _, x in ipairs(found) do table.insert(names, x.Name) end
	return names
end
-- ANY PLAYER'S LOADOUT (the Players page): yours as Wspr reads it; someone else's from what the game shares
-- about them: their LoadoutSlot1..n, other attributes that look like a loadout (Slot1, EquippedTower2, a list),
-- loadout folders on them, or a folder in ReplicatedStorage named after them. Only names the game knows as
-- towers count, when it says which those are. A few seconds' answer is reused
AR.WORDS = { "loadout", "equip", "slot", "deck", "hotbar", "tower" }
function AR.LoadoutFromAttrs(plr, known)
	local slots, list = {}, nil
	for k, v in pairs(plr:GetAttributes()) do
		local lk = string.lower(k)
		local fits = false
		for _, w in ipairs(AR.WORDS) do if string.find(lk, w, 1, true) then fits = true break end end
		if fits and type(v) == "string" and v ~= "" and #v < 400 then
			local i = tonumber(string.match(k, "(%d+)$"))
			if i and #v < 40 then
				slots[#slots + 1] = { I = i, Name = v }
			elseif not list then
				local okj, arr = pcall(function() return S.HttpService:JSONDecode(v) end)
				list = okj and type(arr) == "table" and AR.ReadSlots(arr, known, next(known) ~= nil) or nil
			end
		end
	end
	if #slots > 0 then
		table.sort(slots, function(a, b) return a.I < b.I end)
		local names, hits = {}, 0
		for _, x in ipairs(slots) do
			table.insert(names, x.Name)
			if known[AR.Key(x.Name)] then hits += 1 end
		end
		if next(known) == nil or hits >= math.max(1, math.ceil(#names / 2)) then return names end
	end
	return list
end
function AR.LoadoutFromStorage(plr, known)
	AR.Homes = AR.Homes or setmetatable({}, { __mode = "k" })
	local home = AR.Homes[plr]
	if home == nil or (home and not home.Parent) then
		home = false
		local want = { [plr.Name] = true, [tostring(plr.UserId)] = true }
		local level, n = { S.ReplicatedStorage }, 0
		for _ = 1, 4 do
			local nxt = {}
			for _, inst in ipairs(level) do
				for _, o in ipairs(inst:GetChildren()) do
					n += 1
					if want[o.Name] and (o:IsA("Folder") or o:IsA("Configuration")) then home = o break end
					if o:IsA("Folder") or o:IsA("Configuration") then table.insert(nxt, o) end
				end
				if home or n > 20000 then break end
			end
			if home or n > 20000 then break end
			level = nxt
		end
		AR.Homes[plr] = home
	end
	if not home then return nil end
	for _, o in ipairs(home:GetDescendants()) do
		if AR.LOADOUT_KEYS[string.lower(o.Name)] then
			if o:IsA("StringValue") and o.Value ~= "" then
				local okj, arr = pcall(function() return S.HttpService:JSONDecode(o.Value) end)
				local names = okj and type(arr) == "table" and AR.ReadSlots(arr, known, next(known) ~= nil)
				if names then return names end
			elseif #o:GetChildren() > 0 then
				local names = {}
				for _, c in ipairs(o:GetChildren()) do table.insert(names, (c:IsA("StringValue") and c.Value ~= "" and c.Value) or c.Name) end
				if #names <= 10 then return names end
			end
		end
	end
	return nil
end
-- the answer for the Players page: read in the background (it can take a moment), reused for 5 seconds.
-- The names, where they came from, and true while the first look is still going
function AR.LoadoutOf(plr)
	AR.OfCache = AR.OfCache or setmetatable({}, { __mode = "k" })
	local c = AR.OfCache[plr]
	if not c then
		c = { At = 0 }
		AR.OfCache[plr] = c
	end
	if not c.Busy and os.clock() - c.At > 5 then
		c.Busy = true
		task.spawn(function()
			local ok, names, from = pcall(AR.LoadoutRead, plr)
			c.Busy, c.At = false, os.clock()
			if ok then c.Names, c.From = names, from else Con.Log("WARN", "players: " .. tostring(names)) end
		end)
	end
	return c.Names, c.From, c.At == 0
end
function AR.LoadoutRead(plr)
	local names, from
	if plr == LP and #AR.Loadout > 0 and AR.LoadoutFrom ~= "not found yet" and AR.LoadoutFrom ~= "not scanned yet" then
		names, from = AR.Loadout, AR.LoadoutFrom
	end
	if not names then
		local ok, r = pcall(AR.LoadoutFromSlots, plr)
		if ok and r then names, from = r, "their loadout slots" end
	end
	local known = (not names) and AR.KnownNames() or {}
	if not names then
		local ok, r = pcall(AR.LoadoutFromAttrs, plr, known)
		if ok and r then names, from = r, "what the game shares about them" end
	end
	if not names then
		local ok, r = pcall(AR.LoadoutFromPlayer, known, plr)
		if ok and r then names, from = r, "their player data" end
	end
	if not names then
		local ok, r = pcall(AR.LoadoutFromStorage, plr, known)
		if ok and r then names, from = r, "their data in the game" end
	end
	if not names then
		-- once a player: what the game does show about them, to find where their loadout lives
		AR.OfTold = AR.OfTold or setmetatable({}, { __mode = "k" })
		if not AR.OfTold[plr] then
			AR.OfTold[plr] = true
			local keys = {}
			for k, v in pairs(plr:GetAttributes()) do if #keys < 25 then table.insert(keys, k .. "=" .. string.sub(tostring(v), 1, 30)) end end
			local kids = {}
			for _, ch in ipairs(plr:GetChildren()) do if #kids < 15 then table.insert(kids, ch.Name .. "(" .. ch.ClassName .. ")") end end
			Con.Log("INFO", "players: no loadout for " .. plr.Name .. ". Attributes: " .. (#keys > 0 and table.concat(keys, ", ") or "none")
				.. ". On them: " .. (#kids > 0 and table.concat(kids, ", ") or "nothing"))
		end
	end
	return names, from
end
function AR.ScanLoadout()
	if AR.LoadoutBusy then return end
	local ok, err = pcall(AR.ScanLoadoutRun)
	AR.LoadoutBusy = false
	if not ok then Con.Log("WARN", "loadout scan failed: " .. tostring(err)) end
end
function AR.ScanLoadoutRun()
	if AR.LoadoutBusy then return end
	AR.LoadoutBusy = true
	AR.LoadoutScanAt = os.clock()
	local names, from
	local okL, slots = pcall(AR.LoadoutFromSlots)
	if okL and slots then names, from = slots, "your loadout slots" end
	-- every tower name the game knows: only needed when the slots didn't answer
	local known = names and {} or AR.KnownNames()
	local okP, p
	if not names then okP, p = pcall(AR.LoadoutFromPlayer, known) end
	if okP and p then names, from = p, "your player data" end
	if not names then
		local okM, m = pcall(AR.LoadoutFromMemory, known)
		if okM and m then names, from = m, "game memory" end
	end
	if not names then
		local okS, sc = pcall(AR.LoadoutFromScreen, known)
		if okS and sc then names, from = sc, "your hotbar" end
	end
	local list, seen = {}, {}
	local function add(n)
		if type(n) == "string" and n ~= "" and not seen[AR.Key(n)] then
			seen[AR.Key(n)] = true
			table.insert(list, n)
		end
	end
	for _, n in ipairs(names or {}) do add(n) end
	-- towers you've actually placed (catches anything the scan missed)
	local placed = 0
	for _, e in ipairs(Reg.List) do
		if e.Mine and e.Name and not seen[AR.Key(e.Name)] then add(e.Name) placed += 1 end
	end
	for _, n in ipairs(Cfg.LoadoutExtra) do add(n) end
	if not names then from = #list > 0 and "towers you've placed" or "not found yet" end
	AR.Loadout, AR.LoadoutFrom = list, from
	AR.LoadoutBusy = false
	local sig = table.concat(list, "|")
	if sig ~= AR.LoadoutSig then
		AR.LoadoutSig = sig
		Con.Log("INFO", "loadout (" .. from .. "): " .. (#list > 0 and table.concat(list, ", ") or "none"))
		if #list > 0 then Con.Event("info", "Loadout found: " .. table.concat(list, ", ")) end
		if App.RenderLoadout then pcall(App.RenderLoadout) end
	end
end

--// ----------------------------------------------------------
--// TOWER STATS + ABILITIES  (read straight from the game's own tower objects)
--// TDX tower objects keep DamageDealt / CashEarned / HealingDealt, and
--// AbilityHandler.Abilities[name] = ability with CanUse(), CanAfford() and Use().
--// ----------------------------------------------------------
AB.Used = 0
AB.Busy = setmetatable({}, { __mode = "k" })
AB.AutoFired = {}   -- [hash] = when auto ability last used one of this tower's abilities (recordings leave those out)
AB.AIM_KEYS = {
	"IsManualAimRetargeting", "IsManualAimAtPath", "IsManualAimAtGround", "IsManualAimAtGroundDirectional",
	"IsManualRelocation", "IsManualAimAtTower", "IsManualAimAtEnemy", "IsManualRotation", "IsDirectControl",
}
function AB.Num(obj, k)
	local v = type(obj) == "table" and rawget(obj, k)
	return type(v) == "number" and v or nil
end
function AB.StatText(obj)
	local c, h, d = AB.Num(obj, "CashEarned"), AB.Num(obj, "HealingDealt"), AB.Num(obj, "DamageDealt")
	if c and c > 0 then return "$" .. U.Short(c) .. " earned" end
	if h and h > 0 then return U.Short(h) .. " healed" end
	if d then return U.Short(d) .. " dmg" end
	return "–"
end
-- the abilities of one tower object. Passive and game-triggered ones are left out; ones that need
-- aiming are listed but never fired automatically.
function AB.List(obj)
	local out = {}
	local h = type(obj) == "table" and rawget(obj, "AbilityHandler")
	local abs = type(h) == "table" and rawget(h, "Abilities")
	if type(abs) ~= "table" then return out end
	for key, ab in pairs(abs) do
		if type(ab) == "table" and not rawget(ab, "Passive") and not rawget(ab, "CustomTriggered") then
			local aim = false
			for _, k in ipairs(AB.AIM_KEYS) do if rawget(ab, k) then aim = true break end end
			local name = rawget(ab, "DisplayName") or rawget(ab, "Name") or key
			table.insert(out, { Name = tostring(name), Ab = ab, Auto = not aim })
		end
	end
	table.sort(out, function(a, b) return a.Name < b.Name end)
	return out
end
function AB.Cooldown(ab)
	local v = rawget(ab, "CooldownRemaining")
	return type(v) == "number" and v or 0
end
function AB.Ready(ab)
	local okU, can = pcall(function() return ab:CanUse() end)
	return okU and can == true
end
function AB.Key(tower, ability) return tostring(tower) .. " · " .. tostring(ability) end
function AB.Allowed(key)
	for _, n in ipairs(Cfg.AbilityOff) do if n == key then return false end end
	return true
end
function AB.SetAllowed(key, on)
	for i = #Cfg.AbilityOff, 1, -1 do if Cfg.AbilityOff[i] == key then table.remove(Cfg.AbilityOff, i) end end
	if not on then table.insert(Cfg.AbilityOff, key) end
	Store.Save()
end
-- every ability on your towers, grouped by tower type + ability name
function AB.Collect()
	local groups, order = {}, {}
	for _, e in ipairs(Reg.List) do
		if e.Mine and e.Obj and not e.Blocked then
			for _, a in ipairs(AB.List(e.Obj)) do
				local key = AB.Key(e.Name, a.Name)
				local g = groups[key]
				if not g then
					g = { Key = key, Tower = e.Name, Name = a.Name, Auto = a.Auto, Items = {}, Hashes = {} }
					groups[key] = g
					table.insert(order, g)
				end
				table.insert(g.Items, a.Ab)
				table.insert(g.Hashes, e.Hash)
			end
		end
	end
	table.sort(order, function(a, b) return a.Key < b.Key end)
	return order
end
-- Ability chaining: several towers with the same ability (three Commanders' Call to Arms) take turns, one every
-- cooldown ÷ towers, so the effect never drops. Without it they all fire together and then nothing happens for
-- the whole cooldown. The full cooldown is read from the ability if the game has it there, else learned from the
-- countdown right after a use.
AB.FullCd, AB.ChainLast = {}, {}
AB.CD_KEYS = { "Cooldown", "MaxCooldown", "CooldownTime", "CooldownDuration", "CooldownLength" }
function AB.FullCooldown(g)
	local best = AB.FullCd[g.Key] or 0
	for _, ab in ipairs(g.Items) do
		for _, k in ipairs(AB.CD_KEYS) do
			local v = rawget(ab, k)
			if type(v) == "number" and v > best and v < 900 then best = v end
		end
		local r = AB.Cooldown(ab)
		if r > best and r < 900 then best = r end
	end
	AB.FullCd[g.Key] = best
	return best
end
-- seconds between two uses in a chained group, or nil when the group isn't chained
function AB.ChainGap(g)
	if not Cfg.ChainAbilities or #g.Items < 2 then return nil end
	local cd = AB.FullCooldown(g)
	if cd > 0 then return cd / #g.Items end
	return 3   -- cooldown not known yet: one at a time until it shows (right after the first use)
end
-- runs twice a second: fire every ready, affordable, allowed ability that needs no aiming
function AB.Step()
	if not Cfg.AutoAbility then return end
	for _, g in ipairs(AB.Collect()) do
		local gap = g.Auto and AB.ChainGap(g)
		local last = AB.ChainLast[g.Key]
		local wait = gap and last and os.clock() - last < gap
		if g.Auto and AB.Allowed(g.Key) and not wait and not AB.RuleOwns(g.Key) then
			local fired = false
			for ai, ab in ipairs(g.Items) do
				if not fired and not AB.Busy[ab] and AB.Ready(ab) then
					local okA, afford = pcall(function() return ab:CanAfford() end)
					if not okA and not AB.AffordErr then
						AB.AffordErr = true
						Con.Log("WARN", "auto-ability can't check ability cost: " .. tostring(afford))
					end
					if okA and afford then
						AB.Busy[ab] = true
						if g.Hashes[ai] ~= nil then AB.AutoFired[tostring(g.Hashes[ai])] = os.clock() end
						if gap then
							fired = true   -- chained: one per turn
							AB.ChainLast[g.Key] = os.clock()
						end
						task.spawn(function()
							Perf.Sent()
							local ok, res = pcall(function() return ab:Use() end)
							if ok and res ~= false then
								AB.Used += 1
								AB.LastUsed = os.clock()
								Con.Log("INFO", "used " .. g.Name .. " (" .. g.Tower .. ")")
								Con.Event("ability", "Used " .. g.Name .. "  ·  " .. g.Tower)
							elseif not ok then
								Con.Log("WARN", "couldn't use " .. g.Name .. ": " .. tostring(res))
							end
							task.wait(1)
							AB.Busy[ab] = nil
						end)
					end
				end
			end
		end
	end
end
-- "ready" / "12s" / "needs aiming" for a group of the same ability
function AB.Status(g)
	if not g.Auto then return "needs aiming - use it yourself" end
	local ready, soonest = 0, math.huge
	for _, ab in ipairs(g.Items) do
		if AB.Ready(ab) then ready += 1 else soonest = math.min(soonest, AB.Cooldown(ab)) end
	end
	local n = #g.Items
	local towers = n .. (n == 1 and " tower" or " towers")
	if ready > 0 then return towers .. "  ·  ready" end
	if soonest < math.huge and soonest > 0 then return towers .. "  ·  ready in " .. math.ceil(soonest) .. "s" end
	return towers .. "  ·  not usable right now"
end


--// ==========================================================
--// APP ROOT
--// ==========================================================
App.Guis = {}
-- true for anything inside Wspr's own windows (so a "Wave 37" or "$12.5k" Wspr shows is never read back as the game's)
function App.Own(o)
	for _, g in ipairs(App.Guis) do
		if o == g or o:IsDescendantOf(g) then return true end
	end
	return false
end
App.Host = App.Parent()
do
	local OLD = { WsprGuide = 1, WsprAbilityBar = 1, Wspr = 1, WsprLobby = 1, WsprHud = 1, WsprToasts = 1, WsprWorld = 1, WsprTag = 1, Eleven = 1, ElevenLobby = 1, ElevenHud = 1, ElevenToasts = 1, ElevenWorld = 1, ElevenTag = 1, PrismHolo = 1, PrismHoloWorld = 1, PrismTag = 1, PrismHUD = 1 }
	for _, old in ipairs(App.Host:GetChildren()) do if OLD[old.Name] then pcall(function() old:Destroy() end) end end
end
App.Root = U.New("ScreenGui", { Name = "Wspr", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 60 })
App.ToastGui = U.New("ScreenGui", { Name = "WsprToasts", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 62 })
App.Hud = U.New("ScreenGui", { Name = "WsprHud", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 59, Enabled = false })
App.World = U.New("Folder", { Name = "WsprWorld" })
App.Guis = { App.Root, App.ToastGui, App.Hud }
App.Tags, App.Lights, App.LightSeen, App.Rows, App.Pages, App.Nav = {}, {}, {}, {}, {}, {}
App.Visible, App.Mode, App.Frame, App.Query = true, nil, 0, ""
App.SIZES = { { 920, 610 }, { 1140, 730 } }
App.SIDE, App.INSP, App.BAR, App.TITLE = 224, 292, 32, 38
App.Data = {}   -- what the game shows right now: Wave, Cash, Hp, Max (refreshed twice a second)

--// ----------------------------------------------------------
--// COMPONENTS (themed)
--// ----------------------------------------------------------
-- ---------- glass: the layered look (hairline borders, hover glow, top-edge light) ----------
-- Every colour here is read from T when it's used, so theme and accent changes need nothing extra.
U.HAIR, U.HAIR_HOT, U.HAIR_T = 0.93, 0.78, 0.15
-- a 1px white border at 0.93 (the one already on it, if it has one)
function U.Hairline(o, tr)
	local st = o:FindFirstChildOfClass("UIStroke")
	if not st then
		st = U.Stroke(tr or U.HAIR, T.White, 1)
		st.Parent = o
	end
	return st
end
-- hovering brightens the border and tints it toward the accent (0.15s, Quad Out). rest: its transparency when
-- not hovered (1 for rows that show no border until hovered). A border with its own colour (selected) is left alone
function U.HoverBorder(o, rest)
	local st = U.Hairline(o, rest or U.HAIR)
	if st.Color ~= T.White then return st end
	local base = rest or st.Transparency
	st.Transparency = base
	o.MouseEnter:Connect(function()
		U.Tween(st, U.HAIR_T, { Transparency = U.HAIR_HOT, Color = T.White:Lerp(T.Accent, 0.6) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	end)
	o.MouseLeave:Connect(function()
		U.Tween(st, U.HAIR_T, { Transparency = base, Color = T.White }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	end)
	return st
end
-- a 1px light along a card's top edge, fading in from both ends (1 -> 0.85 -> 1). It sits in a Folder so the
-- card's list layout doesn't move it, and it puts itself back on the edge whatever the card's padding does
function U.TopHighlight(card, inset)
	inset = inset or 14
	local f = Instance.new("Folder")
	f.Name = "WsprEdge"
	f.Parent = card
	local line = U.Frame({ Parent = f, BackgroundColor3 = T.White, BackgroundTransparency = 0, Position = UDim2.fromOffset(inset, 0), Size = UDim2.new(1, -inset * 2, 0, 1), ZIndex = card.ZIndex + 1 })
	U.New("UIGradient", { Parent = line, Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.85), NumberSequenceKeypoint.new(1, 1),
	}) })
	local function fit()
		if not line.Parent then return end
		local sc = line.AbsoluteSize.Y
		if sc <= 0 or card.AbsoluteSize.X <= 0 then return end
		local dy = (line.AbsolutePosition.Y - card.AbsolutePosition.Y) / sc
		local dx = (line.AbsolutePosition.X - card.AbsolutePosition.X) / sc - inset
		local dw = (line.AbsoluteSize.X - (card.AbsoluteSize.X - inset * 2 * sc)) / sc
		if math.abs(dy) > 0.5 or math.abs(dx) > 0.5 or math.abs(dw) > 0.5 then
			local p, z = line.Position, line.Size
			line.Position = UDim2.new(p.X.Scale, p.X.Offset - dx, p.Y.Scale, p.Y.Offset - dy)
			line.Size = UDim2.new(z.X.Scale, z.X.Offset - dw, z.Y.Scale, z.Y.Offset)
		end
	end
	card:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	task.defer(fit)
	return line
end
-- a soft glow behind a control: an image drawn under it (in a Folder next to it, so list layouts leave it
-- alone) and kept centred on it as it moves. color: a function for its colour. lit: a function saying
-- whether it glows now (nil: always). Returns a refresh function: call it when lit may have changed
U.GLOW_IMG = "rbxassetid://6014261993"
function U.Glow(target, color, spread, tr, lit)
	local holder = target.Parent
	if not holder then return function() end end
	spread, tr = spread or 12, tr or 0.7
	local f = Instance.new("Folder")
	f.Name = "WsprGlow"
	f.Parent = holder
	local g = U.New("ImageLabel", {
		Parent = f, BackgroundTransparency = 1, Image = U.GLOW_IMG, ImageTransparency = 1, ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Rect.new(49, 49, 450, 450), SliceScale = math.max(0.05, spread * 1.6 / 49), AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(spread * 2 + 10, spread * 2 + 10), ZIndex = math.max(0, target.ZIndex - 1),
	})
	g:SetAttribute("WsprFixed", true)
	Theme.Bind(g, "ImageColor3", color)
	local on = nil
	local function fit()
		if not (g.Parent and target.Parent) then return end
		g.Visible = target.Visible
		local s = (g.Size.X.Offset > 0 and g.AbsoluteSize.X > 0) and g.AbsoluteSize.X / g.Size.X.Offset or 1
		if s <= 0 then return end
		local w, h = target.AbsoluteSize.X / s + spread * 2, target.AbsoluteSize.Y / s + spread * 2
		if math.abs(g.Size.X.Offset - w) > 0.5 or math.abs(g.Size.Y.Offset - h) > 0.5 then g.Size = UDim2.fromOffset(w, h) end
		local d = ((target.AbsolutePosition + target.AbsoluteSize / 2) - (g.AbsolutePosition + g.AbsoluteSize / 2)) / s
		if math.abs(d.X) > 0.5 or math.abs(d.Y) > 0.5 then
			local p = g.Position
			g.Position = UDim2.new(p.X.Scale, p.X.Offset + d.X, p.Y.Scale, p.Y.Offset + d.Y)
		end
	end
	local function refresh(animate)
		local want = (lit == nil) or (lit() and true or false)
		g.ImageColor3 = color()
		if want == on then return end
		on = want
		if animate == false then g.ImageTransparency = want and tr or 1
		else U.Tween(g, 0.16, { ImageTransparency = want and tr or 1 }) end
	end
	target:GetPropertyChangedSignal("AbsolutePosition"):Connect(fit)
	target:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	target:GetPropertyChangedSignal("Visible"):Connect(fit)
	target.AncestryChanged:Connect(function() if not target.Parent then f:Destroy() end end)
	refresh(false)
	task.defer(fit)
	return refresh, g
end
-- a small search box for a section header. onChange gets the text, lower case and trimmed ("" when cleared)
function U.Filter(parent, onChange, props)
	props = props or {}
	props.Parent = parent
	props.BackgroundColor3 = T.Raised
	props.BackgroundTransparency = 0.35
	props.Size = props.Size or UDim2.fromOffset(150, 22)
	local f = U.Frame(props)
	U.Corner(6).Parent = f
	local st = U.Stroke(0.9, T.White, 1)
	st.Parent = f
	local box = U.New("TextBox", {
		Parent = f, Text = "", PlaceholderText = "Filter", PlaceholderColor3 = T.Muted, Font = T.Regular, TextSize = 12, TextColor3 = T.Text,
		TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false, BackgroundTransparency = 1, BorderSizePixel = 0,
		Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -30, 1, 0), ClipsDescendants = true,
	})
	local x = U.Text({
		Class = "TextButton", Parent = f, Text = "×", Font = T.Bold, TextSize = 14, TextColor3 = T.Sub, TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -3, 0.5, 0), Size = UDim2.fromOffset(18, 18), BackgroundColor3 = T.White,
		BackgroundTransparency = 1, Visible = false,
	})
	U.Corner(UDim.new(1, 0)).Parent = x
	x.MouseEnter:Connect(function() U.Tween(x, 0.12, { BackgroundTransparency = 0.9, TextColor3 = T.Text }) end)
	x.MouseLeave:Connect(function() U.Tween(x, 0.12, { BackgroundTransparency = 1, TextColor3 = T.Sub }) end)
	x.MouseButton1Click:Connect(function() box.Text = "" end)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		x.Visible = box.Text ~= ""
		U.Safe("filter", onChange, string.lower((string.gsub(box.Text, "^%s*(.-)%s*$", "%1"))))
	end)
	box.Focused:Connect(function() U.Tween(st, 0.15, { Color = T.Accent, Transparency = 0.3 }) end)
	box.FocusLost:Connect(function() U.Tween(st, 0.2, { Color = T.White, Transparency = 0.9 }) end)
	return box, f
end
-- show only the rows of a list whose WsprFilter attribute holds q; a line says so when none do
function U.FilterRows(list, q)
	q = q or ""
	local total, shown = 0, 0
	for _, c in ipairs(list:GetChildren()) do
		local key = c:IsA("GuiObject") and c:GetAttribute("WsprFilter")
		if type(key) == "string" then
			total += 1
			local show = q == "" or string.find(string.lower(key), q, 1, true) ~= nil
			c.Visible = show
			if show then shown += 1 end
		end
	end
	local none = list:FindFirstChild("WsprNoMatch")
	if total > 0 and shown == 0 and q ~= "" then
		if not none then
			none = U.Text({ Parent = list, Name = "WsprNoMatch", Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Muted,
				TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 100000 })
		end
		none.Text = 'Nothing matches "' .. q .. '"'
		none.Visible = true
	elseif none then
		none.Visible = false
	end
end
-- a filter box placed in a section header, right after its title (and its "?")
function U.SectionFilter(section, title, hasHelp, onChange)
	return U.Filter(section, onChange, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, U.TextWidth(string.upper(title), 11, T.Bold) + (hasHelp and 32 or 12), 0.5, 0) })
end
App.Filters = { Join = "", Replace = "", Types = "" }
function U.Card(parent, order, props)
	props = props or {}
	props.Parent = parent
	props.LayoutOrder = order
	props.BackgroundColor3 = T.Card
	local glass = props.BackgroundTransparency == nil
	props.BackgroundTransparency = props.BackgroundTransparency or 0
	props.Size = props.Size or UDim2.new(1, 0, 0, 0)
	if props.AutomaticSize == nil and props.Size.Y.Offset == 0 and props.Size.Y.Scale == 0 then props.AutomaticSize = Enum.AutomaticSize.Y end
	local c = U.Frame(props)
	if glass then Theme.Bind(c, "BackgroundTransparency", function() return T.CardAlpha or 0 end) end
	U.Corner(12).Parent = c
	U.Hairline(c)
	return c
end
-- a card with a padded vertical stack inside (a section: it gets the top-edge light)
function U.Panel(parent, order, gap, pad)
	local c = U.Card(parent, order)
	U.Pad(pad or 16).Parent = c
	U.List(Enum.FillDirection.Vertical, gap or 12).Parent = c
	U.TopHighlight(c)
	return c
end
function U.Label(parent, text, size, color, font, order, props)
	props = props or {}
	props.Parent = parent
	props.Text = text
	props.TextSize = size or 13
	props.TextColor3 = color or T.Text
	props.Font = font or T.Font
	props.LayoutOrder = order
	props.Size = props.Size or UDim2.new(1, 0, 0, math.ceil((size or 13) * 1.25))
	return U.Text(props)
end
-- the floating help card: one for all "?" badges, on the toast layer so no scroll area clips it. It sits
-- under the badge (above it near the bottom of the screen) and always inside the screen
U.TIP_W = 300
-- the card shows while the mouse is on the "?" or on the card itself (a short grace covers the gap between
-- them) and closes once it's on neither. It fades, slides and grows in, and fades out
U.TipOpen, U.TipGen = false, 0
U.TipOnBadge, U.TipOnCard = nil, false   -- what the mouse is on, from the hover events (the surest signal)
-- is the point on it? Pointer positions may or may not count the top bar, so both are tried
function U.TipInside(o, pos, pad)
	if not (o and o.Parent and pos) then return false end
	pad = pad or 0
	local a, z = o.AbsolutePosition, o.AbsoluteSize
	local inset = Vector2.zero
	pcall(function() inset = S.GuiService:GetGuiInset() end)
	for _, q in ipairs({ pos, pos - inset, pos + inset }) do
		if q.X >= a.X - pad and q.X <= a.X + z.X + pad and q.Y >= a.Y - pad and q.Y <= a.Y + z.Y + pad then return true end
	end
	return false
end
-- where the pointer is, in the same space as the card (that layer ignores the top bar inset)
function U.TipPointer(input)
	if input and input.UserInputType == Enum.UserInputType.Touch then
		local inset = Vector2.zero
		pcall(function() inset = S.GuiService:GetGuiInset() end)
		return Vector2.new(input.Position.X, input.Position.Y) + inset
	end
	return S.UserInputService:GetMouseLocation()
end
function U.TipHide(now)
	U.TipGen += 1
	U.TipPending = false
	U.TipOpen, U.TipFor = false, nil
	local tip = U.Tip
	if not (tip and tip.Visible) then return end
	if now then tip.Visible = false return end
	local gen = U.TipGen
	local q, i = Enum.EasingStyle.Quad, Enum.EasingDirection.In
	U.Tween(tip, 0.12, { BackgroundTransparency = 1 }, q, i)
	U.Tween(U.TipBody, 0.12, { TextTransparency = 1 }, q, i)
	U.Tween(U.TipHead, 0.12, { TextTransparency = 1 }, q, i)
	U.Tween(U.TipStroke, 0.12, { Transparency = 1 }, q, i)
	U.Tween(U.TipScale, 0.12, { Scale = 0.96 }, q, i)
	task.delay(0.13, function() if gen == U.TipGen and not U.TipOpen then tip.Visible = false end end)
end
-- close it shortly, unless the mouse is back on the "?" or the card by then
function U.TipLater()
	if U.TipPending then return end   -- one check at a time: moving the mouse doesn't keep pushing it back
	U.TipPending = true
	local gen = U.TipGen
	task.delay(0.25, function()
		if gen ~= U.TipGen then return end
		U.TipPending = false
		if not U.TipOpen then return end
		if U.TipOnCard or (U.TipOnBadge and U.TipOnBadge == U.TipFor) then return end
		local pos = U.TipPointer()
		if not U.TipInside(U.TipFor, pos, 2) and not U.TipInside(U.Tip, pos, 2) then U.TipHide() end
	end)
end
function U.TipShow(anchor)
	local text = anchor:GetAttribute("WsprTip")
	if type(text) ~= "string" or text == "" or not anchor.Parent then return end
	local tip = U.Tip
	if not (tip and tip.Parent) then
		tip = U.Frame({ Parent = App.ToastGui, BackgroundTransparency = 1, Size = UDim2.fromOffset(U.TIP_W, 0), AutomaticSize = Enum.AutomaticSize.Y, ZIndex = 80, Visible = false })
		U.Corner(10).Parent = tip
		U.TipStroke = U.Stroke(0.85, T.White, 1)
		U.TipStroke.Parent = tip
		U.TipScale = U.New("UIScale", { Parent = tip, Scale = 1 })
		U.Pad(10, 12, 11, 12).Parent = tip
		U.List(Enum.FillDirection.Vertical, 4).Parent = tip
		U.TipHead = U.Text({ Parent = tip, Text = "", Font = T.Bold, TextSize = 10, TextColor3 = T.Muted, Size = UDim2.new(1, 0, 0, 13), ZIndex = 81, LayoutOrder = 1 })
		U.TipBody = U.Text({ Parent = tip, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Text, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), ZIndex = 81, LayoutOrder = 2 })
		tip.Active = true
		tip.MouseEnter:Connect(function() U.TipOnCard = true end)
		tip.MouseLeave:Connect(function() U.TipOnCard = false if U.TipOpen then U.TipLater() end end)
		-- the mouse moved off both without a leave event (it happens when things overlap): close it too
		On(S.UserInputService.InputChanged, function(input)
			if not U.TipOpen or input.UserInputType ~= Enum.UserInputType.MouseMovement then return end
			if U.TipOnCard or (U.TipOnBadge and U.TipOnBadge == U.TipFor) then return end
			local pos = U.TipPointer(input)
			if not U.TipInside(U.TipFor, pos, 14) and not U.TipInside(U.Tip, pos, 14) then U.TipLater() end
		end)
		-- a tap or click anywhere else closes it (touch has no mouse to move away)
		On(S.UserInputService.InputBegan, function(input)
			if not U.TipOpen then return end
			local t = input.UserInputType
			if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then return end
			local pos = U.TipPointer(input)
			if not U.TipInside(U.Tip, pos) and not U.TipInside(U.TipFor, pos) then U.TipHide() end
		end)
		U.Tip = tip
	end
	-- colours read now, so a theme change since last time shows
	tip.BackgroundColor3 = T.GlassBottom or T.Card
	U.TipBody.TextColor3 = T.Text
	U.TipHead.TextColor3 = T.Muted
	local head = anchor:GetAttribute("WsprTipTitle")
	U.TipHead.Visible = type(head) == "string" and head ~= ""
	U.TipHead.Text = U.TipHead.Visible and string.upper(head) or ""
	U.TipBody.Text = text
	-- its height before it's drawn: the wrapped text, the title and the padding
	local ok, sz = pcall(function() return S.TextService:GetTextSize(text, 12, T.Regular, Vector2.new(U.TIP_W - 24, 4000)) end)
	local h = (ok and sz.Y or math.ceil(#text / 48) * 15) + 21 + (U.TipHead.Visible and 17 or 0)
	local screen = App.ToastGui.AbsoluteSize
	local ap, as = anchor.AbsolutePosition, anchor.AbsoluteSize
	-- beside the "?" (right, else left), so the pointer on it doesn't cover the text
	local x, from = ap.X + as.X + 12, -8
	if x + U.TIP_W > screen.X - 8 then x, from = ap.X - U.TIP_W - 12, 8 end
	x = math.clamp(x, 8, math.max(8, screen.X - U.TIP_W - 8))
	local y = math.clamp(ap.Y - 8, 8, math.max(8, screen.Y - h - 8))
	local was = U.TipOpen and tip.Visible
	U.TipGen += 1
	U.TipPending = false
	U.TipOpen, U.TipFor = true, anchor
	local q, o = Enum.EasingStyle.Quint, Enum.EasingDirection.Out
	if was then
		-- already showing (moved to another "?"): glide over
		U.Tween(tip, 0.18, { Position = UDim2.fromOffset(x, y) }, q, o)
		return
	end
	-- in: from a little toward the "?", slightly small and see-through
	tip.Position = UDim2.fromOffset(x + from, y)
	U.TipScale.Scale = 0.94
	if not tip.Visible then
		tip.BackgroundTransparency = 1
		U.TipBody.TextTransparency, U.TipHead.TextTransparency, U.TipStroke.Transparency = 1, 1, 1
	end
	tip.Visible = true
	U.Tween(tip, 0.2, { Position = UDim2.fromOffset(x, y), BackgroundTransparency = 0.03 }, q, o)
	U.Tween(U.TipScale, 0.2, { Scale = 1 }, q, o)
	U.Tween(U.TipBody, 0.2, { TextTransparency = 0 }, q, o)
	U.Tween(U.TipHead, 0.2, { TextTransparency = 0 }, q, o)
	U.Tween(U.TipStroke, 0.2, { Transparency = 0.85 }, q, o)
end
-- a small round "?" badge; hovering it shows text in the help card (a tap shows it too, for touch).
-- change it later with badge:SetAttribute("WsprTip", text)
function U.Help(parent, text, props, title)
	props = props or {}
	props.Class = "TextButton"
	props.Parent = parent
	props.Text = "?"
	props.Font = T.Bold
	props.TextSize = 10
	props.TextColor3 = T.Muted
	props.TextXAlignment = Enum.TextXAlignment.Center
	props.BackgroundColor3 = T.White
	props.BackgroundTransparency = 0.94
	props.Size = props.Size or UDim2.fromOffset(16, 16)
	local b = U.Text(props)
	U.Corner(UDim.new(1, 0)).Parent = b
	local st = U.Stroke(0.8, T.White, 1)
	st.Parent = b
	b:SetAttribute("WsprTip", text)
	if title then b:SetAttribute("WsprTipTitle", title) end
	local function hot(on)
		U.Tween(st, 0.15, { Color = on and T.Accent or T.White, Transparency = on and 0.25 or 0.8 })
		U.Tween(b, 0.15, { TextColor3 = on and T.Text or T.Muted, BackgroundTransparency = on and 0.88 or 0.94 })
	end
	b.MouseEnter:Connect(function() hot(true) U.TipOnBadge = b U.TipShow(b) end)
	b.MouseLeave:Connect(function()
		hot(false)
		if U.TipOnBadge == b then U.TipOnBadge = nil end
		if U.TipFor == b then U.TipLater() end
	end)
	b.MouseButton1Click:Connect(function()
		if not (U.TipOpen and U.TipFor == b) then U.TipShow(b) end
	end)
	return b
end
-- section header: small caps title, optional "?" help right after it, optional slot on the right for buttons
function U.Section(parent, title, order, right, help)
	local f = U.Frame({ Parent = parent, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = order })
	local caps = string.upper(title)
	U.Text({ Parent = f, Text = caps, Font = T.Bold, TextSize = 11, TextColor3 = T.Muted, Size = UDim2.new(1, -120, 1, 0) })
	local slot, badge
	if right then
		slot = U.Frame({ Parent = f, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.new(0, 260, 0, 26) })
		U.List(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center).Parent = slot
	end
	if help then
		badge = U.Help(f, help, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, U.TextWidth(caps, 11, T.Bold) + 7, 0.5, 0) }, title)
	end
	return f, slot, badge
end
function U.Divider(parent, order, inset)
	return U.Frame({ Parent = parent, BackgroundColor3 = T.White, BackgroundTransparency = 0.93, Size = UDim2.new(1, -(inset or 0) * 2, 0, 1), Position = UDim2.fromOffset(inset or 0, 0), LayoutOrder = order })
end
function U.Line(parent, vertical, props)
	props = props or {}
	props.Parent = parent
	props.BackgroundColor3 = T.White
	props.BackgroundTransparency = props.BackgroundTransparency or 0.93
	props.Size = props.Size or (vertical and UDim2.new(0, 1, 1, 0) or UDim2.new(1, 0, 0, 1))
	return U.Frame(props)
end
function U.Scroll(parent, props)
	props = props or {}
	props.Parent = parent
	props.BackgroundTransparency = 1
	props.BorderSizePixel = 0
	props.CanvasSize = UDim2.new()
	props.AutomaticCanvasSize = Enum.AutomaticSize.Y
	props.ScrollingDirection = Enum.ScrollingDirection.Y
	props.ScrollBarThickness = 3
	props.ScrollBarImageColor3 = T.Sub
	props.ScrollBarImageTransparency = 0.5
	props.Size = props.Size or UDim2.fromScale(1, 1)
	return U.New("ScrollingFrame", props)
end
-- push button: "primary" (accent), "secondary" (default), "ghost" (no fill) or "danger"
function U.Button(parent, text, kind, cb, width, order)
	kind = kind or "secondary"
	local w = width or (U.TextWidth(text, 13, T.Font) + 28)
	local b = U.Text({
		Class = "TextButton", Parent = parent, Text = text, Font = T.Font, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundTransparency = 0, Size = UDim2.fromOffset(w, 30), LayoutOrder = order, TextTruncate = Enum.TextTruncate.AtEnd,
	})
	U.Corner(8).Parent = b
	local st = U.Stroke(kind == "secondary" and 0.9 or 1)
	st.Parent = b
	local hover, down = false, false
	local function paint(animate)
		local look
		if kind == "primary" then
			look = { BackgroundColor3 = hover and T.AccentHi or T.Accent, BackgroundTransparency = 0, TextColor3 = T.White }
		elseif kind == "danger" then
			look = { BackgroundColor3 = T.Bad, BackgroundTransparency = hover and 0.72 or 0.86, TextColor3 = T.Bad }
		elseif kind == "ghost" then
			look = { BackgroundColor3 = T.White, BackgroundTransparency = hover and 0.93 or 1, TextColor3 = hover and T.Text or T.Sub }
		else
			look = { BackgroundColor3 = hover and T.Hover or T.Raised, BackgroundTransparency = 0, TextColor3 = T.Text }
		end
		if down then look.BackgroundTransparency = math.max(0, look.BackgroundTransparency - 0.08) end
		U.Look(b, look, animate)
	end
	Theme.Paint(b, paint)
	b.MouseEnter:Connect(function() hover = true paint(true) end)
	b.MouseLeave:Connect(function() hover, down = false, false paint(true) end)
	b.MouseButton1Down:Connect(function() down = true paint(true) end)
	b.MouseButton1Up:Connect(function() down = false paint(true) end)
	b.MouseButton1Click:Connect(function() U.Safe("button '" .. text .. "'", cb, b) end)
	return b
end
-- switch; returns a setter
function U.Switch(parent, on, cb, small)
	local W, H = small and 30 or 40, small and 17 or 22
	local K = H - 4
	local sw = U.Text({ Class = "TextButton", Parent = parent, Text = "", BackgroundColor3 = T.Raised, BackgroundTransparency = 0, Size = UDim2.fromOffset(W, H) })
	U.Corner(UDim.new(1, 0)).Parent = sw
	U.Stroke(0.9).Parent = sw
	local knob = U.Frame({ Parent = sw, BackgroundColor3 = T.White, BackgroundTransparency = 0, Size = UDim2.fromOffset(K, K), Position = UDim2.fromOffset(2, 2) })
	U.Corner(UDim.new(1, 0)).Parent = knob
	local state = on and true or false
	local anim = false
	local glow
	local function paint()
		local t = anim and 0.16 or 0
		U.Tween(sw, t, { BackgroundColor3 = state and T.Accent or T.Raised }, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		U.Tween(knob, t, { Position = UDim2.fromOffset(state and (W - K - 2) or 2, 2) }, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		if glow then glow(anim) end
	end
	Theme.Paint(sw, paint)
	-- a soft accent glow under the track while it's on
	glow = U.Glow(sw, function() return T.Accent end, small and 6 or 8, 0.62, function() return state end)
	anim = true
	sw.MouseButton1Click:Connect(function()
		state = not state
		paint()
		U.Safe("switch", cb, state)
	end)
	return function(v)
		v = v and true or false
		if v ~= state then state = v paint() end
	end, sw
end
-- segmented control; returns a setter
function U.Segmented(parent, options, value, cb, width, order)
	local seg = U.Frame({ Parent = parent, BackgroundColor3 = T.Raised, BackgroundTransparency = 0, Size = UDim2.fromOffset(width or 180, 30), LayoutOrder = order })
	U.Corner(8).Parent = seg
	U.Pad(3).Parent = seg
	U.Stroke(0.92).Parent = seg
	U.List(Enum.FillDirection.Horizontal, 2).Parent = seg
	local btns = {}
	local function paint()
		for opt, b in pairs(btns) do
			local sel = opt == value
			b.BackgroundTransparency = sel and 0 or 1
			b.TextColor3 = sel and T.Text or T.Sub
			if seg:GetAttribute("WsprMono") then U.Mono(b, sel) else b.Font = sel and T.Bold or T.Font end
		end
	end
	for i, opt in ipairs(options) do
		local b = U.Text({
			Class = "TextButton", Parent = seg, Text = opt, Font = T.Font, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center,
			BackgroundColor3 = T.Hover, Size = UDim2.new(1 / #options, -2 + 2 / #options, 1, 0), LayoutOrder = i,
		})
		U.Corner(6).Parent = b
		b.MouseButton1Click:Connect(function()
			if value == opt then return end
			value = opt
			paint()
			U.Safe("segment", cb, opt)
		end)
		btns[opt] = b
	end
	paint()
	return function(v) value = v paint() end, seg
end
function U.Field(parent, placeholder, width, order)
	local box = U.New("TextBox", {
		Parent = parent, Text = "", PlaceholderText = placeholder, PlaceholderColor3 = T.Muted, Font = T.Regular, TextSize = 13,
		TextColor3 = T.Text, TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false, BackgroundColor3 = T.Raised,
		BackgroundTransparency = 0, BorderSizePixel = 0, Size = UDim2.fromOffset(width or 200, 30), ClipsDescendants = true, LayoutOrder = order,
	}, { U.Corner(8), U.Pad(0, 10, 0, 10) })
	local st = U.Stroke(0.9)
	st.Parent = box
	box.Focused:Connect(function() U.Tween(st, 0.15, { Color = T.Accent, Transparency = 0.2 }) end)
	box.FocusLost:Connect(function() U.Tween(st, 0.2, { Color = T.White, Transparency = 0.9 }) end)
	return box
end
-- status chip: coloured dot + text on a tinted pill; returns an object with :Set(text, colour)
function U.Chip(parent, text, color, order)
	local c = U.Frame({ Parent = parent, BackgroundColor3 = color or T.Sub, BackgroundTransparency = 0.86, Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = order })
	U.Corner(UDim.new(1, 0)).Parent = c
	U.Pad(0, 10, 0, 8).Parent = c
	U.List(Enum.FillDirection.Horizontal, 6, nil, Enum.VerticalAlignment.Center).Parent = c
	local dot = U.Frame({ Parent = c, BackgroundColor3 = color or T.Sub, BackgroundTransparency = 0, Size = UDim2.fromOffset(6, 6), LayoutOrder = 1 })
	U.Corner(UDim.new(1, 0)).Parent = dot
	local l = U.Text({ Parent = c, Text = text, Font = T.Font, TextSize = 12, TextColor3 = T.Text, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 24), LayoutOrder = 2, TextTruncate = Enum.TextTruncate.None })
	local o = { Frame = c, Label = l, Dot = dot }
	function o.Set(_, t, col)
		if l.Text ~= t then l.Text = t end
		col = col or T.Sub
		dot.BackgroundColor3 = col
		c.BackgroundColor3 = col
	end
	return o
end
-- small tinted pill with text only (statuses like "Ready" / "12s")
function U.Pill(parent, text, color, order)
	local l = U.Text({
		Parent = parent, Text = text, Font = T.Bold, TextSize = 11, TextColor3 = color or T.Sub, TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundColor3 = color or T.Sub, BackgroundTransparency = 0.85, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 20),
		LayoutOrder = order, TextTruncate = Enum.TextTruncate.None,
	})
	U.Corner(UDim.new(1, 0)).Parent = l
	U.Pad(0, 8, 0, 8).Parent = l
	return l
end
function U.SetPill(l, text, color)
	if l.Text ~= text then l.Text = text end
	l.TextColor3 = color
	l.BackgroundColor3 = color
end
function U.Progress(parent, props)
	props = props or {}
	props.Parent = parent
	props.BackgroundColor3 = T.White
	props.BackgroundTransparency = 0.9
	props.Size = props.Size or UDim2.new(1, 0, 0, 4)
	local track = U.Frame(props)
	U.Corner(UDim.new(1, 0)).Parent = track
	local fill = U.Frame({ Parent = track, BackgroundColor3 = T.Accent, BackgroundTransparency = 0, Size = UDim2.fromScale(0, 1) })
	U.Corner(UDim.new(1, 0)).Parent = fill
	return function(frac, color)
		frac = math.clamp(tonumber(frac) or 0, 0, 1)
		fill.Size = UDim2.fromScale(frac, 1)
		fill.Visible = frac > 0
		if color then fill.BackgroundColor3 = color end
	end, track
end
function U.HealthColor(f)
	if f > 0.5 then return T.Good end
	if f > 0.25 then return T.Warn end
	return T.Bad
end
-- a big number tile
function U.Stat(parent, label, order, size)
	local c = U.Card(parent, order, { Size = size or UDim2.new(1, 0, 0, 92), AutomaticSize = Enum.AutomaticSize.None })
	U.Pad(14, 16, 12, 16).Parent = c
	U.Text({ Parent = c, Text = string.upper(label), Font = T.Bold, TextSize = 11, TextColor3 = T.Muted, Size = UDim2.new(1, 0, 0, 14) })
	local v = U.Text({ Parent = c, Text = "–", Font = T.Black, TextSize = 26, TextColor3 = T.Text, Position = UDim2.fromOffset(0, 20), Size = UDim2.new(1, 0, 0, 30) })
	local sub = U.Text({ Parent = c, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, Position = UDim2.fromOffset(0, 52), Size = UDim2.new(1, 0, 0, 14) })
	local setBar, bar = U.Progress(c, { Position = UDim2.new(0, 0, 1, -4), Size = UDim2.new(1, 0, 0, 4), Visible = false })
	return { Card = c, Value = v, Sub = sub, SetBar = setBar, Bar = bar }
end
-- key / value row
function U.KV(parent, key, value, order, valueColor)
	local row = U.Frame({ Parent = parent, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = order })
	U.Text({ Parent = row, Text = key, Font = T.Regular, TextSize = 13, TextColor3 = T.Sub, Size = UDim2.new(0.5, -6, 1, 0) })
	return U.Text({
		Parent = row, Text = value or "", Font = T.Font, TextSize = 13, TextColor3 = valueColor or T.Text, RichText = true,
		TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.new(0.5, -6, 1, 0),
	}), row
end
-- a settings row: title + description on the left, a control slot on the right
U.DESC_MAX = 95   -- longer than this doesn't fit on the line: the rest is in the "?" next to the title
function U.OptionRow(parent, title, desc, order, slotWidth)
	local row = U.Frame({ Parent = parent, Size = UDim2.new(1, 0, 0, desc and 44 or 32), LayoutOrder = order })
	local sw = slotWidth or 60
	U.Text({ Parent = row, Text = title, Font = T.Font, TextSize = 13, TextColor3 = T.Text, Position = UDim2.fromOffset(0, desc and 4 or 0), Size = UDim2.new(1, -sw - 12, 0, desc and 18 or 32) })
	if desc then
		U.Text({ Parent = row, Text = desc, Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, Position = UDim2.fromOffset(0, 23), Size = UDim2.new(1, -sw - 12, 0, 16) })
		if #desc > U.DESC_MAX then
			U.Help(row, desc, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, U.TextWidth(title, 13, T.Font) + 7, 0, 13) }, title)
		end
	end
	local slot = U.Frame({ Parent = row, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.new(0, sw, 0, 30) })
	U.List(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center).Parent = slot
	return row, slot
end
function U.Empty(parent, title, body, order, height)
	local f = U.Frame({ Parent = parent, Size = UDim2.new(1, 0, 0, height or 96), LayoutOrder = order })
	local ring = U.Frame({ Parent = f, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 8), Size = UDim2.fromOffset(30, 30), BackgroundColor3 = T.White, BackgroundTransparency = 0.95 })
	U.Corner(UDim.new(1, 0)).Parent = ring
	U.Stroke(0.85, T.Muted, 1.5).Parent = ring
	local dot = U.Frame({ Parent = ring, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(8, 8), BackgroundColor3 = T.Muted, BackgroundTransparency = 0 })
	U.Corner(UDim.new(1, 0)).Parent = dot
	local t = U.Text({ Parent = f, Text = title, Font = T.Bold, TextSize = 13, TextColor3 = T.Text, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 46), Size = UDim2.new(1, 0, 0, 18) })
	local b = U.Text({ Parent = f, Text = body or "", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 66), Size = UDim2.new(1, 0, 0, 16) })
	return f, t, b
end
function U.Logo(parent, size, props)
	props = props or {}
	props.Parent = parent
	props.BackgroundColor3 = T.White
	props.BackgroundTransparency = 0
	props.Size = UDim2.fromOffset(size, size)
	local f = U.Frame(props)
	U.Corner(math.floor(size * 0.3)).Parent = f
	local g = U.New("UIGradient", { Rotation = 135, Parent = f })
	Theme.Bind(g, "Color", T.Logo)
	local letter = U.Text({ Parent = f, Text = "W", Font = T.Black, TextSize = math.floor(size * 0.46), TextColor3 = T.White, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), TextTruncate = Enum.TextTruncate.None })
	-- Wspr's emblem over the "W" tile once it's downloaded (the tile stays where pictures can't load)
	local img = U.New("ImageLabel", { Parent = f, Name = "Emblem", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Image = "", ScaleType = Enum.ScaleType.Crop, ImageTransparency = 1 })
	img:SetAttribute("WsprFixed", true)
	U.Corner(math.floor(size * 0.3)).Parent = img
	local function show(id, animate)
		if not img.Parent then return end
		img.Image = id
		letter.Visible = false
		U.Tween(img, animate and 0.3 or 0, { ImageTransparency = 0 })
	end
	if App.LogoImage then
		local id = App.LogoImage(function(x) show(x, true) end)
		if id then show(id, false) end
	end
	return f
end
-- a rounded tile with a hash colour and a short label (towers in tables, loadout cards)
function U.Avatar(parent, text, color, size, props)
	props = props or {}
	props.Parent = parent
	props.BackgroundColor3 = color
	props.BackgroundTransparency = 0.8
	props.Size = UDim2.fromOffset(size, size)
	local f = U.Frame(props)
	U.Corner(math.floor(size * 0.28)).Parent = f
	U.Stroke(0.6, color, 1).Parent = f
	local l = U.Text({ Parent = f, Text = text, Font = T.Black, TextSize = math.floor(size * 0.4), TextColor3 = color:Lerp(T.White, 0.35), TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), TextTruncate = Enum.TextTruncate.None })
	return f, l
end
function U.Initials(name)
	name = tostring(name or "?")
	local a, b = string.match(name, "^(%w)%w*%s+(%w)")
	if a then return string.upper(a .. b) end
	return string.upper(string.sub(name, 1, 1)) .. string.lower(string.sub(name, 2, 2))
end

--// ----------------------------------------------------------
--// TOWER PICTURES  (towers/<name>.png on GitHub, downloaded once into the executor's workspace)
--// ----------------------------------------------------------
App.IMG_BASE = "https://raw.githubusercontent.com/" .. REPO .. "/main/towers/"
App.IMG_DIR = "Wspr/towers1"   -- bump the number when the pictures change, so everyone downloads them again
App.IMG_KEYS = {}
for _, k in ipairs(string.split([[
aaturret,armoredfactory,artillery,aviator,barracks,behemothfactory,bubbleblower,chickenhouse,
combatdrone,combatmedic,commander,commando,cryoblaster,cryohelicopter,cryomortar,cryoranger,edj,
farm,flametrooper,goldenjuggernaut,goldenminelayer,goldenmobster,goldenranger,goldenwarship,googunner,
grenadier,helicopter,icebreaker,jettrooper,john,juggernaut,lasergunner,machinegunner,medic,
minelayer,missiletrooper,mlrs,mobster,noobtuber,oilderrick,operator,patrolboat,phaser,psychoslayer,
railgunner,ranger,refractor,relic,scarecrow,scout,scouthelicopter,sentry,shieldtower,shocktrooper,
shotgunner,slammerbase,sniper,stinger,toxicnator,trolltower,voidtraitor,warmachinefactory,warship,
xwm,zed
]], ",")) do
	k = string.gsub(k, "%s", "")
	if k ~= "" then App.IMG_KEYS[k] = true end
end
App.Img = { Cache = {}, Wait = {}, Pending = {}, Busy = 0, Got = 0, Failed = 0 }
-- "Cryo Blaster" -> "cryoblaster"; "Slammer" -> "slammerbase", "Shield Tower" -> "shieldtower", "XWM Turret" -> "xwm"
App.Img.Missed = {}
function App.ImgKey(name)
	local k = string.gsub(string.lower(tostring(name or "")), "[^%w]", "")
	if k == "" then return nil end
	if App.IMG_KEYS[k] then return k end
	for _, suf in ipairs({ "tower", "base", "factory", "turret" }) do
		if App.IMG_KEYS[k .. suf] then return k .. suf end
		if #k > #suf and string.sub(k, -#suf) == suf and App.IMG_KEYS[string.sub(k, 1, -#suf - 1)] then return string.sub(k, 1, -#suf - 1) end
	end
	if not App.Img.Missed[k] then   -- say once which names have no picture, so a missing one is easy to spot in the report
		App.Img.Missed[k] = true
		Con.Log("INFO", "tower picture: no picture for \"" .. tostring(name) .. "\"")
	end
	return nil
end
function App.AssetFn()
	if typeof(getcustomasset) == "function" then return getcustomasset end
	local f = G.getsynasset
	return typeof(f) == "function" and f or nil
end
function App.ImgCan()
	if not Cfg.TowerPics then return false end
	return App.AssetFn() ~= nil and typeof(writefile) == "function" and typeof(isfile) == "function"
end
-- a tower's picture (a content id), or nil for now: cb(id) runs once it's been downloaded
function App.TowerImage(name, cb)
	local key = App.ImgKey(name)
	if not key or not App.ImgCan() then return nil end
	local c = App.Img.Cache[key]
	if c then return c end
	if c == false then return nil end
	if cb then
		local w = App.Img.Wait[key] or {}
		table.insert(w, cb)
		App.Img.Wait[key] = w
	end
	if not App.Img.Pending[key] then
		App.Img.Pending[key] = true
		task.spawn(App.ImgFetch, key)
	end
	return nil
end
function App.ImgFetch(key)
	while App.Img.Busy >= 4 do task.wait(0.1) end   -- a few at a time
	App.Img.Busy += 1
	local path = App.IMG_DIR .. "/" .. key .. ".png"
	local ok, id = pcall(function()
		if not isfile(path) then
			if typeof(makefolder) == "function" then
				pcall(makefolder, "Wspr")
				pcall(makefolder, App.IMG_DIR)
			end
			local data = game:HttpGet(App.IMG_BASE .. key .. ".png")
			if type(data) ~= "string" or #data < 64 or string.sub(data, 2, 4) ~= "PNG" then error("the download wasn't a picture") end
			writefile(path, data)
		end
		local okA, got = pcall(App.AssetFn(), path)
		if not okA or type(got) ~= "string" or got == "" then
			-- a saved file that won't load (half-written, or from an old upload): fetch it once more
			if typeof(delfile) == "function" then pcall(delfile, path) end
			local data = game:HttpGet(App.IMG_BASE .. key .. ".png")
			if type(data) ~= "string" or #data < 64 or string.sub(data, 2, 4) ~= "PNG" then error("the download wasn't a picture") end
			writefile(path, data)
			got = App.AssetFn()(path)
		end
		return got
	end)
	App.Img.Busy -= 1
	App.Img.Pending[key] = nil
	local waiting = App.Img.Wait[key] or {}
	App.Img.Wait[key] = nil
	if ok and type(id) == "string" and id ~= "" then
		App.Img.Cache[key] = id
		App.Img.Got += 1
		for _, cb in ipairs(waiting) do pcall(cb, id) end
	else
		App.Img.Cache[key] = false
		App.Img.Failed += 1
		Con.Log("INFO", "tower picture " .. key .. ": " .. tostring(id))
	end
end
-- Wspr's emblem (brand/logo128.png on GitHub, downloaded once like the tower pictures): a content id, or nil
-- for now and cb(id) once it's there. Needs the same executor functions as the pictures, not the setting
App.LOGO_URL = "https://raw.githubusercontent.com/" .. REPO .. "/main/brand/logo128.png"
App.LOGO_FILE = "Wspr/logo1.png"   -- bump the number when the logo changes
App.LogoPic = { Id = nil, Wait = {}, Busy = false }
function App.LogoImage(cb)
	local L = App.LogoPic
	if L.Id then return L.Id end
	if L.Id == false or not (App.AssetFn() and typeof(writefile) == "function" and typeof(isfile) == "function") then return nil end
	if cb then table.insert(L.Wait, cb) end
	if L.Busy then return nil end
	L.Busy = true
	task.spawn(function()
		local ok, id = pcall(function()
			if not isfile(App.LOGO_FILE) then
				if typeof(makefolder) == "function" then pcall(makefolder, "Wspr") end
				local data = game:HttpGet(App.LOGO_URL)
				if type(data) ~= "string" or #data < 64 or string.sub(data, 2, 4) ~= "PNG" then error("the download wasn't a picture") end
				writefile(App.LOGO_FILE, data)
			end
			return App.AssetFn()(App.LOGO_FILE)
		end)
		L.Busy = false
		local waiting = L.Wait
		L.Wait = {}
		if ok and type(id) == "string" and id ~= "" then
			L.Id = id
			for _, f in ipairs(waiting) do pcall(f, id) end
		else
			L.Id = false
			Con.Log("INFO", "logo: " .. tostring(id))
		end
	end)
	return nil
end
-- a tower's picture on its colour tile; the letters until the picture is there (or if there isn't one)
function App.TowerIcon(parent, name, size, props, dim)
	local f, letters = U.Avatar(parent, U.Initials(name), T.NameColor(name), size, props)
	local img = U.New("ImageLabel", {
		Parent = f, Name = "Picture", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Image = "",
		ScaleType = Enum.ScaleType.Fit, ImageTransparency = dim and 0.55 or 0,
	})
	local function show(id)
		if not img.Parent then return end
		img.Image = id
		letters.Visible = false
	end
	local id = App.TowerImage(name, show)
	if id then show(id) end
	return f, img
end

--// ----------------------------------------------------------
--// ICONS  (drawn from frames, so they look the same on every client)
--// ----------------------------------------------------------
App.ICONS = {}
local function iconPart(box, x, y, w, h, r, ring)
	local f = U.Frame({ Parent = box, BackgroundColor3 = T.Sub, BackgroundTransparency = ring and 1 or 0, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h) })
	if r then U.Corner(r).Parent = f end
	local st
	if ring then
		st = U.Stroke(0, T.Sub, ring)
		st.Parent = f
	end
	return { F = f, S = st }
end
function App.ICONS.overview(b) return { iconPart(b, 0, 0, 7, 7, 2), iconPart(b, 9, 0, 7, 7, 2), iconPart(b, 0, 9, 7, 7, 2), iconPart(b, 9, 9, 7, 7, 2) } end
function App.ICONS.towers(b) return { iconPart(b, 1, 8, 4, 8, 1), iconPart(b, 6, 2, 4, 14, 1), iconPart(b, 11, 5, 4, 11, 1) } end
function App.ICONS.loadout(b) return { iconPart(b, 0, 1, 3, 3, 1), iconPart(b, 5, 1, 11, 3, 1), iconPart(b, 0, 6.5, 3, 3, 1), iconPart(b, 5, 6.5, 11, 3, 1), iconPart(b, 0, 12, 3, 3, 1), iconPart(b, 5, 12, 11, 3, 1) } end
function App.ICONS.replace(b) return { iconPart(b, 1.5, 1.5, 13, 13, UDim.new(1, 0), 2), iconPart(b, 10, 0, 6, 6, UDim.new(1, 0)) } end
function App.ICONS.abilities(b) return { iconPart(b, 0.5, 0.5, 15, 15, UDim.new(1, 0), 1.5), iconPart(b, 4.5, 4.5, 7, 7, UDim.new(1, 0)) } end
function App.ICONS.upgrades(b) return { iconPart(b, 0.75, 0.75, 14.5, 14.5, 4, 1.5), iconPart(b, 7, 3.5, 2, 9, 1), iconPart(b, 3.5, 7, 9, 2, 1) } end
function App.ICONS.strategy(b) return { iconPart(b, 0, 0.5, 6, 6, UDim.new(1, 0)), iconPart(b, 8.5, 2.5, 7.5, 2, 1), iconPart(b, 0, 9, 16, 2, 1), iconPart(b, 0, 13.5, 11, 2, 1) } end
function App.ICONS.join(b)
	return { iconPart(b, 0.5, 0.5, 15, 15, UDim.new(1, 0), 1.5), iconPart(b, 6, 4.5, 1.5, 7, 0), iconPart(b, 7.5, 5.5, 1.5, 5, 0), iconPart(b, 9, 6.5, 1.5, 3, 0) }
end
function App.ICONS.match(b) return { iconPart(b, 2, 1, 2, 14, 1), iconPart(b, 4, 1, 10, 7, 2) } end
function App.ICONS.players(b) return { iconPart(b, 4.5, 0, 7, 7, UDim.new(1, 0)), iconPart(b, 1.5, 9, 13, 7, 3) } end
function App.ICONS.settings(b)
	return { iconPart(b, 0, 2.5, 16, 2, 1), iconPart(b, 0, 7, 16, 2, 1), iconPart(b, 0, 11.5, 16, 2, 1),
		iconPart(b, 2, 1, 5, 5, UDim.new(1, 0)), iconPart(b, 9, 5.5, 5, 5, UDim.new(1, 0)), iconPart(b, 5, 10, 5, 5, UDim.new(1, 0)) }
end
function App.ICONS.battles(b)
	return { iconPart(b, 1.5, 0.75, 13, 14.5, 3, 1.5), iconPart(b, 4.5, 4.5, 7, 1.5, 1), iconPart(b, 4.5, 7.5, 7, 1.5, 1), iconPart(b, 4.5, 10.5, 4.5, 1.5, 1) }
end
function App.ICONS.profiles(b)
	return { iconPart(b, 4.5, 0.75, 10.75, 10.75, 3, 1.5), iconPart(b, 0.75, 4.5, 10.75, 10.75, 3, 1.5), iconPart(b, 4, 8, 4, 4, UDim.new(1, 0)) }
end
function App.ICONS.theme(b)
	return { iconPart(b, 0.5, 0.5, 15, 15, UDim.new(1, 0), 1.5), iconPart(b, 3.5, 6.5, 3, 3, UDim.new(1, 0)), iconPart(b, 6.5, 3.5, 3, 3, UDim.new(1, 0)), iconPart(b, 9.5, 6.5, 3, 3, UDim.new(1, 0)) }
end
function App.ICONS.about(b)
	local parts = { iconPart(b, 0.5, 0.5, 15, 15, UDim.new(1, 0), 1.5), iconPart(b, 7, 3.5, 2, 2, 1), iconPart(b, 7, 7, 2, 6, 1) }
	return parts
end
function App.Icon(kind, parent, props)
	props = props or {}
	props.Parent = parent
	props.Size = UDim2.fromOffset(16, 16)
	local box = U.Frame(props)
	local parts = App.ICONS[kind] and App.ICONS[kind](box) or {}
	local function set(c)
		for _, p in ipairs(parts) do
			if p.S then p.S.Color = c else p.F.BackgroundColor3 = c end
		end
	end
	return box, set
end

--// ----------------------------------------------------------
--// WINDOW SHELL
--// ----------------------------------------------------------
function App.WinSize() local s = App.SIZES[Cfg.Zoomed and 2 or 1] return s[1], s[2] end
App.Holder = U.Frame({ Parent = App.Root, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(App.WinSize()) })
if type(Cfg.WinPos) == "table" and #Cfg.WinPos == 4 and type(Cfg.WinPos[1]) == "number" then
	App.Holder.Position = UDim2.new(Cfg.WinPos[1], Cfg.WinPos[2], Cfg.WinPos[3], Cfg.WinPos[4])
end
App.Scale = U.New("UIScale", { Parent = App.Holder })
-- glass: white under a theme gradient (so the gradient's colours are the window's colours), slightly see-through
App.Win = U.Frame({ Parent = App.Holder, BackgroundColor3 = T.White, BackgroundTransparency = 0.08, Size = UDim2.fromScale(1, 1) })
U.Corner(14).Parent = App.Win
U.Hairline(App.Win)
App.WinGrad = U.New("UIGradient", { Parent = App.Win, Rotation = 90 })
Theme.Bind(App.WinGrad, "Color", function() return T.GlassSeq() end)
Theme.Bind(App.WinGrad, "Rotation", function() return T.GlassAngle or 90 end)

-- sidebar
App.Side = U.Frame({ Parent = App.Win, BackgroundColor3 = T.Side, BackgroundTransparency = 0, Size = UDim2.new(0, App.SIDE, 1, 0) })
U.Corner(14).Parent = App.Side
U.Frame({ Parent = App.Side, BackgroundColor3 = T.Side, BackgroundTransparency = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 14, 1, 0) })
U.Line(App.Win, true, { Position = UDim2.fromOffset(App.SIDE, 0), BackgroundTransparency = U.HAIR })   -- the sidebar's hairline edge
App.SideHead = U.Text({ Class = "TextButton", Parent = App.Side, Text = "", Size = UDim2.new(1, 0, 0, 68) })

-- content column: a title strip on top (drag it to move; window buttons on the right), then the pages
App.Content = U.Frame({ Parent = App.Win, Position = UDim2.fromOffset(App.SIDE + 1, 0), Size = UDim2.new(1, -App.SIDE - 1, 1, 0), ClipsDescendants = true })
App.TitleBar = U.Text({ Class = "TextButton", Parent = App.Content, Text = "", Size = UDim2.new(1, 0, 0, App.TITLE), ZIndex = 5 })
App.Status = U.Frame({ Parent = App.Content, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, App.BAR) })
U.Line(App.Status, false, { BackgroundTransparency = 0.93 })
App.StatusL = U.Text({ Parent = App.Status, Text = "", Font = T.Mono, TextSize = 12, TextColor3 = T.Sub, RichText = true, Position = UDim2.fromOffset(20, 0), Size = UDim2.new(0.4, -20, 1, 0) })
App.StatusR = U.Text({
	Parent = App.Status, Text = "", Font = T.Mono, TextSize = 12, TextColor3 = T.Sub, RichText = true, TextXAlignment = Enum.TextXAlignment.Right,
	AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -18, 0, 0), Size = UDim2.new(0.6, -18, 1, 0),
})

-- dragging (sidebar top + every page header). The window can't be left off screen.
function App.ClampWindow(ease)
	local cam = workspace.CurrentCamera
	if not cam then return end
	local vp = cam.ViewportSize
	local s = App.Scale.Scale
	local w, h = App.Holder.Size.X.Offset * s, App.Holder.Size.Y.Offset * s
	local p = App.Holder.Position
	local cx = p.X.Scale * vp.X + p.X.Offset
	local cy = p.Y.Scale * vp.Y + p.Y.Offset
	cx = math.clamp(cx, 90 - w / 2, vp.X - 90 + w / 2)
	cy = math.clamp(cy, h / 2, math.max(h / 2, vp.Y - 60 + h / 2))
	local to = UDim2.new(0.5, cx - vp.X * 0.5, 0.5, cy - vp.Y * 0.5)
	if ease then U.Tween(App.Holder, 0.22, { Position = to }) else App.Holder.Position = to end
	return to
end
function App.SavePos(p)
	p = p or App.Holder.Position
	Cfg.WinPos = { p.X.Scale, p.X.Offset, p.Y.Scale, p.Y.Offset }
	Store.Save()
end
-- onClick (optional): a press that ends without moving the window is a click
function U.Drag(handle, onClick)
	handle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			local d = { Mouse = Vector2.new(input.Position.X, input.Position.Y), Pos = App.Holder.Position }
			App.DragFrom = d
			local c
			c = input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					App.DragFrom = nil
					c:Disconnect()
					if onClick and not d.Moved then
						App.Holder.Position = d.Pos
						U.Safe("click", onClick)
						return
					end
					App.SavePos(App.ClampWindow(true))
				end
			end)
		end
	end)
end
On(S.UserInputService.InputChanged, function(input)
	local d = App.DragFrom
	if d and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		local delta = Vector2.new(input.Position.X, input.Position.Y) - d.Mouse
		if delta.Magnitude > 4 then d.Moved = true end
		App.Holder.Position = UDim2.new(d.Pos.X.Scale, d.Pos.X.Offset + delta.X, d.Pos.Y.Scale, d.Pos.Y.Offset + delta.Y)
	end
end)
U.Drag(App.SideHead)
-- Larger minimise: a click on the top bar (not a drag) minimises
U.Drag(App.TitleBar, function() if Cfg.BigMinimize then App.Minimize() end end)

-- fit to the screen, times the interface size you picked in Settings
function App.Fit()
	local cam = workspace.CurrentCamera
	if not cam then return end
	local vp = cam.ViewportSize
	local w, h = App.WinSize()
	local want = tonumber(Cfg.UIScale) or 1
	App.BaseScale = math.clamp(math.min(want, (vp.X - 40) / w, (vp.Y - 40) / h), 0.45, 1.5)
	App.Scale.Scale = App.BaseScale
	App.ClampWindow()
	if App.ClampHud then App.ClampHud() end
end
App.Fit()
if workspace.CurrentCamera then On(workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"), App.Fit) end

--// ----------------------------------------------------------
--// WINDOW BUTTONS (minimise, maximise, close: top right) + BRAND
--// ----------------------------------------------------------
App.QuitArmed = 0
App.WinBtns = U.Frame({ Parent = App.TitleBar, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 6), Size = UDim2.fromOffset(3 * 40 + 2 * 2, 26), ZIndex = 6 })
U.List(Enum.FillDirection.Horizontal, 2, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center).Parent = App.WinBtns
-- draws the icon from thin frames (the same on every client): "min" a line, "max" four corners, "close" an X
function App.WinIcon(kind, parent)
	local box = U.Frame({ Parent = parent, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(10, 10), ZIndex = 8 })
	local parts = {}
	local function bar(x, y, w, h, rot)
		local f = U.Frame({ Parent = box, BackgroundColor3 = T.Sub, BackgroundTransparency = 0, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), Rotation = rot or 0, ZIndex = 8 })
		table.insert(parts, f)
	end
	if kind == "min" then
		bar(0, 5, 10, 1)
	elseif kind == "max" then
		bar(0, 0, 3, 1) bar(0, 0, 1, 3)        -- top left
		bar(7, 0, 3, 1) bar(9, 0, 1, 3)        -- top right
		bar(0, 9, 3, 1) bar(0, 7, 1, 3)        -- bottom left
		bar(7, 9, 3, 1) bar(9, 7, 1, 3)        -- bottom right
	else
		bar(-2, 4.5, 14, 1, 45) bar(-2, 4.5, 14, 1, -45)
	end
	return function(c) for _, f in ipairs(parts) do f.BackgroundColor3 = c end end, box, parts
end
function App.WinButton(kind, order, cb)
	local b = U.Text({ Class = "TextButton", Parent = App.WinBtns, Text = "", BackgroundColor3 = T.White, BackgroundTransparency = 1, Size = UDim2.fromOffset(40, 26), LayoutOrder = order, ZIndex = 7 })
	U.Corner(6).Parent = b
	local setIcon, box, parts = App.WinIcon(kind, b)
	local hover = false
	local function paint(animate)
		if kind == "close" and hover then
			b.BackgroundColor3 = rgb(232, 17, 35)
			U.Look(b, { BackgroundTransparency = 0 }, animate)
			setIcon(T.White)
		else
			if not (kind == "close" and animate) then b.BackgroundColor3 = T.White end
			U.Look(b, { BackgroundTransparency = hover and 0.92 or 1 }, animate)
			setIcon(hover and T.Text or T.Sub)
		end
	end
	Theme.Paint(b, paint)
	b.MouseEnter:Connect(function() hover = true paint(true) end)
	b.MouseLeave:Connect(function() hover = false paint(true) end)
	b.MouseButton1Click:Connect(function() U.Safe("window button " .. kind, cb) end)
	return b, box, parts
end
App.MinBtn, App.MinBox, App.MinParts = App.WinButton("min", 1, function() App.Minimize() end)
App.WinButton("max", 2, function() App.SetZoom(not Cfg.Zoomed) end)
App.WinButton("close", 3, function()
	if os.clock() - App.QuitArmed < 2.5 then G.Wspr.Unload() return end
	App.QuitArmed = os.clock()
	App.Flash("Click × again to quit Wspr (or press " .. Cfg.UnloadKey .. ")", T.Bad)
end)
-- Larger minimise: a wider button with a thicker dash, and a handle in the middle of the top bar that
-- lights up under the mouse ("Click to minimise")
App.TopHandle = U.Frame({ Parent = App.TitleBar, BackgroundColor3 = T.White, BackgroundTransparency = 0.8, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), Size = UDim2.fromOffset(56, 5), Visible = false, ZIndex = 6 })
U.Corner(UDim.new(1, 0)).Parent = App.TopHandle
App.TopHint = U.Text({ Parent = App.TitleBar, Text = "Click to minimise", Font = T.Regular, TextSize = 11, TextColor3 = T.Sub, TextTransparency = 1, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0.5, 46, 0.5, 0), Size = UDim2.fromOffset(130, 14), Visible = false, ZIndex = 6 })
function App.TopHover(on)
	if not Cfg.BigMinimize then return end
	local q, o = Enum.EasingStyle.Quint, Enum.EasingDirection.Out
	U.Tween(App.TopHandle, 0.18, { Size = UDim2.fromOffset(on and 76 or 56, 5), BackgroundColor3 = on and T.Accent or T.White, BackgroundTransparency = on and 0.25 or 0.8 }, q, o)
	U.Tween(App.TopHint, 0.18, { TextTransparency = on and 0.1 or 1, Position = UDim2.new(0.5, on and 50 or 46, 0.5, 0) }, q, o)
end
App.TitleBar.MouseEnter:Connect(function() App.TopHover(true) end)
App.TitleBar.MouseLeave:Connect(function() App.TopHover(false) end)
function App.ApplyBigMin(animate)
	local big = Cfg.BigMinimize and true or false
	local q, o = Enum.EasingStyle.Quint, Enum.EasingDirection.Out
	local t = animate and 0.2 or 0
	local bw = big and 64 or 40
	App.WinBtns.Size = UDim2.fromOffset(bw + 40 + 40 + 2 * 2, 26)
	U.Tween(App.MinBtn, t, { Size = UDim2.fromOffset(bw, 26) }, q, o)
	U.Tween(App.MinBox, t, { Size = UDim2.fromOffset(big and 20 or 10, 10) }, q, o)
	local dash = App.MinParts and App.MinParts[1]
	if dash then
		if not dash:FindFirstChildOfClass("UICorner") then U.Corner(UDim.new(1, 0)).Parent = dash end
		U.Tween(dash, t, { Size = UDim2.fromOffset(big and 20 or 10, big and 3 or 1), Position = UDim2.fromOffset(0, big and 3.5 or 5) }, q, o)
	end
	App.TopHandle.Visible, App.TopHint.Visible = big, big
	if not big then App.TopHint.TextTransparency = 1 end
end
App.ApplyBigMin(false)
function App.SetZoom(z)
	Cfg.Zoomed = z and true or false
	Store.Save()
	U.Tween(App.Holder, 0.35, { Size = UDim2.fromOffset(App.WinSize()) })
	task.delay(0.36, App.Fit)
	task.delay(0.4, function() Reg.Dirty = true end)
end

do
	local logo = U.Logo(App.SideHead, 36, { Position = UDim2.fromOffset(16, 18) })
	logo.Name = "Logo"
	U.Text({ Parent = App.SideHead, Text = "Wspr", Font = T.Black, TextSize = 17, TextColor3 = T.Text, Position = UDim2.fromOffset(62, 18), Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X })
	local ver = U.Text({
		Parent = App.SideHead, Text = VERSION, Font = T.Bold, TextSize = 10, TextColor3 = T.Accent, TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundColor3 = T.Accent, BackgroundTransparency = 0.82, Position = UDim2.fromOffset(62 + U.TextWidth("Wspr", 17, T.Black) + 8, 20), Size = UDim2.fromOffset(0, 17),
		AutomaticSize = Enum.AutomaticSize.X, TextTruncate = Enum.TextTruncate.None,
	})
	U.Corner(UDim.new(1, 0)).Parent = ver
	U.Pad(0, 6, 0, 6).Parent = ver
	Theme.Bind(ver, "TextColor3", function() return T.AccentHi end)
	Theme.Bind(ver, "BackgroundColor3", function() return T.Accent end)
	U.Text({ Parent = App.SideHead, Text = "Tower Defense X", Font = T.Regular, TextSize = 12, TextColor3 = T.Muted, Position = UDim2.fromOffset(62, 38), Size = UDim2.fromOffset(150, 16) })
end

--// ----------------------------------------------------------
--// SIDEBAR NAV  (items placed by hand so the selection highlight can glide between them)
--// ----------------------------------------------------------
-- a small amber tag like "BETA" (x, y: where its left edge and vertical centre go)
function App.TagPill(parent, text, x, y, z)
	local l = U.Text({
		Parent = parent, Text = text, Font = T.Bold, TextSize = 9, TextColor3 = T.Warn, TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundColor3 = T.Warn, BackgroundTransparency = 0.84, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(0, 15), AutomaticSize = Enum.AutomaticSize.X, ZIndex = z, TextTruncate = Enum.TextTruncate.None,
	})
	U.Corner(UDim.new(1, 0)).Parent = l
	U.Pad(0, 5, 0, 5).Parent = l
	Theme.Paint(l, function() l.TextColor3 = T.Warn l.BackgroundColor3 = T.Warn end)
	return l
end
App.NAV = {
	{ "Overview", "overview", "General" }, { "Towers", "towers" }, { "Loadout", "loadout" },
	{ "Auto-replace", "replace", "Automation" }, { "Abilities", "abilities" }, { "Upgrades", "upgrades" }, { "Strategy", "strategy", nil, "BETA" }, { "Battle log", "battles" },
	{ "Match", "match", "Match" }, { "Players", "players" },
	{ "Profiles", "profiles", "Wspr" }, { "Theme", "theme" }, { "Settings", "settings" }, { "About", "about" },
}
if Live.Lobby then
	-- the lobby has no towers or waves: just what's useful before a match
	App.NAV = {
		{ "Auto join", "join", "Lobby", "BETA" }, { "Strategy", "strategy", nil, "BETA" }, { "Battle log", "battles" },
		{ "Profiles", "profiles", "Wspr" }, { "Theme", "theme" }, { "Settings", "settings" }, { "About", "about" },
	}
end
App.NavList = U.Frame({ Parent = App.Side, Position = UDim2.fromOffset(10, 72), Size = UDim2.new(1, -20, 1, -148), ClipsDescendants = true })
App.NavSel = U.Frame({ Parent = App.NavList, BackgroundColor3 = T.Accent, BackgroundTransparency = 0.84, Size = UDim2.new(1, 0, 0, 26), ZIndex = 1 })
U.Corner(8).Parent = App.NavSel
Theme.Bind(App.NavSel, "BackgroundColor3", function() return T.Accent end)
do
	local bar = U.Frame({ Parent = App.NavSel, BackgroundColor3 = T.Accent, BackgroundTransparency = 0, Position = UDim2.new(0, 0, 0.5, -7), Size = UDim2.fromOffset(3, 14) })
	U.Corner(UDim.new(1, 0)).Parent = bar
	Theme.Bind(bar, "BackgroundColor3", function() return T.Accent end)
	local y = 0
	local step = 28
	do
		local groups = 0
		for _, spec in ipairs(App.NAV) do if spec[3] then groups += 1 end end
		local room = App.SIZES[1][2] - 148
		local need = #App.NAV * 28 + groups * 23 - 5
		if need > room then step = math.max(26, math.floor((room - groups * 23 + 5) / #App.NAV)) end
	end
	for i, spec in ipairs(App.NAV) do
		local name, icon, group = spec[1], spec[2], spec[3]
		if group then
			if i > 1 then y += 5 end
			U.Text({ Parent = App.NavList, Text = string.upper(group), Font = T.Bold, TextSize = 10, TextColor3 = T.Muted, Position = UDim2.fromOffset(10, y), Size = UDim2.new(1, -20, 0, 16), ZIndex = 2 })
			y += 18
		end
		local b = U.Text({ Class = "TextButton", Parent = App.NavList, Text = "", BackgroundColor3 = T.White, BackgroundTransparency = 1, Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, 26), ZIndex = 2 })
		U.Corner(8).Parent = b
		local _, setIcon = App.Icon(icon, b, { Position = UDim2.new(0, 11, 0.5, -8), ZIndex = 3 })
		local label = U.Text({ Parent = b, Text = name, Font = T.Font, TextSize = 13, TextColor3 = T.Sub, Position = UDim2.fromOffset(36, 0), Size = UDim2.new(1, -84, 1, 0), ZIndex = 3 })
		if spec[4] then App.TagPill(b, spec[4], 36 + U.TextWidth(name, 13, T.Bold) + 6, 13, 3) end
		local badge = U.Text({
			Parent = b, Text = "", Font = T.Bold, TextSize = 11, TextColor3 = T.Sub, TextXAlignment = Enum.TextXAlignment.Center,
			BackgroundColor3 = T.White, BackgroundTransparency = 0.92, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0),
			Size = UDim2.fromOffset(0, 18), AutomaticSize = Enum.AutomaticSize.X, Visible = false, ZIndex = 3, TextTruncate = Enum.TextTruncate.None,
		})
		U.Corner(UDim.new(1, 0)).Parent = badge
		U.Pad(0, 6, 0, 6).Parent = badge
		local dot = U.Frame({ Parent = b, BackgroundColor3 = T.Muted, BackgroundTransparency = 0, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(7, 7), Visible = false, ZIndex = 3 })
		U.Corner(UDim.new(1, 0)).Parent = dot
		local item = { Btn = b, Label = label, Badge = badge, Dot = dot, SetIcon = setIcon, Y = y }
		App.Nav[name] = item
		b.MouseEnter:Connect(function() item.Hover = true App.PaintNav(true) end)
		b.MouseLeave:Connect(function() item.Hover = false App.PaintNav(true) end)
		b.MouseButton1Click:Connect(function() App.Go(name) end)
		y += step
	end
	App.NavHeight = y
end
-- pages reached from another page, not the sidebar: the sidebar keeps their parent lit
App.SubPages = { Teach = "Settings" }
function App.PaintNav(animate)
	for n, item in pairs(App.Nav) do
		local sel = n == (App.SubPages[Cfg.Page] or Cfg.Page)
		U.Look(item.Btn, { BackgroundTransparency = (not sel and item.Hover) and 0.95 or 1 }, animate)
		U.Look(item.Label, { TextColor3 = sel and T.Text or (item.Hover and T.Text or T.Sub) }, animate)
		item.Label.Font = sel and T.Bold or T.Font
		item.SetIcon(sel and T.AccentHi or (item.Hover and T.Text or T.Muted))
	end
end
Theme.Paint(App.NavList, App.PaintNav)
-- badge text / colour, or a status dot
function App.NavBadge(name, text, color)
	local item = App.Nav[name]
	if not item then return end
	item.Badge.Visible = text ~= nil and text ~= ""
	if text and item.Badge.Text ~= text then item.Badge.Text = text end
	item.Badge.TextColor3 = color or T.Sub
	item.Badge.BackgroundColor3 = color or T.White
	item.Badge.BackgroundTransparency = color and 0.84 or 0.92
end
function App.NavDot(name, color)
	local item = App.Nav[name]
	if not item then return end
	item.Dot.Visible = color ~= nil and not item.Badge.Visible
	if color then item.Dot.BackgroundColor3 = color end
end

-- live status card at the bottom of the sidebar
App.SideCard = U.Card(App.Side, nil, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -12), Size = UDim2.new(1, -24, 0, 62), AutomaticSize = Enum.AutomaticSize.None })
U.Pad(10, 12, 10, 12).Parent = App.SideCard
U.List(Enum.FillDirection.Vertical, 6).Parent = App.SideCard
function App.SideRow(order, title)
	local r = U.Frame({ Parent = App.SideCard, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = order })
	local dot = U.Frame({ Parent = r, BackgroundColor3 = T.Muted, BackgroundTransparency = 0, Position = UDim2.new(0, 0, 0.5, -3), Size = UDim2.fromOffset(6, 6) })
	U.Corner(UDim.new(1, 0)).Parent = dot
	-- live (green / amber / red) dots glow softly in their own colour; grey ones don't
	local glow = U.Glow(dot, function() return dot.BackgroundColor3 end, 6, 0.4, function() return dot.BackgroundColor3 ~= T.Muted end)
	dot:GetPropertyChangedSignal("BackgroundColor3"):Connect(function() glow() end)
	U.Text({ Parent = r, Text = title, Font = T.Font, TextSize = 12, TextColor3 = T.Text, Position = UDim2.fromOffset(13, 0), Size = UDim2.new(0.55, -13, 1, 0) })
	local v = U.Text({ Parent = r, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.45, 0, 1, 0) })
	return { Dot = dot, Value = v }
end
App.SideList = App.SideRow(1, "Tower list")
App.SideHook = App.SideRow(2, "Remote hook")

--// ----------------------------------------------------------
--// PAGES
--// ----------------------------------------------------------
function App.NewPage(name, title, sub)
	local p = { Name = name }
	p.Frame = U.Frame({ Parent = App.Content, Position = UDim2.fromOffset(0, App.TITLE), Size = UDim2.new(1, 0, 1, -App.BAR - App.TITLE), Visible = false })
	p.Bar = U.Text({ Class = "TextButton", Parent = p.Frame, Text = "", Size = UDim2.new(1, 0, 0, 64) })
	U.Drag(p.Bar)
	p.Title = U.Text({ Parent = p.Bar, Text = title, Font = T.Black, TextSize = 19, TextColor3 = T.Text, Position = UDim2.fromOffset(22, 12), Size = UDim2.new(0.5, -22, 0, 24) })
	p.Sub = U.Text({ Parent = p.Bar, Text = sub or "", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, Position = UDim2.fromOffset(22, 37), Size = UDim2.new(0.55, -22, 0, 15) })
	p.Tools = U.Frame({ Parent = p.Bar, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -20, 0.5, 0), Size = UDim2.new(0.5, 0, 0, 30) })
	U.List(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center).Parent = p.Tools
	U.Line(p.Frame, false, { Position = UDim2.fromOffset(0, 64) })
	p.Body = U.Frame({ Parent = p.Frame, Position = UDim2.fromOffset(0, 65), Size = UDim2.new(1, 0, 1, -65) })
	App.Pages[name] = p
	return p
end
-- a "?" beside a page's title; x: where it goes (default: right after the title)
function App.PageHelp(p, text, x)
	return U.Help(p.Bar, text, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(x or (22 + U.TextWidth(p.Title.Text, 19, T.Black) + 8), 24) }, p.Title.Text)
end
function App.ScrollPage(name, title, sub)
	local p = App.NewPage(name, title, sub)
	p.Scroll = U.Scroll(p.Body)
	U.Pad(18, 22, 22, 22).Parent = p.Scroll
	U.List(Enum.FillDirection.Vertical, 14).Parent = p.Scroll
	return p
end
function App.Go(name)
	U.TipHide(true)
	if name == "Teach" and not Cfg.DevMode then name = "Settings" end
	if not (App.Pages[name] and (App.Nav[name] or App.Nav[App.SubPages[name] or ""])) then name = App.NAV[1][1] end
	local changed = Cfg.Page ~= name
	Cfg.Page = name
	if Live.Lobby then Cfg.LobbyPage = name end
	if changed then Store.Save() end
	-- fill the page before it moves: building rows takes a frame or two, and doing it after the slide
	-- started made the slide jump
	if App.PageUpdate[name] then U.Safe("page " .. name, App.PageUpdate[name]) end
	if name == "Towers" and App.RowsStale and App.Sync then pcall(App.Sync) end
	for n, p in pairs(App.Pages) do
		local show = n == name
		if show and (changed or not p.Frame.Visible) then
			p.Frame.Position = UDim2.fromOffset(0, App.TITLE + 8)
			p.Frame.Visible = true
			task.defer(function() U.Tween(p.Frame, 0.24, { Position = UDim2.fromOffset(0, App.TITLE) }) end)
		end
		p.Frame.Visible = show
	end
	local item = App.Nav[App.SubPages[name] or name]
	if item then
		if changed then
			U.Tween(App.NavSel, 0.26, { Position = UDim2.fromOffset(0, item.Y) }, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		else
			App.NavSel.Position = UDim2.fromOffset(0, item.Y)
		end
	end
	App.PaintNav(changed)
end
App.PageUpdate = {}
App.Switches, App.SwitchAfter = {}, {}
-- an on/off option row bound to a saved setting
function App.OptionSwitch(parent, title, desc, key, order, after)
	local _, slot = U.OptionRow(parent, title, desc, order, 44)
	App.SwitchAfter[key] = after
	local set = U.Switch(slot, Cfg[key], function(v) App.SetOption(key, v, true) end)
	App.Switches[key] = App.Switches[key] or {}
	table.insert(App.Switches[key], set)
end
-- change a saved on/off option from anywhere (a switch, the status card, the overview) and keep every switch in step
function App.SetOption(key, v, fromSwitch)
	Cfg[key] = v
	Store.Save()
	Reg.Dirty = true
	for _, set in ipairs(App.Switches[key] or {}) do pcall(set, v) end
	local after = App.SwitchAfter[key]
	if after then U.Safe("option " .. key, after, v) end
end
function App.BindSwitch(key, set)
	App.Switches[key] = App.Switches[key] or {}
	table.insert(App.Switches[key], set)
end
-- what auto-replace / auto-ability do when switched
App.SwitchAfter.AutoReplace = function(v)
	if v then
		if not Hash.InstallSpy() then App.Flash("No remote hook on this executor - only towers seen at low health get replaced", T.Warn) end
		App.Flash(AR.Tpl and "Auto-replace is on" or "Auto-replace is on. Place one tower by hand so it learns how.", T.Good)
	else
		for _, q in ipairs(AR.Queue) do q.Cancelled = true end
		AR.Queue = {}
		App.Flash("Auto-replace is off", T.Sub)
	end
end
App.SwitchAfter.AutoAbility = function(v) App.Flash(v and "Auto-ability is on" or "Auto-ability is off", v and T.Good or T.Sub) end

--// ==========================================================
--// PAGE: OVERVIEW
--// ==========================================================
App.PO = App.ScrollPage("Overview", "Overview", "Your match at a glance")
do
	local sc = App.PO.Scroll
	local tiles = U.Frame({ Parent = sc, Size = UDim2.new(1, 0, 0, 92), LayoutOrder = 1 })
	U.New("UIGridLayout", { Parent = tiles, CellSize = UDim2.new(0.25, -9, 0, 92), CellPadding = UDim2.fromOffset(12, 12), SortOrder = Enum.SortOrder.LayoutOrder })
	App.OWave = U.Stat(tiles, "Wave", 1)
	App.OCash = U.Stat(tiles, "Cash", 2)
	App.OBase = U.Stat(tiles, "Base health", 3)
	App.OTowers = U.Stat(tiles, "Your towers", 4)

	-- automation cards
	local row = U.Frame({ Parent = sc, Size = UDim2.new(1, 0, 0, 178), LayoutOrder = 2 })
	U.List(Enum.FillDirection.Horizontal, 12).Parent = row
	local function autoCard(order, icon, title, key, page)
		local c = U.Card(row, order, { Size = UDim2.new(0.5, -6, 1, 0), AutomaticSize = Enum.AutomaticSize.None })
		U.Pad(16).Parent = c
		local tile = U.Frame({ Parent = c, BackgroundColor3 = T.Accent, BackgroundTransparency = 0.82, Size = UDim2.fromOffset(32, 32) })
		U.Corner(9).Parent = tile
		Theme.Bind(tile, "BackgroundColor3", function() return T.Accent end)
		local _, setIcon = App.Icon(icon, tile, { Position = UDim2.fromOffset(8, 8) })
		Theme.Paint(tile, function() setIcon(T.AccentHi) end)
		U.Text({ Parent = c, Text = title, Font = T.Bold, TextSize = 15, TextColor3 = T.Text, Position = UDim2.fromOffset(44, -1), Size = UDim2.new(1, -100, 0, 18) })
		local state = U.Text({ Parent = c, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, Position = UDim2.fromOffset(44, 18), Size = UDim2.new(1, -100, 0, 15) })
		local holder = U.Frame({ Parent = c, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 5), Size = UDim2.fromOffset(40, 22) })
		App.BindSwitch(key, (U.Switch(holder, Cfg[key], function(v) App.SetOption(key, v, true) end)))
		local lines = U.Frame({ Parent = c, Position = UDim2.fromOffset(0, 46), Size = UDim2.new(1, 0, 1, -82) })
		U.List(Enum.FillDirection.Vertical, 4).Parent = lines
		local rows = {}
		for i = 1, 3 do
			local r = U.Frame({ Parent = lines, Size = UDim2.new(1, 0, 0, 20), LayoutOrder = i, Visible = false })
			local t = U.Text({ Parent = r, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Text, Size = UDim2.new(1, -96, 1, 0) })
			local pill = U.Pill(r, "", T.Sub)
			pill.AnchorPoint = Vector2.new(1, 0.5)
			pill.Position = UDim2.new(1, 0, 0.5, 0)
			rows[i] = { Row = r, Text = t, Pill = pill }
		end
		local foot = U.Text({ Parent = c, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Muted, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, -110, 0, 24) })
		local open = U.Button(c, "Open", "ghost", function() App.Go(page) end, 70)
		open.AnchorPoint = Vector2.new(1, 1)
		open.Position = UDim2.new(1, 4, 1, 3)
		return { State = state, Rows = rows, Foot = foot }
	end
	App.OAR = autoCard(1, "replace", "Auto-replace", "AutoReplace", "Auto-replace")
	App.OAB = autoCard(2, "abilities", "Auto-ability", "AutoAbility", "Abilities")

	-- recent activity
	local act = U.Panel(sc, 3, 6)
	local _, slot = U.Section(act, "Recent activity", 1, true)
	U.Button(slot, "Clear", "ghost", function() table.clear(Con.Activity) Con.Rev += 1 end, 60)
	App.OActList = U.Frame({ Parent = act, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 })
	U.List(Enum.FillDirection.Vertical, 2).Parent = App.OActList
	App.OActRows = {}

	-- how Wspr is connected to the game
	local sys = U.Panel(sc, 4, 10)
	U.Section(sys, "Connection", 1)
	local chips = U.Frame({ Parent = sys, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 })
	local lay = U.List(Enum.FillDirection.Horizontal, 8)
	pcall(function() lay.Wraps = true end)
	lay.Parent = chips
	App.OChips = {
		List = U.Chip(chips, "Tower list", T.Muted, 1), Hook = U.Chip(chips, "Remote hook", T.Muted, 2),
		Format = U.Chip(chips, "Placement", T.Muted, 3), Game = U.Chip(chips, "Game data", T.Muted, 4),
	}
end
App.ACT_COLORS = { replaced = "Good", died = "Bad", sold = "Sub", upgraded = "Accent", ability = "Info", warn = "Warn", info = "Muted" }
function App.RenderActivity()
	for _, r in ipairs(App.OActRows) do r:Destroy() end
	App.OActRows = {}
	if #Con.Activity == 0 then
		local f = U.Empty(App.OActList, "Nothing yet", "Replacements, deaths, upgrades and abilities show up here.", 1, 92)
		table.insert(App.OActRows, f)
		return
	end
	for i = 1, math.min(8, #Con.Activity) do
		local a = Con.Activity[i]
		local r = U.Frame({ Parent = App.OActList, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = i })
		U.Text({ Parent = r, Text = a.Clock, Font = T.Mono, TextSize = 11, TextColor3 = T.Muted, Size = UDim2.new(0, 44, 1, 0) })
		local col = T[App.ACT_COLORS[a.Kind] or "Muted"] or T.Muted
		local dot = U.Frame({ Parent = r, BackgroundColor3 = col, BackgroundTransparency = 0, Position = UDim2.new(0, 50, 0.5, -3), Size = UDim2.fromOffset(6, 6) })
		U.Corner(UDim.new(1, 0)).Parent = dot
		U.Text({ Parent = r, Text = a.Text, Font = T.Regular, TextSize = 13, TextColor3 = T.Text, Position = UDim2.fromOffset(66, 0), Size = UDim2.new(1, -66, 1, 0) })
		table.insert(App.OActRows, r)
	end
end
App.RenderActivity()
-- one line about what auto-replace is busy with
function App.ARWork()
	local work = {}
	for _, q in ipairs(AR.Queue) do
		table.insert(work, { Name = q.Name, Why = q == AR.Placing and "placing" or (q.Why or "waiting"), Busy = q == AR.Placing })
	end
	for job in pairs(AR.UpJobs) do table.insert(work, { Name = job.Name, Why = job.Why == "upgrading" and "upgrading" or job.Why, Busy = job.Why == "upgrading", Up = true }) end
	return work
end
function App.MineCount()
	local mine, hashed = 0, 0
	for _, e in ipairs(Reg.List) do
		if e.Mine and not e.Blocked then
			mine += 1
			if e.Hash ~= nil then hashed += 1 end
		end
	end
	return mine, hashed
end
function App.NextAbility()
	local soon, any, ready = math.huge, false, 0
	local groups = AB.Collect()
	for _, g in ipairs(groups) do
		if g.Auto and AB.Allowed(g.Key) then
			any = true
			for _, ab in ipairs(g.Items) do
				if AB.Ready(ab) then ready += 1 else soon = math.min(soon, AB.Cooldown(ab)) end
			end
		end
	end
	return any, ready, soon, groups
end
App.PageUpdate.Overview = function()
	local d = App.Data
	App.OWave.Value.Text = d.Wave ~= nil and tostring(d.Wave) or "–"
	local u = Tele.WaveUsed
	App.OWave.Sub.Text = u and (u.Kind == "screen" and "from the screen" or "from game data") or "not found yet"
	App.OCash.Value.Text = d.Cash ~= nil and ("$" .. U.Short(d.Cash)) or "–"
	App.OCash.Sub.Text = AR.GameCash() and "exact, from the game" or (d.Cash ~= nil and "read from the screen" or "not found yet")
	if d.Hp then
		local f = (d.Max and d.Max > 0) and d.Hp / d.Max or nil
		App.OBase.Value.Text = f and (math.floor(f * 100 + 0.5) .. "%") or U.Short(d.Hp)
		App.OBase.Sub.Text = d.Max and (U.Short(d.Hp) .. " / " .. U.Short(d.Max)) or "health"
		App.OBase.Bar.Visible = f ~= nil
		if f then App.OBase.SetBar(f, U.HealthColor(f)) end
	else
		App.OBase.Value.Text = "–"
		App.OBase.Sub.Text = "not found yet"
		App.OBase.Bar.Visible = false
	end
	local mine, hashed = App.MineCount()
	App.OTowers.Value.Text = tostring(mine)
	App.OTowers.Sub.Text = mine > 0 and (hashed .. " with a hash") or "place a tower"
	-- auto-replace card
	local work = App.ARWork()
	if not Cfg.AutoReplace then
		App.OAR.State.Text = "Off  ·  dead towers stay gone"
	elseif #work > 0 then
		App.OAR.State.Text = U.Plural(#work, "tower") .. " in progress"
	else
		App.OAR.State.Text = "Watching " .. U.Plural(mine, "tower")
	end
	for i, r in ipairs(App.OAR.Rows) do
		local w = work[i]
		r.Row.Visible = w ~= nil
		if w then
			r.Text.Text = w.Name
			U.SetPill(r.Pill, w.Busy and (w.Up and "upgrading" or "placing") or (string.find(w.Why, "cash", 1, true) and "needs cash" or "waiting"), w.Busy and T.Accent or T.Warn)
		end
	end
	if #work == 0 and Cfg.AutoReplace then
		local r = App.OAR.Rows[1]
		r.Row.Visible = true
		r.Text.Text = AR.Tpl and "Ready to replace any tower that dies" or "Place one tower by hand so it learns how"
		U.SetPill(r.Pill, AR.Tpl and "ready" or "setup", AR.Tpl and T.Good or T.Warn)
	end
	App.OAR.Foot.Text = string.format("%d replaced  ·  %d upgrades  ·  %d died", AR.Stats.Replaced, AR.Stats.Upgrades, AR.Stats.Died)
	-- auto-ability card
	local any, ready, soon, groups = App.NextAbility()
	if not Cfg.AutoAbility then
		App.OAB.State.Text = "Off  ·  you use abilities yourself"
	elseif not any then
		App.OAB.State.Text = "No abilities it can use on your towers"
	else
		App.OAB.State.Text = ready > 0 and (ready .. " ready now") or ((soon < math.huge and soon > 0) and ("Next ready in " .. math.ceil(soon) .. "s") or "Waiting")
	end
	local shown = 0
	for _, g in ipairs(groups) do
		if shown >= 3 then break end
		shown += 1
		local r = App.OAB.Rows[shown]
		r.Row.Visible = true
		r.Text.Text = g.Name .. "  ·  " .. g.Tower
		local st, col = App.AbilityState(g)
		U.SetPill(r.Pill, st, col)
	end
	for i = shown + 1, 3 do App.OAB.Rows[i].Row.Visible = false end
	App.OAB.Foot.Text = AB.Used .. " used this session"
	-- activity + connection
	if App.ActRev ~= Con.Rev then
		App.ActRev = Con.Rev
		App.RenderActivity()
	end
	local nC = AR.Count(D.Containers)
	local hasList = Hash.HasList()
	App.OChips.List:Set(hasList and ("Tower list  ·  live (" .. Hash.Stats.Live .. ")") or (nC > 0 and "Tower list  ·  folders only" or "Tower list  ·  not found"), (hasList and Hash.Stats.Live > 0) and T.Good or (nC > 0 and T.Warn or T.Bad))
	App.OChips.Hook:Set(AR.Hooked() and "Remote hook  ·  armed" or "Remote hook  ·  unavailable", AR.Hooked() and T.Good or T.Warn)
	App.OChips.Format:Set(AR.Tpl and ("Placement  ·  " .. (AR.TplSaved and "remembered" or "learned")) or "Placement  ·  place one tower by hand", AR.Tpl and T.Good or T.Warn)
	App.OChips.Game:Set(AR.GameMods and "Game data  ·  connected" or "Game data  ·  not found", AR.GameMods and T.Good or T.Muted)
end
-- "Ready" / "8s" / "Needs aiming" for an ability group
function App.AbilityState(g)
	if not g.Auto then return "needs aiming", T.Muted end
	if not AB.Allowed(g.Key) then return "off", T.Muted end
	local ready, soonest = 0, math.huge
	for _, ab in ipairs(g.Items) do
		if AB.Ready(ab) then ready += 1 else soonest = math.min(soonest, AB.Cooldown(ab)) end
	end
	if ready > 0 then return "ready", T.Good end
	if soonest < math.huge and soonest > 0 then return math.ceil(soonest) .. "s", T.Warn end
	return "not usable", T.Muted
end

--// ==========================================================
--// PAGE: TOWERS  (table + inspector)
--// ==========================================================
App.PT = App.NewPage("Towers", "Towers", "")
App.SetSort = U.Segmented(App.PT.Tools, { "Hash", "Name", "Level", "Stats" }, Cfg.Sort, function(v) Cfg.Sort = v Store.Save() Reg.Dirty = true end, 236, 1)
App.Search = U.Field(App.PT.Tools, "Search name or #hash", 180, 2)
App.Search:GetPropertyChangedSignal("Text"):Connect(function()
	App.Query = string.lower(App.Search.Text)
	Reg.Dirty = true
end)
App.ListArea = U.Frame({ Parent = App.PT.Body, Size = UDim2.fromScale(1, 1) })
App.Header = U.Frame({ Parent = App.ListArea, Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 24) })
function App.Cell(parent, text, props)
	props = props or {}
	props.Parent = parent
	props.Text = text
	props.Font = props.Font or T.Regular
	props.TextSize = props.TextSize or 13
	props.TextColor3 = props.TextColor3 or T.Text
	props.Size = props.Size or UDim2.new(0, 60, 1, 0)
	return U.Text(props)
end
App.HeadCells = {}
for k, label in pairs({ Hash = "TOWER", Name = "", Level = "LEVEL", Health = "HEALTH", Src = "STATS", Act = "" }) do
	App.HeadCells[k] = App.Cell(App.Header, label, { Font = T.Bold, TextSize = 11, TextColor3 = T.Muted })
end
U.Line(App.ListArea, false, { Position = UDim2.fromOffset(16, 34), Size = UDim2.new(1, -32, 0, 1) })
App.Rows.List = U.Scroll(App.ListArea, { Position = UDim2.fromOffset(0, 36), Size = UDim2.new(1, 0, 1, -36) })
U.List(Enum.FillDirection.Vertical, 2, Enum.HorizontalAlignment.Center).Parent = App.Rows.List
U.Pad(6, 0, 10, 0).Parent = App.Rows.List
App.EmptyBox, App.EmptyTitle, App.EmptyBody = U.Empty(App.ListArea, "No towers yet", "Place a tower - Wspr reads the game's own tower list.", nil, 110)
App.EmptyBox.AnchorPoint = Vector2.new(0.5, 0.5)
App.EmptyBox.Position = UDim2.fromScale(0.5, 0.45)
App.EmptyBox.Size = UDim2.new(1, -60, 0, 110)

-- column layout; compact while the inspector is open
function App.PlaceCols(c, compact)
	c.Hash.Position = UDim2.fromOffset(18, 0)
	c.Hash.Size = UDim2.new(0, 70, 1, 0)
	c.Name.Position = UDim2.fromOffset(92, 0)
	c.Health.Visible = not compact
	c.Src.Visible = not compact
	if compact then
		c.Level.Position = UDim2.new(1, -86, 0, 0)
		c.Level.Size = UDim2.new(0, 70, 1, 0)
		c.Name.Size = UDim2.new(1, -92 - 94, 1, 0)
		c.Act.Visible = false
	else
		c.Act.Position = UDim2.new(1, -72, 0, 0)
		c.Act.Size = UDim2.new(0, 58, 1, 0)
		c.Src.Position = UDim2.new(1, -196, 0, 0)
		c.Src.Size = UDim2.new(0, 116, 1, 0)
		c.Health.Position = UDim2.new(1, -312, 0, 0)
		c.Health.Size = UDim2.new(0, 104, 1, 0)
		c.Level.Position = UDim2.new(1, -392, 0, 0)
		c.Level.Size = UDim2.new(0, 72, 1, 0)
		c.Name.Size = UDim2.new(1, -92 - 400, 1, 0)
		c.Act.Visible = true
	end
end
function App.NewRow()
	local r = {}
	r.Btn = U.Text({ Class = "TextButton", Text = "", BackgroundColor3 = T.White, BackgroundTransparency = 1, Size = UDim2.new(1, -16, 0, 40) })
	U.Corner(9).Parent = r.Btn
	U.HoverBorder(r.Btn, 1)   -- table rows show their border only on hover
	r.Hash = U.Frame({ Parent = r.Btn })
	r.Dot = U.Frame({ Parent = r.Hash, BackgroundTransparency = 0, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(8, 8) })
	U.Corner(UDim.new(1, 0)).Parent = r.Dot
	r.HashT = U.Text({ Parent = r.Hash, Font = T.Bold, TextSize = 13, Position = UDim2.fromOffset(15, 0), Size = UDim2.new(1, -15, 1, 0) })
	r.Name = App.Cell(r.Btn, "", { Font = T.Font, TextSize = 14 })
	r.Level = U.Frame({ Parent = r.Btn })
	r.LevelT = U.Text({
		Parent = r.Level, Text = "", Font = T.Mono, TextSize = 12, TextColor3 = T.Text, TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundColor3 = T.White, BackgroundTransparency = 0.92, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.fromOffset(0, 22), AutomaticSize = Enum.AutomaticSize.X, TextTruncate = Enum.TextTruncate.None,
	})
	U.Corner(6).Parent = r.LevelT
	U.Pad(0, 8, 0, 8).Parent = r.LevelT
	r.Health = U.Frame({ Parent = r.Btn })
	r.SetHp, r.HpBar = U.Progress(r.Health, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.new(1, -42, 0, 5) })
	r.HpT = U.Text({ Parent = r.Health, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 38, 1, 0) })
	r.Src = App.Cell(r.Btn, "", { TextSize = 12, TextColor3 = T.Sub })
	r.Act = U.Text({
		Class = "TextButton", Parent = r.Btn, Text = "View", Font = T.Font, TextSize = 12, TextColor3 = T.Text,
		TextXAlignment = Enum.TextXAlignment.Center, BackgroundColor3 = T.Raised, BackgroundTransparency = 1,
	})
	U.Corner(7).Parent = r.Act
	r.Cells = { Hash = r.Hash, Name = r.Name, Level = r.Level, Health = r.Health, Src = r.Src, Act = r.Act }
	r.Btn.MouseEnter:Connect(function()
		App.HoverRow = r
		App.Hover = r.Model
		App.PaintRow(r)
		Reg.Dirty = true
	end)
	r.Btn.MouseLeave:Connect(function()
		if App.HoverRow == r then App.HoverRow = nil end
		if App.Hover == r.Model then App.Hover = nil end
		App.PaintRow(r)
		Reg.Dirty = true
	end)
	r.Btn.MouseButton1Click:Connect(function() if r.Model then App.Inspect(r.Model) end end)
	r.Act.MouseButton1Click:Connect(function()
		if r.Model then
			App.Inspect(r.Model)
			App.Focus(r.Model)
		end
	end)
	return r
end
function App.PaintRow(r)
	local sel = r.Model ~= nil and r.Model == App.Sel
	local hover = App.HoverRow == r
	if sel then
		r.Btn.BackgroundColor3 = T.Accent
		r.Btn.BackgroundTransparency = 0.8
	else
		r.Btn.BackgroundColor3 = T.White
		r.Btn.BackgroundTransparency = hover and 0.95 or 1
	end
	r.Act.BackgroundTransparency = hover and 0 or 1
	r.Act.TextTransparency = hover and 0 or 1
end
function App.LevelText(lv)
	if lv == nil then return "–" end
	return (string.gsub(tostring(lv), "%s*|%s*", " · "))
end
function App.FillRow(r, e, i, compact)
	r.Model, r.Entry = e.M, e
	r.Btn.LayoutOrder = i
	r.Dot.BackgroundColor3 = e.Color
	local hs = e.Hash ~= nil and ("#" .. tostring(e.Hash)) or "—"
	if #hs > 9 then hs = string.sub(hs, 1, 8) .. "…" end
	r.HashT.Text = hs
	r.HashT.TextColor3 = e.Hash ~= nil and e.Color or T.Muted
	r.Name.Text = e.Name
	r.LevelT.Text = App.LevelText(e.Level)
	local okH, hp, max = pcall(Hash.Health, e.Obj, e.M)
	if okH and hp and max and max > 0 then
		local f = math.clamp(hp / max, 0, 1)
		r.HpBar.Visible = true
		r.SetHp(f, U.HealthColor(f))
		r.HpT.Text = math.floor(f * 100 + 0.5) .. "%"
	else
		r.HpBar.Visible = false
		r.HpT.Text = "–"
	end
	r.Src.Text = AB.StatText(e.Obj)
	App.PlaceCols(r.Cells, compact)
	App.PaintRow(r)
end
App.PlaceCols(App.HeadCells, false)

-- inspector pane
App.InspPane = U.Frame({ Parent = App.PT.Body, BackgroundColor3 = T.Side, BackgroundTransparency = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, App.INSP, 1, 0), Visible = false })
U.Line(App.InspPane, true, { BackgroundTransparency = 0.92 })
App.InspScroll = U.Scroll(App.InspPane, { Position = UDim2.fromOffset(1, 0), Size = UDim2.new(1, -1, 1, 0) })
U.Pad(16, 16, 18, 16).Parent = App.InspScroll
U.List(Enum.FillDirection.Vertical, 12).Parent = App.InspScroll
App.InspX = U.Text({
	Class = "TextButton", Parent = App.InspPane, Text = "×", Font = T.Bold, TextSize = 16, TextColor3 = T.Sub, TextXAlignment = Enum.TextXAlignment.Center,
	BackgroundColor3 = T.Raised, BackgroundTransparency = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 12), Size = UDim2.fromOffset(24, 24), ZIndex = 3, TextTruncate = Enum.TextTruncate.None,
})
U.Corner(UDim.new(1, 0)).Parent = App.InspX
App.InspX.MouseButton1Click:Connect(function() App.CloseInspector() end)

function App.SetSplit(open)
	local was = App.InspPane.Visible
	App.InspPane.Visible = open
	App.ListArea.Size = open and UDim2.new(1, -App.INSP, 1, 0) or UDim2.fromScale(1, 1)
	App.PlaceCols(App.HeadCells, open)
	if open and not was then
		App.InspPane.Position = UDim2.new(1, 40, 0, 0)
		U.Tween(App.InspPane, 0.3, { Position = UDim2.fromScale(1, 0) })
	end
end
function App.FindEntry(m)
	for _, x in ipairs(Reg.List) do if x.M == m then return x end end
	return nil
end
function App.Inspect(m)
	if not m or not m.Parent then return end
	App.Sel = m
	local e = App.FindEntry(m) or Reg.Entry(m, "picked", Hash.Snap[m])
	App.SelEntry = e
	App.SelHash = e.Hash
	App.SelPos = D.Pivot(m)
	App.SelSig = nil
	if Cfg.Page ~= "Towers" then App.Go("Towers") end
	App.SetSplit(true)
	App.RenderInspector(e)
	Reg.Dirty = true
end
function App.RenderInspector(e)
	local sig = table.concat({ tostring(e.Hash), e.Name, tostring(e.Level), tostring(e.Mine), e.Src, tostring(e.Blocked), tostring(App.InspDetails) }, "|")
	if sig == App.SelSig then return end
	App.SelSig = sig
	local m = e.M
	for _, c in ipairs(App.InspScroll:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
	-- header
	local head = U.Frame({ Parent = App.InspScroll, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1 })
	U.List(Enum.FillDirection.Vertical, 10).Parent = head
	local top = U.Frame({ Parent = head, Size = UDim2.new(1, 0, 0, 48), LayoutOrder = 1 })
	U.Avatar(top, e.Hash ~= nil and "#" or "?", e.Color, 48)
	U.Text({ Parent = top, Text = e.Hash ~= nil and ("#" .. tostring(e.Hash)) or "No hash", Font = T.Black, TextSize = 22, TextColor3 = e.Hash ~= nil and e.Color or T.Sub, Position = UDim2.fromOffset(60, 0), Size = UDim2.new(1, -96, 0, 26) })
	U.Text({ Parent = top, Text = e.Name, Font = T.Bold, TextSize = 14, TextColor3 = T.Text, Position = UDim2.fromOffset(60, 27), Size = UDim2.new(1, -96, 0, 18) })
	local chips = U.Frame({ Parent = head, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 2 })
	U.List(Enum.FillDirection.Horizontal, 6).Parent = chips
	U.Chip(chips, "Level " .. App.LevelText(e.Level), T.Accent, 1)
	U.Chip(chips, e.Mine and "Yours" or (e.Owner and e.Owner.Name or "Owner unknown"), e.Mine and T.Good or T.Sub, 2)
	-- actions
	local acts = U.Frame({ Parent = App.InspScroll, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 })
	U.New("UIGridLayout", { CellSize = UDim2.new(0.5, -4, 0, 30), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = acts })
	U.Button(acts, App.Focused == m and "Camera back" or "Focus camera", "primary", function()
		if App.Focused and App.Focused == App.Sel then App.Unfocus() else App.Focus(App.Sel) end
		App.SelSig = nil
	end, nil, 1)
	U.Button(acts, "Copy hash", nil, function()
		if App.SelEntry and App.SelEntry.Hash ~= nil then U.Copy(tostring(App.SelEntry.Hash)) else App.Flash("This tower has no hash yet", T.Warn) end
	end, nil, 2)
	U.Button(acts, "Copy path", nil, function() if App.Sel then U.Copy(App.Sel:GetFullName()) end end, nil, 3)
	U.Button(acts, "Track folder", nil, function() App.TrackFolder(App.Sel) end, nil, 4)
	-- upgrade queue: pick the levels you want, Wspr buys them as soon as you can afford them
	App.InspQStatus = nil
	local lv = AR.ParseLevel(e.Level)
	if e.Mine and e.Hash ~= nil and lv then
		local qp = U.Panel(App.InspScroll, 3, 4, 14)
		U.Section(qp, "Upgrade queue", 0)
		local q = UQ.Find(e.Hash)
		if not (App.QFor ~= nil and Hash.Same(App.QFor, e.Hash)) then
			App.QFor = e.Hash
			App.QTarget = q and table.clone(q.Target) or nil
		end
		local target = App.QTarget or {}
		for p = 1, #lv do target[p] = math.max(target[p] or (q and q.Target[p]) or lv[p], lv[p]) end
		App.QTarget = target
		for p = 1, #lv do
			local row = U.Frame({ Parent = qp, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = p })
			U.Text({ Parent = row, Text = "P" .. p, Font = T.Mono, TextSize = 13, TextColor3 = T.Sub, Size = UDim2.new(0, 60, 1, 0) })
			local right = U.Frame({ Parent = row, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.new(1, -60, 1, 0) })
			U.List(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center).Parent = right
			U.Text({ Parent = right, Text = tostring(lv[p]) .. "  →", Font = T.Mono, TextSize = 13, TextColor3 = T.Muted, Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 1 })
			local val
			local function show() val.Text = tostring(target[p]) val.TextColor3 = target[p] > lv[p] and T.AccentHi or T.Text end
			U.Button(right, "-", nil, function() target[p] = math.max(lv[p], target[p] - 1) show() end, 30, 2)
			val = U.Mono(U.Text({ Parent = right, Text = "", Font = T.Bold, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromOffset(26, 30), LayoutOrder = 3 }), true)
			U.Button(right, "+", nil, function() target[p] = math.min(lv[p] + 10, target[p] + 1) show() end, 30, 4)
			show()
		end
		local qa = U.Frame({ Parent = qp, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 10 })
		U.List(Enum.FillDirection.Horizontal, 8).Parent = qa
		U.Button(qa, q and "Update" or "Add to queue", "primary", function()
			local ok, res = UQ.Add(App.SelEntry, App.QTarget or {})
			if ok then
				-- yours now: no group takes it this match
				local nq = UQ.Find(e.Hash)
				if nq then nq.Group, nq.GroupSig = nil, nil end
				UQ.Hand[tostring(e.Hash)] = true
				UQ.Assign[tostring(e.Hash)] = nil
				App.Flash((res == "updated" and "Changed: " or "Queued: ") .. e.Name .. " #" .. tostring(e.Hash) .. " to " .. UQ.Text(UQ.Find(e.Hash).Target), T.Good)
			else
				App.Flash(res, T.Warn)
			end
			App.SelSig = nil
			if App.SelEntry then App.RenderInspector(App.SelEntry) end
		end, nil, 1)
		if q then
			U.Button(qa, "Remove", "danger", function()
				if q.Group then UQ.GroupSkip[tostring(e.Hash)] = true end
				UQ.Remove(e.Hash)
				App.QTarget = nil
				App.Flash("Took " .. e.Name .. " #" .. tostring(e.Hash) .. " off the upgrade queue", T.Sub)
				App.SelSig = nil
				if App.SelEntry then App.RenderInspector(App.SelEntry) end
			end, nil, 2)
		end
		App.InspQStatus = U.Text({ Parent = qp, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 11 })
	end
	-- auto-replace for this one tower
	if e.Mine and e.Hash ~= nil then
		local rp = U.Panel(App.InspScroll, 4, 4, 14)
		local typeOn = AR.Allowed(e.Name)
		local desc = not typeOn and ("All " .. e.Name .. " towers are off (Auto-replace page)")
			or "Off: when this one dies it stays gone. This match only."
		local _, slot = U.OptionRow(rp, "Replace this tower", desc, 1, 44)
		local h, name = e.Hash, e.Name
		U.Switch(slot, typeOn and AR.TowerAllowed(h), function(v)
			AR.SetTowerAllowed(h, v)
			if v and not AR.Allowed(name) then
				App.Flash(name .. " is off for its whole type: switch it on under Choose which towers (Auto-replace page)", T.Warn)
			else
				App.Flash(name .. " #" .. tostring(h) .. (v and " will be replaced when it dies" or " won't be replaced this match"), v and T.Good or T.Sub)
			end
		end)
	end
	-- live stats (updated twice a second by App.UpdateInspStats)
	local st = U.Panel(App.InspScroll, 5, 2, 14)
	U.Section(st, "Live", 0)
	App.InspDmg = U.KV(st, "Damage dealt", "", 1)
	App.InspCash = U.KV(st, "Cash earned", "", 2)
	App.InspHeal = U.KV(st, "Healing done", "", 3)
	App.InspHp = U.KV(st, "Health", "", 4)
	App.InspAbil = {}
	for i, a in ipairs(AB.List(e.Obj)) do
		local v = U.KV(st, a.Name, "", 10 + i)
		table.insert(App.InspAbil, { Label = v, Ab = a.Ab, Auto = a.Auto })
	end
	App.UpdateInspStats(e)
	local info = U.Panel(App.InspScroll, 6, 2, 14)
	U.Section(info, "Info", 0)
	U.KV(info, "Hash", e.Hash ~= nil and tostring(e.Hash) or "–", 1)
	U.KV(info, "Found by", e.Src, 2)
	U.KV(info, "Level", App.LevelText(e.Level), 3)
	U.KV(info, "Owner", e.Mine and "You" or (e.Owner and e.Owner.Name or "–"), 4, e.Mine and T.Good or nil)
	U.KV(info, "Folder", m.Parent and m.Parent.Name or "–", 5)
	-- details (collapsed by default)
	local tog = U.Button(App.InspScroll, App.InspDetails and "Hide details" or "Show details", "ghost", function()
		App.InspDetails = not App.InspDetails
		App.SelSig = nil
		if App.SelEntry then App.RenderInspector(App.SelEntry) end
	end, nil, 6)
	tog.Size = UDim2.new(1, 0, 0, 30)
	if App.InspDetails then
		local attrs = U.Panel(App.InspScroll, 7, 2, 14)
		U.Section(attrs, "Attributes", 0)
		local any = false
		for k, v in pairs(m:GetAttributes()) do
			any = true
			U.KV(attrs, k, U.Esc(U.Fmt(v)), nil, Hash.KeyLike(k) and T.AccentHi or nil)
		end
		for _, c in ipairs(m:GetChildren()) do
			if c:IsA("ValueBase") then
				any = true
				local ok, v = pcall(function() return c.Value end)
				U.KV(attrs, c.Name, U.Esc(ok and U.Fmt(v) or "?"), nil, Hash.KeyLike(c.Name) and T.AccentHi or nil)
			end
		end
		if not any then U.KV(attrs, "None", "") end
		local obj = e.Obj
		if obj then
			local og = U.Panel(App.InspScroll, 8, 2, 14)
			U.Section(og, "Client object", 0)
			local n = 0
			for k, v in next, obj do
				n += 1
				if n > 24 then U.KV(og, "…", "") break end
				U.KV(og, U.Esc(tostring(k)), U.Esc(U.Fmt(v)))
			end
		end
		local path = U.Panel(App.InspScroll, 9, 6, 14)
		U.Section(path, "Path", 0)
		U.Text({ Parent = path, Text = m:GetFullName(), Font = T.Mono, TextSize = 11, TextColor3 = T.Sub, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 14), LayoutOrder = 1 })
	end
end
function App.UpdateInspStats(e)
	if not (e and App.InspDmg and App.InspDmg.Parent) then return end
	if App.InspQStatus and App.InspQStatus.Parent then
		local q, i = UQ.Find(e.Hash)
		App.InspQStatus.Text = q and string.format("Number %d in the queue, to %s  ·  %s%s", i, UQ.Text(q.Target), q.Why or "waiting", Cfg.UpgradeQueue and "" or " (queue is paused)")
			or "Not queued. Pick the levels you want and Wspr buys them as soon as you can afford them."
	end
	local d, c, h = AB.Num(e.Obj, "DamageDealt"), AB.Num(e.Obj, "CashEarned"), AB.Num(e.Obj, "HealingDealt")
	App.InspDmg.Text = d and U.Short(d) or "–"
	App.InspCash.Text = c and ("$" .. U.Short(c)) or "–"
	App.InspHeal.Text = h and U.Short(h) or "–"
	local okH, hp, max = pcall(Hash.Health, e.Obj, e.M)
	if okH and hp then
		App.InspHp.Text = (max and max > 0) and (U.Short(hp) .. " / " .. U.Short(max)) or U.Short(hp)
		App.InspHp.TextColor3 = (max and max > 0) and U.HealthColor(hp / max) or T.Text
	else
		App.InspHp.Text = "–"
	end
	for _, x in ipairs(App.InspAbil or {}) do
		if not x.Auto then
			x.Label.Text = "needs aiming"
			x.Label.TextColor3 = T.Muted
		elseif AB.Ready(x.Ab) then
			x.Label.Text = "ready"
			x.Label.TextColor3 = T.Good
		else
			local cd = AB.Cooldown(x.Ab)
			x.Label.Text = cd > 0 and ("ready in " .. math.ceil(cd) .. "s") or "not usable right now"
			x.Label.TextColor3 = T.Warn
		end
	end
end
function App.CloseInspector()
	App.Sel = nil
	App.SelEntry = nil
	App.SelSig = nil
	App.SetSplit(false)
	App.Unfocus()
	Reg.Dirty = true
end
function App.TrackFolder(m)
	if not m or not m.Parent then return end
	local c = m.Parent
	if D.Grouping(c) and c.Parent ~= workspace then c = c.Parent end
	if c == workspace then App.Flash("That tower sits directly in Workspace - nothing to pin", T.Warn) return end
	Cfg.Pinned = D.PathArray(c)
	Store.Save()
	D.Containers[c] = "pinned"
	Con.Log("SCAN", "pinned tower folder: " .. c:GetFullName())
	App.Flash("Now tracking the folder \"" .. c.Name .. "\"", T.Good)
	Reg.Dirty = true
end

--// ==========================================================
--// PAGE: LOADOUT
--// ==========================================================
App.PL = App.ScrollPage("Loadout", "Loadout", "Switch tower types on or off for auto-replace, and set the money to have first.")
U.Button(App.PL.Tools, "All off", nil, function()
	for _, n in ipairs(AR.Loadout) do AR.SetAllowed(n, false) end
	App.RenderLoadout()
end, nil, 3)
U.Button(App.PL.Tools, "All on", nil, function()
	for _, n in ipairs(AR.Loadout) do AR.SetAllowed(n, true) end
	App.RenderLoadout()
end, nil, 2)
U.Button(App.PL.Tools, "Refresh", "primary", function()
	AR.LoadoutSig, AR.MemAt = nil, nil
	task.spawn(function()
		AR.ScanLoadout()
		App.Flash(#AR.Loadout > 0 and ("Loadout: " .. U.Plural(#AR.Loadout, "tower")) or "Couldn't find your loadout - add towers by name", #AR.Loadout > 0 and T.Good or T.Warn)
	end)
end, nil, 1)
do
	local sc = App.PL.Scroll
	local top = U.Panel(sc, 1, 10)
	local srcRow = U.Frame({ Parent = top, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 1 })
	U.Text({ Parent = srcRow, Text = "Found from", Font = T.Regular, TextSize = 13, TextColor3 = T.Sub, Size = UDim2.new(0, 90, 1, 0) })
	App.LoadoutFrom = U.Text({ Parent = srcRow, Text = "", Font = T.Font, TextSize = 13, TextColor3 = T.Text, Position = UDim2.fromOffset(92, 0), Size = UDim2.new(1, -92, 1, 0) })
	local addRow = U.Frame({ Parent = top, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 2 })
	local field = U.Field(addRow, "Missing one? Type its name and press Enter", 200)
	field.Size = UDim2.new(1, -80, 0, 30)
	local function addName()
		local name = string.gsub(field.Text, "^%s*(.-)%s*$", "%1")
		if name == "" then return end
		field.Text = ""
		for _, n in ipairs(Cfg.LoadoutExtra) do if AR.Key(n) == AR.Key(name) then return end end
		table.insert(Cfg.LoadoutExtra, name)
		Store.Save()
		AR.LoadoutSig = nil
		task.spawn(AR.ScanLoadout)
		App.Flash("Added " .. name .. " to your loadout", T.Good)
	end
	local addB = U.Button(addRow, "Add", nil, addName, 72)
	addB.AnchorPoint = Vector2.new(1, 0)
	addB.Position = UDim2.new(1, 0, 0, 0)
	field.FocusLost:Connect(function(enter) if enter then U.Safe("loadout add", addName) end end)
	U.Section(sc, "Auto-replace these towers", 2)
	App.LoadoutGrid = U.Frame({ Parent = sc, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 3 })
	U.New("UIGridLayout", { Parent = App.LoadoutGrid, CellSize = UDim2.new(0.333, -8, 0, 100), CellPadding = UDim2.fromOffset(12, 12), SortOrder = Enum.SortOrder.LayoutOrder })
	App.LoadoutRows = {}
	U.Text({ Parent = sc, Text = "Min money: auto-replace waits until you have at least this much before it places or re-upgrades a tower of that type. Leave it empty for no minimum.",
		Font = T.Regular, TextSize = 12, TextColor3 = T.Muted, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 4 })
end
function App.RenderLoadout()
	-- never rebuild the cards while you're typing in one of them
	if App.LoadoutTyping then App.LoadoutCountSig = nil return end
	for _, r in ipairs(App.LoadoutRows) do r:Destroy() end
	App.LoadoutRows = {}
	local grid = App.LoadoutGrid
	if #AR.Loadout == 0 then
		local c = U.Card(grid, 1, { AutomaticSize = Enum.AutomaticSize.None })
		U.Text({ Parent = c, Text = "No towers yet - press Refresh in a match, or add them by name", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, TextWrapped = true, Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -28, 1, 0) })
		table.insert(App.LoadoutRows, c)
		return
	end
	local counts = {}
	for _, e in ipairs(Reg.List) do if e.Mine and e.Name then counts[AR.Key(e.Name)] = (counts[AR.Key(e.Name)] or 0) + 1 end end
	for i, name in ipairs(AR.Loadout) do
		local placed = counts[AR.Key(name)] or 0
		local custom = false
		for _, n in ipairs(Cfg.LoadoutExtra) do if AR.Key(n) == AR.Key(name) then custom = true end end
		local c = U.Card(grid, i, { AutomaticSize = Enum.AutomaticSize.None })
		U.HoverBorder(c)
		local av = App.TowerIcon(c, name, 40, { Position = UDim2.fromOffset(12, 12) })
		av.Name = "Avatar"
		U.Text({ Parent = c, Text = name, Font = T.Bold, TextSize = 14, TextColor3 = T.Text, Position = UDim2.fromOffset(60, 13), Size = UDim2.new(1, -116, 0, 18) })
		U.Text({
			Parent = c, Text = (placed > 0 and (placed .. " placed") or "none placed") .. (custom and "  ·  added by you" or ""),
			Font = T.Regular, TextSize = 12, TextColor3 = placed > 0 and T.Sub or T.Muted, Position = UDim2.fromOffset(60, 32), Size = UDim2.new(1, -116, 0, 16),
		})
		local holder = U.Frame({ Parent = c, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0, 32), Size = UDim2.fromOffset(40, 22) })
		U.Switch(holder, AR.Allowed(name), function(v)
			AR.SetAllowed(name, v)
			App.Flash(name .. (v and " will be auto-replaced" or " won't be auto-replaced"), v and T.Good or T.Sub)
		end)
		-- minimum money before this tower type is replaced
		U.Line(c, false, { Position = UDim2.new(0, 12, 0, 62), Size = UDim2.new(1, -24, 0, 1) })
		U.Text({ Parent = c, Text = "Min money", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, Position = UDim2.fromOffset(12, 68), Size = UDim2.new(1, -124, 0, 26) })
		local box = U.Field(c, "none", 96)
		box.AnchorPoint = Vector2.new(1, 0)
		box.Position = UDim2.new(1, -14, 0, 67)
		box.Size = UDim2.fromOffset(96, 26)
		local function showMin()
			local m = AR.MinCash(name)
			box.Text = m and ("$" .. U.Short(m)) or ""
		end
		showMin()
		box.Focused:Connect(function() App.LoadoutTyping = true end)
		box.FocusLost:Connect(function()
			App.LoadoutTyping = false
			local before = AR.MinCash(name) or 0
			local n = U.Money(box.Text)
			if n == nil then
				App.Flash("Type an amount like 5000 or 12.5k, or leave it empty for no minimum", T.Warn)
				showMin()
				return
			end
			AR.SetMinCash(name, n)
			showMin()
			if n ~= before then
				App.Flash(n > 0 and (name .. " is only replaced once you have $" .. U.Short(n)) or (name .. " has no minimum now"), T.Good)
			end
		end)
		if custom then
			local x = U.Text({
				Class = "TextButton", Parent = c, Text = "×", Font = T.Bold, TextSize = 13, TextColor3 = T.Sub, TextXAlignment = Enum.TextXAlignment.Center,
				BackgroundColor3 = T.Raised, BackgroundTransparency = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 6),
				Size = UDim2.fromOffset(18, 18), TextTruncate = Enum.TextTruncate.None,
			})
			U.Corner(UDim.new(1, 0)).Parent = x
			x.MouseButton1Click:Connect(function()
				for j = #Cfg.LoadoutExtra, 1, -1 do if AR.Key(Cfg.LoadoutExtra[j]) == AR.Key(name) then table.remove(Cfg.LoadoutExtra, j) end end
				Store.Save()
				AR.LoadoutSig = nil
				task.spawn(AR.ScanLoadout)
			end)
		end
		table.insert(App.LoadoutRows, c)
	end
end
App.PageUpdate.Loadout = function()
	App.LoadoutFrom.Text = AR.LoadoutBusy and "Scanning..." or tostring(AR.LoadoutFrom)
	local counts = {}
	for _, e in ipairs(Reg.List) do if e.Mine and e.Name then counts[AR.Key(e.Name)] = (counts[AR.Key(e.Name)] or 0) + 1 end end
	local parts = {}
	for _, n in ipairs(AR.Loadout) do table.insert(parts, n .. "=" .. tostring(counts[AR.Key(n)] or 0)) end
	local sig = table.concat(parts, ",")
	if sig ~= App.LoadoutCountSig then
		App.LoadoutCountSig = sig
		App.RenderLoadout()
	end
end

--// ==========================================================
--// PAGE: AUTO-REPLACE
--// ==========================================================
App.PA = App.ScrollPage("Auto-replace", "Auto-replace", "Puts your towers back when they die, then upgrades them back.")
do
	local sc = App.PA.Scroll
	local hero = U.Panel(sc, 1, 14)
	local _, slot = U.OptionRow(hero, "Replace towers that die", "Places the same tower on the same spot again, the moment the game allows it.", 1, 44)
	App.BindSwitch("AutoReplace", (U.Switch(slot, Cfg.AutoReplace, function(v) App.SetOption("AutoReplace", v, true) end)))
	local stats = U.Frame({ Parent = hero, Size = UDim2.new(1, 0, 0, 58), LayoutOrder = 2 })
	U.New("UIGridLayout", { Parent = stats, CellSize = UDim2.new(0.25, -6, 0, 58), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder })
	App.ARStat = {}
	-- telemetry tiles: a 2px colour bar on top (Mint, your accent, Rose, Gold), a bold monospace counter, a small caps label
	local TILE = {
		Replaced = function() return T.FindAccent("Mint")[2] end, Upgrades = function() return T.Accent end,
		Died = function() return T.FindAccent("Rose")[2] end, Sold = function() return T.FindAccent("Gold")[2] end,
	}
	for i, k in ipairs({ "Replaced", "Upgrades", "Died", "Sold" }) do
		local c = U.Frame({ Parent = stats, BackgroundColor3 = T.Raised, BackgroundTransparency = 0.4, LayoutOrder = i })
		U.Corner(10).Parent = c
		U.Hairline(c)
		local bar = U.Frame({ Parent = c, BackgroundTransparency = 0, Position = UDim2.fromOffset(U.RADIUS.Card, 0), Size = UDim2.new(1, -U.RADIUS.Card * 2, 0, 2) })
		bar:SetAttribute("WsprFixed", true)   -- its own colour: a theme change doesn't repaint it (the accent one is bound below)
		Theme.Bind(bar, "BackgroundColor3", TILE[k])
		App.ARStat[k] = U.Mono(U.Text({ Parent = c, Text = "0", Font = T.Black, TextSize = 22, TextColor3 = T.Text, Position = UDim2.fromOffset(12, 9), Size = UDim2.new(1, -24, 0, 24) }), true)
		U.Text({ Parent = c, Text = string.upper(k == "Upgrades" and "Re-upgrades" or k), Font = T.Bold, TextSize = 10, TextColor3 = T.Muted, Position = UDim2.fromOffset(12, 36), Size = UDim2.new(1, -24, 0, 14) })
	end

	local opts = U.Panel(sc, 2, 10)
	U.Section(opts, "Options", 0)
	App.OptionSwitch(opts, "Re-upgrade to its old level", "Follows the upgrade path you took on the old tower. Waits for cash as long as it takes.", "ReUpgrade", 1)
	U.Divider(opts, 2)
	App.OptionSwitch(opts, "Replace towers I sell", "Off: a tower you sell stays gone. On: it's placed again too.", "ReplaceSold", 3)

	-- which towers: by type (saved), and single towers switched off this match
	local ch = U.Panel(sc, 3, 6)
	local chSec, cslot = U.Section(ch, "Choose which towers", 0, true,
		"Switch a tower type off and it's never put back (saved for every match). For a single tower, open it on the Towers page and switch off Replace this tower (this match only). Min money per type is on the Loadout page.")
	U.Button(cslot, "Min money", "ghost", function() App.Go("Loadout") end, nil, 1)
	U.Button(cslot, "All off", "ghost", function()
		for _, n in ipairs(AR.Loadout) do AR.SetAllowed(n, false) end
		App.Flash("No tower type is auto-replaced now", T.Sub)
	end, nil, 2)
	U.Button(cslot, "All on", "ghost", function()
		for _, n in ipairs(AR.Loadout) do AR.SetAllowed(n, true) end
		AR.NoReplace = {}
		App.ARChooseSig = nil
		App.Flash("Every tower is auto-replaced again", T.Good)
	end, nil, 3)
	U.SectionFilter(chSec, "Choose which towers", true, function(q) App.Filters.Replace = q U.FilterRows(App.ARChooseList, q) end)
	App.ARChooseList = U.Frame({ Parent = ch, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 })
	U.List(Enum.FillDirection.Vertical, 4).Parent = App.ARChooseList
	App.ARChooseRows, App.ARChooseSig = {}, nil

	local wait = U.Panel(sc, 4, 8)
	local _, wslot = U.Section(wait, "Waiting", 0, true)
	U.Button(wslot, "Clear", "danger", function()
		local n = #AR.Queue
		for _, q in ipairs(AR.Queue) do q.Cancelled = true end
		AR.Queue = {}
		App.Flash(n > 0 and ("Cleared " .. U.Plural(n, "waiting tower")) or "Nothing is waiting", T.Sub)
	end, 64)
	U.Button(wslot, "Retry now", nil, function()
		for _, q in ipairs(AR.Queue) do q.Next = 0 end
		App.Flash(#AR.Queue > 0 and ("Retrying " .. U.Plural(#AR.Queue, "waiting tower")) or "Nothing is waiting", T.Sub)
	end)
	App.ARList = U.Frame({ Parent = wait, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1 })
	U.List(Enum.FillDirection.Vertical, 4).Parent = App.ARList
	App.ARRows = {}

	local setup = U.Panel(sc, 5, 4)
	U.Section(setup, "Setup", 0)
	App.ARFormat = U.KV(setup, "Placement format", "", 1)
	App.ARSell = U.KV(setup, "Sell detection", "", 2)
	App.ARGame = U.KV(setup, "Game checks", "", 3)
end
function App.RenderARList(work)
	for _, r in ipairs(App.ARRows) do r:Destroy() end
	App.ARRows = {}
	if #work == 0 then
		local f = U.Empty(App.ARList, "Nothing waiting", Cfg.AutoReplace and "All your towers are standing." or "Auto-replace is off.", 1, 92)
		table.insert(App.ARRows, f)
		return
	end
	for i, w in ipairs(work) do
		local r = U.Frame({ Parent = App.ARList, BackgroundColor3 = T.Raised, BackgroundTransparency = 0.5, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = i })
		U.Corner(9).Parent = r
		local col = w.Busy and T.Accent or T.Warn
		local dot = U.Frame({ Parent = r, BackgroundColor3 = col, BackgroundTransparency = 0, Position = UDim2.new(0, 14, 0.5, -4), Size = UDim2.fromOffset(8, 8) })
		U.Corner(UDim.new(1, 0)).Parent = dot
		U.Text({ Parent = r, Text = w.Name, Font = T.Bold, TextSize = 13, TextColor3 = T.Text, Position = UDim2.fromOffset(32, 0), Size = UDim2.new(0.4, -32, 1, 0) })
		U.Text({ Parent = r, Text = w.Why, Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 0), Size = UDim2.new(0.6, -14, 1, 0) })
		table.insert(App.ARRows, r)
	end
end
-- the types to choose from: your loadout and anything you have placed
function App.ARChooseTypes()
	local out, seen = {}, {}
	local function add(n)
		local k = AR.Key(n)
		if n and k ~= "" and not seen[k] then seen[k] = true table.insert(out, n) end
	end
	for _, n in ipairs(AR.Loadout) do add(n) end
	for _, e in ipairs(Reg.List) do if e.Mine and e.Name then add(e.Name) end end
	return out
end
function App.ARChooseUpdate()
	local types = App.ARChooseTypes()
	local placed, off, offList = {}, {}, {}
	for _, e in ipairs(Reg.List) do
		if e.Mine and e.Name then
			local k = AR.Key(e.Name)
			placed[k] = (placed[k] or 0) + 1
			if not AR.TowerAllowed(e.Hash) then
				off[k] = (off[k] or 0) + 1
				offList[k] = offList[k] or {}
				table.insert(offList[k], e.Hash)
			end
		end
	end
	local parts = {}
	for _, n in ipairs(types) do
		local k = AR.Key(n)
		table.insert(parts, n .. tostring(AR.Allowed(n)) .. (placed[k] or 0) .. "/" .. (off[k] or 0) .. "/" .. tostring(AR.MinCash(n)))
	end
	local sig = table.concat(parts, "|")
	if sig == App.ARChooseSig then return end
	App.ARChooseSig = sig
	for _, r in ipairs(App.ARChooseRows) do r:Destroy() end
	App.ARChooseRows = {}
	if #types == 0 then
		local f = U.Empty(App.ARChooseList, "No towers yet", "Your loadout shows here once Wspr finds it in a match.", 1, 92)
		table.insert(App.ARChooseRows, f)
		return
	end
	for i, n in ipairs(types) do
		local k = AR.Key(n)
		local on = AR.Allowed(n)
		local r = U.Frame({ Parent = App.ARChooseList, BackgroundColor3 = T.Raised, BackgroundTransparency = on and 0.5 or 0.75, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = i })
		r:SetAttribute("WsprFilter", n)
		U.Corner(10).Parent = r
		U.HoverBorder(r)
		App.RowStrip(r, on, 7, 24)
		App.TowerIcon(r, n, 24, { Position = UDim2.new(0, 14, 0.5, -12) })
		U.Text({ Parent = r, Text = n, Font = T.Bold, TextSize = 13, TextColor3 = on and T.Text or T.Sub, Position = UDim2.fromOffset(48, 2), Size = UDim2.new(1, -230, 0, 16) })
		local bits = { (placed[k] or 0) > 0 and ((placed[k]) .. " placed") or "none placed" }
		if not on then table.insert(bits, "never replaced") end
		if on and (off[k] or 0) > 0 then table.insert(bits, off[k] .. " switched off this match") end
		local m = AR.MinCash(n)
		if m then table.insert(bits, "waits for $" .. U.Short(m)) end
		U.Text({ Parent = r, Text = table.concat(bits, "  ·  "), Font = T.Regular, TextSize = 12, TextColor3 = (on and (off[k] or 0) > 0) and T.Warn or T.Sub, Position = UDim2.fromOffset(48, 17), Size = UDim2.new(1, -230, 0, 14), TextTruncate = Enum.TextTruncate.AtEnd })
		local right = U.Frame({ Parent = r, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(200, 28) })
		U.List(Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center).Parent = right
		if on and offList[k] then
			local hs = offList[k]
			U.Button(right, "Turn " .. (#hs > 1 and ("all " .. #hs) or "it") .. " back on", "ghost", function()
				for _, h in ipairs(hs) do AR.SetTowerAllowed(h, true) end
				App.SelSig = nil
				App.Flash(n .. ": every one is replaced again", T.Good)
			end, nil, 1)
		end
		local _, sw = U.Switch(right, on, function(v)
			AR.SetAllowed(n, v)
			App.SelSig = nil
			App.Flash(n .. (v and " will be auto-replaced" or " won't be auto-replaced"), v and T.Good or T.Sub)
		end)
		sw.LayoutOrder = 2
		table.insert(App.ARChooseRows, r)
	end
	U.FilterRows(App.ARChooseList, App.Filters.Replace)
end
App.PageUpdate["Auto-replace"] = function()
	App.ARChooseUpdate()
	App.ARStat.Replaced.Text = tostring(AR.Stats.Replaced)
	App.ARStat.Upgrades.Text = tostring(AR.Stats.Upgrades)
	App.ARStat.Died.Text = tostring(AR.Stats.Died)
	App.ARStat.Sold.Text = tostring(AR.Stats.Sold)
	local work = App.ARWork()
	local parts = {}
	for _, w in ipairs(work) do table.insert(parts, w.Name .. ":" .. w.Why) end
	local sig = table.concat(parts, "|") .. tostring(Cfg.AutoReplace)
	if sig ~= App.ARSig then
		App.ARSig = sig
		App.RenderARList(work)
	end
	App.ARFormat.Text = AR.Tpl and (AR.TplSaved and "Remembered from last time" or "Learned") or "Place one tower by hand"
	App.ARFormat.TextColor3 = AR.Tpl and T.Good or T.Warn
	App.ARSell.Text = AR.Hooked() and "Watching sell calls" or "Unavailable - low health only"
	App.ARSell.TextColor3 = AR.Hooked() and T.Good or T.Warn
	App.ARGame.Text = AR.GameMods and "Using the game's own checks" or "Not found - guessing"
	App.ARGame.TextColor3 = AR.GameMods and T.Good or T.Muted
end

--// ==========================================================
--// PAGE: TEACH (developer mode): everything you can show Wspr by doing it once by hand
--// ==========================================================
App.PTeach = App.ScrollPage("Teach", "Teach Wspr", "Show Wspr how the game does something, once, by hand.")
App.TagPill(App.PTeach.Bar, "DEV", 22 + U.TextWidth("Teach Wspr", 19, T.Black) + 8, 24, 2)
U.Button(App.PTeach.Tools, "Back to Settings", "ghost", function() App.Go("Settings") end, nil, 1)
-- a card for one thing Wspr can learn: title with a "?", one line of what it's for, a status line
function App.TeachCard(order, title, what, help)
	local c = U.Panel(App.PTeach.Scroll, order, 8)
	local _, slot = U.Section(c, title, 0, true, help)
	U.Text({ Parent = c, Text = what, Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 1 })
	local status = U.Text({ Parent = c, Text = "", RichText = true, Font = T.Mono, TextSize = 12, TextColor3 = T.Muted, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 2 })
	return c, slot, status
end
do
	-- picked up by watching you play (no button: do it once by hand)
	local _, _, st = App.TeachCard(40, "Picked up by watching",
		"These learn by themselves the first time you do them by hand in a match.",
		"Placing a tower: place one by hand. Selling: sell one by hand. Skip vote: vote to skip a wave by hand. Wave counter: found by itself; Match shows where it reads from.")
	App.TeachWatch = st
	-- coming later: things Wspr could learn the same way
	local later = U.Panel(App.PTeach.Scroll, 90, 6)
	U.Section(later, "Coming later", 0, nil, "Ideas for what Wspr could learn next, the same way: you do it once by hand and Wspr remembers the call. Not built yet.")
	local IDEAS = {
		{ "Play again", "The end-of-match button, so endless farming can start the next match by itself." },
		{ "Ready / start early", "Start the first wave without waiting for the timer." },
		{ "Difficulty vote", "Vote for the same difficulty every time (the map vote is built: Map vote, above)." },
		{ "Other gamepasses", "Speed or perks from other gamepasses (like a 2x speed), learned like the game speed." },
		{ "Rewards", "Claim daily rewards and quests from the lobby." },
	}
	for i, idea in ipairs(IDEAS) do
		local row = U.Frame({ Parent = later, BackgroundColor3 = T.Raised, BackgroundTransparency = 0.7, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = i })
		U.Corner(9).Parent = row
		U.Text({ Parent = row, Text = idea[1], Font = T.Bold, TextSize = 13, TextColor3 = T.Sub, Position = UDim2.fromOffset(12, 2), Size = UDim2.new(1, -110, 0, 16) })
		U.Text({ Parent = row, Text = idea[2], Font = T.Regular, TextSize = 12, TextColor3 = T.Muted, Position = UDim2.fromOffset(12, 17), Size = UDim2.new(1, -110, 0, 14) })
		local tag = App.TagPill(row, "PLANNED", 0, 17, 2)
		tag.AnchorPoint = Vector2.new(1, 0.5)
		tag.Position = UDim2.new(1, -12, 0.5, 0)
	end
end
if not Live.Lobby then
	local _, _, st = App.TeachCard(10, "Game modes", "Modes for auto join are taught in the lobby: open this page there.", nil)
	st.Text = ""
end
do
	local c, _, st = App.TeachCard(15, "Map vote",
		"Optional. In the voting room Wspr finds the map's board by its name and walks up to press E on its own. Teach it only if that doesn't work in your game.",
		"Do it in the voting room, right after joining a mode (before the map loads). Press Teach, then follow the steps in Wspr's bar: the vote-for-new-maps button, the VIP choose button, the search box, a map in the list, Vote on a card, then Ready. Skip what you don't have (no VIP: skip the choose button and the next two go with it).")
	App.MVTeachSt = st
	local row = U.Frame({ Parent = c, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 3 })
	U.List(Enum.FillDirection.Horizontal, 8).Parent = row
	App.MVTeachBtn = U.Button(row, "Teach", "primary", function()
		if App.MV.Teaching then App.MV.CancelTeach() return end
		local ok, why = App.MV.StartTeach()
		if not ok then App.Flash(why, T.Warn) return end
		App.Flash("Teaching the map vote: follow the steps in Wspr's bar.", T.Accent)
	end, 90, 1)
	U.Button(row, "Forget it", "ghost", function()
		if not App.MV.Taught() then return end
		Cfg.MapScreen = false
		Store.Save()
		App.Flash("Forgot the map vote", T.Sub)
	end, 100, 2)
end
App.PageUpdate.Teach = function()
	if App.AJTeachBtn then
		local want = AJ.Teaching and "Cancel" or "Teach"
		if App.AJTeachBtn.Text ~= want then App.AJTeachBtn.Text = want end
	end
	local function col(c) return '<font color="' .. T.Hex(c) .. '">' end
	local function line(name, ok, how)
		return col(ok and T.Good or T.Muted) .. (ok and "● " or "○ ") .. "</font>" .. name .. col(T.Muted) .. "  ·  " .. how .. "</font>"
	end
	App.TeachWatch.Text = table.concat({
		line("Placing a tower", AR.Tpl ~= nil, AR.Tpl and (AR.TplSaved and "remembered" or "learned") or "place one by hand"),
		line("Selling", type(Cfg.SellFormat) == "table", type(Cfg.SellFormat) == "table" and "learned" or "sell one by hand"),
		line("Skip vote", type(Cfg.SkipFormat) == "table" or VS.Tpl ~= nil, (type(Cfg.SkipFormat) == "table" or VS.Tpl ~= nil) and "learned" or "vote to skip by hand"),
		line("Wave counter", Cfg.WaveSource and true or false, Cfg.WaveSource and tostring(Cfg.WaveSource) or "found by itself"),
	}, "\n")
	if App.SRSpeedStatus then
		App.SRSpeedStatus.Text = SR.SpeedStatus()
		App.SRLearn.Text = SR.SpeedTeach and "Done" or (SR.SpeedFmt() and "Learn again" or "Learn")
	end
	if App.MVTeachSt then
		local taught = App.MV.Taught()
		local bits = {}
		for _, s in ipairs(App.MV.STAGES) do
			local on = taught and taught[s.Key] ~= nil
			table.insert(bits, col(on and T.Good or T.Muted) .. (on and "● " or "○ ") .. "</font>" .. s.Key)
		end
		App.MVTeachSt.Text = App.MV.Teaching and (col(T.Accent) .. U.Esc(App.MV.Why or "") .. "</font>") or table.concat(bits, "   ")
		local want = App.MV.Teaching and "Cancel" or "Teach"
		if App.MVTeachBtn.Text ~= want then App.MVTeachBtn.Text = want end
	end
	if App.TeachAim then
		local n = 0
		for _ in pairs(AB.AimCalls()) do n += 1 end
		App.TeachAim.Text = n > 0 and (col(T.Good) .. "● </font>" .. U.Plural(n, "aimed ability", "aimed abilities") .. " learned") or (col(T.Muted) .. "○ </font>none learned yet")
	end
	if Live.Lobby and App.PageUpdate["Auto join"] then pcall(App.PageUpdate["Auto join"]) end
end

--// ==========================================================
--// PAGE: ABILITIES
--// ==========================================================
App.PB = App.ScrollPage("Abilities", "Abilities", "Fires your towers' abilities the moment they're ready.")
do
	local sc = App.PB.Scroll
	local hero = U.Panel(sc, 1, 10)
	local _, slot = U.OptionRow(hero, "Use abilities automatically", "Uses each ability as soon as it's off cooldown and you can afford it.", 1, 44)
	App.BindSwitch("AutoAbility", (U.Switch(slot, Cfg.AutoAbility, function(v) App.SetOption("AutoAbility", v, true) end)))
	App.OptionSwitch(hero, "Chain the same ability", "Towers with the same ability take turns over its cooldown, so the effect never drops.", "ChainAbilities", 2)
	App.ABCount = U.Text({ Parent = hero, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 3 })
	App.OptionSwitch(hero, "Ability hotbar", "Your abilities with a key, at the bottom of the screen: cooldowns, how many are ready, click to use. Drag it by its handle.", "AbilityBar", 4)
	local list = U.Panel(sc, 2, 4)
	U.Section(list, "Your towers' abilities", 0, nil, "Set key, then press a key: in a match it uses that ability right away, no tower to click. One: the next tower that's ready; All: every ready one. An ability you aim starts the game's own aiming, then you click the spot. Backspace clears a key.")
	App.ABList = U.Frame({ Parent = list, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 })
	U.List(Enum.FillDirection.Vertical, 4).Parent = App.ABList
	App.ABRows, App.ABSig = {}, nil
end
function App.RenderAbilities(groups)
	for _, x in ipairs(App.ABRows) do x.Row:Destroy() end
	App.ABRows = {}
	if #groups == 0 then
		local f = U.Empty(App.ABList, "No abilities yet", "None of your towers have an ability right now.", 1, 92)
		table.insert(App.ABRows, { Row = f })
		return
	end
	for i, g in ipairs(groups) do
		local r = U.Frame({ Parent = App.ABList, BackgroundColor3 = T.Raised, BackgroundTransparency = 0.5, Size = UDim2.new(1, 0, 0, 48), LayoutOrder = i })
		U.Corner(10).Parent = r
		U.HoverBorder(r)
		App.TowerIcon(r, g.Tower, 30, { Position = UDim2.new(0, 10, 0.5, -15) })
		U.Text({ Parent = r, Text = g.Name, Font = T.Bold, TextSize = 13, TextColor3 = g.Auto and T.Text or T.Sub, Position = UDim2.fromOffset(50, 7), Size = UDim2.new(1, -370, 0, 17) })
		local sub = U.Text({ Parent = r, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, Position = UDim2.fromOffset(50, 25), Size = UDim2.new(1, -370, 0, 15) })
		local right = U.Frame({ Parent = r, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(330, 30) })
		U.List(Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center).Parent = right
		local pill = U.Pill(right, "", T.Sub, 1)
		do
			local key = g.Key
			local b = AB.BindOf(key)
			local kb
			kb = U.Button(right, b and ("Key  " .. AB.KeyShort(b.K)) or "Set key", b and "primary" or nil, function()
				if App.ABBind and App.ABBind.Key == key then
					App.ABBind = nil
					App.ABSig = nil
					pcall(App.PageUpdate.Abilities)
					return
				end
				App.ABBind = { Key = key, At = os.clock() }
				kb.Text = "Press a key"
				App.Flash("Press the key for " .. g.Name .. " (Esc cancels, Backspace clears)", T.Accent)
			end, 92, 5)
			U.Button(right, (b and b.All) and "All" or "One", "ghost", function()
				local cur = AB.BindOf(key)
				if not cur then App.Flash("Set a key first", T.Sub) return end
				AB.SetBind(key, cur.K, not cur.All)
				App.ABSig = nil
				pcall(App.PageUpdate.Abilities)
				App.Flash(g.Name .. ": " .. (cur.All and "one tower per press (the next one that's ready)" or "every ready tower at once"), T.Good)
			end, 44, 6)
		end
		if g.Auto then
			local key = g.Key
			U.Switch(right, AB.Allowed(key), function(v)
				AB.SetAllowed(key, v)
				App.Flash(g.Name .. (v and " will be used automatically" or " won't be used automatically"), v and T.Good or T.Sub)
			end)
		end
		table.insert(App.ABRows, { Row = r, Sub = sub, Pill = pill, Key = g.Key })
	end
end
App.PageUpdate.Abilities = function()
	local groups = AB.Collect()
	local keys = {}
	for _, g in ipairs(groups) do
		local b = AB.BindOf(g.Key)
		table.insert(keys, g.Key .. (g.Auto and "+" or "-") .. (b and (b.K .. (b.All and "a" or "")) or ""))
	end
	local sig = table.concat(keys, "|")
	if sig ~= App.ABSig then
		App.ABSig = sig
		App.RenderAbilities(groups)
	end
	local byKey = {}
	for _, g in ipairs(groups) do byKey[g.Key] = g end
	for _, x in ipairs(App.ABRows) do
		local g = x.Key and byKey[x.Key]
		if g and x.Sub then
			local gap = g.Auto and AB.ChainGap(g)
			x.Sub.Text = g.Tower .. "  ·  " .. U.Plural(#g.Items, "tower")
				.. (gap and (AB.FullCd[g.Key] or 0) > 0 and ("  ·  chained, one every " .. math.ceil(gap) .. "s") or (gap and "  ·  chained" or ""))
			local st, col = App.AbilityState(g)
			U.SetPill(x.Pill, st, col)
		end
	end
	local any, ready, soon = App.NextAbility()
	local nextTxt = (any and soon < math.huge and soon > 0 and ready == 0) and ("  ·  next ready in " .. math.ceil(soon) .. "s") or (ready > 0 and ("  ·  " .. ready .. " ready now") or "")
	App.ABCount.Text = AB.Used .. " used this session" .. (Cfg.AutoAbility and nextTxt or "")
	App.ARuleUpdate(groups)
end

-- ---------- ability rules (an ability you aim at a tower: a Medic's Uber) ----------
do
	local c, slot, st = App.TeachCard(30, "Aimed abilities",
		"Abilities you aim at a tower, like a Medic's Uber, so a rule can use them on the right tower.",
		"On the Abilities page, under Ability rules: press Learn (Relearn once learned) and use the ability by hand on any tower.")
	App.TeachAim = st
	U.Button(slot, "Open Abilities", "ghost", function() App.Go("Abilities") end, nil, 1)
end
do
	local p = U.Panel(App.PB.Scroll, 3, 8)
	U.Section(p, "Ability rules", 0, nil, "For an ability you aim at a tower, like a Medic's Uber. Press Learn and use it once by hand on any tower. Then pick the towers it goes on, first pick first (1 Phaser, 2 Refractor), and switch the rule on: it's used the moment it's ready, from the wave you set, on the nearest tower of the first kind you have. Its key works once it's learned: it goes on the rule's towers in your order; with none picked or none free, point your mouse at a tower and press it.")
	App.ARuleList = U.Frame({ Parent = p, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 })
	U.List(Enum.FillDirection.Vertical, 6).Parent = App.ARuleList
	App.ARuleRows, App.ARuleSig = {}, nil
end
-- the abilities to show: ones you aim at a tower, and any with a rule or a learned call saved
function App.AimGroups(groups)
	local out, seen = {}, {}
	local aimed = {}
	for _, g in ipairs(groups) do
		if not g.Auto then
			table.insert(aimed, g)
			local ab = g.Items[1]
			if ab and rawget(ab, "IsManualAimAtTower") then seen[g.Key] = true table.insert(out, { Key = g.Key, Tower = g.Tower, Name = g.Name, G = g }) end
		end
	end
	-- the game didn't say which ones aim at a tower: show every aimed one
	if #out == 0 then
		for _, g in ipairs(aimed) do seen[g.Key] = true table.insert(out, { Key = g.Key, Tower = g.Tower, Name = g.Name, G = g }) end
	end
	local saved = {}
	for k, r in pairs(AB.AimRules()) do if r.On or #(r.Targets or {}) > 0 then saved[k] = true end end
	for k in pairs(AB.AimCalls()) do saved[k] = true end
	for k in pairs(saved) do
		if not seen[k] and App.IsEquipped(string.match(k, "^(.-)%s*·") or k) then
			seen[k] = true
			table.insert(out, { Key = k, Tower = string.match(k, "^(.-)%s*·") or k, Name = string.match(k, "·%s*(.+)$") or k })
		end
	end
	table.sort(out, function(a, b) return a.Key < b.Key end)
	return out
end
function App.ARuleRender(list)
	for _, x in ipairs(App.ARuleRows) do x.Row:Destroy() end
	App.ARuleRows = {}
	if #list == 0 then
		local f = U.Empty(App.ARuleList, "No aimed abilities yet", "Place a tower with an ability you aim at a tower (a Medic) and it shows here.", 1, 92)
		table.insert(App.ARuleRows, { Row = f })
		return
	end
	local types = App.UQGroupTypes()
	for i, a in ipairs(list) do
		local key = a.Key
		local rule = AB.Rule(key)
		local call = AB.AimCalls()[key]
		local teaching = AB.AimTeach and AB.AimTeach.Key == key
		local r = U.Frame({ Parent = App.ARuleList, BackgroundColor3 = T.Raised, BackgroundTransparency = 0.5, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = i })
		U.Corner(10).Parent = r
		U.Pad(10).Parent = r
		U.List(Enum.FillDirection.Vertical, 8).Parent = r
		U.Stroke((rule.On and call) and 0.55 or 1, T.Violet).Parent = r
		-- top: icon, name, what it knows; Learn and the switch on the right
		local top = U.Frame({ Parent = r, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 1 })
		App.TowerIcon(top, a.Tower, 30, { Position = UDim2.new(0, 0, 0.5, -15) })
		U.Text({ Parent = top, Text = a.Name .. "  ·  " .. a.Tower, Font = T.Bold, TextSize = 13, TextColor3 = T.Text, Position = UDim2.fromOffset(40, 0), Size = UDim2.new(1, -230, 0, 17) })
		local status, scol
		if teaching then status, scol = "Watching: use it by hand on any tower now", T.Accent
		elseif call then status, scol = "Learned" .. (call.Learned and (" " .. call.Learned) or "") .. "  ·  " .. (string.match(call.Remote, "([^%.]+)$") or call.Remote), T.Good
		else status, scol = "Not learned yet: press Learn, then use it once by hand", T.Warn end
		U.Text({ Parent = top, Text = status, Font = T.Regular, TextSize = 12, TextColor3 = scol, Position = UDim2.fromOffset(40, 17), Size = UDim2.new(1, -230, 0, 15), TextTruncate = Enum.TextTruncate.AtEnd })
		local right = U.Frame({ Parent = top, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(180, 30) })
		U.List(Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center).Parent = right
		local learnB = U.Button(right, teaching and "Cancel" or (call and "Relearn" or "Learn"), (teaching or call) and "ghost" or "primary", function()
			if teaching then
				AB.StopAimTeach()
				App.Flash("Stopped learning", T.Sub)
			else
				local g = a.G or { Key = key, Tower = a.Tower }
				local ok, why = AB.StartAimTeach(g)
				if not ok then App.Flash("Can't learn now: " .. tostring(why), T.Warn) return end
				App.Flash("Use " .. a.Name .. " by hand on any tower now (60s)", T.Accent)
			end
			App.ARuleSig = nil
		end, 78, 1)
		learnB.Visible = teaching or not call or Cfg.DevMode
		local _, sw = U.Switch(right, rule.On, function(v)
			if v and not call then App.Flash("Learn it first: press Learn and use it once by hand", T.Warn) end
			if v and #rule.Targets == 0 then App.Flash("Pick the towers it goes on", T.Warn) end
			rule.On = v
			Store.Save()
			App.ARuleSig = nil
			if v and call and #rule.Targets > 0 then App.Flash(a.Name .. " goes on " .. table.concat(rule.Targets, ", then ") .. " when it's ready", T.Good) end
		end)
		sw.LayoutOrder = 2
		-- the towers it goes on: click to add (it gets the next number) or take off
		local chips = U.Frame({ Parent = r, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 })
		local cl = U.List(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
		pcall(function() cl.Wraps = true end)
		cl.Parent = chips
		U.Text({ Parent = chips, Text = "Goes on", Font = T.Bold, TextSize = 12, TextColor3 = T.Muted, Size = UDim2.fromOffset(58, 30), LayoutOrder = 0 })
		local shown = {}
		local all = {}
		for _, n in ipairs(rule.Targets) do table.insert(all, n) end
		for _, n in ipairs(types) do table.insert(all, n) end
		for _, n in ipairs(all) do
			local k = AR.Key(n)
			if not shown[k] then
				shown[k] = true
				local at
				for j, t in ipairs(rule.Targets) do if AR.Key(t) == k then at = j break end end
				U.Button(chips, at and (at .. "   " .. n) or n, at and "primary" or "ghost", function()
					local cur
					for j, t in ipairs(rule.Targets) do if AR.Key(t) == k then cur = j break end end
					if cur then table.remove(rule.Targets, cur) else table.insert(rule.Targets, n) end
					Store.Save()
					App.ARuleSig = nil
				end, nil, at or (100 + #shown))
			end
		end
		-- from wave
		local wrow = U.Frame({ Parent = r, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 3 })
		U.List(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center).Parent = wrow
		U.Text({ Parent = wrow, Text = "From wave", Font = T.Bold, TextSize = 12, TextColor3 = T.Muted, Size = UDim2.fromOffset(70, 30), LayoutOrder = 0 })
		local function setWave(d)
			rule.Wave = math.clamp((tonumber(rule.Wave) or 0) + d, 0, 200)
			Store.Save()
			App.ARuleSig = nil
		end
		U.Button(wrow, "-", "ghost", function() setWave(-1) end, 30, 1)
		U.Text({ Parent = wrow, Text = (tonumber(rule.Wave) or 0) > 0 and tostring(rule.Wave) or "any", Font = T.Bold, TextSize = 13, TextColor3 = T.Text, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromOffset(40, 30), LayoutOrder = 2 })
		U.Button(wrow, "+", "ghost", function() setWave(1) end, 30, 3)
		U.Button(wrow, "+10", "ghost", function() setWave(10) end, 44, 4)
		local note = U.Text({ Parent = wrow, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, Size = UDim2.fromOffset(260, 30), LayoutOrder = 5 })
		table.insert(App.ARuleRows, { Row = r, Key = key, Note = note })
	end
end
function App.ARuleUpdate(groups)
	local list = App.AimGroups(groups)
	local parts = { tostring(AB.AimTeach and AB.AimTeach.Key), table.concat(App.UQGroupTypes(), ",") }
	for _, a in ipairs(list) do
		local rule = AB.AimRules()[a.Key] or {}
		local call = AB.AimCalls()[a.Key]
		table.insert(parts, a.Key .. ":" .. tostring(rule.On) .. ":" .. table.concat(rule.Targets or {}, ",") .. ":" .. tostring(rule.Wave)
			.. ":" .. tostring(call and call.Learned or call ~= nil))
	end
	local sig = table.concat(parts, "|")
	if sig ~= App.ARuleSig then
		App.ARuleSig = sig
		App.ARuleRender(list)
	end
	-- the live line: how many it has been used on, who's next
	local byKey = {}
	for _, g in ipairs(groups) do byKey[g.Key] = g end
	for _, x in ipairs(App.ARuleRows) do
		if x.Note then
			local g, rule = byKey[x.Key], AB.AimRules()[x.Key]
			local txt = ""
			if rule and rule.On and AB.AimCalls()[x.Key] then
				local ready = 0
				if g then for _, ab in ipairs(g.Items) do if AB.Ready(ab) then ready += 1 end end end
				local wv = tonumber((App.Data or {}).Wave) or 0
				if (tonumber(rule.Wave) or 0) > wv then txt = "waiting for wave " .. rule.Wave
				elseif not g then txt = "no " .. (string.match(x.Key, "^(.-)%s*·") or "tower") .. " placed"
				elseif ready > 0 then txt = ready .. " ready  ·  looking for a target"
				else txt = "on cooldown" end
				txt = txt .. ((AB.AimDone[x.Key] or 0) > 0 and ("  ·  used " .. AB.AimDone[x.Key] .. "x") or "")
			end
			x.Note.Text = txt
		end
	end
end

--// ==========================================================
--// PAGE: UPGRADES (the upgrade queue)
--// ==========================================================
App.PUQ = App.ScrollPage("Upgrades", "Upgrade queue", "Upgrades bought as soon as you can afford them.")
do
	local sc = App.PUQ.Scroll
	local hero = U.Panel(sc, 1, 10)
	local _, slot = U.OptionRow(hero, "Buy queued upgrades", "Top of the list first, one level at a time. Replacing dead towers always goes first.", 1, 44)
	App.BindSwitch("UpgradeQueue", (U.Switch(slot, Cfg.UpgradeQueue, function(v) App.SetOption("UpgradeQueue", v, true) end)))
	App.UQCount = U.Text({ Parent = hero, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 2 })
	local list = U.Panel(sc, 2, 4)
	local _, qslot = U.Section(list, "Queue", 0, true, "Open one of your towers on the Towers page, pick the level you want on each path under Upgrade queue, then press Add to queue. A tower that's sold or dies leaves the queue. A tower you add yourself keeps your levels for the match, even after it's done: no group takes it.")
	U.Button(qslot, "Clear", "ghost", function()
		if #UQ.List == 0 then return end
		local n = #UQ.List
		for _, q in ipairs(UQ.List) do if q.Group then UQ.GroupSkip[tostring(q.Hash)] = true end end
		UQ.List = {}
		App.QTarget = nil
		App.SelSig = nil
		App.Flash("Cleared the upgrade queue (" .. U.Plural(n, "tower") .. ")", T.Sub)
	end, nil, 1)
	App.UQList = U.Frame({ Parent = list, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1 })
	U.List(Enum.FillDirection.Vertical, 4).Parent = App.UQList
	App.UQRows, App.UQSig = {}, nil
	-- by tower type
	local gp = U.Panel(sc, 3, 6)
	local gpSec = U.Section(gp, "Upgrade by tower type", 0, nil, "Set the levels for a tower type and switch it on: every one of your towers of that type below those levels is queued, towers you place later too. Press Split to send some of them to another path, e.g. 1 Oil Derrick to 4-0 and All the rest to 0-4: towers join in the order you place them and keep their group. Saved for your next matches.")
	U.SectionFilter(gpSec, "Upgrade by tower type", true, function(q) App.Filters.Types = q U.FilterRows(App.UQGroupList, q) end)
	App.UQGroupList = U.Frame({ Parent = gp, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 })
	U.List(Enum.FillDirection.Vertical, 4).Parent = App.UQGroupList
	App.UQGroupRows, App.UQGroupSig = {}, nil
end
function App.RenderUpgradeQueue()
	for _, x in ipairs(App.UQRows) do x.Row:Destroy() end
	App.UQRows = {}
	if #UQ.List == 0 then
		local f = U.Empty(App.UQList, "Nothing queued", "Open a tower on the Towers page and add it from there.", 1, 92)
		table.insert(App.UQRows, { Row = f })
		return
	end
	for i, q in ipairs(UQ.List) do
		local r = U.Frame({ Parent = App.UQList, BackgroundColor3 = T.Raised, BackgroundTransparency = 0.5, Size = UDim2.new(1, 0, 0, 36), LayoutOrder = i })
		U.Corner(10).Parent = r
		local strip = App.RowStrip(r, Cfg.UpgradeQueue, 7, 24)
		local _, avt = U.Avatar(r, tostring(i), T.HashColor(q.Hash), 24, { Position = UDim2.new(0, 14, 0.5, -12) })
		if avt then U.Mono(avt, true) end
		U.Text({ Parent = r, Text = q.Name .. "  #" .. tostring(q.Hash) .. (q.Group and "  ·  by type" or ""), Font = T.Bold, TextSize = 13, TextColor3 = T.Text, Position = UDim2.fromOffset(48, 3), Size = UDim2.new(1, -260, 0, 16) })
		local sub = U.Text({ Parent = r, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, Position = UDim2.fromOffset(48, 18), Size = UDim2.new(1, -260, 0, 14) })
		local right = U.Frame({ Parent = r, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(200, 28) })
		U.List(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center).Parent = right
		local h = q.Hash
		local function moveBy(d)
			local _, at = UQ.Find(h)
			if at then UQ.Move(at, d) end
			App.UQSig = nil
			pcall(App.PageUpdate.Upgrades)
		end
		if i > 1 then U.Button(right, "Up", "ghost", function() moveBy(-1) end, 40, 1) end
		if i < #UQ.List then U.Button(right, "Down", "ghost", function() moveBy(1) end, 52, 2) end
		U.Button(right, "Remove", "danger", function()
			-- a tower from a group isn't added back until you change that group
			if q.Group then UQ.GroupSkip[tostring(h)] = true end
			UQ.Remove(h)
			App.SelSig = nil
			App.UQSig = nil
			pcall(App.PageUpdate.Upgrades)
		end, 70, 3)
		table.insert(App.UQRows, { Row = r, Sub = sub, Q = q, Strip = strip })
	end
end
-- a 3px strip at the left edge of a row's tower picture: your accent while it's automated, grey while it's off.
-- returns a function to change it (true / false)
-- top: the picture's top edge (default: centred in the row)
function App.RowStrip(row, on, x, h, top)
	local strip = U.Frame({ Parent = row, BackgroundTransparency = 0, AnchorPoint = Vector2.new(0, top and 0 or 0.5), Position = top and UDim2.fromOffset(x, top) or UDim2.new(0, x, 0.5, 0), Size = UDim2.fromOffset(3, h) })
	U.Corner(UDim.new(1, 0)).Parent = strip
	local state = on
	Theme.Bind(strip, "BackgroundColor3", function() return state and T.Accent or T.Muted end)
	strip.BackgroundTransparency = on and 0 or 0.45
	return function(v)
		if v == state then return end
		state = v
		U.Tween(strip, 0.15, { BackgroundColor3 = v and T.Accent or T.Muted, BackgroundTransparency = v and 0 or 0.45 })
	end
end
-- a tower type you have equipped this match (in your loadout, or one you've placed). Before the loadout is
-- found (or in the lobby) every type counts, so nothing disappears while Wspr is still looking
function App.IsEquipped(name)
	if #AR.Loadout == 0 then return true end
	local key = AR.Key(name)
	for _, n in ipairs(AR.Loadout) do if AR.Key(n) == key then return true end end
	for _, e in ipairs(Reg.List) do if e.Mine and e.Name and AR.Key(e.Name) == key then return true end end
	return false
end
-- the tower types to show: the ones you have equipped. Saved levels for other types are kept (they come
-- back when you equip that tower again); they're only listed while the loadout isn't found yet
function App.UQGroupTypes()
	local out, seen = {}, {}
	local function add(name)
		local key = AR.Key(name)
		if name and key ~= "" and not seen[key] then
			seen[key] = true
			table.insert(out, name)
		end
	end
	for _, n in ipairs(AR.Loadout) do add(n) end
	for _, e in ipairs(Reg.List) do if e.Mine and e.Name then add(e.Name) end end
	if #AR.Loadout == 0 then
		for _, g in pairs(UQ.Groups()) do add(g.Name) end
	end
	return out
end
-- how many paths a type has (from one of your towers of it), and the best level you have on each
function App.UQTypeLevels(name)
	local key, best = AR.Key(name), nil
	for _, e in ipairs(Reg.List) do
		if e.Mine and e.Name and AR.Key(e.Name) == key then
			local lv = AR.ParseLevel(e.Level)
			if lv then best = AR.MaxLevels(best, lv) end
		end
	end
	return best
end
-- "-  n  +" for one path. arr[p] is changed in place, then changed() runs
function App.LevelStepper(parent, p, arr, order, changed)
	local box = U.Frame({ Parent = parent, Size = UDim2.fromOffset(96, 30), LayoutOrder = order })
	U.List(Enum.FillDirection.Horizontal, 4, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center).Parent = box
	U.Text({ Parent = box, Text = "P" .. p, Font = T.Mono, TextSize = 12, TextColor3 = T.Muted, Size = UDim2.fromOffset(18, 30), LayoutOrder = 1 })
	local val
	local function show() val.Text = tostring(arr[p]) val.TextColor3 = arr[p] > 0 and T.AccentHi or T.Sub end
	U.Button(box, "-", nil, function() if arr[p] > 0 then arr[p] -= 1 show() changed() end end, 24, 2)
	val = U.Mono(U.Text({ Parent = box, Text = "", Font = T.Bold, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromOffset(18, 30), LayoutOrder = 3 }), true)
	U.Button(box, "+", nil, function() if arr[p] < UQ.PATH_MAX then arr[p] += 1 show() changed() end end, 24, 4)
	show()
	return box
end
function App.RenderUQGroups()
	for _, x in ipairs(App.UQGroupRows) do x.Row:Destroy() end
	App.UQGroupRows = {}
	local types = App.UQGroupTypes()
	if #types == 0 then
		local f = U.Empty(App.UQGroupList, "No tower types yet", "Your loadout shows here once Wspr has found it.", 1, 92)
		table.insert(App.UQGroupRows, { Row = f })
		return
	end
	local order = 0
	for _, name in ipairs(types) do
		local list = UQ.TypeGroups(name)
		if #list == 0 then list = { { Id = AR.Key(name), G = nil } } end   -- not saved yet
		local have = App.UQTypeLevels(name)
		for k, x in ipairs(list) do
			order += 1
			local id, g = x.Id, x.G
			local paths = (have and #have) or (g and #g.Target > 0 and #g.Target) or 2
			local target, first = {}, {}
			for p = 1, paths do
				target[p] = (g and tonumber(g.Target[p])) or (#list == 1 and have and have[p]) or 0
				first[p] = (g and type(g.First) == "table" and tonumber(g.First[p])) or 0
			end
			local count = tonumber(g and g.Count) or 0   -- 0: all the rest
			local W = math.max(44 + paths * 104 + 48, 300)   -- label, steppers, switch
			local r = U.Frame({ Parent = App.UQGroupList, BackgroundColor3 = T.Raised, BackgroundTransparency = 0.5, Size = UDim2.new(1, 0, 0, 96), LayoutOrder = order })
			r:SetAttribute("WsprFilter", name)
			U.Corner(10).Parent = r
			local setStrip = App.RowStrip(r, g ~= nil and g.On == true, 7, 28, 6)
			App.TowerIcon(r, name, 28, { Position = UDim2.fromOffset(14, 6) })
			U.Text({ Parent = r, Text = name .. (#list > 1 and ("  ·  group " .. k) or ""), Font = T.Bold, TextSize = 13, TextColor3 = T.Text, Position = UDim2.fromOffset(52, 5), Size = UDim2.new(1, -64 - W, 0, 16) })
			local sub = U.Text({ Parent = r, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, Position = UDim2.fromOffset(52, 21), Size = UDim2.new(1, -64 - W, 0, 14) })
			local hint = U.Text({ Parent = r, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Muted, Position = UDim2.fromOffset(52, 40), Size = UDim2.new(1, -64 - W, 0, 52), TextWrapped = true, TextTruncate = Enum.TextTruncate.None, TextYAlignment = Enum.TextYAlignment.Top })
			local function copy(a) local t = {} for p = 1, paths do t[p] = a[p] end return t end
			local function showHint()
				local any, differs = false, false
				for p = 1, paths do
					if math.min(first[p], target[p]) > 0 then any = true end
					if math.min(first[p], target[p]) ~= target[p] then differs = true end
				end
				local who
				if count > 0 then
					who = "Takes the first " .. U.Plural(count, name) .. " you place."
				elseif #list > 1 then
					who = "Takes every " .. name .. " the other groups don't."
				else
					who = "Takes every " .. name .. ". Press Split to send some to another path."
				end
				hint.Text = who .. ((any and differs) and " All of them reach First before any goes past it." or " First is optional.")
			end
			local function save()
				UQ.SetGroup(id, name, copy(target), nil, copy(first))
				App.UQSig = nil
				showHint()
			end
			-- goal row
			local top = U.Frame({ Parent = r, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 3), Size = UDim2.fromOffset(W, 30) })
			U.List(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center).Parent = top
			U.Text({ Parent = top, Text = "Goal", Font = T.Font, TextSize = 12, TextColor3 = T.Sub, Size = UDim2.fromOffset(36, 30), LayoutOrder = 0 })
			for p = 1, paths do App.LevelStepper(top, p, target, p, save) end
			local swHolder = U.Frame({ Parent = top, Size = UDim2.fromOffset(40, 22), LayoutOrder = 10 })
			U.Switch(swHolder, g ~= nil and g.On, function(v)
				local ng = UQ.SetGroup(id, name, copy(target), v, copy(first))
				App.UQSig = nil
				setStrip(v and true or false)
				if v and not UQ.GroupWants(ng) then
					App.Flash("Pick a goal above 0 for " .. name .. " first", T.Warn)
				elseif v then
					local f = UQ.GroupFirst(ng)
					App.Flash((count > 0 and ("The first " .. U.Plural(count, name)) or ("Every " .. name)) .. (f and (" goes to " .. UQ.Text(f) .. ", then to ") or " goes up to ") .. UQ.Text(target), T.Good)
				else
					App.Flash(name .. ": upgrade by type is off", T.Sub)
				end
			end)
			-- first-step row
			local bottom = U.Frame({ Parent = r, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 33), Size = UDim2.fromOffset(W, 30) })
			U.List(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center).Parent = bottom
			U.Text({ Parent = bottom, Text = "First", Font = T.Font, TextSize = 12, TextColor3 = T.Sub, Size = UDim2.fromOffset(36, 30), LayoutOrder = 0 })
			for p = 1, paths do App.LevelStepper(bottom, p, first, p, save) end
			U.Frame({ Parent = bottom, Size = UDim2.fromOffset(40, 22), LayoutOrder = 10 })   -- lines up with the switch above
			-- How many, Split, Remove
			local third = U.Frame({ Parent = r, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 63), Size = UDim2.fromOffset(W, 30) })
			U.List(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center).Parent = third
			U.Text({ Parent = third, Text = "How many", Font = T.Font, TextSize = 12, TextColor3 = T.Sub, Size = UDim2.fromOffset(60, 30), LayoutOrder = 0 })
			local val
			local function showCount()
				val.Text = count > 0 and tostring(count) or "All"
				val.TextColor3 = count > 0 and T.AccentHi or T.Sub
			end
			local function saveCount()
				UQ.SetGroup(id, name, copy(target), nil, copy(first), count > 0 and count or false)
				App.UQSig = nil
				showCount()
				showHint()
			end
			-- below 1 is "All" (all the rest)
			U.Button(third, "-", nil, function() if count > 0 then count -= 1 saveCount() end end, 24, 1)
			val = U.Text({ Parent = third, Text = "", Font = T.Bold, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromOffset(28, 30), LayoutOrder = 2 })
			U.Button(third, "+", nil, function() if count < UQ.COUNT_MAX then count += 1 saveCount() end end, 24, 3)
			showCount()
			U.Button(third, "Split", "ghost", function()
				save()
				local nid = UQ.AddSplit(name)
				App.UQGroupSig = nil
				pcall(App.PageUpdate.Upgrades)
				App.Flash("Added group " .. UQ.GroupNum(nid) .. " for " .. name .. ": set its goal and How many, then switch it on", T.Good)
			end, 50, 4)
			if #list > 1 then
				U.Button(third, "Remove", "danger", function()
					UQ.RemoveGroup(id)
					App.UQGroupSig = nil
					App.UQSig = nil
					pcall(App.PageUpdate.Upgrades)
					App.Flash("Removed " .. name .. " group " .. k, T.Sub)
				end, 64, 5)
			end
			showHint()
			table.insert(App.UQGroupRows, { Row = r, Sub = sub, Name = name, Id = id })
		end
	end
	U.FilterRows(App.UQGroupList, App.Filters.Types)
end
App.PageUpdate.Upgrades = function()
	-- tower types and their groups (rebuilt only when the list, the groups or the number of paths changes)
	local gkeys = {}
	for _, n in ipairs(App.UQGroupTypes()) do
		local have = App.UQTypeLevels(n)
		local ids = {}
		for _, x in ipairs(UQ.TypeGroups(n)) do table.insert(ids, x.Id) end
		table.insert(gkeys, AR.Key(n) .. ":" .. tostring(have and #have or 0) .. ":" .. table.concat(ids, ","))
	end
	local gsig = table.concat(gkeys, "|")
	if gsig ~= App.UQGroupSig then
		App.UQGroupSig = gsig
		App.RenderUQGroups()
	end
	for _, x in ipairs(App.UQGroupRows) do
		if x.Sub and x.Id then
			local g = UQ.Groups()[x.Id]
			local placed, queued = UQ.GroupCounts(x.Id)
			local state = "off"
			if g and g.On then
				if not UQ.GroupWants(g) then
					state = "on  ·  pick a goal"
				else
					local _, there, count, first = UQ.GroupNow(x.Id, g)
					if first and there < count then
						state = string.format("first step: %d of %d at %s", there, count, UQ.Text(first))
					else
						state = "on  ·  up to " .. UQ.Text(g.Target)
					end
				end
			end
			local cap = tonumber(g and g.Count)
			x.Sub.Text = string.format("%s  ·  %s  ·  %s", cap and (placed .. " of " .. cap .. " in it") or (placed .. " in it"), queued .. " queued", state)
		end
	end
	local keys = {}
	for _, q in ipairs(UQ.List) do table.insert(keys, tostring(q.Hash)) end
	local sig = table.concat(keys, "|")
	if sig ~= App.UQSig then
		App.UQSig = sig
		App.RenderUpgradeQueue()
	end
	for _, x in ipairs(App.UQRows) do
		local q = x.Q
		if q and x.Sub then
			local cur = AR.FindByHash(q.Hash)
			x.Sub.Text = string.format("%s  →  %s  ·  %s", cur and App.LevelText(cur.Level) or "?", UQ.Text(q.Target), Cfg.UpgradeQueue and (q.Why or "waiting") or "paused")
			if x.Strip then x.Strip(Cfg.UpgradeQueue and true or false) end
		end
	end
	App.UQCount.Text = U.Plural(UQ.Bought, "level") .. " bought from the queue this match" .. (Cfg.UpgradeQueue and "" or "  ·  paused")
end

--// ==========================================================
--// PAGE: STRATEGY (recorder)
--// ==========================================================
App.PSR = App.ScrollPage("Strategy", "Strategy", "Record a match, then play it back.")
App.TagPill(App.PSR.Bar, "BETA", 22 + U.TextWidth("Strategy", 19, T.Black) + 8, 24, 2)
App.SRHelp = App.PageHelp(App.PSR, "", 22 + U.TextWidth("Strategy", 19, T.Black) + 8 + U.TextWidth("BETA", 9, T.Bold) + 10 + 6)
do
	local sc = App.PSR.Scroll
	local hero = U.Panel(sc, 1, 10)
	local top = U.Frame({ Parent = hero, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = 1 })
	App.SRDot = U.Frame({ Parent = top, BackgroundColor3 = T.Muted, BackgroundTransparency = 0, Position = UDim2.fromOffset(0, 5), Size = UDim2.fromOffset(10, 10) })
	U.Corner(UDim.new(1, 0)).Parent = App.SRDot
	App.SRTitle = U.Text({ Parent = top, Text = "Not recording", Font = T.Bold, TextSize = 14, TextColor3 = T.Text, Position = UDim2.fromOffset(18, 0), Size = UDim2.new(1, -300, 0, 20), TextTruncate = Enum.TextTruncate.AtEnd })
	App.SRSub = U.Text({ Parent = top, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, Position = UDim2.fromOffset(18, 21), Size = UDim2.new(1, -300, 0, 16), TextTruncate = Enum.TextTruncate.AtEnd })
	local right = U.Frame({ Parent = top, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 4), Size = UDim2.fromOffset(290, 30) })
	U.List(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center).Parent = right
	App.SRName = U.Field(right, "Name (optional)", 180, 1)
	App.SRRec = U.Button(right, "Record", "primary", function()
		if Live.Lobby then App.Flash("Join a match first: recording happens in a match", T.Warn) return end
		if SR.Playing() then App.Flash("Stop the replay first", T.Warn) return end
		if not AR.Hooked() then App.Flash("Recording needs the remote hook, and this executor doesn't have one", T.Warn) return end
		SR.Play = nil
		local have = SR.Start()
		App.Flash(have and have > 0 and ("Recording. Your " .. U.Plural(have, "tower") .. " already placed are the first steps.") or "Recording. Place, upgrade and sell as usual.", T.Bad)
		pcall(App.PageUpdate.Strategy)
	end, 90, 2)
	App.SRStop = U.Button(right, "Stop", "danger", function()
		local rec = SR.Stop(App.SRName.Text)
		App.SRName.Text = ""
		App.SRSavedSig = nil
		App.Flash(rec and ("Saved " .. rec.Name .. " (" .. U.Plural(#rec.Steps, "step") .. ")") or "Nothing was recorded", rec and T.Good or T.Sub)
		pcall(App.PageUpdate.Strategy)
	end, 90, 3)
	App.SRStop.Visible = false
	U.Glow(App.SRRec, function() return T.Accent end, 12, 0.68)
	-- while a replay runs
	App.SRPause = U.Button(right, "Pause", nil, function()
		local P = SR.Play
		if P and P.State == "paused" then SR.Resume() else SR.Pause() end
		pcall(App.PageUpdate.Strategy)
	end, 90, 4)
	App.SRHalt = U.Button(right, "Stop replay", "danger", function()
		SR.Halt()
		App.Flash("Replay stopped", T.Sub)
		pcall(App.PageUpdate.Strategy)
	end, 110, 5)
	App.SRPause.Visible, App.SRHalt.Visible = false, false
	App.SRBarSet, App.SRBar = U.Progress(hero, { LayoutOrder = 2 })
	App.SRBar.Visible = false
	local cur = U.Panel(sc, 2, 4)
	local sec = U.Section(cur, "This recording", 0)
	App.SRCurTitle = sec:FindFirstChildWhichIsA("TextLabel")
	App.SRSteps = U.Frame({ Parent = cur, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1 })
	U.List(Enum.FillDirection.Vertical, 2).Parent = App.SRSteps
	local saved = U.Panel(sc, 3, 4)
	U.Section(saved, "Saved strategies", 0, nil, "Play starts from the first step. Start it at the beginning of a match, on the map it was recorded on. Auto plays it by itself at the start of every match. Share copies a code a friend can paste in the box below. A battle from the Battle log can be saved here too.")
	App.SRAutoText = U.Text({ Parent = saved, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 1 })
	-- replay settings
	local rs = U.Panel(sc, 4, 6)
	U.Section(rs, "Replay settings", 0)
	App.OptionSwitch(rs, "Follow the waves", "On: no step before the wave it was recorded in. Off: every step as soon as you can afford it.", "ReplayWaves", 10)
	App.OptionSwitch(rs, "Repeat skip votes", "Votes to skip the same waves the recording skipped. Off while auto skip is on (it does the voting).", "ReplaySkips", 20)
	App.OptionSwitch(rs, "Skip at the same moment", "Votes as many seconds into the wave as the recording did (0:08 in), not as soon as the vote opens.", "ReplaySkipTiming", 25)
	App.OptionSwitch(rs, "Repeat game speed", "Picks the same speed (0.5x / 1.5x) when the recording did, then votes for it. Needs the speed gamepass.", "ReplaySpeed", 30)
	local speedCard, _, speedSt = App.TeachCard(20, "Game speed",
		"The speed gamepass (0.5x / 1.5x) and its vote, so a replay can change the speed like the recording did.",
		"In a match: press Learn, then press >>> in the game, pick 0.5x or 1.5x and vote. Then press Done. Learn again replaces it.")
	speedSt.Visible = false
	local _, lslot = U.OptionRow(speedCard, "Learn game speed", "Change the speed by hand once (>>>, 0.5x or 1.5x, vote).", 3, 120)
	App.SRLearn = U.Button(lslot, "Learn", nil, function()
		if SR.SpeedTeach then
			local ok, res = SR.FinishSpeedTeach()
			App.Flash(ok and ("Learned the game speed" .. (res.Vote and " and the vote" or " (no vote seen - press Learn again and vote too)")) or ("Didn't learn the game speed: " .. tostring(res)), ok and T.Good or T.Warn)
		else
			local ok, why = SR.StartSpeedTeach()
			App.Flash(ok and "Learning: press >>>, pick 0.5x or 1.5x, then vote. Then press Done." or ("Can't learn: " .. tostring(why)), ok and T.Accent or T.Warn)
		end
		pcall(App.PageUpdate.Strategy)
		pcall(App.PageUpdate.Teach)
	end, 110)
	App.SRSpeedStatus = U.Text({ Parent = speedCard, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Muted, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 4 })
	App.OptionSwitch(rs, "Skip towers you don't have", "A tower that isn't in your loadout is skipped straight away, with its upgrades.", "ReplaySkipMissing", 60)
	local _, gslot = U.OptionRow(rs, "Give up on a step after", "A step that keeps failing (not cash: that always waits) is skipped after this long.", 70, 240)
	local GIVE = { ["15s"] = 15, ["30s"] = 30, ["60s"] = 60, ["Never"] = 0 }
	local gcur = "30s"
	for k, v in pairs(GIVE) do if v == (tonumber(Cfg.ReplayGiveUp) or 30) then gcur = k end end
	U.Segmented(gslot, { "15s", "30s", "60s", "Never" }, gcur, function(v) Cfg.ReplayGiveUp = GIVE[v] or 30 Store.Save() end, 240)
	local _, pslot = U.OptionRow(rs, "Pause between steps", "Slows the replay down: a short wait after every step.", 80, 240)
	local GAP = { ["Off"] = 0, ["0.5s"] = 0.5, ["1s"] = 1, ["2s"] = 2 }
	local pcur = "Off"
	for k, v in pairs(GAP) do if v == (tonumber(Cfg.ReplayGap) or 0) then pcur = k end end
	U.Segmented(pslot, { "Off", "0.5s", "1s", "2s" }, pcur, function(v) Cfg.ReplayGap = GAP[v] or 0 Store.Save() end, 240)
	App.OptionSwitch(rs, "Equip the strategy's towers", "In the lobby, Auto and Play put the strategy's missing towers in your loadout before joining, in the place of towers it doesn't use, through your inventory (Search, Equip / Unequip).", "AutoEquip", 86)
	local _, eqslot = U.OptionRow(rs, "Inventory button", "In the lobby press Teach, then click what opens your inventory (your loadout). Wspr folds away while you do it, and presses it to equip towers.", 87, 200)
	App.EQLearnB = U.Button(eqslot, "Teach", "primary", function()
		local EQ = App.EQ
		if EQ.OpenTeaching then
			EQ.EndOpenTeach("Teaching cancelled")
			return
		end
		local ok, why = EQ.TeachOpen()
		if ok then
			App.Flash("Click what opens your inventory (your loadout) - " .. "Wspr is in its bar meanwhile", T.Accent)
		else
			App.Flash("Can't teach: " .. tostring(why), T.Warn)
		end
		pcall(App.PageUpdate.Strategy)
	end, 110, 1)
	App.EQForgetB = U.Button(eqslot, "Forget", "ghost", function()
		Cfg.InvOpen, Cfg.EquipCall, Cfg.UnequipCall = false, false, false
		Store.Save()
		App.Flash("Forgot the inventory button", T.Sub)
		pcall(App.PageUpdate.Strategy)
	end, 80, 2)
	App.EQStatus = U.Text({ Parent = rs, Text = "", Font = T.Mono, TextSize = 12, TextColor3 = T.Sub, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 88 })
	App.OptionSwitch(rs, "Auto-play only on its own map", "With a strategy set to Auto: on another map, it doesn't start.", "AutoPlayMap", 90)
	App.OptionSwitch(rs, "Vote for its map", "In the voting room after joining a mode: votes for the Auto strategy's map and presses Ready. With VIP it chooses the map; without, it votes for new maps until it shows. It finds the map's board by its name and presses E there; if that doesn't work in your game, teach the vote (Developer mode, Teach, Map vote).", "MapVote", 91)
	App.OptionSwitch(rs, "I have VIP", "Lets the map vote use OVERRIDE MAP: it searches the map and picks it when it isn't on the boards. Off: it only votes and presses CHANGE MAPS, even if you taught OVERRIDE MAP. Leave off without VIP (the button may offer to buy it).", "MapVip", 92)
	App.OptionSwitch(rs, "Back to lobby after the match", "When the match ends (Victory, Defeat or Game over on screen), saves the battle log and presses RETURN TO LOBBY 5s later, so auto join can start the next one. Auto in the lobby turns it on.", "AutoLobby", 94)
	local _, fm = U.OptionRow(rs, "Farm: stop after", "Matches played. The farm (Auto pressed in the lobby) stops joining, goes back to the lobby and waits.", 95, 280)
	local FM = { ["Off"] = 0, ["5"] = 5, ["10"] = 10, ["25"] = 25, ["50"] = 50 }
	local fmCur = "Off"
	for k, v in pairs(FM) do if v == (tonumber(Cfg.FarmMaxMatches) or 0) then fmCur = k end end
	U.Segmented(fm, { "Off", "5", "10", "25", "50" }, fmCur, function(v) Cfg.FarmMaxMatches = FM[v] or 0 Store.Save() end, 280)
	local _, fh = U.OptionRow(rs, "Farm: stop after hours", "Hours since you pressed Auto. A match under way is played to the end first.", 96, 280)
	local FH = { ["Off"] = 0, ["1h"] = 1, ["2h"] = 2, ["4h"] = 4, ["8h"] = 8 }
	local fhCur = "Off"
	for k, v in pairs(FH) do if v == (tonumber(Cfg.FarmMaxHours) or 0) then fhCur = k end end
	U.Segmented(fh, { "Off", "1h", "2h", "4h", "8h" }, fhCur, function(v) Cfg.FarmMaxHours = FH[v] or 0 Store.Save() end, 280)
	local _, fl = U.OptionRow(rs, "Farm: stop after losses in a row", "A strategy that keeps losing (a game update, a missing tower) stops instead of losing all night.", 97, 280)
	local FL = { ["Off"] = 0, ["1"] = 1, ["2"] = 2, ["3"] = 3 }
	local flCur = "Off"
	for k, v in pairs(FL) do if v == (tonumber(Cfg.FarmMaxLosses) or 0) then flCur = k end end
	U.Segmented(fl, { "Off", "1", "2", "3" }, flCur, function(v) Cfg.FarmMaxLosses = FL[v] or 0 Store.Save() end, 280)
	local _, fw = U.OptionRow(rs, "Farm: a map it has no strategy for", "The vote didn't get one of your maps. Stay: the match runs unplayed. Leave: back to the lobby to join again. Stop: the farm stops.", 98, 280)
	local fwCur = (Cfg.FarmWrongMap == "Leave" or Cfg.FarmWrongMap == "Stop") and Cfg.FarmWrongMap or "Stay"
	U.Segmented(fw, { "Stay", "Leave", "Stop" }, fwCur, function(v) Cfg.FarmWrongMap = v Store.Save() end, 280)
	App.FarmStatusL = U.Text({ Parent = rs, Text = "", Font = T.Mono, TextSize = 12, TextColor3 = T.Sub, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 99 })
	App.MVStatus = U.Text({ Parent = rs, Text = "", Font = T.Mono, TextSize = 12, TextColor3 = T.Sub, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 93 })
	App.OptionSwitch(rs, "Repeat abilities and tower options", "Uses the abilities you clicked and sets the tower options you picked (an Aviator's flight path, targeting), on the same towers. Waits for an ability's cooldown.", "ReplayActs", 100)
	App.OptionSwitch(rs, "Use towers I already have", "Started partway through: your towers count as the first place steps of their kind, wherever they stand, and upgrades they have are passed.", "ReplayCatchUp", 110)
	App.SRSaved = U.Frame({ Parent = saved, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 })
	U.List(Enum.FillDirection.Vertical, 4).Parent = App.SRSaved
	-- import a friend's code
	local imp = U.Frame({ Parent = saved, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 3 })
	App.SRCode = U.Field(imp, "Paste a strategy code from a friend", 200, 1)
	App.SRCode.Size = UDim2.new(1, -100, 0, 30)
	local function doImport()
		local code = App.SRCode.Text
		if string.gsub(code, "%s", "") == "" then App.Flash("Paste a strategy code first", T.Warn) return end
		local rec, why = SR.Import(code)
		if not rec then App.Flash("Couldn't import: " .. tostring(why), T.Warn) return end
		App.SRCode.Text = ""
		App.SRSavedSig = nil
		App.Flash("Imported " .. rec.Name .. " (" .. U.Plural(#rec.Steps, "step") .. ")", T.Good)
		pcall(App.PageUpdate.Strategy)
	end
	local ib = U.Button(imp, "Import", "primary", doImport, 90)
	U.Glow(ib, function() return T.Accent end, 12, 0.68)
	ib.AnchorPoint = Vector2.new(1, 0)
	ib.Position = UDim2.fromScale(1, 0)
	App.SRStepsRev, App.SRSavedSig = nil, nil
end
App.SR_HINT_REC = "Start at the beginning of a match. Every place, upgrade, sell, skip vote and game speed change is saved with its wave and cash. Auto-replace putting towers back isn't recorded; upgrades from the upgrade queue are. It saves as it goes, so a match that ends mid-recording keeps it."
App.SR_HINT_PLAY = "Steps run in order. Each one waits for its wave and your cash, then is checked: a tower has to show up, a level has to go up. A step that can't be done is skipped after a while. Auto-replace still goes first."
-- one recorded step. note: what's shown on the right instead of the wave and cash (replay status)
function App.SRStepRow(parent, rec, s, order, state, note)
	local now = state == "now"
	local r = U.Frame({ Parent = parent, BackgroundColor3 = now and T.Accent or T.Raised, BackgroundTransparency = now and 0.82 or 0.6, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = order })
	U.Corner(7).Parent = r
	local col = s.K == "place" and T.Good or (s.K == "sell" and T.Bad or T.AccentHi)
	if state == "done" or state == "skipped" then col = T.Muted end
	U.Text({ Parent = r, Text = "#" .. tostring(s.I), Font = T.Bold, TextSize = 12, TextColor3 = T.Muted, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(0, 40, 1, 0) })
	U.Text({ Parent = r, Text = SR.Describe(rec, s) .. (s.Start and "  (already placed)" or ""), Font = T.Font, TextSize = 12, TextColor3 = col, Position = UDim2.fromOffset(50, 0), Size = UDim2.new(1, -330, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd })
	local wt = s.K == "skip" and SR.StepWT(rec, s)
	local right = note or ((s.Wave ~= nil and ("wave " .. tostring(s.Wave)) or "wave ?") .. (wt and ("  ·  " .. SR.Clock(wt) .. " in") or "")
		.. (s.Cash and ("  ·  $" .. U.Short(s.Cash)) or ""))
	local rc = state == "skipped" and T.Warn or (now and T.Text or (state == "done" and T.Muted or T.Sub))
	local lbl = U.Text({ Parent = r, Text = right, Font = T.Regular, TextSize = 12, TextColor3 = rc, TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 0), Size = UDim2.fromOffset(270, 28) })
	return r, lbl
end
function App.SRRenderSteps()
	for _, c in ipairs(App.SRSteps:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
	App.SRNowLbl = nil
	local P = SR.Play
	if not SR.Recording and P then
		-- the replay: the last few steps done, the one it's on, and what's next
		App.SRCurTitle.Text = "REPLAY  ·  " .. string.upper(P.Rec.Name)
		local rec, n = P.Rec, #P.Rec.Steps
		local from, to = math.max(1, P.I - 3), math.min(n, P.I + 8)
		local order = 0
		for i = from, to do
			local s = rec.Steps[i]
			local state, note
			if P.Skipped[i] then state, note = "skipped", "skipped: " .. P.Skipped[i]
			elseif i < P.I then state, note = "done", "done"
			elseif i == P.I and P.State ~= "done" then state = "now"
			else state = "next" end
			order += 1
			local _, lbl = App.SRStepRow(App.SRSteps, rec, s, order, state, note)
			if state == "now" then App.SRNowLbl = lbl end
		end
		if to < n then
			order += 1
			U.Text({ Parent = App.SRSteps, Text = "+" .. U.Plural(n - to, "more step"), Font = T.Regular, TextSize = 12, TextColor3 = T.Muted, Size = UDim2.new(1, 0, 0, 22), Position = UDim2.fromOffset(10, 0), LayoutOrder = order })
		end
		return
	end
	App.SRCurTitle.Text = "THIS RECORDING"
	local rec = SR.Rec
	if not rec or #rec.Steps == 0 then
		U.Empty(App.SRSteps, SR.Recording and "Waiting for your first move" or "Nothing recorded yet", SR.Recording and "Place a tower and it shows up here." or "Press Record, then play as usual.", 1, 80)
	else
		-- newest steps first (up to 40)
		for i = #rec.Steps, math.max(1, #rec.Steps - 39), -1 do App.SRStepRow(App.SRSteps, rec, rec.Steps[i], #rec.Steps - i + 1) end
	end
end
App.PageUpdate.Strategy = function()
	local rec, P = SR.Rec, SR.Play
	local playing = SR.Playing()
	App.SRRec.Visible = not SR.Recording and not playing
	App.SRStop.Visible = SR.Recording
	App.SRName.Visible = not playing
	App.SRPause.Visible, App.SRHalt.Visible = playing, playing
	App.SRBar.Visible = P ~= nil and not SR.Recording
	App.SRHelp:SetAttribute("WsprTip", (P and not SR.Recording) and App.SR_HINT_PLAY or App.SR_HINT_REC)
	if SR.Recording and rec then
		local secs = math.floor(os.clock() - rec.Started)
		App.SRDot.BackgroundColor3 = T.Bad
		App.SRTitle.Text = string.format("Recording  ·  %s  ·  %d:%02d", U.Plural(#rec.Steps, "step"), secs // 60, secs % 60)
		App.SRSub.Text = "Map: " .. rec.Map .. ((#SR.Pending > 0) and ("  ·  matching " .. U.Plural(#SR.Pending, "new tower")) or "")
	elseif P then
		local n = #P.Rec.Steps
		local at = math.min(P.I, n)
		App.SRBarSet((P.I - 1) / n, P.State == "done" and T.Good or (P.State == "running" and T.Accent or T.Muted))
		local skipped = P.SkipCount > 0 and ("  ·  " .. P.SkipCount .. " skipped") or ""
		if playing then
			App.SRDot.BackgroundColor3 = P.State == "paused" and T.Warn or T.Good
			App.SRPause.Text = P.State == "paused" and "Resume" or "Pause"
			App.SRTitle.Text = string.format("%s  ·  step %d of %d%s", P.State == "paused" and "Replay paused" or "Replaying", at, n, skipped)
			App.SRSub.Text = P.Rec.Name .. "  ·  " .. tostring(P.Why or "")
		else
			App.SRDot.BackgroundColor3 = P.State == "done" and T.Good or T.Muted
			App.SRTitle.Text = (P.State == "done" and "Replay finished" or "Replay stopped") .. "  ·  " .. U.Plural(P.Done, "step") .. " done" .. skipped
			App.SRSub.Text = P.Rec.Name .. "  ·  map: " .. SR.MapName()
		end
		if App.SRNowLbl then App.SRNowLbl.Text = tostring(P.Why or "") end
	else
		App.SRDot.BackgroundColor3 = T.Muted
		App.SRTitle.Text = "Not recording"
		App.SRSub.Text = "Map: " .. SR.MapName()
	end
	local rev = (SR.Rev or 0) .. "|" .. tostring(rec) .. "|" .. tostring(P) .. "|" .. (SR.PlayRev or 0) .. "|" .. tostring(SR.Recording)
	if App.SRStepsRev ~= rev then
		App.SRStepsRev = rev
		App.SRRenderSteps()
		if P and App.SRNowLbl then App.SRNowLbl.Text = tostring(P.Why or "") end
	end
	App.SRSpeedStatus.Text = SR.SpeedStatus()
	App.SRLearn.Text = SR.SpeedTeach and "Done" or (SR.SpeedFmt() and "Learn again" or "Learn")
	SR.Load()
	if App.MVStatus then App.MVStatus.Text = "Map vote: " .. App.MV.Status() end
	if App.FarmStatusL then App.FarmStatusL.Text = App.FarmSay() end
	if App.EQStatus then
		App.EQStatus.Text = App.EQ.Status()
		App.EQLearnB.Text = App.EQ.OpenTeaching and "Cancel" or (type(Cfg.InvOpen) == "table" and "Teach again" or "Teach")
		App.EQForgetB.Visible = type(Cfg.InvOpen) == "table" and not App.EQ.OpenTeaching
	end
	App.SRAutoLobby = nil
	local autoNames = SR.AutoNames()
	if Live.Lobby and Cfg.AutoPlay and App.SRAutoText then
		local rec = SR.ByName(Cfg.AutoPlay)
		if rec then
			local bits = { "Auto: " .. rec.Name .. (#autoNames > 1 and (" +" .. (#autoNames - 1) .. " more") or "") }
			table.insert(bits, Cfg.JoinFollowAuto and ("joins " .. AJ.Target()) or "auto join uses your pick")
			local maps, miss, seen = {}, {}, {}
			for _, n in ipairs(autoNames) do
				local r = SR.ByName(n)
				if r then
					if SR.KnowsMap(r) and not table.find(maps, r.Map) then table.insert(maps, r.Map) end
					for _, t in ipairs(App.MissingTowers(r) or {}) do if not seen[t] then seen[t] = true table.insert(miss, t) end end
				end
			end
			if #maps > 0 then table.insert(bits, (Cfg.MapVote and (#maps > 1 and "votes for any of " or "votes for ") or "map vote off: ") .. table.concat(maps, ", ")) end
			if #miss > 0 then table.insert(bits, "NOT EQUIPPED: " .. table.concat(miss, ", ")) end
			local run = Cfg.FarmRun
			if type(run) == "table" and tonumber(run.Started) then
				if Cfg.FarmOn then
					local maxM = tonumber(Cfg.FarmMaxMatches) or 0
					table.insert(bits, U.Plural(tonumber(run.Matches) or 0, "match", "matches") .. " played" .. (maxM > 0 and (" of " .. maxM) or ""))
				elseif run.Stopped then
					table.insert(bits, "FARM STOPPED: " .. run.Stopped .. " (switch Join automatically on to farm again)")
				end
			end
			App.SRAutoLobby = table.concat(bits, "  ·  ")
		end
	end
	local autoSay = #autoNames > 1 and ("Auto-play: " .. #autoNames .. " strategies (" .. table.concat(autoNames, ", ") .. "). The one for the map that loads starts by itself at the start of every match. Press Auto on one to take it out.")
		or (Cfg.AutoPlay and ("Auto-play: " .. Cfg.AutoPlay .. " starts by itself at the start of every match" .. (Cfg.AutoPlayMap and " on its own map." or ".") .. " Press Auto again to stop. Press Auto on strategies for other maps too, and the farm plays whichever map comes up."))
	App.SRAutoText.Text = (Live.Lobby and Cfg.AutoPlay and App.SRAutoLobby) and App.SRAutoLobby or autoSay
		or "Auto-play is off. Press Auto on a strategy to play it by itself at the start of every match."
	local keys = { table.concat(autoNames, ",") }
	for _, r in ipairs(SR.Saved) do table.insert(keys, r.Name .. #r.Steps) end
	local sig = table.concat(keys, "|")
	if sig ~= App.SRSavedSig then
		App.SRSavedSig = sig
		for _, c in ipairs(App.SRSaved:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
		if #SR.Saved == 0 then
			U.Empty(App.SRSaved, "No saved strategies", "Record a match and it's saved here.", 1, 80)
		end
		for i, r in ipairs(SR.Saved) do
			local row = U.Frame({ Parent = App.SRSaved, BackgroundColor3 = T.Raised, BackgroundTransparency = 0.5, Size = UDim2.new(1, 0, 0, 48), LayoutOrder = i })
			U.Corner(10).Parent = row
			U.HoverBorder(row)
			local isAuto = SR.IsAuto(r.Name)
			U.Text({ Parent = row, Text = r.Name .. (isAuto and ((Cfg.AutoPlay == r.Name and #autoNames > 1) and "  ·  AUTO (joins its mode)" or "  ·  AUTO") or "") .. (r.Imported and "  ·  imported" or "") .. (r.FromBattle and "  ·  from a battle" or "") .. (r.Unfinished and "  ·  unfinished" or ""), Font = T.Bold, TextSize = 13, TextColor3 = T.Text, Position = UDim2.fromOffset(12, 7), Size = UDim2.new(1, -400, 0, 17), TextTruncate = Enum.TextTruncate.AtEnd })
			local places, ups, sells = 0, 0, 0
			for _, s in ipairs(r.Steps) do
				if s.K == "place" then places += 1 elseif s.K == "upgrade" then ups += 1 elseif s.K == "sell" then sells += 1 end
			end
			U.Text({ Parent = row, Text = string.format("%s%s  ·  %s, %s, %s  ·  up to wave %s", tostring(App.Maps.Display(r.Map)), r.Mode and ("  ·  " .. r.Mode) or "", U.Plural(places, "tower"), U.Plural(ups, "upgrade"), U.Plural(sells, "sell"), tostring(r.Waves or "?")),
				Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, Position = UDim2.fromOffset(12, 25), Size = UDim2.new(1, -400, 0, 15), TextTruncate = Enum.TextTruncate.AtEnd })
			local guide = U.Button(row, "Guide", "primary", function() App.StartGuide(r, r.Name) end, 64, nil)
			guide.Position = UDim2.new(1, -372, 0.5, -15)
			local auto = U.Button(row, "Auto", isAuto and "primary" or "ghost", function()
				if SR.IsAuto(r.Name) then
					SR.SetAuto(r.Name, false)
					if not Cfg.AutoPlay then
						App.Flash(App.FarmOff() and "Auto-play is off, and so are auto join and back to lobby" or "Auto-play is off", T.Sub)
					else
						App.Flash("Auto is off for " .. r.Name .. ". Still farming: " .. table.concat(SR.AutoNames(), ", "), T.Sub)
					end
				elseif Cfg.AutoPlay then
					-- one more for the farm: it plays when its map comes up
					SR.SetAuto(r.Name, true)
					local first = SR.ByName(Cfg.AutoPlay)
					local pm, m = first and SR.ModeOfRec(first), SR.ModeOfRec(r)
					App.Flash("Also farming " .. r.Name .. (SR.KnowsMap(r) and (": it plays when " .. r.Map .. " comes up") or ": it doesn't know its map, so it plays only on a map none of the others is for"), T.Good)
					if pm and m and pm ~= m then
						task.delay(0.4, function() App.Flash(r.Name .. " was played on " .. m .. ", the farm joins " .. pm .. " (" .. first.Name .. "): it plays only in a " .. m .. " match.", T.Warn) end)
					end
					local miss = App.MissingTowers(r)
					if Live.Lobby and Cfg.FarmOn and App.EQ.WillFix(App.EQ.AutoRecs()) then
						task.spawn(function() App.EQ.Report(App.EQ.Fix(App.EQ.AutoRecs())) end)
					elseif miss and #miss > 0 then task.delay(0.8, function() App.Flash("Not equipped: " .. table.concat(miss, ", ") .. ". The replay skips " .. (#miss == 1 and "it." or "them."), T.Warn) end) end
				else
					SR.SetAuto(r.Name, true)
					if Live.Lobby then
						Store.Save()
						App.AutoFarm(r)
					else
						App.Flash(r.Name .. " will play by itself at the start of every match", T.Good)
						local miss = App.MissingTowers(r)
						if miss and #miss > 0 then task.delay(0.4, function() App.Flash("Not equipped: " .. table.concat(miss, ", ") .. ". The replay skips " .. (#miss == 1 and "it." or "them."), T.Warn) end) end
					end
				end
				Store.Save()
				App.SRSavedSig = nil
				pcall(App.PageUpdate.Strategy)
			end, 60, nil)
			auto.Position = UDim2.new(1, -300, 0.5, -15)
			local armedPlay = 0
			local play = U.Button(row, "Play", "primary", function()
				if Live.Lobby then App.PlayFromLobby(r) return end
				local differs, now = SR.MapDiffers(r)
				if differs and os.clock() - armedPlay > 3 then
					armedPlay = os.clock()
					App.Flash("Recorded on " .. tostring(r.Map) .. ", this is " .. tostring(now) .. ". Click Play again to play it anyway", T.Warn)
					return
				end
				local ok, why = SR.Begin(r)
				if not ok then App.Flash("Can't replay: " .. tostring(why), T.Warn) return end
				App.Flash("Replaying " .. r.Name, T.Good)
				pcall(App.PageUpdate.Strategy)
			end, 64, nil)
			play.Position = UDim2.new(1, -232, 0.5, -15)
			local share = U.Button(row, "Share", nil, function()
				local ok, code = pcall(SR.Export, r)
				if not ok then App.Flash("Couldn't make a code: " .. tostring(code), T.Warn) return end
				local f = (typeof(setclipboard) == "function" and setclipboard) or (typeof(toclipboard) == "function" and toclipboard)
				if f and pcall(f, code) then
					App.Flash("Code for " .. r.Name .. " copied. Send it to a friend; they paste it under Saved strategies.", T.Good)
				else
					-- no clipboard: put it in the box so it can be selected and copied by hand
					App.SRCode.Text = code
					App.Flash("Your executor can't copy, so the code is in the box below. Select it and press Ctrl+C.", T.Warn)
				end
			end, 64, nil)
			share.Position = UDim2.new(1, -160, 0.5, -15)
			local armed = 0
			local del = U.Button(row, "Delete", "danger", function()
				if SR.Play and SR.Play.Rec == r and SR.Playing() then App.Flash("Stop the replay before deleting it", T.Warn) return end
				if os.clock() - armed > 3 then
					armed = os.clock()
					App.Flash("Click Delete again to delete " .. r.Name, T.Warn)
					return
				end
				SR.Delete(r)
				if SR.IsAuto(r.Name) then
					SR.SetAuto(r.Name, false)
					if not Cfg.AutoPlay then App.FarmOff() end
					Store.Save()
				end
				App.SRSavedSig = nil
				App.Flash("Deleted " .. r.Name, T.Sub)
				pcall(App.PageUpdate.Strategy)
			end, 76, nil)
			del.Position = UDim2.new(1, -88, 0.5, -15)
		end
	end
end

--// ==========================================================
--// PAGE: BATTLE LOG
--// ==========================================================
App.PBL = App.ScrollPage("Battle log", "Battle log", "Every match, recorded by itself.")
do
	local sc = App.PBL.Scroll
	local hero = U.Panel(sc, 1, 10)
	App.OptionSwitch(hero, "Record every match", "Waves, cash and every move, saved as you play.", "BattleLog", 1, function(v)
		if v then pcall(BL.Begin) else pcall(BL.Finish) end
		App.BLSig = nil
	end)
	local _, kslot = U.OptionRow(hero, "Keep the last", "Older battles are deleted. Battles you saved as a strategy stay on the Strategy page.", 2, 200)
	local cur = tostring(tonumber(Cfg.BattleKeep) or 20)
	if cur ~= "10" and cur ~= "20" and cur ~= "50" then cur = "20" end
	U.Segmented(kslot, { "10", "20", "50" }, cur, function(v)
		Cfg.BattleKeep = tonumber(v) or 20
		Store.Save()
		BL.Load()
		BL.WriteList()
		App.BLSig = nil
	end, 200)
	local list = U.Panel(sc, 2, 4)
	U.Section(list, "Battles", 0, nil, "Each battle keeps the map, mode, time, game speed, waves, cash and base health, and every place, upgrade, sell and skip vote. Open shows it all in order. Guide walks you through it step by step in a new match. Save as strategy puts it on the Strategy page to replay. Share copies a code a friend pastes on their Strategy page.")
	App.BLList = U.Frame({ Parent = list, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1 })
	U.List(Enum.FillDirection.Vertical, 4).Parent = App.BLList
	App.BLDetPanel = U.Panel(sc, 3, 4)
	local _, dslot = U.Section(App.BLDetPanel, "Battle", 0, true)
	App.BLDetTitle = App.BLDetPanel:FindFirstChildWhichIsA("Frame"):FindFirstChildWhichIsA("TextLabel")
	U.Button(dslot, "Close", "ghost", function() App.BLOpen = nil App.BLDetPanel.Visible = false end, 70, 1)
	App.BLDet = U.Frame({ Parent = App.BLDetPanel, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1 })
	U.List(Enum.FillDirection.Vertical, 2).Parent = App.BLDet
	App.BLDetPanel.Visible = false
	App.BLRows, App.BLSig = {}, nil
end
-- one line of a battle's timeline
function App.BLLine(parent, order, when, text, color, right)
	local r = U.Frame({ Parent = parent, BackgroundColor3 = T.Raised, BackgroundTransparency = 0.6, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = order })
	U.Corner(7).Parent = r
	U.Text({ Parent = r, Text = when, Font = T.Mono, TextSize = 11, TextColor3 = T.Muted, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(0, 56, 1, 0) })
	U.Text({ Parent = r, Text = text, Font = T.Font, TextSize = 12, TextColor3 = color or T.Text, Position = UDim2.fromOffset(70, 0), Size = UDim2.new(1, -300, 1, 0) })
	U.Text({ Parent = r, Text = right or "", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 0), Size = UDim2.fromOffset(220, 26) })
	return r
end
-- everything about one battle: what it was, then every wave, move and speed change in time order
function App.BLRenderDetails(b)
	for _, c in ipairs(App.BLDet:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
	App.BLDetTitle.Text = string.upper(BL.Title(b))
	local live = BL.R and BL.R.Rec == b
	local c = BL.Counts(b)
	local order = 0
	local function kv(k, v) order += 1 U.KV(App.BLDet, k, v, order) end
	kv("Map", tostring(b.Map or "?"))
	kv("Mode", b.Mode or "not shown by the game")
	kv("Started", tostring(b.Created or "?") .. (live and "  (being recorded)" or ""))
	kv("Length", BL.Clock(b.Duration))
	kv("Reached", "wave " .. tostring(b.Waves or "?") .. (b.Result and ("  ·  " .. b.Result) or ""))
	if b.Hp then kv("Base health at the end", U.Short(b.Hp) .. (b.Max and (" / " .. U.Short(b.Max)) or "")) end
	if b.Cash then kv("Cash at the end", "$" .. U.Short(b.Cash)) end
	kv("Loadout", (type(b.Loadout) == "table" and #b.Loadout > 0) and table.concat(b.Loadout, ", ") or "not found")
	kv("Moves", string.format("%s, %s, %s, %s", U.Plural(c.place, "tower"), U.Plural(c.upgrade, "upgrade"), U.Plural(c.sell, "sell"), U.Plural(c.skip, "skip vote")))
	local speeds = {}
	for _, sp in ipairs(b.SpeedLog or {}) do table.insert(speeds, SR.SpeedText(sp.V) .. " at " .. BL.Clock(sp.T)) end
	kv("Game speed", #speeds > 0 and table.concat(speeds, ", ") or "never changed (as far as Wspr could see)")
	if b.Players then kv("Players in the server", tostring(b.Players)) end
	-- the timeline
	local items = {}
	for _, w in ipairs(b.WaveLog or {}) do table.insert(items, { T = tonumber(w.T) or 0, Wave = w }) end
	for _, st in ipairs(b.Steps or {}) do table.insert(items, { T = tonumber(st.T) or 0, Step = st }) end
	for _, sp in ipairs(b.SpeedLog or {}) do table.insert(items, { T = tonumber(sp.T) or 0, Speed = sp }) end
	table.sort(items, function(x, y)
		if x.T ~= y.T then return x.T < y.T end
		return (x.Wave and 0 or 1) < (y.Wave and 0 or 1)
	end)
	order += 1
	U.Section(App.BLDet, "Timeline", order)
	local shown = 0
	for _, it in ipairs(items) do
		if shown >= 400 then break end
		shown += 1
		order += 1
		local when = BL.Clock(it.T)
		if it.Wave then
			local w = it.Wave
			local hp = w.Hp and (w.Max and w.Max > 0 and (math.floor(w.Hp / w.Max * 100 + 0.5) .. "% base") or (U.Short(w.Hp) .. " base")) or nil
			App.BLLine(App.BLDet, order, when, "Wave " .. tostring(w.W), T.AccentHi, table.concat({ w.Cash and ("$" .. U.Short(w.Cash)) or "", hp or "" }, hp and w.Cash and "  ·  " or ""))
		elseif it.Speed then
			App.BLLine(App.BLDet, order, when, "Game speed: " .. SR.SpeedText(it.Speed.V), T.Info, it.Speed.W and ("wave " .. tostring(it.Speed.W)) or "")
		else
			local st = it.Step
			if st.K ~= "speed" then   -- speed changes show from the speed list above
				local col = st.K == "place" and T.Good or (st.K == "sell" and T.Bad or (st.K == "skip" and T.Warn or T.Text))
				App.BLLine(App.BLDet, order, when, SR.Describe(b, st) .. (st.Start and "  (already placed)" or ""), col,
					(st.Wave ~= nil and ("wave " .. tostring(st.Wave)) or "")
					.. ((st.K == "skip" and SR.StepWT(b, st)) and ("  ·  " .. SR.Clock(SR.StepWT(b, st)) .. " in") or "")
					.. (st.Cash and ("  ·  $" .. U.Short(st.Cash)) or ""))
			else
				shown -= 1
				order -= 1
			end
		end
	end
	if #items > shown then
		order += 1
		U.Text({ Parent = App.BLDet, Text = "+" .. (#items - shown) .. " more (Save as strategy to see every step on the Strategy page)", Font = T.Regular, TextSize = 12, TextColor3 = T.Muted, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = order })
	end
	if #items == 0 then
		order += 1
		U.Empty(App.BLDet, "Nothing happened yet", "Waves and moves show up here as they happen.", order, 80)
	end
end
function App.BLOpenBattle(b)
	App.BLOpen = b
	App.BLDetRev = BL.R and BL.R.Rec == b and BL.R.Rev or nil
	App.BLDetPanel.Visible = true
	App.BLRenderDetails(b)
end
function App.BLRenderList(all)
	for _, r in ipairs(App.BLRows) do r.Row:Destroy() end
	App.BLRows = {}
	if #all == 0 then
		local f = U.Empty(App.BLList, "No battles yet", Cfg.BattleLog and "Play a match and it shows up here." or "Turn on Record every match, then play a match.", 1, 92)
		table.insert(App.BLRows, { Row = f })
		return
	end
	for i, b in ipairs(all) do
		local live = BL.R and BL.R.Rec == b
		local row = U.Frame({ Parent = App.BLList, BackgroundColor3 = live and T.Accent or T.Raised, BackgroundTransparency = live and 0.85 or 0.5, Size = UDim2.new(1, 0, 0, 48), LayoutOrder = i })
		U.Corner(10).Parent = row
		U.HoverBorder(row)
		local dot = U.Frame({ Parent = row, BackgroundColor3 = live and T.Bad or (b.Result == "won" and T.Good or (b.Result == "lost" and T.Warn or T.Muted)), Position = UDim2.new(0, 12, 0.5, -4), Size = UDim2.fromOffset(8, 8) })
		U.Corner(UDim.new(1, 0)).Parent = dot
		U.Text({ Parent = row, Text = BL.Title(b) .. (live and "  ·  now" or ""), Font = T.Bold, TextSize = 13, TextColor3 = T.Text, Position = UDim2.fromOffset(28, 7), Size = UDim2.new(1, -436, 0, 17) })
		local sub = U.Text({ Parent = row, Text = BL.Summary(b), Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, Position = UDim2.fromOffset(28, 25), Size = UDim2.new(1, -436, 0, 15) })
		local right = U.Frame({ Parent = row, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(406, 30) })
		U.List(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center).Parent = right
		if not live then U.Button(right, "Guide", "primary", function() App.StartGuide(b, BL.Title(b)) end, 60, 0) end
		U.Button(right, "Open", nil, function() App.BLOpenBattle(b) end, 58, 1)
		U.Button(right, "Save as strategy", "primary", function()
			local rec, why = BL.ToStrategy(b)
			if not rec then App.Flash("Can't save it: " .. tostring(why), T.Warn) return end
			App.SRSavedSig = nil
			App.Flash("Saved as " .. rec.Name .. ". Play it from the Strategy page.", T.Good)
		end, 124, 2)
		U.Button(right, "Share", nil, function()
			local ok, code = pcall(BL.Export, b)
			if not ok then App.Flash("Couldn't make a code: " .. tostring(code), T.Warn) return end
			local f = (typeof(setclipboard) == "function" and setclipboard) or (typeof(toclipboard) == "function" and toclipboard)
			if f and pcall(f, code) then
				App.Flash("Code copied. A friend pastes it on their Strategy page to play this battle.", T.Good)
			else
				print("[Wspr] battle code: " .. code)
				App.Flash("Your executor can't copy: the code is printed in the console (F9)", T.Warn)
			end
		end, 58, 3)
		if not live then
			local armed = 0
			U.Button(right, "Delete", "danger", function()
				if os.clock() - armed > 3 then
					armed = os.clock()
					App.Flash("Click Delete again to delete this battle", T.Warn)
					return
				end
				BL.Delete(b)
				if App.BLOpen == b then App.BLOpen = nil App.BLDetPanel.Visible = false end
				App.BLSig = nil
				App.Flash("Deleted the battle", T.Sub)
			end, 66, 4)
		end
		table.insert(App.BLRows, { Row = row, Sub = sub, B = b })
	end
end
App.PageUpdate["Battle log"] = function()
	local all = BL.All()
	local keys = {}
	for _, b in ipairs(all) do table.insert(keys, tostring(b.Id)) end
	local sig = table.concat(keys, "|")
	if sig ~= App.BLSig then
		App.BLSig = sig
		App.BLRenderList(all)
	end
	for _, r in ipairs(App.BLRows) do if r.Sub and r.B then r.Sub.Text = BL.Summary(r.B) end end
	-- the open battle: the live one follows along (at most every 3 seconds)
	local b = App.BLOpen
	if b and BL.R and BL.R.Rec == b and App.BLDetRev ~= BL.R.Rev and os.clock() - (App.BLDetAt or 0) > 3 then
		App.BLDetRev, App.BLDetAt = BL.R.Rev, os.clock()
		App.BLRenderDetails(b)
	end
end

--// ==========================================================
--// PAGE: AUTO JOIN (lobby only)
--// ==========================================================
if Live.Lobby then
	App.PAJ = App.ScrollPage("Auto join", "Auto join", "Join a match from the lobby without going through the menus.")
	App.TagPill(App.PAJ.Bar, "BETA", 22 + U.TextWidth("Auto join", 19, T.Black) + 8, 24, 2)
	local sc = App.PAJ.Scroll
	local hero = U.Panel(sc, 1, 10)
	local top = U.Frame({ Parent = hero, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = 1 })
	App.AJDot = U.Frame({ Parent = top, BackgroundColor3 = T.Muted, BackgroundTransparency = 0, Position = UDim2.fromOffset(0, 5), Size = UDim2.fromOffset(10, 10) })
	U.Corner(UDim.new(1, 0)).Parent = App.AJDot
	App.AJTitle = U.Text({ Parent = top, Text = "", Font = T.Bold, TextSize = 14, TextColor3 = T.Text, Position = UDim2.fromOffset(18, 0), Size = UDim2.new(1, -240, 0, 20), TextTruncate = Enum.TextTruncate.AtEnd })
	App.AJSub = U.Text({ Parent = top, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, Position = UDim2.fromOffset(18, 21), Size = UDim2.new(1, -240, 0, 16), TextTruncate = Enum.TextTruncate.AtEnd })
	local right = U.Frame({ Parent = top, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 4), Size = UDim2.fromOffset(220, 30) })
	U.List(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center).Parent = right
	App.AJCancel = U.Button(right, "Cancel", "danger", function()
		if AJ.Teaching then App.AJCancelTeach() else App.AJCancelJoin() end
		AJ.Rev = (AJ.Rev or 0) + 1
		pcall(App.PageUpdate["Auto join"])
	end, 90, 1)
	App.AJJoin = U.Button(right, "Join now", "primary", function()
		if AJ.Teaching and AJ.Teaching.Guided then
			AJ.SkipStage()
			pcall(App.PageUpdate["Auto join"])
			return
		end
		if AJ.Teaching then
			local ok, t = AJ.Finish()
			if ok then
				App.Flash("Learned " .. t.Label .. ". Press Join now to use it.", T.Good)
			else
				App.Flash("Didn't see anything that starts a match. Press Teach and try again.", T.Warn)
			end
			AJ.Rev = (AJ.Rev or 0) + 1
			pcall(App.PageUpdate["Auto join"])
			return
		end
		if AJ.Cancelled then AJ.Reset() end   -- after a cancel, Join now starts over (and auto join carries on from it)
		local pickNow = AJ.Target()
		local ok, why = AJ.Join(pickNow)
		App.Flash(ok and ("Joining " .. pickNow) or ("Can't join: " .. tostring(why)), ok and T.Good or T.Warn)
		pcall(App.PageUpdate["Auto join"])
	end, 100, 2)
	local _, wslot = U.OptionRow(hero, "Play", "Play Group (Matchmaking or Party), or Play Solo.", 2, 300)
	U.Glow(App.AJJoin, function() return T.Accent end, 12, 0.68)
	App.AJWaySet = U.Segmented(wslot, AJ.WAYS, AJ.WayOf(Cfg.JoinPick), function(way) App.AJWay(way) end, 300)
	App.OptionSwitch(hero, "Join automatically", "In the lobby, Wspr joins what you picked below after the countdown. Switching it off stops a join under way (the game's Cancel too).", "AutoJoin", 3,
		function()
			if not Cfg.AutoJoin and Live.Lobby and (AJ.Sent or AJ.Doing) then App.StopJoin() end   -- the window comes back if joining folded it
			-- the farm stopped at a limit: switching auto join on again starts a new farm run
			if Cfg.AutoJoin and Live.Lobby and Cfg.AutoPlay and not Cfg.FarmOn and type(Cfg.FarmRun) == "table" and Cfg.FarmRun.Stopped then
				Cfg.FarmOn = true
				App.FarmNewRun()
				App.Flash("Farm started again: the counts start from 0", T.Good)
			end
			AJ.Reset()
			pcall(App.PageUpdate["Auto join"])
		end)
	App.OptionSwitch(hero, "Follow the Auto-play strategy", "Joins the mode the Auto-play strategy was recorded in (the way you picked above). In the voting room Wspr votes for its map (Strategy page).", "JoinFollowAuto", 6,
		function() AJ.Reset() pcall(App.PageUpdate["Auto join"]) end)
	App.OptionSwitch(hero, "Minimise while joining", "Wspr folds into its small bar so you can watch it press the game's menus. The bar shows each step and has Cancel.", "JoinMinimize", 5)
	local _, dslot = U.OptionRow(hero, "Countdown", "Time to cancel before it joins.", 4, 180)
	local cur = tostring(tonumber(Cfg.JoinDelay) or 10) .. "s"
	local dset, dseg = U.Segmented(dslot, { "5s", "10s", "30s" }, cur, function(v)
		Cfg.JoinDelay = tonumber((string.gsub(v, "s", ""))) or 10
		Store.Save()
	end, 170)
	dseg:SetAttribute("WsprMono", true)   -- the countdown choices read as telemetry
	dset(cur)

	local pick = U.Panel(sc, 2, 4)
	App.AJPickTitle = U.Section(pick, "What to join", 0)
	U.SectionFilter(App.AJPickTitle, "What to join", false, function(q) App.Filters.Join = q U.FilterRows(App.AJList, q) end)
	App.AJList = U.Frame({ Parent = pick, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1 })
	U.List(Enum.FillDirection.Vertical, 4).Parent = App.AJList

	local teach, _, teachSt = App.TeachCard(10, "Game modes",
		"A mode Wspr can't join yet (a new or event mode): do it once in the game's menus while Wspr watches.",
		"Pick how you join it (Matchmaking, Party or Solo) and where the mode is (the Modes tab, or Events for past event modes). Type its name as the game shows it and press Teach, then follow the steps in Wspr's bar. Teaching it for Matchmaking also works out Party, and the other way round. The modes in What to join on the Auto join page have their own Teach button in developer mode.")
	teachSt.Visible = false
	App.AJTeachWay = (AJ.WayOf(Cfg.JoinPick))
	App.AJTeachEvents = false
	local _, wslot2 = U.OptionRow(teach, "Join it with", "Play Group's Matchmaking or Party tab, or Play Solo.", 5, 300)
	U.Segmented(wslot2, AJ.WAYS, App.AJTeachWay, function(v) App.AJTeachWay = v end, 300)
	local _, eslot = U.OptionRow(teach, "The mode is on", "After Change mode: MODES (the usual ones) or EVENTS (past event modes).", 6, 200)
	U.Segmented(eslot, { "Modes", "Events" }, "Modes", function(v) App.AJTeachEvents = v == "Events" end, 200)
	App.AJHow = U.Text({ Parent = teach, Text = "", RichText = true, Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 11 })
	App.AJHow2 = U.Text({ Parent = teach, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Muted, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 12 })
	local other = U.Frame({ Parent = teach, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 13 })
	App.AJCustom = U.Field(other, "Another mode, like Halloween 2026", 200, 1)
	App.AJCustom.Size = UDim2.new(1, -100, 0, 30)
	local tb = U.Button(other, "Teach", "primary", function()
		if AJ.Teaching then App.AJCancelTeach() return end
		local name = (string.gsub(App.AJCustom.Text, "^%s*(.-)%s*$", "%1"))
		if name == "" then App.Flash("Type the mode's name first, as the game shows it", T.Warn) return end
		local way = App.AJTeachWay or AJ.WayOf(Cfg.JoinPick)
		local label = (way ~= "Solo" and AJ.WayOf(name) == "Solo") and AJ.LabelFor(way, name) or name
		App.AJStartTeach(label, { Events = App.AJTeachEvents and way ~= "Solo" })
		App.AJCustom.Text = ""
	end, 90)
	tb.AnchorPoint = Vector2.new(1, 0)
	tb.Position = UDim2.fromScale(1, 0)
	App.AJTeachBtn = tb

	local share = U.Panel(sc, 4, 8)
	U.Section(share, "Share what you taught", 0)
	U.Text({ Parent = share, Text = "Copy a code with everything you've taught. Whoever pastes it below and presses Import can join without teaching.",
		Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 1 })
	local srow = U.Frame({ Parent = share, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 2 })
	App.AJCode = U.Field(srow, "Paste an auto join code (WSPRJOIN1:...)", 200, 1)
	App.AJCode.Size = UDim2.new(1, -208, 0, 30)
	local imp = U.Button(srow, "Import", nil, function()
		local ok, res = AJ.Import(App.AJCode.Text)
		if ok then
			App.AJCode.Text = ""
			App.AJSig = nil
			App.Flash("Imported " .. res .. (res == 1 and " join" or " joins"), T.Good)
			pcall(App.PageUpdate["Auto join"])
		else
			App.Flash("Can't import: " .. tostring(res), T.Warn)
		end
	end, 96)
	imp.AnchorPoint = Vector2.new(1, 0)
	imp.Position = UDim2.new(1, -104, 0, 0)
	local copy = U.Button(srow, "Copy code", "primary", function()
		local code, why = AJ.Export()
		if not code then App.Flash("Nothing to copy: " .. tostring(why), T.Warn) return end
		local copied = typeof(setclipboard) == "function" and pcall(setclipboard, code)
		if copied then
			App.Flash("Copied the code for everything you taught", T.Good)
		else
			App.AJCode.Text = code
			App.Flash("Your executor can't copy: the code is in the box, select it and press Ctrl+C", T.Warn)
		end
	end, 96)
	copy.AnchorPoint = Vector2.new(1, 0)
	copy.Position = UDim2.fromScale(1, 0)
	App.AJSig = nil
end
-- stop teaching: nothing from this try is kept, and the window comes back if teaching folded it
function App.AJCancelTeach()
	if not AJ.Teaching then return end
	AJ.AbortTeach()
	App.TeachDone()
	App.Flash("Stopped teaching. Nothing from this try was kept.", T.Sub)
	AJ.Rev = (AJ.Rev or 0) + 1
	pcall(App.PageUpdate["Auto join"])
	pcall(App.PageUpdate.Teach)
end
function App.AJStartTeach(label, opts)
	opts = opts or { Events = AJ.IsEvent(label) }
	local ok, why = AJ.Teach(label, opts)
	if not ok then App.Flash(tostring(why), T.Warn) return false end
	Cfg.JoinPick = label
	Store.Save()
	App.AJSig = nil
	local way = AJ.WayOf(label)
	if way == "Solo" then
		App.Flash("Watching. Now do Play Solo, then " .. string.gsub(label, " · ", ", then ") .. " in the game's menus.", T.Accent)
	else
		-- out of the way of the game's menus: the steps show in the small bar (click it to open Wspr)
		if not App.Minimized then App.TeachMin = true App.Minimize() end
		App.Flash("Teaching " .. label .. (opts.Events and " (Events tab)" or "") .. ": follow the steps in Wspr's bar. Start with PLAY GROUP.", T.Accent)
	end
	pcall(App.PageUpdate["Auto join"])
	return true
end
-- the towers a strategy places that aren't in your loadout. nil: your loadout can't be read here (can't tell)
function App.MissingTowers(r)
	if AR.LoadoutFrom == "not scanned yet" then pcall(AR.ScanLoadout) end   -- after that the lobby / match loops keep it fresh
	if #AR.Loadout == 0 or AR.LoadoutFrom == "not found yet" or AR.LoadoutFrom == "towers you've placed" then return nil end
	local out, seen = {}, {}
	for _, st in ipairs(type(r) == "table" and type(r.Steps) == "table" and r.Steps or {}) do
		if st.K == "place" and type(st.Tower) == "string" and not seen[AR.Key(st.Tower)] then
			seen[AR.Key(st.Tower)] = true
			if not SR.InLoadout(st.Tower) then table.insert(out, st.Tower) end
		end
	end
	return out
end
-- Auto pressed in the lobby: follow this strategy. Auto join joins its mode (the way it was played: Matchmaking,
-- Party or Solo), the map vote votes for its map, then it plays. Says what it will do, and which towers are missing
function App.AutoFarm(r)
	App.SetOption("JoinFollowAuto", true)
	App.SetOption("AutoLobby", true)
	local mapKnown = type(r.Map) == "string" and r.Map ~= "" and r.Map ~= "unknown map"
	if mapKnown then App.SetOption("MapVote", true) end
	local label = AJ.Target()
	local ok, why = AJ.Get(label)
	if ok then
		Cfg.FarmOn = true   -- saved: Auto off stops auto join even after the teleports
		App.FarmNewRun()
		App.SetOption("AutoJoin", true)
		AJ.Reset()
		App.Flash("Auto: " .. r.Name .. ". Joins " .. label .. (mapKnown and (", votes for " .. r.Map) or "") .. ", plays it, then comes back to the lobby. Joining in "
			.. (tonumber(Cfg.JoinDelay) or 10) .. "s (Cancel on the Auto join page).", T.Good)
	else
		App.Flash("Auto: " .. r.Name .. " is set, but Wspr can't join " .. tostring(label) .. " yet (" .. tostring(why) .. "). Teach it first (Teach, Game modes).", T.Warn)
	end
	if r.Join == nil and (type(r.Mode) ~= "string" or r.Mode == "") then
		Con.Event("info", "Auto: " .. r.Name .. " doesn't say which mode it was played in, so auto join uses your pick (" .. Cfg.JoinPick .. ")")
	end
	local miss = App.MissingTowers(r)
	if App.EQ.WillFix(App.EQ.AutoRecs()) then
		task.delay(0.4, function() App.Flash((miss and #miss > 0) and ("Equipping " .. table.concat(miss, ", ") .. " before it joins") or "Checking the strategy's towers in your inventory before it joins", T.Accent) end)
		task.spawn(function() App.EQ.Report(App.EQ.Fix(App.EQ.AutoRecs())) end)
	elseif miss and #miss > 0 then
		local text = "Not equipped: " .. table.concat(miss, ", ") .. ". Equip " .. (#miss == 1 and "it" or "them") .. " before the match, or the replay skips " .. (#miss == 1 and "it" or "them") .. "."
		task.delay(0.4, function() App.Flash(text, T.Warn) end)
		Con.Event("warn", "Auto: " .. r.Name .. ": " .. text)
	elseif miss == nil then
		Con.Log("INFO", "auto: couldn't read your loadout here, so the towers weren't checked")
	end
	pcall(App.PageUpdate["Auto join"])
end
-- Auto switched off (in the lobby or in a match, also after teleports): what Auto in the lobby switched on goes
-- off with it, so no next match is joined and none is left by itself. Says whether there was anything to stop
function App.FarmOff()
	if not (Cfg.FarmOn or (Cfg.JoinFollowAuto and Cfg.AutoJoin)) then return false end   -- following Auto: nothing left to follow
	Cfg.FarmOn = false
	-- auto join off stops a join under way (its switch does: App.StopJoin); a join started by Join now stops too
	if Cfg.AutoJoin then App.SetOption("AutoJoin", false)
	elseif Live.Lobby and (AJ.Sent or AJ.Doing) then App.StopJoin() end
	if Cfg.AutoLobby then App.SetOption("AutoLobby", false) end
	Store.Save()
	Store.Flush()   -- now: a teleport straight after mustn't bring Auto back
	pcall(App.PageUpdate["Auto join"])
	return true
end
-- FARM STOP RULES: a farm run (Auto pressed in the lobby) counts its matches, wins and losses across the
-- teleports (saved in Cfg.FarmRun). It stops by itself after so many matches, so many hours, or so many losses in
-- a row: auto join goes off, Back to lobby still brings you to the lobby, and Wspr waits there
function App.FarmNewRun()
	Cfg.FarmRun = { Started = os.time(), Matches = 0, Wins = 0, Losses = 0, Streak = 0 }
	Store.Save()
	return Cfg.FarmRun
end
function App.FarmRunNow()
	local run = Cfg.FarmRun
	if type(run) ~= "table" or not tonumber(run.Started) then run = App.FarmNewRun() end
	for _, k in ipairs({ "Matches", "Wins", "Losses", "Streak" }) do run[k] = tonumber(run[k]) or 0 end
	return run
end
function App.FarmClock(secs)
	secs = math.max(0, math.floor(secs))
	local h, m = secs // 3600, secs % 3600 // 60
	return h > 0 and (h .. "h " .. m .. "m") or (m .. "m")
end
-- a limit the run has reached, as a reason ("played 10 matches"), or nil
function App.FarmLimit(run)
	local maxM, maxH, maxL = tonumber(Cfg.FarmMaxMatches) or 0, tonumber(Cfg.FarmMaxHours) or 0, tonumber(Cfg.FarmMaxLosses) or 0
	if maxM > 0 and run.Matches >= maxM then return "played " .. U.Plural(run.Matches, "match", "matches") end
	if maxL > 0 and run.Streak >= maxL then return "lost " .. (run.Streak == 1 and "a match" or (run.Streak .. " in a row")) end
	if maxH > 0 and os.time() - run.Started >= maxH * 3600 then return "ran for " .. App.FarmClock(os.time() - run.Started) end
	return nil
end
function App.FarmStop(why)
	if not Cfg.FarmOn then return end
	local run = App.FarmRunNow()
	Cfg.FarmOn = false
	run.Stopped, run.StoppedAt = why, os.time()
	if Cfg.AutoJoin then App.SetOption("AutoJoin", false) end
	Store.Save()
	Store.Flush()
	Con.Event("warn", "Farm stopped: " .. why)
	App.Flash("Farm stopped: " .. why .. (Live.Lobby and "." or (Cfg.AutoLobby and ". Wspr goes back to the lobby and waits there." or "."))
		.. " Switch Join automatically on to farm again.", T.Warn)
	pcall(App.PageUpdate["Auto join"])
end
-- the match is over (App.End): count it, then check the limits
function App.FarmMatchOver(res)
	if not Cfg.FarmOn then return end
	local run = App.FarmRunNow()
	run.Matches += 1
	if res == "won" then run.Wins += 1 run.Streak = 0 elseif res == "lost" then run.Losses += 1 run.Streak += 1 end
	Store.Save()
	Con.Log("INFO", "farm: match " .. run.Matches .. " over (" .. tostring(res or "result not seen") .. ")")
	local why = App.FarmLimit(run)
	if why then App.FarmStop(why) end
end
-- twice a second in the lobby, before auto join: the hours may have run out while you were in a match
function App.FarmCheck()
	if not Cfg.FarmOn or type(Cfg.FarmRun) ~= "table" then return end
	local why = App.FarmLimit(App.FarmRunNow())
	if why then App.FarmStop(why) end
end
-- the map that loaded isn't one any Auto strategy is for: stay (and let the match run), leave it, or stop the farm
function App.FarmWrongMap(map)
	local w = Cfg.FarmWrongMap
	if w == "Leave" then
		App.Flash("No strategy for " .. map .. ": leaving to join again", T.Warn)
		task.delay(3, function()
			if Live.Alive and not Live.Lobby and Cfg.FarmOn then App.GoLobby("no Auto strategy is for " .. map) end
		end)
	elseif w == "Stop" then
		App.FarmStop("got " .. map .. ", which none of its strategies is for")
	end
end
-- the run so far, for the Strategy page: "4 matches (3 won, 1 lost) in 1h 12m · stops after 10 matches"
function App.FarmSay()
	local run = Cfg.FarmRun
	local lim = {}
	if (tonumber(Cfg.FarmMaxMatches) or 0) > 0 then table.insert(lim, Cfg.FarmMaxMatches .. " matches") end
	if (tonumber(Cfg.FarmMaxHours) or 0) > 0 then table.insert(lim, Cfg.FarmMaxHours .. "h") end
	if (tonumber(Cfg.FarmMaxLosses) or 0) > 0 then table.insert(lim, Cfg.FarmMaxLosses == 1 and "a loss" or (Cfg.FarmMaxLosses .. " losses in a row")) end
	local limits = #lim > 0 and ("Stops after " .. table.concat(lim, ", or ") .. ".") or "No limits: it farms until you stop it."
	if type(run) ~= "table" or not tonumber(run.Started) then return "Farm: not started (press Auto on a strategy in the lobby). " .. limits end
	local secs = (Cfg.FarmOn and os.time() or (tonumber(run.StoppedAt) or os.time())) - run.Started
	local head = (Cfg.FarmOn and "Farm: " or (run.Stopped and ("Farm stopped (" .. run.Stopped .. "): ") or "Last farm: "))
		.. U.Plural(tonumber(run.Matches) or 0, "match", "matches") .. " (" .. (tonumber(run.Wins) or 0) .. " won, " .. (tonumber(run.Losses) or 0) .. " lost) in " .. App.FarmClock(secs) .. "."
	return head .. " " .. limits
end
-- leave this match for the lobby (Settings' Go to lobby, without asking twice)
function App.GoLobby(why)
	Con.Event("info", "Back to the lobby: " .. tostring(why))
	if Cfg.LoadAfterTeleport then pcall(App.QueueTeleport) end
	local ok, err = pcall(function() S.TeleportService:Teleport(PLACE.Lobby, LP) end)
	if not ok then Con.Log("WARN", "back to lobby: teleport failed: " .. tostring(err)) end
	return ok
end
-- the game's own Cancel / Leave for a join it already has (looking for players, a party waiting to start).
-- Only right after Wspr sent a join, and only a short button that says just that, so nothing else is pressed
App.LEAVE = { "cancelmatchmaking", "leavematchmaking", "leavequeue", "cancelqueue", "cancelsearch", "stopsearching", "leaveparty", "leavegroup", "leave", "cancel" }
function App.LeaveButton()
	local pg = LP:FindFirstChildOfClass("PlayerGui")
	if not pg then return nil end
	local best, rank, n = nil, math.huge, 0
	for _, d in ipairs(pg:GetDescendants()) do
		n += 1
		if n > 20000 then break end
		if d:IsA("GuiButton") then
			local t = App.MV.Norm(AJ.TextOf(d))
			if #t > 0 and #t <= 20 then
				for i, w in ipairs(App.LEAVE) do
					if i < rank and string.sub(t, 1, #w) == w and VS.Shown(d) then best, rank = d, i break end
				end
			end
		end
	end
	return best
end
function App.LeaveQueue()
	for _ = 1, 6 do
		if not (Live.Alive and Live.Lobby) or AJ.Teleporting then return false end
		local b = App.LeaveButton()
		if b then
			Con.Log("INFO", "auto join: pressed the game's " .. AJ.TextOf(b) .. " (" .. b:GetFullName() .. ")")
			App.MV.Click(b)
			App.Flash("Left the game's queue (" .. AJ.TextOf(b) .. ")", T.Sub)
			return true
		end
		task.wait(0.5)
	end
	Con.Log("INFO", "auto join: no Cancel / Leave button of the game on screen - the join it already has may still go ahead")
	App.Flash("Wspr stopped joining, but couldn't find the game's Cancel. Press it yourself if it's still looking.", T.Warn)
	return false
end
-- stop a join: Wspr stops pressing the menus, and one already sent is cancelled in the game too
function App.StopJoin()
	local sent = AJ.Sent ~= nil and not AJ.Cancelled
	if Cfg.PlayOnce then Cfg.PlayOnce = false Store.Save() end   -- a Play from the lobby is off too
	pcall(AJ.Cancel)
	if sent and Live.Lobby then task.spawn(App.LeaveQueue) end
end
-- Play pressed in the lobby: join the strategy's mode now (Matchmaking, Party or Solo, as it was played), vote
-- for its map in the voting room, then replay it in that match. Once: Auto isn't switched on
function App.PlayFromLobby(r)
	if AJ.Teaching then App.Flash("Finish teaching first", T.Warn) return end
	if App.Joining() then App.Flash("A join is already under way (Cancel is on the Auto join page)", T.Warn) return end
	Cfg.PlayOnce = { Name = r.Name, At = os.time() }
	local label = AJ.Target()
	local ok, why = AJ.Get(label)
	if not ok then
		Cfg.PlayOnce = false
		Store.Save()
		App.Flash("Can't join " .. tostring(label) .. " for " .. r.Name .. " yet (" .. tostring(why) .. "). Teach it first (Teach, Game modes).", T.Warn)
		return
	end
	Store.Save()
	Store.Flush()   -- the teleport mustn't come before the save
	if App.EQ.WillFix({ r }) then
		App.Flash("Play: " .. r.Name .. ". Checking its towers in your inventory first...", T.Accent)
		task.spawn(function()
			App.EQ.Report(App.EQ.Fix({ r }))
			if SR.OnceName() == r.Name and Live.Alive and Live.Lobby and not App.Joining() then App.PlayJoin(r, label) end
		end)
		return
	end
	App.PlayJoin(r, label)
end
function App.PlayJoin(r, label)
	AJ.Reset()
	local okJ, whyJ = AJ.Join(label)
	if not okJ then
		Cfg.PlayOnce = false
		Store.Save()
		App.Flash("Can't join: " .. tostring(whyJ), T.Warn)
		return
	end
	local mapKnown = type(r.Map) == "string" and r.Map ~= "" and r.Map ~= "unknown map"
	App.Flash("Play: " .. r.Name .. ". Joining " .. label .. (mapKnown and (", votes for " .. r.Map) or "") .. ", then plays it once.", T.Good)
	if r.Join == nil and (type(r.Mode) ~= "string" or r.Mode == "") then
		Con.Event("info", "Play: " .. r.Name .. " doesn't say which mode it was played in, so it joins your pick (" .. Cfg.JoinPick .. ")")
	end
	local miss = App.MissingTowers(r)
	if miss and #miss > 0 then
		local text = "Not equipped: " .. table.concat(miss, ", ") .. ". The replay skips " .. (#miss == 1 and "it." or "them.")
		task.delay(0.4, function() App.Flash(text, T.Warn) end)
		Con.Event("warn", "Play: " .. r.Name .. ": " .. text)
	end
	pcall(App.PageUpdate["Auto join"])
end
-- stop a join (the page's Cancel and the bar's): the window comes back if joining folded it
function App.AJCancelJoin()
	App.StopJoin()
	App.Flash("Auto join cancelled", T.Sub)
	AJ.Rev = (AJ.Rev or 0) + 1
	App.JoinMin = nil
	if App.Minimized then App.Restore() end
	pcall(App.PageUpdate["Auto join"])
end
-- a join is under way: pressing the menus, or waiting for players / the teleport (until the next try is due)
function App.Joining()
	if not (Live.Lobby and AJ.Sent) or AJ.Cancelled or AJ.Teaching then return false end
	if AJ.Teleporting or AJ.Doing then return true end
	return os.clock() - AJ.Sent < (AJ.WAIT[AJ.WayOf(AJ.SentLabel)] or 30) + 2
end
-- a join started: fold Wspr into its bar so you can watch the game's menus (not again on a retry if you opened it)
function App.JoinStarted()
	if Cfg.JoinMinimize == false or not Live.Lobby or AJ.Teaching or App.Minimized then return end
	if AJ.Tries <= 1 then App.JoinWasOpened = nil elseif App.JoinWasOpened then return end
	if not (App.Root.Enabled and App.Holder.Visible) then return end
	App.JoinMin = true
	App.Minimize()
end
-- twice a second in the lobby: the join was cancelled, gave up or timed out -> the window comes back
function App.JoinCheck()
	if not App.JoinMin or App.Joining() then return end
	App.JoinMin = nil
	if App.Minimized then App.Restore() end
end
-- a ring flashes on the game's button as Wspr presses it, so you can follow along
function App.PressMark(btn)
	if not (btn and btn.Parent) then return end
	local p, sz = btn.AbsolutePosition, btn.AbsoluteSize
	if sz.X <= 0 or sz.Y <= 0 then return end
	local sg = btn:FindFirstAncestorOfClass("ScreenGui")
	if sg and not sg.IgnoreGuiInset then
		local inset = Vector2.new(0, 0)
		pcall(function() inset = S.GuiService:GetGuiInset() end)
		p += inset   -- Wspr's own screen starts above the top bar
	end
	local pad = 6
	local ring = U.Frame({ Parent = App.Root, BackgroundColor3 = T.Accent, BackgroundTransparency = 0.82, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(p.X + sz.X / 2, p.Y + sz.Y / 2), Size = UDim2.fromOffset(sz.X + pad * 2, sz.Y + pad * 2), ZIndex = 25 })
	ring:SetAttribute("WsprFixed", true)
	U.Corner(10).Parent = ring
	local st = U.Stroke(0, T.Accent, 2)
	st.Parent = ring
	local sc = U.New("UIScale", { Parent = ring, Scale = 1.15 })
	U.Tween(sc, 0.28, { Scale = 1 }, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	task.delay(0.6, function()
		U.Tween(ring, 0.3, { BackgroundTransparency = 1 })
		U.Tween(st, 0.3, { Transparency = 1 })
		task.delay(0.32, function() ring:Destroy() end)
	end)
end
-- teaching ended: bring the window back if teaching hid it
function App.TeachDone()
	if App.TeachMin then
		App.TeachMin = nil
		if App.Minimized then App.Restore() end
	end
	pcall(App.Go, "Auto join")
end
-- is this point over Wspr's own window or bar? (input positions may or may not count the top bar)
function App.OverWspr(pos)
	local inset = Vector2.new(0, 0)
	pcall(function() inset = S.GuiService:GetGuiInset() end)
	local function inside(g)
		if not (g and g.Visible) then return false end
		local p, sz = g.AbsolutePosition, g.AbsoluteSize
		for _, q in ipairs({ pos, pos + inset }) do
			if q.X >= p.X and q.X <= p.X + sz.X and q.Y >= p.Y and q.Y <= p.Y + sz.Y then return true end
		end
		return false
	end
	return App.Root.Enabled and ((not App.Minimized and inside(App.Holder)) or inside(App.HudBar)) or false
end
-- Matchmaking / Party / Solo: keeps the mode when it can
function App.AJWay(way)
	local mode = AJ.ModeOf(Cfg.JoinPick)
	local from = AJ.WayOf(Cfg.JoinPick)
	if (way == "Solo" or from == "Solo") and not table.find(AJ.DIFFS, mode) then mode = "Easy" end
	Cfg.JoinPick = AJ.LabelFor(way, mode)
	Store.Save()
	AJ.Reset()
	App.AJSig = nil
	pcall(App.PageUpdate["Auto join"])
end
function App.AJRender()
	for _, c in ipairs(App.AJList:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
	local calls, mine = AJ.Calls(), AJ.Mine()
	for i, label in ipairs(AJ.Labels(AJ.WayOf(Cfg.JoinPick))) do
		local c, own = calls[label], mine[label]
		local sel = Cfg.JoinPick == label
		local row = U.Text({ Class = "TextButton", Parent = App.AJList, Text = "", BackgroundColor3 = sel and T.Accent or T.Raised, BackgroundTransparency = sel and 0.82 or 0.5, Size = UDim2.new(1, 0, 0, 48), LayoutOrder = i })
		row:SetAttribute("WsprFilter", label)
		U.Corner(10).Parent = row
		U.HoverBorder(row)
		local ring = U.Frame({ Parent = row, BackgroundColor3 = sel and T.Accent or T.Raised, BackgroundTransparency = sel and 0 or 1, Position = UDim2.new(0, 12, 0.5, -7), Size = UDim2.fromOffset(14, 14) })
		U.Corner(UDim.new(1, 0)).Parent = ring
		U.Stroke(sel and 0 or 0.5, sel and T.Accent or T.Sub, 1.5).Parent = ring
		local name = AJ.WayOf(label) ~= "Solo" and AJ.ModeOf(label) or label
		U.Text({ Parent = row, Text = name, Font = T.Bold, TextSize = 13, TextColor3 = T.Text, Position = UDim2.fromOffset(36, 7), Size = UDim2.new(1, -220, 0, 17), TextTruncate = Enum.TextTruncate.AtEnd })
		local status
		if type(c) ~= "table" then status = "not taught yet"
		elseif c.Built and c ~= own then status = "built into Wspr  ·  " .. AJ.Describe(label)
		elseif c.From then status = "worked out from " .. c.From .. "  ·  " .. AJ.Describe(label)
		else status = "taught " .. tostring(c.At or "") .. "  ·  " .. AJ.Describe(label) end
		U.Text({ Parent = row, Text = status, Font = T.Regular, TextSize = 12, TextColor3 = type(c) == "table" and T.Sub or T.Muted, Position = UDim2.fromOffset(36, 25), Size = UDim2.new(1, -220, 0, 15), TextTruncate = Enum.TextTruncate.AtEnd })
		row.MouseButton1Click:Connect(function()
			Cfg.JoinPick = label
			Store.Save()
			AJ.Reset()
			App.AJSig = nil
			pcall(App.PageUpdate["Auto join"])
		end)
		local teachB = U.Button(row, (type(own) == "table" and not own.From) and "Teach again" or "Teach", nil, function()
			App.AJStartTeach(label)
		end, 96, nil)
		teachB.Position = UDim2.new(1, -184, 0.5, -15)
		teachB.Visible = Cfg.DevMode and true or false
		if type(own) == "table" then
			local forget = U.Button(row, "Forget", "danger", function()
				AJ.Forget(label)
				App.AJSig = nil
				App.Flash("Forgot " .. label, T.Sub)
				pcall(App.PageUpdate["Auto join"])
			end, 76, nil)
			forget.Position = UDim2.new(1, -84, 0.5, -15)
			forget.Visible = Cfg.DevMode and true or false
		end
	end
	U.FilterRows(App.AJList, App.Filters.Join)
end
App.AJHOW = {
	Group = { "1. Pick Matchmaking or Party above, then press Teach next to the mode. Wspr shrinks to a small bar so you can reach the game's menus.\n2. Press what the bar asks, in order: PLAY GROUP, the Matchmaking or Party tab, Change mode, the mode, then Start Game. Wspr remembers each button and what it sends.\n3. It saves by itself after Start Game. Once is enough.",
		"One teach usually covers every mode and both tabs: Wspr finds the Party tab or the Elite row by its text. Those are marked \"worked out\" - teach one by hand if it doesn't work. For another mode, type its name as the game shows it." },
	Solo = { "1. Press Teach next to what you're about to join.\n2. Within a minute, do it in the game's menus: Play Solo, then Survival, then Easy.\n3. Wspr saves what the game sends, even if the teleport starts straight away. Once is enough.",
		"Teaching one difficulty is usually enough: if the game sends the difficulty by name, Wspr works out the other three." },
}
App.PageUpdate["Auto join"] = function()
	if not App.PAJ then return end
	local t = AJ.Teaching
	local taught = AJ.Get(Cfg.JoinPick) ~= nil
	local way = AJ.WayOf(Cfg.JoinPick)
	if t then
		App.AJDot.BackgroundColor3 = T.Warn
		App.AJTitle.Text = "Teaching  ·  " .. t.Label
	elseif Cfg.AutoJoin then
		App.AJDot.BackgroundColor3 = AJ.Cancelled and T.Warn or T.Good
		App.AJTitle.Text = "Auto join on  ·  " .. Cfg.JoinPick
	else
		App.AJDot.BackgroundColor3 = T.Muted
		App.AJTitle.Text = "Auto join off  ·  " .. Cfg.JoinPick
	end
	App.AJSub.Text = (not t and not taught) and "Not taught yet: press Teach next to it below, then join it once by hand" or tostring(AJ.Why or "")
	App.AJCancel.Visible = t ~= nil or (Cfg.AutoJoin and not AJ.Cancelled) or AJ.Sent ~= nil
	App.AJJoin.Text = t and (t.Guided and "Skip step" or "Done") or "Join now"
	if t and t.Guided then
		local lines = {}
		for i, st in ipairs(t.Stages) do
			local say = AJ.StageSay(st, t.Label)
			say = string.upper(string.sub(say, 1, 1)) .. string.sub(say, 2)
			local line
			if st.Done then
				line = '<font color="' .. T.Hex(T.Good) .. '">' .. i .. ". " .. U.Esc(say) .. "  ·  " .. (st.Skipped and "skipped" or ("got " .. U.Esc(AJ.Short(st.Button and st.Button.Text)))) .. (#st.Calls > 0 and " (+call)" or "") .. "</font>"
			elseif i == t.Cur then
				line = "<b>" .. i .. ". " .. U.Esc(say) .. "  ·  now</b>"
			else
				line = '<font color="' .. T.Hex(T.Muted) .. '">' .. i .. ". " .. U.Esc(say) .. "</font>"
			end
			table.insert(lines, line)
		end
		App.AJHow.Text = table.concat(lines, "\n")
		App.AJHow2.Text = "Press each one in the game, in this order. Already on the right tab? Press it anyway, or Skip step."
		App.AJSig = nil   -- back to the instructions when teaching ends
		return
	end
	local sig = tostring(AJ.Rev or 0) .. "|" .. tostring(Cfg.JoinPick)
	if sig ~= App.AJSig then
		App.AJSig = sig
		App.AJWaySet(way)
		local how = App.AJHOW[way == "Solo" and "Solo" or "Group"]
		App.AJHow.Text, App.AJHow2.Text = how[1], how[2]
		App.AJRender()
	end
end

--// ==========================================================
--// PAGE: MATCH
--// ==========================================================
App.PM = App.ScrollPage("Match", "Match", "What Wspr reads from the game right now.")
do
	local sc = App.PM.Scroll
	local tiles = U.Frame({ Parent = sc, Size = UDim2.new(1, 0, 0, 92), LayoutOrder = 1 })
	U.New("UIGridLayout", { Parent = tiles, CellSize = UDim2.new(0.333, -8, 0, 92), CellPadding = UDim2.fromOffset(12, 12), SortOrder = Enum.SortOrder.LayoutOrder })
	App.MWave = U.Stat(tiles, "Wave", 1)
	App.MCash = U.Stat(tiles, "Cash", 2)
	App.MBase = U.Stat(tiles, "Base health", 3)

	-- auto skip: every wave, only some, or all but some
	local vs = U.Panel(sc, 2, 8)
	U.Section(vs, "Auto skip", 0)
	App.OptionSwitch(vs, "Vote to skip waves", "Votes for you when the game's skip vote comes up.", "AutoSkip", 1, function() VS.Done = {} pcall(App.PageUpdate.Match) end)
	local modeRow = U.Frame({ Parent = vs, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 2 })
	App.VS_LABEL = { all = "Every wave", only = "Only these waves", except = "Every wave except these" }
	App.VS_MODE = { ["Every wave"] = "all", ["Only these waves"] = "only", ["Every wave except these"] = "except" }
	App.VSSetMode = U.Segmented(modeRow, { "Every wave", "Only these waves", "Every wave except these" }, App.VS_LABEL[Cfg.SkipMode] or "Every wave", function(v)
		Cfg.SkipMode = App.VS_MODE[v] or "all"
		Store.Save()
		VS.Done = {}
		pcall(App.PageUpdate.Match)
	end, 480, 1)
	App.VSList = U.Frame({ Parent = vs, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 3 })
	U.List(Enum.FillDirection.Horizontal, 8, nil, Enum.VerticalAlignment.Center).Parent = App.VSList
	App.VSField = U.Field(App.VSList, "Waves, like 1-10, 15, 30+", 260, 1)
	App.VSField.Text = Cfg.SkipWaves
	local function saveWaves()
		local ranges, bad = VS.Parse(App.VSField.Text)
		Cfg.SkipWaves = VS.Text(ranges)
		App.VSField.Text = Cfg.SkipWaves
		Store.Save()
		VS.Done = {}
		if #bad > 0 then
			App.Flash("Didn't understand: " .. table.concat(bad, ", ") .. ". Use numbers, ranges like 1-10, or 30+ for 30 and up", T.Warn)
		else
			App.Flash(#ranges > 0 and ("Waves saved: " .. Cfg.SkipWaves) or "Wave list cleared", T.Good)
		end
		pcall(App.PageUpdate.Match)
	end
	U.Button(App.VSList, "Save", "primary", saveWaves, nil, 2)
	App.VSField.FocusLost:Connect(function(enter) if enter then saveWaves() end end)
	App.VSNow = U.KV(vs, "Right now", "", 4)
	App.VSFrom = U.KV(vs, "Skip vote", "", 5)
	U.Text({ Parent = vs, Text = "A wave is the number on your screen when the skip vote comes up. If votes don't go through, press the game's skip button once yourself and Wspr learns how.",
		Font = T.Regular, TextSize = 12, TextColor3 = T.Muted, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 6 })

	local wg = U.Panel(sc, 4, 8)
	local _, slot = U.Section(wg, "Wave source", 0, true)
	U.Button(slot, "Automatic", nil, function()
		Cfg.WaveSource = false
		Store.Save()
		App.ClearWaveRows()
		App.Flash("Wave detection is back to automatic", T.Sub)
	end)
	U.Button(slot, "Choose source", "primary", function() App.ShowWaveSources() end)
	App.WaveFrom = U.KV(wg, "Read from", "", 1)
	U.Text({ Parent = wg, Text = "Wrong wave number? Choose where Wspr reads it from.", Font = T.Regular, TextSize = 12, TextColor3 = T.Muted, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 2 })
	App.WaveBox = U.Frame({ Parent = wg, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 3 })
	U.List(Enum.FillDirection.Vertical, 4).Parent = App.WaveBox
	App.WaveRows = {}

	-- cash goals: "tell me when I can afford X"
	local cg = U.Panel(sc, 3, 8)
	U.Section(cg, "Cash goals", 0)
	U.Text({ Parent = cg, Text = "Wspr tells you the moment you can afford it, even while the window is hidden.", Font = T.Regular, TextSize = 12, TextColor3 = T.Muted, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 1 })
	local addRow = U.Frame({ Parent = cg, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 2 })
	U.List(Enum.FillDirection.Horizontal, 8, nil, Enum.VerticalAlignment.Center).Parent = addRow
	local amount = U.Field(addRow, "An amount, like 5000 or 12.5k", 220, 1)
	local function addAmount()
		local txt = string.lower(string.gsub(amount.Text, "[%s,%$]", ""))
		local n, suf = string.match(txt, "^(%d+%.?%d*)([km]?)$")
		n = tonumber(n)
		if not n then App.Flash("Type an amount, like 5000 or 12.5k", T.Warn) return end
		n = math.floor(n * (suf == "k" and 1000 or (suf == "m" and 1000000 or 1)))
		amount.Text = ""
		App.AddGoal({ Kind = "amount", Amount = n, Label = "$" .. U.Short(n) })
	end
	U.Button(addRow, "Add", "primary", addAmount, nil, 2)
	amount.FocusLost:Connect(function(enter) if enter then addAmount() end end)
	U.Text({ Parent = cg, Text = "Or a tower from your loadout:", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 3 })
	App.GoalTowers = U.Frame({ Parent = cg, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 4 })
	local gl = U.List(Enum.FillDirection.Horizontal, 6)
	gl.Wraps = true
	gl.Parent = App.GoalTowers
	App.GoalBox = U.Frame({ Parent = cg, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 5 })
	U.List(Enum.FillDirection.Vertical, 4).Parent = App.GoalBox
	App.GoalRows, App.GoalSig, App.GoalTowerSig = {}, nil, nil
end
-- cash goals (for this session; each one goes away once it's been announced)
App.Goals = {}
function App.GoalCost(g)
	if g.Kind == "tower" then return AR.TowerCost(g.Name) end
	return g.Amount
end
function App.AddGoal(g)
	for _, x in ipairs(App.Goals) do
		if x.Label == g.Label then App.Flash(g.Label .. " is already a goal", T.Sub) return end
	end
	if #App.Goals >= 6 then App.Flash("That's 6 goals already - remove one first", T.Warn) return end
	table.insert(App.Goals, g)
	App.GoalSig = nil
	local cost = App.GoalCost(g)
	App.Flash("Goal added: " .. g.Label .. (cost and g.Kind == "tower" and (" ($" .. U.Short(cost) .. ")") or ""), T.Good)
	pcall(App.PageUpdate.Match)
end
function App.CheckGoals(cash)
	if not cash then return end
	for i = #App.Goals, 1, -1 do
		local g = App.Goals[i]
		local cost = App.GoalCost(g)
		if cost and cash >= cost then
			table.remove(App.Goals, i)
			App.GoalSig = nil
			local text = g.Kind == "tower" and ("You can afford " .. g.Label .. " ($" .. U.Short(cost) .. ")") or ("You have " .. g.Label .. " now")
			Con.Event("info", text)
			App.Flash(text, T.Good)
		end
	end
end
function App.RenderGoals()
	for _, r in ipairs(App.GoalRows) do r.Row:Destroy() end
	App.GoalRows = {}
	for i, g in ipairs(App.Goals) do
		local r = U.Frame({ Parent = App.GoalBox, BackgroundColor3 = T.Raised, BackgroundTransparency = 0.5, Size = UDim2.new(1, 0, 0, 46), LayoutOrder = i })
		U.Corner(10).Parent = r
		U.Text({ Parent = r, Text = g.Label, Font = T.Bold, TextSize = 13, TextColor3 = T.Text, Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -110, 0, 17) })
		local sub = U.Text({ Parent = r, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, Position = UDim2.new(1, -330, 0, 6), Size = UDim2.fromOffset(230, 17), TextXAlignment = Enum.TextXAlignment.Right })
		local bar = U.Progress(r, { Position = UDim2.new(0, 12, 0, 30), Size = UDim2.new(1, -110, 0, 5) })
		U.Button(r, "Remove", "ghost", function()
			for j, x in ipairs(App.Goals) do if x == g then table.remove(App.Goals, j) break end end
			App.GoalSig = nil
			pcall(App.PageUpdate.Match)
		end, 76, nil).Position = UDim2.new(1, -86, 0, 8)
		table.insert(App.GoalRows, { Row = r, Sub = sub, Bar = bar, G = g })
	end
end
function App.ClearWaveRows()
	for _, r in ipairs(App.WaveRows) do r:Destroy() end
	App.WaveRows = {}
end
function App.ShowWaveSources()
	App.ClearWaveRows()
	Tele.RefreshWaves()
	Tele.Wave()
	if #Tele.WaveCands == 0 then
		local f = U.Empty(App.WaveBox, "No wave sources found", "Nothing on screen or in the game data looks like a wave number.", 1, 92)
		table.insert(App.WaveRows, f)
		return
	end
	for i, c in ipairs(Tele.WaveCands) do
		if i > 12 then break end
		local ok, v = pcall(c.Get)
		local r = U.Frame({ Parent = App.WaveBox, BackgroundColor3 = T.Raised, BackgroundTransparency = 0.5, Size = UDim2.new(1, 0, 0, 42), LayoutOrder = i })
		U.Corner(9).Parent = r
		local hidden = c.Kind == "screen" and not Tele.Visible(c.Inst)
		U.Text({ Parent = r, Text = tostring(ok and v or "?"), Font = T.Black, TextSize = 16, TextColor3 = hidden and T.Muted or T.Text, Position = UDim2.fromOffset(14, 0), Size = UDim2.new(0, 50, 1, 0) })
		U.Text({
			Parent = r, Text = (c.Kind == "screen" and (hidden and "hidden text  ·  " or "on screen  ·  ") or (c.Kind .. "  ·  ")) .. c.Label,
			Font = T.Mono, TextSize = 11, TextColor3 = T.Sub, Position = UDim2.fromOffset(70, 0), Size = UDim2.new(1, -160, 1, 0),
		})
		local inUse = Cfg.WaveSource == c.Label
		local use = U.Button(r, inUse and "In use" or "Use", inUse and "primary" or nil, function()
			Cfg.WaveSource = c.Label
			Store.Save()
			App.Flash("Wave is now read from " .. c.Inst.Name, T.Good)
			App.ClearWaveRows()
		end, 70)
		use.AnchorPoint = Vector2.new(1, 0.5)
		use.Position = UDim2.new(1, -8, 0.5, 0)
		table.insert(App.WaveRows, r)
	end
end
App.PageUpdate.Match = function()
	local d = App.Data
	-- auto skip
	App.VSList.Visible = Cfg.SkipMode ~= "all"
	local listTxt = Cfg.SkipWaves ~= "" and Cfg.SkipWaves or "none listed"
	local rule = Cfg.SkipMode == "only" and ("only waves " .. listTxt) or (Cfg.SkipMode == "except" and ("every wave except " .. listTxt) or "every wave")
	App.VSNow.Text = Cfg.AutoSkip and (U.Esc(VS.Why or "") .. '<font color="' .. T.Hex(T.Muted) .. '">  ·  ' .. U.Esc(rule) .. "  ·  " .. U.Plural(VS.Votes, "vote") .. "</font>") or "Off"
	local _, from = VS.Call()
	App.VSFrom.Text = U.Esc(from)
	App.MWave.Value.Text = d.Wave ~= nil and tostring(d.Wave) or "–"
	App.MCash.Value.Text = d.Cash ~= nil and ("$" .. U.Short(d.Cash)) or "–"
	App.MCash.Sub.Text = AR.GameCash() and "exact, from the game" or (d.Cash ~= nil and "read from the screen" or "not found yet")
	if d.Hp then
		local f = (d.Max and d.Max > 0) and d.Hp / d.Max or nil
		App.MBase.Value.Text = f and (math.floor(f * 100 + 0.5) .. "%") or U.Short(d.Hp)
		App.MBase.Sub.Text = d.Max and (U.Short(d.Hp) .. " / " .. U.Short(d.Max)) or ""
		App.MBase.Bar.Visible = f ~= nil
		if f then App.MBase.SetBar(f, U.HealthColor(f)) end
	else
		App.MBase.Value.Text = "–"
		App.MBase.Sub.Text = "not found yet"
		App.MBase.Bar.Visible = false
	end
	-- cash goals
	local keys = {}
	for _, g in ipairs(App.Goals) do table.insert(keys, g.Label) end
	local sig = table.concat(keys, "|")
	if sig ~= App.GoalSig then
		App.GoalSig = sig
		App.RenderGoals()
	end
	for _, r in ipairs(App.GoalRows) do
		local cost = App.GoalCost(r.G)
		if cost and d.Cash then
			r.Sub.Text = string.format("$%s / $%s  ·  $%s to go", U.Short(d.Cash), U.Short(cost), U.Short(math.max(0, math.ceil(cost - d.Cash))))
			r.Bar(d.Cash / math.max(cost, 1))
		else
			r.Sub.Text = cost and ("$" .. U.Short(cost)) or "cost not known yet"
			r.Bar(0)
		end
	end
	local tsig = table.concat(AR.Loadout, "|")
	if tsig ~= App.GoalTowerSig then
		App.GoalTowerSig = tsig
		for _, c in ipairs(App.GoalTowers:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
		for i, n in ipairs(AR.Loadout) do
			local cost = AR.TowerCost(n)
			U.Button(App.GoalTowers, n .. (cost and ("  $" .. U.Short(cost)) or ""), nil, function()
				App.AddGoal({ Kind = "tower", Name = n, Label = n })
			end, nil, i)
		end
		if #AR.Loadout == 0 then U.Text({ Parent = App.GoalTowers, Text = "Your loadout hasn't been found yet.", Font = T.Regular, TextSize = 12, TextColor3 = T.Muted, Size = UDim2.new(1, 0, 0, 16) }) end
	end
	local u = Tele.WaveUsed
	App.MWave.Sub.Text = u and (Cfg.WaveSource and "pinned source" or "automatic") or "not found yet"
	App.WaveFrom.Text = u and ((Cfg.WaveSource and "pinned  ·  " or "") .. (u.Kind == "screen" and "screen text " or (u.Kind .. " ")) .. U.Esc(u.Inst.Name)) or "nothing found"
end

--// ==========================================================
--// PAGE: PLAYERS
--// ==========================================================
App.PPlayers = App.ScrollPage("Players", "Players", "Everyone in this server and the towers they brought.")
App.PlayerRows, App.PlayersSig = {}, nil
-- towers each player has on the map right now, by type, from the tower list
function App.PlacedBy()
	local out = {}
	for _, e in ipairs(Reg.List) do
		if not e.Blocked and e.Name then
			local p = e.Mine and LP or e.Owner
			if not p and type(e.Obj) == "table" then
				local ok, on = pcall(rawget, e.Obj, "OwnerName")
				if ok and on ~= nil then p = D.PlayerByKey(on) end
			end
			if p then
				local t = out[p]
				if not t then
					t = { N = 0, ByKey = {}, Names = {} }
					out[p] = t
				end
				local key = AR.Key(e.Name)
				if not t.ByKey[key] then table.insert(t.Names, e.Name) end
				t.ByKey[key] = (t.ByKey[key] or 0) + 1
				t.N += 1
			end
		end
	end
	return out
end
function App.TowerChip(parent, name, n, bright, order)
	local c = U.Frame({ Parent = parent, BackgroundColor3 = T.White, BackgroundTransparency = bright and 0.92 or 0.97, Size = UDim2.fromOffset(0, 26), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = order })
	U.Corner(8).Parent = c
	U.Pad(0, 10, 0, 6).Parent = c
	U.List(Enum.FillDirection.Horizontal, 6, nil, Enum.VerticalAlignment.Center).Parent = c
	local col = T.NameColor(name)
	local sw = U.Frame({ Parent = c, BackgroundColor3 = col, BackgroundTransparency = bright and 0 or 0.6, Size = UDim2.fromOffset(14, 14), LayoutOrder = 1 })
	U.Corner(4).Parent = sw
	U.Text({ Parent = c, Text = U.Esc(name) .. (n > 0 and ('  <font color="' .. T.Hex(T.Sub) .. '">×' .. n .. "</font>") or ""), RichText = true, Font = T.Font, TextSize = 12, TextColor3 = bright and T.Text or T.Muted, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 26), LayoutOrder = 2, TextTruncate = Enum.TextTruncate.None })
	return c
end
-- a loadout tower as its picture: dimmed when it isn't on the map, how many are placed in the corner, the name on hover
function App.TowerTile(parent, name, n, bright, order)
	local t = U.Frame({ Parent = parent, Size = UDim2.fromOffset(52, 52), LayoutOrder = order })
	App.TowerIcon(t, name, 52, {}, not bright)
	if n > 0 then
		local badge = U.Text({
			Parent = t, Text = "×" .. n, Font = T.Bold, TextSize = 11, TextColor3 = T.White, TextXAlignment = Enum.TextXAlignment.Center,
			BackgroundColor3 = T.Accent, BackgroundTransparency = 0, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, 3, 1, 3),
			Size = UDim2.fromOffset(0, 16), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 4, TextTruncate = Enum.TextTruncate.None,
		})
		U.Corner(UDim.new(1, 0)).Parent = badge
		U.Pad(0, 5, 0, 5).Parent = badge
	end
	local tip = U.Text({
		Parent = t, Text = name, Font = T.Font, TextSize = 11, TextColor3 = T.Text, TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundColor3 = T.Card, BackgroundTransparency = 0.05, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -4),
		Size = UDim2.fromOffset(0, 18), AutomaticSize = Enum.AutomaticSize.X, Visible = false, ZIndex = 6, TextTruncate = Enum.TextTruncate.None,
	})
	U.Corner(6).Parent = tip
	U.Pad(0, 6, 0, 6).Parent = tip
	t.MouseEnter:Connect(function() tip.Visible = true end)
	t.MouseLeave:Connect(function() tip.Visible = false end)
	return t
end
function App.RenderPlayers(list)
	for _, r in ipairs(App.PlayerRows) do r:Destroy() end
	App.PlayerRows = {}
	for i, x in ipairs(list) do
		local p = x.P
		local card = U.Panel(App.PPlayers.Scroll, i, 10, 14)   -- (App.PP is the Profiles page)
		local head = U.Frame({ Parent = card, Size = UDim2.new(1, 0, 0, 52), LayoutOrder = 1 })
		local av = U.New("ImageLabel", {
			Parent = head, BackgroundColor3 = T.Raised, BackgroundTransparency = 0, BorderSizePixel = 0, Size = UDim2.fromOffset(40, 40),
			Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(p.UserId) .. "&w=150&h=150",
		})
		U.Corner(UDim.new(1, 0)).Parent = av
		local name = "<b>" .. U.Esc(p.DisplayName) .. "</b>"
		if p.Name ~= p.DisplayName then name = name .. '  <font color="' .. T.Hex(T.Muted) .. '">@' .. U.Esc(p.Name) .. "</font>" end
		U.Text({ Parent = head, Text = name, RichText = true, Font = T.Font, TextSize = 14, TextColor3 = T.Text, Position = UDim2.fromOffset(52, 2), Size = UDim2.new(1, -150, 0, 18) })
		local pl = x.Placed
		local sub
		if x.Loadout then
			sub = (pl.N > 0 and (U.Plural(pl.N, "tower") .. " on the map") or "No towers on the map") .. "  ·  loadout from " .. tostring(x.From)
		elseif x.Checking then
			sub = "Looking for their loadout..."
		elseif pl.N > 0 then
			sub = "The game doesn't share their loadout - showing the towers they've placed"
		else
			sub = "The game doesn't share their loadout - their towers show here once they place them"
		end
		U.Text({ Parent = head, Text = sub, Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, TextWrapped = true, Position = UDim2.fromOffset(52, 21), Size = UDim2.new(1, -150, 0, 30) })
		if p == LP then
			local you = U.Pill(head, "You", T.Accent)
			you.AnchorPoint = Vector2.new(1, 0.5)
			you.Position = UDim2.new(1, 0, 0.5, 0)
		end
		local names = x.Loadout or pl.Names
		if #names > 0 then
			local chips = U.Frame({ Parent = card, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 })
			local lay = U.List(Enum.FillDirection.Horizontal, 6)
			pcall(function() lay.Wraps = true end)
			lay.Parent = chips
			for j, n in ipairs(names) do
				local cnt = pl.ByKey[AR.Key(n)] or 0
				if App.ImgCan() and App.ImgKey(n) then
					App.TowerTile(chips, n, cnt, cnt > 0 or x.Loadout == nil, j)
				else
					App.TowerChip(chips, n, cnt, cnt > 0 or x.Loadout == nil, j)
				end
			end
		end
		table.insert(App.PlayerRows, card)
	end
end
App.PageUpdate.Players = function()
	local placed = App.PlacedBy()
	local list = {}
	for _, p in ipairs(S.Players:GetPlayers()) do
		local lo, from, first = AR.LoadoutOf(p)
		table.insert(list, { P = p, Loadout = lo, From = from, Checking = first, Placed = placed[p] or { N = 0, ByKey = {}, Names = {} } })
	end
	table.sort(list, function(a, b)
		if (a.P == LP) ~= (b.P == LP) then return a.P == LP end
		return string.lower(a.P.DisplayName) < string.lower(b.P.DisplayName)
	end)
	local parts = {}
	for _, x in ipairs(list) do
		table.insert(parts, x.P.UserId .. ":" .. x.P.DisplayName .. ":" .. table.concat(x.Loadout or {}, ",") .. ":" .. tostring(x.From) .. ":" .. tostring(x.Checking))
		for _, name in ipairs(x.Placed.Names) do table.insert(parts, name .. "=" .. x.Placed.ByKey[AR.Key(name)]) end
	end
	local sig = table.concat(parts, "|")
	if sig ~= App.PlayersSig then
		App.PlayersSig = sig
		App.RenderPlayers(list)
	end
end

-- leave the match for the lobby (press twice: a stray click shouldn't end a match)
function App.BackToLobby(btn)
	local now = os.clock()
	if not App.LobbyArm or now - App.LobbyArm > 3 then
		App.LobbyArm = now
		if btn then btn.Text = "Press again" end
		App.Flash("Press Go to lobby again to leave this match", T.Warn)
		task.delay(3, function()
			if App.LobbyArm == now then
				App.LobbyArm = nil
				if btn then btn.Text = "Go to lobby" end
			end
		end)
		return
	end
	App.LobbyArm = nil
	if Cfg.LoadAfterTeleport then pcall(App.QueueTeleport) end
	if not App.LobbyFailHooked then
		App.LobbyFailHooked = true
		pcall(function()
			On(S.TeleportService.TeleportInitFailed, function(player, _, msg)
				if player ~= LP or not App.LobbyLeaving then return end
				App.LobbyLeaving = false
				if App.LobbyBtn then App.LobbyBtn.Text = "Go to lobby" end
				App.Flash("Couldn't go to the lobby: " .. tostring(msg), T.Bad)
				Con.Log("WARN", "back to lobby failed: " .. tostring(msg))
			end)
		end)
	end
	local ok, err = pcall(function() S.TeleportService:Teleport(PLACE.Lobby, LP) end)
	if ok then
		App.LobbyLeaving = true
		if btn then btn.Text = "Leaving..." end
		App.Flash("Going back to the lobby...", T.Accent)
		Con.Log("INFO", "back to lobby")
	else
		if btn then btn.Text = "Go to lobby" end
		App.Flash("Couldn't go to the lobby: " .. tostring(err), T.Bad)
		Con.Log("WARN", "back to lobby: " .. tostring(err))
	end
end

--// ==========================================================
--// PAGE: THEME
--// ==========================================================
-- every gui Wspr draws into, for recolouring
function App.ThemeRoots()
	local roots = {}
	for _, g in ipairs(App.Guis) do if g then table.insert(roots, g) end end
	for _, t in pairs(App.Tags) do if t.Gui then table.insert(roots, t.Gui) end end
	return roots
end
-- switch theme and/or accent live (nil keeps the current one)
function App.ApplyLook(theme, accent)
	Theme.Recolor(function()
		if theme then Cfg.Theme = theme T.SetTheme(theme) end
		if accent then Cfg.Accent = accent T.SetAccent(accent) end
	end, App.ThemeRoots())
	Store.Save()
	Reg.Dirty = true
end
App.PT2 = App.ScrollPage("Theme", "Theme", "Pick a look. It changes straight away and is saved.")
do
	local sc = App.PT2.Scroll
	-- themes
	local box = U.Panel(sc, 1, 12)
	local _, nowSlot = U.Section(box, "Colour themes", 0, true)
	local now = U.Text({ Parent = nowSlot, Text = "", Font = T.Font, TextSize = 12, TextColor3 = T.Sub, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.new(1, 0, 1, 0) })
	U.Label(box, "Each theme comes with an accent that suits it. You can change the accent below.", 12, T.Sub, T.Regular, 1)
	local function newGrid(parent, order)
		local g = U.Frame({ Parent = parent, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order })
		U.New("UIGridLayout", { Parent = g, CellSize = UDim2.new(0.25, -8, 0, 118), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder })
		return g
	end
	local grid = newGrid(box, 2)
	local gbox = U.Panel(sc, 2, 12)
	U.Section(gbox, "Gradient themes", 0)
	U.Label(gbox, "The window fades from one colour to another, and the cards let it show through.", 12, T.Sub, T.Regular, 1)
	local ggrid = newGrid(gbox, 2)
	local cards = {}
	for i, th in ipairs(T.THEMES) do
		local acc = T.FindAccent(th.Accent)[2]
		-- a tiny Wspr window drawn in that theme's own colours
		local card = U.Text({ Class = "TextButton", Parent = th.Gradient and ggrid or grid, Text = "", BackgroundColor3 = th.Gradient and T.White or th.Bg, BackgroundTransparency = 0, LayoutOrder = i, ClipsDescendants = true })
		card:SetAttribute("WsprFixed", true)
		if th.Gradient then U.New("UIGradient", { Parent = card, Rotation = 35, Color = T.GlassSeq(th) }) end
		U.Corner(10).Parent = card
		local ring = U.Stroke(0.88, T.White, 1)
		ring.Parent = card
		local side = U.Frame({ Parent = card, BackgroundColor3 = th.Side, Size = UDim2.new(0.3, 0, 0, 84) })
		for n = 0, 3 do
			local bar = U.Frame({ Parent = side, BackgroundColor3 = n == 1 and acc or th.Muted, BackgroundTransparency = n == 1 and 0 or 0.4, Position = UDim2.fromOffset(8, 12 + n * 15), Size = UDim2.new(1, n == 1 and -12 or -18, 0, 5) })
			U.Corner(UDim.new(1, 0)).Parent = bar
		end
		local panel = U.Frame({ Parent = card, BackgroundColor3 = th.Card, BackgroundTransparency = th.Gradient and 0.25 or 0, Position = UDim2.new(0.3, 8, 0, 10), Size = UDim2.new(0.7, -16, 0, 64) })
		U.Corner(6).Parent = panel
		local l1 = U.Frame({ Parent = panel, BackgroundColor3 = th.Text, Position = UDim2.fromOffset(8, 10), Size = UDim2.new(0.6, 0, 0, 5) })
		U.Corner(UDim.new(1, 0)).Parent = l1
		local l2 = U.Frame({ Parent = panel, BackgroundColor3 = th.Sub, BackgroundTransparency = 0.3, Position = UDim2.fromOffset(8, 22), Size = UDim2.new(0.8, -8, 0, 4) })
		U.Corner(UDim.new(1, 0)).Parent = l2
		local btn = U.Frame({ Parent = panel, BackgroundColor3 = acc, Position = UDim2.new(0, 8, 1, -22), Size = UDim2.fromOffset(34, 14) })
		U.Corner(UDim.new(1, 0)).Parent = btn
		local sw = U.Frame({ Parent = panel, BackgroundColor3 = th.Raised, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 1, -22), Size = UDim2.fromOffset(24, 14) })
		U.Corner(UDim.new(1, 0)).Parent = sw
		local knob = U.Frame({ Parent = sw, BackgroundColor3 = th.Sub, Position = UDim2.fromOffset(2, 2), Size = UDim2.fromOffset(10, 10) })
		U.Corner(UDim.new(1, 0)).Parent = knob
		local foot = U.Frame({ Parent = card, BackgroundColor3 = th.Raised, BackgroundTransparency = th.Gradient and 0.15 or 0, Position = UDim2.fromOffset(0, 84), Size = UDim2.new(1, 0, 1, -84) })
		U.Text({ Parent = foot, Text = th.Name, Font = T.Bold, TextSize = 13, TextColor3 = th.Text, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -40, 1, 0) })
		local dot = U.Frame({ Parent = foot, BackgroundColor3 = acc, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(12, 12) })
		U.Corner(UDim.new(1, 0)).Parent = dot
		local inner = U.Frame({ Parent = dot, BackgroundColor3 = T.White, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(4, 4), Visible = false })
		U.Corner(UDim.new(1, 0)).Parent = inner
		cards[th.Name] = { Ring = ring, Inner = inner }
		card.MouseEnter:Connect(function() if T.ThemeName ~= th.Name then U.Look(ring, { Transparency = 0.6 }, true) end end)
		card.MouseLeave:Connect(function() if T.ThemeName ~= th.Name then U.Look(ring, { Transparency = 0.88 }, true) end end)
		card.MouseButton1Click:Connect(function()
			if T.ThemeName == th.Name and T.AccentName == th.Accent then return end
			App.ApplyLook(th.Name, th.Accent)
			App.Flash("Theme: " .. th.Name, T.Accent)
		end)
	end
	-- accents
	local abox = U.Panel(sc, 3, 12)
	U.Section(abox, "Accent colour", 0)
	U.Label(abox, "Used for switches, selections, buttons and highlights.", 12, T.Sub, T.Regular, 1)
	local row = U.Frame({ Parent = abox, Size = UDim2.new(1, 0, 0, 58), LayoutOrder = 2 })
	U.List(Enum.FillDirection.Horizontal, 6).Parent = row
	local swatches = {}
	for i, a in ipairs(T.ACCENTS) do
		local b = U.Text({ Class = "TextButton", Parent = row, Text = "", Size = UDim2.new(1 / #T.ACCENTS, -6, 1, 0), LayoutOrder = i })
		local chip = U.Frame({ Parent = b, BackgroundColor3 = a[2], AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 4), Size = UDim2.fromOffset(30, 30) })
		chip:SetAttribute("WsprFixed", true)
		U.Corner(UDim.new(1, 0)).Parent = chip
		local ring = U.Stroke(1, T.Text, 2)
		ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		ring.Parent = chip
		local name = U.Text({ Parent = b, Text = a[1], Font = T.Font, TextSize = 11, TextColor3 = T.Sub, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 0, 14) })
		swatches[a[1]] = { Ring = ring, Name = name }
		b.MouseEnter:Connect(function() if T.AccentName ~= a[1] then U.Look(ring, { Transparency = 0.6 }, true) end end)
		b.MouseLeave:Connect(function() if T.AccentName ~= a[1] then U.Look(ring, { Transparency = 1 }, true) end end)
		b.MouseButton1Click:Connect(function()
			if T.AccentName == a[1] then return end
			App.ApplyLook(nil, a[1])
			App.Flash("Accent colour: " .. a[1], T.Accent)
		end)
	end
	-- show which theme and accent are in use
	Theme.Paint(grid, function()
		for name, c in pairs(cards) do
			local on = name == T.ThemeName
			c.Ring.Color = on and T.Accent or T.White
			c.Ring.Thickness = on and 2 or 1
			c.Ring.Transparency = on and 0 or 0.88
			c.Inner.Visible = on
		end
		for name, s in pairs(swatches) do
			local on = name == T.AccentName
			s.Ring.Color = T.Text
			s.Ring.Transparency = on and 0 or 1
			s.Name.TextColor3 = on and T.Text or T.Sub
			s.Name.Font = on and T.Bold or T.Font
		end
		now.Text = T.ThemeName .. "  ·  " .. T.AccentName
	end)
end

--// ==========================================================
--// PROFILES: named match setups ("Voidmare", "Easy farm") you switch between in one click. A profile holds
--// what you set up for a match: upgrade groups, ability keys and rules, auto-replace choices, the automation
--// switches. Not the look, the window or anything Wspr learned (call formats stay shared). The active profile
--// is just your current settings: switching saves it first, then loads the other one.
--// ==========================================================
do
local Prof = {}
Prof.KEYS = { "UQGroups", "UpgradeQueue", "AbilityKeys", "AimRules", "AbilityOff", "AutoAbility", "ChainAbilities", "AbilityBar",
	"ARSkip", "ARMinCash", "AutoReplace", "ReUpgrade", "ReplaceSold", "AutoSkip", "SkipMode", "SkipWaves" }
Prof.MAX, Prof.NAME_MAX = 30, 24
Prof.CODE_PREFIX = "WSPRP1:"
function Prof.Copy(v)
	if type(v) ~= "table" then return v end
	local ok, res = pcall(function() return S.HttpService:JSONDecode(S.HttpService:JSONEncode(v)) end)
	return ok and res or table.clone(v)
end
function Prof.All()
	if type(Cfg.Profiles) ~= "table" then Cfg.Profiles = {} end
	return Cfg.Profiles
end
function Prof.Snap(from)
	from = from or Cfg
	local out = {}
	for _, k in ipairs(Prof.KEYS) do out[k] = Prof.Copy(from[k]) end
	return out
end
function Prof.Names()
	local seen, out = {}, {}
	for n in pairs(Prof.All()) do if not seen[n] then seen[n] = true table.insert(out, n) end end
	if not seen[Cfg.Profile] then table.insert(out, Cfg.Profile) end
	table.sort(out, function(a, b)
		if a == Cfg.Profile then return true elseif b == Cfg.Profile then return false end
		return string.lower(a) < string.lower(b)
	end)
	return out
end
function Prof.Data(name)
	if name == Cfg.Profile then return Prof.Snap() end
	return Prof.All()[name]
end
function Prof.CleanName(s)
	s = string.gsub(tostring(s or ""), "[%c]", "")
	s = string.gsub(s, "^%s*(.-)%s*$", "%1")
	return string.sub(s, 1, Prof.NAME_MAX)
end
function Prof.Has(name)
	for _, n in ipairs(Prof.Names()) do if string.lower(n) == string.lower(name) then return n end end
	return nil
end
function Prof.FreeName(base)
	base = Prof.CleanName(base)
	if base == "" then base = "Profile" end
	if not Prof.Has(base) then return base end
	for i = 2, 99 do
		local n = string.sub(base, 1, Prof.NAME_MAX - 3) .. " " .. i
		if not Prof.Has(n) then return n end
	end
	return nil
end
-- put a profile's values into the live settings. Only known keys with the right kind of value are taken
-- (a profile can come from a friend's code); a key the profile doesn't have keeps its current value
function Prof.Apply(data)
	if type(data) ~= "table" then return end
	for _, k in ipairs(Prof.KEYS) do
		local v = data[k]
		if v ~= nil and Store.Accept(k, v) then Cfg[k] = Prof.Copy(v) end
	end
	Store.Save()
	-- every screen that shows these settings draws again
	for _, k in ipairs(Prof.KEYS) do
		if type(Cfg[k]) == "boolean" then
			for _, set in ipairs(App.Switches[k] or {}) do pcall(set, Cfg[k]) end
		end
	end
	if Cfg.AutoReplace then pcall(Hash.InstallSpy) else
		for _, q in ipairs(AR.Queue) do q.Cancelled = true end
		AR.Queue = {}
	end
	if App.VSSetMode then pcall(App.VSSetMode, App.VS_LABEL[Cfg.SkipMode] or "Every wave") end
	if App.VSField then App.VSField.Text = Cfg.SkipWaves end
	VS.Done = {}
	UQ.GroupSkip = {}
	pcall(UQ.SyncGroups)
	App.ABSig, App.ABarSig, App.ARuleSig, App.ARChooseSig, App.LoadoutCountSig, App.UQGroupSig, App.SelSig = nil, nil, nil, nil, nil, nil, nil
	Reg.Dirty = true
end
function Prof.Switch(name)
	if name == Cfg.Profile then return true end
	local data = Prof.All()[name]
	if not data then return false, "no profile called " .. tostring(name) end
	Prof.All()[Cfg.Profile] = Prof.Snap()   -- keep what you had
	Prof.Apply(data)
	Cfg.Profile = name
	Store.Save()
	Con.Log("INFO", "profile: " .. name)
	return true
end
-- a new profile: a copy of what you have now, or Wspr's defaults. Switches to it
function Prof.New(name, blank)
	if #Prof.Names() >= Prof.MAX then return false, "that's the most profiles (" .. Prof.MAX .. ")" end
	name = Prof.CleanName(name)
	if name == "" then name = Prof.FreeName(blank and "New profile" or (Cfg.Profile .. " copy")) end
	if not name then return false, "pick another name" end
	if Prof.Has(name) then return false, "there's already a profile called " .. Prof.Has(name) end
	Prof.All()[name] = blank and Prof.Snap(DEFAULTS) or Prof.Snap()
	Prof.Switch(name)
	return true, name
end
function Prof.Delete(name)
	if name == Cfg.Profile then return false, "it's the one you're using: switch to another first" end
	if not Prof.All()[name] then return false, "not found" end
	Prof.All()[name] = nil
	Store.Save()
	return true
end
function Prof.Rename(old, new)
	new = Prof.CleanName(new)
	if new == "" then return false, "type the new name in the box first" end
	local taken = Prof.Has(new)
	if taken and taken ~= old then return false, "there's already a profile called " .. taken end
	if old == Cfg.Profile then
		Prof.All()[old] = nil
		Cfg.Profile = new
	else
		Prof.All()[new], Prof.All()[old] = Prof.All()[old], nil
	end
	Store.Save()
	return true, new
end
-- what's in it, short: "3 upgrade groups · 2 ability keys · 1 rule · auto-replace"
function Prof.Summary(d)
	if type(d) ~= "table" then return "empty" end
	local function count(t) local n = 0 if type(t) == "table" then for _ in pairs(t) do n += 1 end end return n end
	local bits = {}
	local g = count(d.UQGroups)
	if g > 0 then table.insert(bits, U.Plural(g, "upgrade group")) end
	local k = count(d.AbilityKeys)
	if k > 0 then table.insert(bits, U.Plural(k, "ability key")) end
	local r = 0
	if type(d.AimRules) == "table" then for _, x in pairs(d.AimRules) do if type(x) == "table" and x.On then r += 1 end end end
	if r > 0 then table.insert(bits, U.Plural(r, "ability rule")) end
	local on = {}
	if d.AutoReplace then table.insert(on, "auto-replace") end
	if d.AutoAbility then table.insert(on, "auto-ability") end
	if d.UpgradeQueue then table.insert(on, "upgrades") end
	if d.AutoSkip then table.insert(on, "auto skip") end
	if #on > 0 then table.insert(bits, table.concat(on, ", ") .. " on") end
	local off = count(d.ARSkip)
	if off > 0 then table.insert(bits, off .. " not replaced") end
	return #bits > 0 and table.concat(bits, "  ·  ") or "nothing set up"
end
-- share codes: "WSPRP1:" + base64 JSON. Importing keeps only profile keys with valid values
function Prof.Code(name)
	local d = Prof.Data(name)
	if not d then return nil end
	local ok, json = pcall(function() return S.HttpService:JSONEncode({ v = 1, n = name, d = d }) end)
	return ok and (Prof.CODE_PREFIX .. SR.B64(json)) or nil
end
function Prof.Import(code)
	code = tostring(code or "")
	local at = string.find(code, Prof.CODE_PREFIX, 1, true)
	if not at then return false, "that isn't a profile code (they start with " .. Prof.CODE_PREFIX .. ")" end
	local raw = SR.UnB64(string.sub(code, at + #Prof.CODE_PREFIX))
	local ok, data = false, nil
	if raw then ok, data = pcall(function() return S.HttpService:JSONDecode(raw) end) end
	if not ok or type(data) ~= "table" or type(data.d) ~= "table" then return false, "the code is damaged (was all of it copied?)" end
	if data.v ~= 1 then return false, "this code is from a newer Wspr - update Wspr first" end
	if #Prof.Names() >= Prof.MAX then return false, "that's the most profiles (" .. Prof.MAX .. ")" end
	local clean, any = {}, false
	for _, k in ipairs(Prof.KEYS) do
		local v = data.d[k]
		if v ~= nil and Store.Accept(k, v) then clean[k] = v any = true end
	end
	if not any then return false, "the code has no settings in it" end
	local name = Prof.FreeName(type(data.n) == "string" and data.n or "Shared")
	if not name then return false, "pick another name" end
	Prof.All()[name] = clean
	Store.Save()
	return true, name
end

--// ==========================================================
--// PAGE: PROFILES
--// ==========================================================
App.PP = App.ScrollPage("Profiles", "Profiles", "A setup per strategy: switch in one click.")
do
	local sc = App.PP.Scroll
	-- the one you're using, big
	local hero = U.Panel(sc, 1, 8)
	local top = U.Frame({ Parent = hero, Size = UDim2.new(1, 0, 0, 52), LayoutOrder = 1 })
	App.PPAvatar = U.Frame({ Parent = top, Size = UDim2.fromOffset(52, 52), BackgroundTransparency = 1 })
	U.Text({ Parent = top, Text = "USING NOW", Font = T.Bold, TextSize = 11, TextColor3 = T.Muted, Position = UDim2.fromOffset(66, 4), Size = UDim2.new(1, -66, 0, 14) })
	App.PPName = U.Text({ Parent = top, Text = "", Font = T.Black, TextSize = 22, TextColor3 = T.Text, Position = UDim2.fromOffset(66, 18), Size = UDim2.new(1, -66, 0, 28), TextTruncate = Enum.TextTruncate.AtEnd })
	App.PPSum = U.Text({ Parent = hero, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 2 })
	U.Text({ Parent = hero, Text = "Changes you make are kept in this profile. Switching saves it first, then loads the other one. A profile holds upgrade groups, ability keys and rules, which towers get replaced and their min money, and the automation switches. Not the theme, the window or what Wspr learned.",
		Font = T.Regular, TextSize = 12, TextColor3 = T.Muted, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 3 })
	-- new / rename
	local mk = U.Panel(sc, 2, 8)
	U.Section(mk, "New profile", 0)
	local row = U.Frame({ Parent = mk, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 1 })
	App.PPField = U.Field(row, "Name, e.g. Voidmare", 200, 1)
	App.PPField.Size = UDim2.new(1, -236, 0, 30)
	local btns = U.Frame({ Parent = row, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(228, 30) })
	U.List(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center).Parent = btns
	local function make(blank)
		local ok, res = Prof.New(App.PPField.Text, blank)
		if not ok then App.Flash("Couldn't make it: " .. tostring(res), T.Warn) return end
		App.PPField.Text = ""
		App.PPSig = nil
		App.PPPulse = os.clock()
		App.Flash("Now using " .. res .. (blank and " (a fresh start)" or " (a copy of your setup)"), T.Good)
		pcall(App.PageUpdate.Profiles)
	end
	U.Button(btns, "Copy of this", "primary", function() make(false) end, 110, 1)
	U.Button(btns, "Blank", nil, function() make(true) end, 70, 2)
	U.Button(btns, "Rename", "ghost", function()
		local ok, res = Prof.Rename(Cfg.Profile, App.PPField.Text)
		if not ok then App.Flash("Couldn't rename: " .. tostring(res), T.Warn) return end
		App.PPField.Text = ""
		App.PPSig = nil
		App.Flash("Renamed to " .. res, T.Good)
	end, 72, 3)
	U.Text({ Parent = mk, Text = "Copy of this starts from your current setup. Blank starts from Wspr's defaults. Rename renames the one you're using to the name in the box.",
		Font = T.Regular, TextSize = 12, TextColor3 = T.Muted, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 2 })
	-- the list
	local lp = U.Panel(sc, 3, 6)
	U.Section(lp, "Your profiles", 0)
	App.PPList = U.Frame({ Parent = lp, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1 })
	U.List(Enum.FillDirection.Vertical, 4).Parent = App.PPList
	local imp = U.Frame({ Parent = lp, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 2 })
	App.PPCode = U.Field(imp, "Paste a profile code from a friend", 200, 1)
	App.PPCode.Size = UDim2.new(1, -100, 0, 30)
	local ib = U.Button(imp, "Import", "primary", function()
		local code = App.PPCode.Text
		if string.gsub(code, "%s", "") == "" then App.Flash("Paste a profile code first", T.Warn) return end
		local ok, res = Prof.Import(code)
		if not ok then App.Flash("Couldn't import: " .. tostring(res), T.Warn) return end
		App.PPCode.Text = ""
		App.PPSig = nil
		App.Flash("Imported " .. res .. ". Press Use to switch to it.", T.Good)
	end, 90)
	U.Glow(ib, function() return T.Accent end, 12, 0.68)
	ib.AnchorPoint = Vector2.new(1, 0)
	ib.Position = UDim2.fromScale(1, 0)
	App.PPRows, App.PPSig = {}, nil
end
function App.PPRender(names)
	for _, r in ipairs(App.PPRows) do r:Destroy() end
	App.PPRows = {}
	for i, n in ipairs(names) do
		local active = n == Cfg.Profile
		local col = T.HashColor(n)
		local r = U.Frame({ Parent = App.PPList, BackgroundColor3 = active and col or T.Raised, BackgroundTransparency = active and 0.86 or 0.5, Size = UDim2.new(1, 0, 0, 52), LayoutOrder = i })
		U.Corner(10).Parent = r
		if active then U.Stroke(0.5, col, 1).Parent = r else U.HoverBorder(r) end
		U.Avatar(r, U.Initials(n), col, 32, { Position = UDim2.new(0, 10, 0.5, -16) })
		U.Text({ Parent = r, Text = n, Font = T.Bold, TextSize = 14, TextColor3 = T.Text, Position = UDim2.fromOffset(54, 8), Size = UDim2.new(1, -330, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd })
		U.Text({ Parent = r, Text = Prof.Summary(Prof.Data(n)), Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, Position = UDim2.fromOffset(54, 27), Size = UDim2.new(1, -330, 0, 15), TextTruncate = Enum.TextTruncate.AtEnd })
		local right = U.Frame({ Parent = r, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(270, 30) })
		U.List(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center).Parent = right
		if active then
			U.Pill(right, "In use", col, 1)
		else
			U.Button(right, "Use", "primary", function()
				local ok, why = Prof.Switch(n)
				if not ok then App.Flash("Couldn't switch: " .. tostring(why), T.Warn) return end
				App.PPSig = nil
				App.PPPulse = os.clock()
				App.Flash("Now using " .. n, T.Good)
				pcall(App.PageUpdate.Profiles)
			end, 64, 1)
		end
		U.Button(right, "Share", "ghost", function()
			local code = Prof.Code(n)
			if code then U.Copy(code) else App.Flash("Couldn't make a code", T.Warn) end
		end, 64, 2)
		if not active then
			U.Button(right, "Delete", "danger", function()
				-- a second press within 3s deletes: a profile can't be brought back
				if App.PPDel ~= n or os.clock() - (App.PPDelAt or 0) > 3 then
					App.PPDel, App.PPDelAt = n, os.clock()
					App.Flash("Press Delete again to delete " .. n .. " for good", T.Warn)
					return
				end
				App.PPDel = nil
				local ok, why = Prof.Delete(n)
				if not ok then App.Flash("Couldn't delete: " .. tostring(why), T.Warn) return end
				App.PPSig = nil
				App.Flash("Deleted " .. n, T.Sub)
			end, 70, 3)
		end
		table.insert(App.PPRows, r)
	end
end
App.PageUpdate.Profiles = function()
	local names = Prof.Names()
	local parts = { Cfg.Profile }
	for _, n in ipairs(names) do table.insert(parts, n .. "=" .. Prof.Summary(Prof.Data(n))) end
	local sig = table.concat(parts, "|")
	if sig ~= App.PPSig then
		App.PPSig = sig
		App.PPRender(names)
		for _, c in ipairs(App.PPAvatar:GetChildren()) do c:Destroy() end
		local av = U.Avatar(App.PPAvatar, U.Initials(Cfg.Profile), T.HashColor(Cfg.Profile), 52)
		-- a little pop when you've just switched
		if App.PPPulse and os.clock() - App.PPPulse < 1 then
			local sc = U.New("UIScale", { Parent = av, Scale = 0.6 })
			U.Tween(sc, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
		end
	end
	App.PPName.Text = Cfg.Profile
	App.PPName.TextColor3 = T.HashColor(Cfg.Profile)
	App.PPSum.Text = Prof.Summary(Prof.Snap())
end
end

--// ==========================================================
--// PAGE: SETTINGS
--// ==========================================================
App.PS = App.ScrollPage("Settings", "Settings", "Saved automatically.")
App.KeyBtns = {}
function App.KeyRow(parent, title, key, order)
	local _, slot = U.OptionRow(parent, title, nil, order, 140)
	local b = U.Button(slot, Cfg[key], nil, function(btn)
		if App.Binding and App.Binding.Btn == btn then
			App.Binding = nil
			btn.Text = Cfg[key]
			return
		end
		if App.Binding then pcall(function() App.Binding.Btn.Text = Cfg[App.Binding.Key] end) end
		App.Binding = { Key = key, Btn = btn, At = os.clock() }
		btn.Text = "Press a key..."
	end, 130)
	App.KeyBtns[key] = b
end
do
	local sc = App.PS.Scroll
	-- appearance
	local look = U.Panel(sc, 1, 10)
	U.Section(look, "Appearance", 0)
	local _, tslot = U.OptionRow(look, "Theme and colours", "Themes and the accent colour have their own tab now.", 1, 120)
	U.Button(tslot, "Open Theme", nil, function() App.Go("Theme") end, 110)
	U.Divider(look, 2)
	local _, sslot = U.OptionRow(look, "Interface size", "Bigger or smaller window. It always fits your screen.", 3, 220)
	local SIZES = { ["90%"] = 0.9, ["100%"] = 1, ["110%"] = 1.1, ["125%"] = 1.25 }
	local cur = "100%"
	for k, v in pairs(SIZES) do if math.abs(v - (tonumber(Cfg.UIScale) or 1)) < 0.01 then cur = k end end
	U.Segmented(sslot, { "90%", "100%", "110%", "125%" }, cur, function(v)
		Cfg.UIScale = SIZES[v] or 1
		Store.Save()
		App.Fit()
	end, 220)
	U.Divider(look, 4)
	App.OptionSwitch(look, "Tower pictures", "Each tower's picture instead of its letters, on Players, Loadout and Abilities. Downloaded once.", "TowerPics", 5, function()
		App.PlayersSig = nil
		pcall(App.RenderLoadout)
		App.ABSig = nil
	end)
	U.Divider(look, 6)
	App.OptionSwitch(look, "Larger minimise", "A bigger minimise button, and a click on the window's top bar minimises it.", "BigMinimize", 7, function() App.ApplyBigMin(true) end)

	local world = U.Panel(sc, 2, 10)
	U.Section(world, "In the world", 0)
	App.OptionSwitch(world, "Floating tags", "Hash, name and level above each of your towers.", "Tags", 1, function() App.Layout() end)
	U.Divider(world, 2)
	App.OptionSwitch(world, "Glow", "Colour each of your towers by its hash.", "Glow", 3)
	U.Divider(world, 4)
	App.OptionSwitch(world, "Status card", "A small card with the match and automation while the window is hidden.", "StatusHud", 5, function() pcall(App.UpdateHud) end)
	U.Divider(world, 6)
	App.OptionSwitch(world, "Notifications while hidden", "Pop-ups like \"Replaced EDJ\" even when the window is hidden.", "Toasts", 7)

	local keys = U.Panel(sc, 3, 10)
	U.Section(keys, "Keyboard", 0)
	App.KeyRow(keys, "Show / hide Wspr", "ToggleKey", 1)
	U.Divider(keys, 2)
	App.KeyRow(keys, "Quit Wspr", "UnloadKey", 3)
	U.Divider(keys, 4)
	App.KeyRow(keys, "Guide: skip / next step", "GuideKey", 5)
	U.Divider(keys, 6)
	local _, eslot = U.OptionRow(keys, "Cancel a pick, the camera or the inspector", nil, 7, 60)
	U.Pill(eslot, "Esc", T.Sub)

	if not Live.Lobby then
		local mt = U.Panel(sc, 0, 10)
		U.Section(mt, "This match", 0)
		local _, lslot = U.OptionRow(mt, "Back to the lobby", "Leave this match and go to the TDX lobby. Wspr starts again there.", 1, 140)
		App.LobbyBtn = U.Button(lslot, "Go to lobby", "danger", function(btn) App.BackToLobby(btn) end, 130)
	end

	local det = U.Panel(sc, 4, 10)
	U.Section(det, "Troubleshooting", 0)
	U.Text({ Parent = det, Text = "If towers are missing from the list, try these in order.", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 1 })
	local acts = U.Frame({ Parent = det, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 2 })
	U.List(Enum.FillDirection.Horizontal, 8).Parent = acts
	U.Button(acts, "Pick a tower", "primary", function() App.BeginPick() end, nil, 1)
	U.Button(acts, "Find tower list", nil, function() task.spawn(Hash.DeepScan) end, nil, 2)
	U.Button(acts, "Rescan folders", nil, function() D.Scan() Reg.Dirty = true App.Flash("Folders rescanned", T.Sub) end, nil, 3)
	U.Divider(det, 3)
	App.OptionSwitch(det, "Log tower remotes", "Writes every place / upgrade / sell call to the console and the report.", "SpyLog", 4)
	U.Divider(det, 5)
	App.OptionSwitch(det, "Start again after a teleport", "Wspr starts by itself in your next match, even if your executor's auto-execute doesn't run after a teleport.", "LoadAfterTeleport", 6,
		function() if Cfg.LoadAfterTeleport then pcall(App.QueueTeleport) end end)
	U.Divider(det, 7)
	App.OptionSwitch(det, "Open in the lobby", "Wspr opens a smaller window in the lobby, with auto join. Off: it only shows a notice there.", "LobbyWindow", 8)

	local reset = U.Panel(sc, 5, 10)
	U.Section(reset, "Reset", 0)
	local racts = U.Frame({ Parent = reset, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 1 })
	U.List(Enum.FillDirection.Horizontal, 8).Parent = racts
	U.Button(racts, "Centre the window", nil, function()
		App.Holder.Position = UDim2.fromScale(0.5, 0.5)
		Cfg.WinPos = false
		Cfg.HudPos = false
		Cfg.MiniHudPos = false
		App.HudCard.Position = UDim2.fromOffset(16, 72)
		if App.Minimized then local x, y = App.MiniHudHome() App.HudBar.Position = UDim2.fromOffset(x, y) end
		Store.Save()
		App.Flash("Window and status card moved back", T.Sub)
	end, nil, 1)
	App.ResetArmed = 0
	U.Button(racts, "Reset all settings", "danger", function()
		if os.clock() - App.ResetArmed > 3 then
			App.ResetArmed = os.clock()
			App.Flash("Click again to reset every setting (the placement format is kept)", T.Warn)
			return
		end
		App.ResetArmed = 0
		local keep = Cfg.PlaceFormat
		for k, v in pairs(DEFAULTS) do Cfg[k] = type(v) == "table" and table.clone(v) or v end
		Cfg.PlaceFormat = keep
		Cfg.Page = "Settings"
		Store.Save()
		Store.Flush()
		App.Flash("Settings reset - reloading the look", T.Good)
		task.defer(App.Rebuild)
	end, nil, 2)

	-- developer mode: the Teach page and the teach buttons
	local dev = U.Panel(sc, 6, 10)
	U.Section(dev, "Developer", 0, nil, "Teaching shows Wspr how the game does something (a new mode, the speed gamepass, an aimed ability). What Wspr already knows keeps working with this off.")
	App.OptionSwitch(dev, "Developer mode", "Shows the Teach page and the Teach / Relearn buttons.", "DevMode", 1, function() App.DevApply() end)
	local _, oslot = U.OptionRow(dev, "Teach Wspr", "Game modes, game speed, aimed abilities and more.", 2, 120)
	App.DevOpen = U.Button(oslot, "Open Teach", "primary", function() App.Go("Teach") end, 110)
	App.DevRow = oslot.Parent
	App.DevRow.Visible = Cfg.DevMode and true or false
end
function App.DevApply()
	App.DevRow.Visible = Cfg.DevMode and true or false
	App.AJSig, App.ARuleSig = nil, nil
	if Cfg.DevMode then
		App.Flash("Developer mode is on: Teach is under Settings, and the teach buttons are back", T.Accent)
	else
		if Cfg.Page == "Teach" then App.Go("Settings") end
		App.Flash("Developer mode is off: teach buttons are hidden", T.Sub)
	end
end

--// ==========================================================
--// PAGE: ABOUT
--// ==========================================================
App.PAb = App.ScrollPage("About", "About", "")
do
	local sc = App.PAb.Scroll
	local hero = U.Card(sc, 1, { Size = UDim2.new(1, 0, 0, 120), AutomaticSize = Enum.AutomaticSize.None })
	local g = U.New("UIGradient", { Rotation = 0, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.82), NumberSequenceKeypoint.new(1, 1) }), Parent = hero })
	Theme.Bind(g, "Color", function() return ColorSequence.new(T.Accent, T.Card) end)
	U.Logo(hero, 64, { Position = UDim2.new(0, 24, 0.5, -32) })
	U.Text({ Parent = hero, Text = "Wspr", Font = T.Black, TextSize = 26, TextColor3 = T.Text, Position = UDim2.fromOffset(104, 26), Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.X })
	U.Text({ Parent = hero, Text = "Version " .. VERSION, Font = T.Font, TextSize = 13, TextColor3 = T.Sub, Position = UDim2.fromOffset(104, 58), Size = UDim2.new(1, -120, 0, 16) })
	U.Text({ Parent = hero, Text = "Tower HUD and automation for Tower Defense X", Font = T.Regular, TextSize = 13, TextColor3 = T.Muted, Position = UDim2.fromOffset(104, 78), Size = UDim2.new(1, -120, 0, 16) })

	local caps = U.Panel(sc, 2, 10)
	U.Section(caps, "This executor", 0)
	local chips = U.Frame({ Parent = caps, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1 })
	local lay = U.List(Enum.FillDirection.Horizontal, 8)
	pcall(function() lay.Wraps = true end)
	lay.Parent = chips
	local function cap(name, ok, order) U.Chip(chips, name .. (ok and "" or "  ·  missing"), ok and T.Good or T.Bad, order) end
	cap("Remote hook", typeof(hookmetamethod) == "function", 1)
	cap("Memory scan", typeof(getgc) == "function", 2)
	cap("Clipboard", typeof(setclipboard) == "function" or typeof(toclipboard) == "function", 3)
	cap("Settings file", Store.Can, 4)
	local exec = "unknown"
	pcall(function()
		if typeof(identifyexecutor) == "function" then
			local n, v = identifyexecutor()
			exec = tostring(n) .. (v and (" " .. tostring(v)) or "")
		end
	end)
	App.AboutExec = U.KV(caps, "Executor", exec, 2)

	local help = U.Panel(sc, 3, 10)
	U.Section(help, "Something not working?", 0)
	U.Text({ Parent = help, Text = "Copy a report of everything Wspr sees and send it in. It has no account details.", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 1 })
	local row = U.Frame({ Parent = help, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 2 })
	U.List(Enum.FillDirection.Horizontal, 8).Parent = row
	U.Button(row, "Copy report", "primary", function() App.Report() end, nil, 1)

	local perf = U.Panel(sc, 4, 2)
	U.Section(perf, "Performance  ·  last minute", 0)
	App.AboutPerf = {
		Frame = U.Mono((U.KV(perf, "Wspr's work per frame", "measuring...", 1))),
		Share = U.Mono((U.KV(perf, "Share of a 60 FPS frame", "", 2))),
		Worst = U.Mono((U.KV(perf, "Slowest moment", "", 3))),
		Sent = U.Mono((U.KV(perf, "Requests sent to the game", "", 4))),
	}
	U.Text({ Parent = perf, Text = "Requests are placements, upgrades and abilities. Wspr sends nothing else. Glow on many towers costs some FPS while the window is open; hiding the window turns it off.",
		Font = T.Regular, TextSize = 12, TextColor3 = T.Muted, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 5 })

	local keys = U.Panel(sc, 5, 2)
	U.Section(keys, "Shortcuts", 0)
	App.AboutKeys = {
		Toggle = U.KV(keys, "Show / hide", Cfg.ToggleKey, 1),
		Quit = U.KV(keys, "Quit", Cfg.UnloadKey, 2),
	}
	U.KV(keys, "Cancel / close", "Esc", 3)
end
App.PageUpdate.About = function()
	local p = Perf.Summary()
	if p.Secs < 2 then return end
	local share = p.PerFrame / (1000 / 60) * 100
	local col = share < 3 and T.Good or (share < 10 and T.Warn or T.Bad)
	App.AboutPerf.Frame.Text = string.format("%.2f ms", p.PerFrame)
	App.AboutPerf.Share.Text = string.format("%.1f%%", share)
	App.AboutPerf.Share.TextColor3 = col
	App.AboutPerf.Worst.Text = string.format("%.1f ms", p.Worst)
	App.AboutPerf.Sent.Text = p.Sent == 0 and "none" or (p.Sent .. (p.Sent == 1 and " request" or " requests"))
end

--// ==========================================================
--// NOTIFICATIONS (stacked, top-right; also while the window is hidden if you want)
--// ==========================================================
App.ToastHolder = U.Frame({ Parent = App.ToastGui, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 16), Size = UDim2.new(0, 330, 1, -32) })
App.ToastList = {}
App.TOAST_H, App.TOAST_GAP = 62, 8
function App.Restack()
	local y = 0
	for _, t in ipairs(App.ToastList) do
		U.Tween(t.F, 0.3, { Position = UDim2.fromOffset(0, y) })
		y += (t.H or App.TOAST_H) + App.TOAST_GAP
	end
end
function App.DropToast(t)
	local i = table.find(App.ToastList, t)
	if not i then return end
	table.remove(App.ToastList, i)
	U.Tween(t.F, 0.3, { Position = UDim2.fromOffset(360, t.F.Position.Y.Offset) })
	task.delay(0.32, function() pcall(function() t.F:Destroy() end) end)
	App.Restack()
end
function App.Flash(text, col)
	if not Live.Alive or not App.ToastHolder or not App.ToastHolder.Parent then return end
	if not App.Visible and not Cfg.Toasts then return end
	col = col or T.Accent
	text = tostring(text)
	-- the same message twice in a row: refresh it instead of stacking a copy
	local top = App.ToastList[1]
	if top and top.Text == text then
		top.Token += 1
		local tok = top.Token
		top.Bar.Size = UDim2.fromScale(1, 0)
		U.Tween(top.Bar, top.Dur or 3.6, { Size = UDim2.new(0, 0, 0, 2) }, Enum.EasingStyle.Linear)
		task.delay(top.Dur or 3.6, function() if top.Token == tok then App.DropToast(top) end end)
		return
	end
	-- as tall as the whole message (never cut off), and a long one stays up longer (up to 12s)
	local holderW = App.ToastHolder.AbsoluteSize.X > 0 and App.ToastHolder.AbsoluteSize.X or 330
	local textH = math.max(16, U.TextHeight(text, 12, T.Regular, holderW - 68))
	local H = math.max(App.TOAST_H, 28 + textH + 12)
	local dur = math.clamp(3.6 + #text / 30, 3.6, 12)
	local f = U.Frame({ Parent = App.ToastHolder, BackgroundColor3 = T.Card, BackgroundTransparency = 0.04, Size = UDim2.new(1, 0, 0, H), Position = UDim2.fromOffset(360, 0), ClipsDescendants = true })
	U.Corner(12).Parent = f
	U.Stroke(0.88).Parent = f
	local ring = U.Frame({ Parent = f, BackgroundColor3 = col, BackgroundTransparency = 0.82, Position = UDim2.new(0, 14, 0.5, -14), Size = UDim2.fromOffset(28, 28) })
	U.Corner(UDim.new(1, 0)).Parent = ring
	local dot = U.Frame({ Parent = ring, BackgroundColor3 = col, BackgroundTransparency = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(10, 10) })
	U.Corner(UDim.new(1, 0)).Parent = dot
	U.Text({ Parent = f, Text = "Wspr", Font = T.Bold, TextSize = 13, TextColor3 = T.Text, Position = UDim2.fromOffset(54, 10), Size = UDim2.new(1, -110, 0, 16) })
	U.Text({ Parent = f, Text = os.date("%H:%M"), Font = T.Regular, TextSize = 11, TextColor3 = T.Muted, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 11), Size = UDim2.fromOffset(50, 14) })
	U.Text({ Parent = f, Text = text, Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(54, 28), Size = UDim2.new(1, -68, 0, textH + 2) })
	local bar = U.Frame({ Parent = f, BackgroundColor3 = col, BackgroundTransparency = 0.3, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 2) })
	local t = { F = f, Text = text, Bar = bar, Token = 1, H = H, Dur = dur }
	table.insert(App.ToastList, 1, t)
	while #App.ToastList > 4 do App.DropToast(App.ToastList[#App.ToastList]) end
	App.Restack()
	U.Tween(bar, dur, { Size = UDim2.new(0, 0, 0, 2) }, Enum.EasingStyle.Linear)
	task.delay(dur, function() if t.Token == 1 then App.DropToast(t) end end)
end

--// ==========================================================
--// MINIMISE -> a one-row bar (wave, cash, what's running, two quick switches). Drag it anywhere;
--// click it (or its expand button, or the show / hide key) to open the window again
--// ==========================================================
App.MINI_W, App.MINI_H = 420, 38
App.HudBar = U.Frame({ Parent = App.Root, BackgroundColor3 = T.White, BackgroundTransparency = 0.08, Size = UDim2.fromOffset(App.MINI_W, App.MINI_H), Visible = false, ZIndex = 20 })
App.HudBar:SetAttribute("WsprFixed", true)
U.Corner(UDim.new(0, App.MINI_H / 2)).Parent = App.HudBar   -- a pill, and a rounded card when long text makes it taller
U.Hairline(App.HudBar)
App.HudBarScale = U.New("UIScale", { Parent = App.HudBar, Scale = 1 })
do
	local g = U.New("UIGradient", { Parent = App.HudBar, Rotation = 90 })
	Theme.Bind(g, "Color", function() return T.GlassSeq() end)
	Theme.Bind(g, "Rotation", function() return T.BarAngle or 90 end)
	-- the whole bar is the handle (the buttons on it sit above)
	App.HudBarGrip = U.Text({ Class = "TextButton", Parent = App.HudBar, Text = "", Size = UDim2.fromScale(1, 1), ZIndex = 21 })
	U.Logo(App.HudBar, 22, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 9, 0.5, 0) })
	local RIGHT = 6 + 72 + 6 + 72 + 6 + 26 + 8
	App.HudBarText = U.Text({ Parent = App.HudBar, Text = "", RichText = true, Font = T.Mono, TextSize = 12, TextColor3 = T.Text, Position = UDim2.fromOffset(40, 0), Size = UDim2.new(1, -40 - RIGHT, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd })
	App.HudRight = RIGHT
	local right = U.Frame({ Parent = App.HudBar, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), Size = UDim2.fromOffset(RIGHT - 6, 26), ZIndex = 22 })
	U.List(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center).Parent = right
	-- a status pill you click to switch the feature on / off (in step with every other switch for it)
	local function pill(key, label, order)
		local b = U.Text({ Class = "TextButton", Parent = right, Text = "", BackgroundColor3 = T.Raised, BackgroundTransparency = 0.4, Size = UDim2.fromOffset(72, 22), LayoutOrder = order, ZIndex = 22 })
		U.Corner(UDim.new(1, 0)).Parent = b
		local st = U.Stroke(0.9, T.White, 1)
		st.Parent = b
		local dot = U.Frame({ Parent = b, BackgroundColor3 = T.Muted, BackgroundTransparency = 0, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 9, 0.5, 0), Size = UDim2.fromOffset(6, 6), ZIndex = 23 })
		U.Corner(UDim.new(1, 0)).Parent = dot
		local t = U.Mono(U.Text({ Parent = b, Text = label, Font = T.Bold, TextSize = 10, TextColor3 = T.Muted, Position = UDim2.fromOffset(20, 0), Size = UDim2.new(1, -24, 1, 0), ZIndex = 23 }), true)
		local on = Cfg[key] and true or false
		local hover = false
		-- on, the pill itself lights up: an accent fill and a border that slowly breathes
		local breath
		local function breathe(want)
			if want and not breath then
				st.Transparency = 0
				local ok, tw = pcall(function()
					return S.TweenService:Create(st, TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = 0.55 })
				end)
				if ok and tw then breath = tw tw:Play() end
			elseif not want and breath then
				breath:Cancel()
				breath = nil
			end
		end
		local function paint(animate)
			local q, o = Enum.EasingStyle.Quint, Enum.EasingDirection.Out
			local tt = animate and 0.16 or 0
			U.Tween(b, tt, { BackgroundColor3 = on and T.Accent or T.Raised, BackgroundTransparency = on and (hover and 0.3 or 0.42) or (hover and 0.25 or 0.4) }, q, o)
			st.Color = on and T.AccentHi or T.White
			breathe(on)
			if not on then U.Tween(st, tt, { Transparency = 0.9 }, q, o) end
			U.Tween(dot, tt, { BackgroundColor3 = on and T.White or T.Muted }, q, o)
			U.Tween(t, tt, { TextColor3 = on and T.White or (hover and T.Text or T.Muted) }, q, o)
		end
		Theme.Paint(b, function() paint(false) end)
		App.BindSwitch(key, function(v) v = v and true or false if v ~= on then on = v paint(true) end end)
		b.MouseEnter:Connect(function() hover = true paint(true) end)
		b.MouseLeave:Connect(function() hover = false paint(true) end)
		b.MouseButton1Click:Connect(function() App.SetOption(key, not Cfg[key]) end)
		return b
	end
	App.HudPills = { pill("AutoReplace", "REPLACE", 1), pill("AutoAbility", "ABILITY", 2) }
	-- while teaching auto join: Skip step and Cancel
	local function action(label, kind, order, w, cb)
		local b = U.Text({ Class = "TextButton", Parent = right, Text = "", BackgroundColor3 = kind == "danger" and T.Bad or T.Raised, BackgroundTransparency = kind == "danger" and 0.8 or 0.4, Size = UDim2.fromOffset(w, 22), LayoutOrder = order, ZIndex = 22, Visible = false })
		U.Corner(UDim.new(1, 0)).Parent = b
		local st = U.Stroke(kind == "danger" and 0.5 or 0.9, kind == "danger" and T.Bad or T.White, 1)
		st.Parent = b
		local t = U.Mono(U.Text({ Parent = b, Text = label, Font = T.Bold, TextSize = 10, TextColor3 = kind == "danger" and T.Bad or T.Text, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 23 }), true)
		b.MouseEnter:Connect(function() U.Tween(b, 0.15, { BackgroundTransparency = kind == "danger" and 0.65 or 0.2 }) end)
		b.MouseLeave:Connect(function() U.Tween(b, 0.15, { BackgroundTransparency = kind == "danger" and 0.8 or 0.4 }) end)
		b.MouseButton1Click:Connect(function() U.Safe("bar " .. label, cb) end)
		return b
	end
	App.HudTeach = {
		action("SKIP STEP", "ghost", 1, 76, function()
			if App.MV.Teaching then App.MV.SkipStage() pcall(App.UpdateMiniHud) return end
			if AJ.Teaching and AJ.Teaching.Guided then AJ.SkipStage() pcall(App.UpdateMiniHud) end
		end),
		action("CANCEL", "danger", 2, 66, function()
			if App.EQ.OpenTeaching then App.EQ.EndOpenTeach("Teaching cancelled") return end
			if App.MV.Teaching then App.MV.CancelTeach() return end
			if AJ.Teaching then App.AJCancelTeach() else App.AJCancelJoin() end
		end),
	}
	-- expand: back to the full window
	local ex = U.Text({ Class = "TextButton", Parent = right, Text = "", BackgroundColor3 = T.White, BackgroundTransparency = 1, Size = UDim2.fromOffset(26, 26), LayoutOrder = 3, ZIndex = 22 })
	U.Corner(UDim.new(1, 0)).Parent = ex
	local setIcon = App.WinIcon("max", ex)
	setIcon(T.Sub)
	ex.MouseEnter:Connect(function() U.Tween(ex, 0.15, { BackgroundTransparency = 0.9 }) setIcon(T.Text) end)
	ex.MouseLeave:Connect(function() U.Tween(ex, 0.15, { BackgroundTransparency = 1 }) setIcon(T.Sub) end)
	ex.MouseButton1Click:Connect(function() App.Restore() end)
	-- the bar's border brightens under the mouse
	App.HudBarGrip.MouseEnter:Connect(function() local s = App.HudBar:FindFirstChildOfClass("UIStroke") if s then U.Tween(s, 0.15, { Transparency = U.HAIR_HOT }) end end)
	App.HudBarGrip.MouseLeave:Connect(function() local s = App.HudBar:FindFirstChildOfClass("UIStroke") if s then U.Tween(s, 0.2, { Transparency = U.HAIR }) end end)
end
-- where the bar goes: where you left it, else the top middle of the screen (always on screen)
function App.MiniHudHome()
	local vp = App.Root.AbsoluteSize
	if vp.X <= 0 then local cam = workspace.CurrentCamera vp = cam and cam.ViewportSize or Vector2.new(1280, 720) end
	local w = App.HudBar.Size.X.Offset
	local x, y = (vp.X - w) / 2, 12
	local sp = Cfg.MiniHudPos
	if type(sp) == "table" and type(sp[1]) == "number" and type(sp[2]) == "number" then x, y = sp[1], sp[2] end
	return math.clamp(x, 0, math.max(0, vp.X - w)), math.clamp(y, 0, math.max(0, vp.Y - App.HudBar.Size.Y.Offset))
end
-- a glass shape that flies from one rectangle to another (the window into the bar, and back). At the end
-- it fades away over what it turned into, so the swap doesn't pop
function App.Morph(fromPos, fromSize, toPos, toSize, fromR, toR, t, arrive)
	local gh = U.Frame({ Parent = App.Root, BackgroundColor3 = T.GlassBottom or T.Card, BackgroundTransparency = 0.04, Position = UDim2.fromOffset(fromPos.X, fromPos.Y), Size = UDim2.fromOffset(fromSize.X, fromSize.Y), ZIndex = 30 })
	gh:SetAttribute("WsprFixed", true)
	local c = U.New("UICorner", { Parent = gh, CornerRadius = UDim.new(0, fromR) })
	local st = U.Stroke(0.85, T.White, 1)
	st.Parent = gh
	local q, o = Enum.EasingStyle.Quint, Enum.EasingDirection.Out
	U.Tween(gh, t, { Position = UDim2.fromOffset(toPos.X, toPos.Y), Size = UDim2.fromOffset(toSize.X, toSize.Y) }, q, o)
	U.Tween(c, t, { CornerRadius = UDim.new(0, toR) }, q, o)
	task.delay(t * 0.85, function()
		if arrive then U.Safe("morph", arrive) end
		U.Tween(gh, 0.18, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		U.Tween(st, 0.18, { Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		task.delay(0.2, function() gh:Destroy() end)
	end)
end
-- where the window sits on screen (its saved place and size), in pixels
function App.WindowRect()
	local vp, p, sc = App.Root.AbsoluteSize, App.Holder.Position, App.Scale.Scale
	local w, h = App.Holder.Size.X.Offset * sc, App.Holder.Size.Y.Offset * sc
	local cx, cy = vp.X * p.X.Scale + p.X.Offset, vp.Y * p.Y.Scale + p.Y.Offset
	return Vector2.new(cx - w / 2, cy - h / 2), Vector2.new(w, h)
end
function App.Minimize()
	if App.Minimized then return end
	U.TipHide(true)
	local ap, as = App.WindowRect()
	if App.Holder.Visible and App.Holder.AbsoluteSize.X > 0 then ap, as = App.Holder.AbsolutePosition, App.Holder.AbsoluteSize end
	App.Minimized = true
	App.Holder.Visible = false
	pcall(App.UpdateMiniHud, true)   -- the right width first (it's wider while teaching auto join)
	local x, y = App.MiniHudHome()
	App.HudBar.Position = UDim2.fromOffset(x, y)
	App.Morph(ap, as, Vector2.new(x, y), Vector2.new(App.HudBar.Size.X.Offset, App.HudBar.Size.Y.Offset), U.RADIUS.Window, App.MINI_H / 2, 0.36, function()
		if not App.Minimized then return end
		App.HudBar.Visible = true
		App.HudBarScale.Scale = 0.97
		U.Tween(App.HudBarScale, 0.22, { Scale = 1 }, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		pcall(App.UpdateHud)
	end)
end
function App.Restore()
	if not App.Minimized then return end
	if App.JoinMin then App.JoinWasOpened = true end
	App.JoinMin = nil
	App.Minimized = false
	App.MiniDrag = nil
	local bp, bs = App.HudBar.AbsolutePosition, App.HudBar.AbsoluteSize
	local wasBar = App.HudBar.Visible and bs.X > 0
	App.HudBar.Visible = false
	local function open()
		if App.Minimized then return end
		pcall(App.UpdateHud)
		App.Holder.Visible = true
		if App.RowsStale then pcall(App.Sync) end
		App.Scale.Scale = (App.BaseScale or 1) * 0.97
		U.Tween(App.Scale, 0.26, { Scale = App.BaseScale or 1 }, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	end
	if not wasBar then open() return end
	local wp, ws = App.WindowRect()
	App.Morph(bp, bs, wp, ws, App.MINI_H / 2, U.RADIUS.Window, 0.36, open)
end
function App.ClampMiniHud(ease)
	if not App.HudBar or App.MiniDrag then return end   -- not while you're dragging it
	local vp = App.Root.AbsoluteSize
	if vp.X <= 0 then return end
	local p, w = App.HudBar.Position, App.HudBar.Size.X.Offset
	local to = UDim2.fromOffset(math.clamp(p.X.Offset, 0, math.max(0, vp.X - w)), math.clamp(p.Y.Offset, 0, math.max(0, vp.Y - App.HudBar.Size.Y.Offset)))
	if to == p then return end
	if ease then U.Tween(App.HudBar, 0.22, { Position = to }, Enum.EasingStyle.Quint, Enum.EasingDirection.Out) else App.HudBar.Position = to end
end
App.Root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() if App.Minimized then App.ClampMiniHud() end end)
-- drag: it follows the pointer with a short glide and lifts a little while held. A press that doesn't
-- move is a click: it opens the window
-- (held anywhere on the bar: its text and its empty space too; the buttons on it still click)
function App.MiniDragEnd()
	local d = App.MiniDrag
	App.MiniDrag = nil
	if not d then return end
	if not d.Moved then App.Restore() return end
	U.Tween(App.HudBarScale, 0.2, { Scale = 1 }, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	-- settle where the pointer let go (kept on screen), and remember it
	local vp = App.Root.AbsoluteSize
	local p, w = d.Target or App.HudBar.Position, App.HudBar.Size.X.Offset
	local x, y = math.clamp(p.X.Offset, 0, math.max(0, vp.X - w)), math.clamp(p.Y.Offset, 0, math.max(0, vp.Y - App.HudBar.Size.Y.Offset))
	U.Tween(App.HudBar, 0.2, { Position = UDim2.fromOffset(x, y) }, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	Cfg.MiniHudPos = { x, y }
	Store.Save()
end
function App.MiniDragBegin(input)
	if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
	if App.MiniDrag then return end
	local from = Vector2.new(input.Position.X, input.Position.Y)
	App.MiniDrag = { From = from, Pos = App.HudBar.Position, Moved = false }
	local c
	c = input.Changed:Connect(function()
		if input.UserInputState ~= Enum.UserInputState.End then return end
		c:Disconnect()
		App.MiniDragEnd()
	end)
end
App.HudBarGrip.InputBegan:Connect(App.MiniDragBegin)
App.HudBarText.InputBegan:Connect(App.MiniDragBegin)
-- the release, however it comes (some inputs never report their own end)
On(S.UserInputService.InputEnded, function(input)
	if App.MiniDrag and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then App.MiniDragEnd() end
end)
On(S.UserInputService.InputChanged, function(input)
	local d = App.MiniDrag
	if not d or (input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch) then return end
	local delta = Vector2.new(input.Position.X, input.Position.Y) - d.From
	if not d.Moved then
		if delta.Magnitude < 4 then return end
		d.Moved = true
		U.Tween(App.HudBarScale, 0.18, { Scale = 1.03 }, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	end
	d.Target = UDim2.fromOffset(d.Pos.X.Offset + delta.X, d.Pos.Y.Offset + delta.Y)
	U.Tween(App.HudBar, 0.08, { Position = d.Target }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
end)
-- the bar's readout: wave and cash, then what's running (recording, a replay, auto join in the lobby).
-- While auto join is being taught it's wider and shows the step to do
function App.UpdateMiniHud(force)
	if not (force or App.HudBar.Visible) then return end
	local d = App.Data
	local function col(c) return '<font color="' .. T.Hex(c) .. '">' end
	local mute = col(T.Muted)
	local parts = {}
	if Live.Lobby then
		table.insert(parts, "<b>LOBBY</b>")
	else
		table.insert(parts, mute .. "W</font> <b>" .. (d.Wave ~= nil and tostring(d.Wave) or "–") .. "</b>")
		table.insert(parts, mute .. "$</font><b>" .. (d.Cash ~= nil and U.Short(d.Cash) or "–") .. "</b>")
	end
	local P = SR.Play
	local state
	if not Live.Lobby and App.MV.Teaching then
		state = col(T.Accent) .. U.Esc(App.MV.Why or "") .. "</font>"
	elseif not Live.Lobby and App.MV.Up and not App.MV.Done and App.MV.Why then
		state = col(T.Accent) .. "<b>MAP</b> " .. U.Esc(App.MV.Why) .. "</font>"
	elseif not Live.Lobby and App.End.SeenAt and App.End.Why then
		state = col(T.Accent) .. "<b>OVER</b> " .. U.Esc(App.End.Why) .. "</font>"
	elseif SR.Recording and SR.Rec then
		state = col(T.Bad) .. "● REC " .. #SR.Rec.Steps .. "</font>"
	elseif SR.Playing() and P and P.Rec then
		local n = #P.Rec.Steps
		state = col(P.State == "paused" and T.Warn or T.Good) .. (P.State == "paused" and "PAUSED " or "PLAY ") .. math.min(P.I or 0, n) .. "/" .. n .. "</font>"
	elseif Live.Lobby then
		if App.EQ.OpenTeaching then
			local t = App.EQ.OpenTeaching
			local left = math.max(0, math.ceil(60 - (os.clock() - t.Started)))
			state = col(T.Accent) .. "<b>TEACH THE INVENTORY BUTTON</b></font>  " .. U.Esc(t.Id and "Got your click - waiting for the inventory to open..."
				or ((t.Note and (t.Note .. " ") or "") .. "Click your loadout (the tower slots on your screen) or whatever opens the inventory. Wspr saves it once the inventory opens, then you can close it.")) .. mute .. "  (" .. left .. "s left)</font>"
		elseif App.EQ.Busy then
			state = col(T.Accent) .. "<b>EQUIP</b> " .. U.Esc(App.EQ.Why or "checking your towers") .. "</font>"
		elseif AJ.Teaching and AJ.Why and AJ.Why ~= "" then
			state = col(T.Accent) .. U.Esc(AJ.Why) .. "</font>"
		elseif App.Joining() then
			state = col(T.Accent) .. "<b>JOINING</b> " .. U.Esc(AJ.SentLabel or "") .. "</font>" .. mute .. "  ·  </font>" .. U.Esc(AJ.Doing or AJ.Why or "")
		else
			state = Cfg.AutoJoin and (col(T.Good) .. "JOIN ON</font>") or (mute .. "JOIN OFF</font>")
		end
	elseif Cfg.AutoPlay then
		state = mute .. "AUTO-PLAY</font>"
	end
	if state then table.insert(parts, state) end
	App.HudBarText.Text = table.concat(parts, mute .. "  ·  </font>")
	-- teaching: Skip step and Cancel instead of the two switches. Joining: Cancel
	local mvTeach = App.MV.Teaching ~= nil
	local eqTeach = App.EQ.OpenTeaching ~= nil
	local teaching = AJ.Teaching ~= nil or mvTeach or eqTeach
	local joining = not teaching and App.Joining()
	if App.HudPills then for _, b in ipairs(App.HudPills) do b.Visible = not (teaching or joining) end end
	if App.HudTeach then
		App.HudTeach[1].Visible = mvTeach or (AJ.Teaching and AJ.Teaching.Guided and true) or false
		App.HudTeach[2].Visible = teaching or joining
	end
	-- always as big as its text needs, so nothing is cut off: wider (in 40px steps, so a ticking countdown
	-- doesn't make it twitch; 620 at least for a step to do), and past 900px or the screen's width it wraps onto
	-- more lines and grows taller
	local plain = string.gsub(App.HudBarText.Text, "<[^>]+>", "")
	local side = 40 + (App.HudRight or 196) + 16
	local need = side + U.TextWidth(plain, 12, T.Mono)
	local busy = (Live.Lobby and (teaching or joining)) or mvTeach or eqTeach or (App.MV.Up and not App.MV.Done) or App.EQ.Busy
	local w = math.max(busy and 620 or App.MINI_W, math.ceil(need / 40) * 40)
	local vp = App.Root.AbsoluteSize.X
	local maxW = vp > 0 and math.min(900, math.floor(vp - 16)) or 900
	local h = App.MINI_H
	if w > maxW then
		w = maxW
		local textH = U.TextHeight(plain, 12, T.Mono, w - side + 16)
		h = math.max(App.MINI_H, math.ceil((textH + 18) / 8) * 8)
	end
	local wrap = h > App.MINI_H
	if App.HudBarText.TextWrapped ~= wrap then
		App.HudBarText.TextWrapped = wrap
		App.HudBarText.TextTruncate = wrap and Enum.TextTruncate.None or Enum.TextTruncate.AtEnd
	end
	if App.HudBar.Size.X.Offset ~= w or App.HudBar.Size.Y.Offset ~= h then
		if App.HudBar.Visible then U.Tween(App.HudBar, 0.25, { Size = UDim2.fromOffset(w, h) }, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		else App.HudBar.Size = UDim2.fromOffset(w, h) end
		task.delay(0.26, function() App.ClampMiniHud(true) end)
	end
end

--// ==========================================================
--// STATUS CARD  (while the window is hidden or minimised)
--// ==========================================================
App.HudCard = U.Frame({ Parent = App.Hud, BackgroundColor3 = T.Card, BackgroundTransparency = 0.06, Position = UDim2.fromOffset(16, 72), Size = UDim2.fromOffset(268, 0), AutomaticSize = Enum.AutomaticSize.Y })
U.Corner(14).Parent = App.HudCard
U.Stroke(0.86).Parent = App.HudCard
U.Pad(12, 14, 12, 14).Parent = App.HudCard
U.List(Enum.FillDirection.Vertical, 10).Parent = App.HudCard
do
	-- header: drag handle
	App.HudHead = U.Text({ Class = "TextButton", Parent = App.HudCard, Text = "", Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 0 })
	U.Logo(App.HudHead, 22, {})
	U.Text({ Parent = App.HudHead, Text = "Wspr", Font = T.Bold, TextSize = 14, TextColor3 = T.Text, Position = UDim2.fromOffset(30, 0), Size = UDim2.new(1, -30, 1, 0) })
	App.HudKey = U.Text({ Parent = App.HudHead, Text = "", Font = T.Regular, TextSize = 11, TextColor3 = T.Muted, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 130, 1, 0) })
	-- three numbers
	local stats = U.Frame({ Parent = App.HudCard, BackgroundColor3 = T.Raised, BackgroundTransparency = 0.45, Size = UDim2.new(1, 0, 0, 46), LayoutOrder = 1 })
	U.Corner(10).Parent = stats
	App.HudStat = {}
	for i, k in ipairs({ "Wave", "Cash", "Towers" }) do
		local c = U.Frame({ Parent = stats, Position = UDim2.new((i - 1) / 3, 0, 0, 0), Size = UDim2.new(1 / 3, 0, 1, 0) })
		App.HudStat[k] = U.Text({ Parent = c, Text = "–", Font = T.Black, TextSize = 16, TextColor3 = T.Text, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 0, 20) })
		U.Text({ Parent = c, Text = k, Font = T.Regular, TextSize = 11, TextColor3 = T.Muted, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 26), Size = UDim2.new(1, 0, 0, 14) })
		if i > 1 then U.Line(c, true, { Position = UDim2.new(0, 0, 0, 10), Size = UDim2.new(0, 1, 1, -20) }) end
	end
end
-- a row you can click to switch the feature on / off
function App.HudRow(order, title, key)
	local row = U.Text({ Class = "TextButton", Parent = App.HudCard, Text = "", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order })
	U.List(Enum.FillDirection.Vertical, 3).Parent = row
	local top = U.Frame({ Parent = row, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 1 })
	local dot = U.Frame({ Parent = top, BackgroundColor3 = T.Muted, BackgroundTransparency = 0, Position = UDim2.new(0, 0, 0.5, -3.5), Size = UDim2.fromOffset(7, 7) })
	U.Corner(UDim.new(1, 0)).Parent = dot
	U.Text({ Parent = top, Text = title, Font = T.Bold, TextSize = 13, TextColor3 = T.Text, Position = UDim2.fromOffset(15, 0), Size = UDim2.new(1, -60, 1, 0) })
	local holder = U.Frame({ Parent = top, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(30, 17) })
	local set, sw = U.Switch(holder, Cfg[key], function(v) App.SetOption(key, v, true) end, true)
	App.BindSwitch(key, set)
	local value = U.Text({ Parent = row, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, TextWrapped = true, Size = UDim2.new(1, -15, 0, 15), Position = UDim2.fromOffset(15, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 })
	U.Pad(0, 0, 0, 15).Parent = value
	row.MouseButton1Click:Connect(function() App.SetOption(key, not Cfg[key]) end)
	return { Row = row, Dot = dot, Value = value }
end
App.HudAR = App.HudRow(2, "Auto-replace", "AutoReplace")
App.HudAB = App.HudRow(3, "Auto-ability", "AutoAbility")
-- strategy: shown only while recording or replaying. Clicking it pauses or resumes a replay
do
	local row = U.Text({ Class = "TextButton", Parent = App.HudCard, Text = "", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 4, Visible = false })
	U.List(Enum.FillDirection.Vertical, 3).Parent = row
	local top = U.Frame({ Parent = row, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 1 })
	local dot = U.Frame({ Parent = top, BackgroundColor3 = T.Muted, BackgroundTransparency = 0, Position = UDim2.new(0, 0, 0.5, -3.5), Size = UDim2.fromOffset(7, 7) })
	U.Corner(UDim.new(1, 0)).Parent = dot
	local title = U.Text({ Parent = top, Text = "Strategy", Font = T.Bold, TextSize = 13, TextColor3 = T.Text, Position = UDim2.fromOffset(15, 0), Size = UDim2.new(1, -15, 1, 0) })
	local value = U.Text({ Parent = row, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, TextWrapped = true, Size = UDim2.new(1, -15, 0, 15), Position = UDim2.fromOffset(15, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 })
	U.Pad(0, 0, 0, 15).Parent = value
	row.MouseButton1Click:Connect(function()
		local P = SR.Play
		if not SR.Playing() then return end
		if P.State == "paused" then SR.Resume() else SR.Pause() end
		pcall(App.UpdateHud)
	end)
	App.HudSR = { Row = row, Dot = dot, Title = title, Value = value }
end
App.HudVS = App.HudRow(5, "Auto skip", "AutoSkip")
U.Text({ Parent = App.HudCard, Text = "Click a row to switch it  ·  drag the top to move", Font = T.Regular, TextSize = 11, TextColor3 = T.Muted, Size = UDim2.new(1, 0, 0, 14), LayoutOrder = 9 })
function App.ClampHud()
	local cam = workspace.CurrentCamera
	if not (cam and App.HudCard) then return end
	local vp = cam.ViewportSize
	local p = App.HudCard.Position
	App.HudCard.Position = UDim2.fromOffset(math.clamp(p.X.Offset, 0, math.max(0, vp.X - 268)), math.clamp(p.Y.Offset, 0, math.max(0, vp.Y - 60)))
end
if type(Cfg.HudPos) == "table" and type(Cfg.HudPos[1]) == "number" and type(Cfg.HudPos[2]) == "number" then
	App.HudCard.Position = UDim2.fromOffset(Cfg.HudPos[1], Cfg.HudPos[2])
end
App.ClampHud()
App.HudHead.InputBegan:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
	App.HudDrag = { From = Vector2.new(input.Position.X, input.Position.Y), Pos = App.HudCard.Position }
	local c
	c = input.Changed:Connect(function()
		if input.UserInputState == Enum.UserInputState.End then
			App.HudDrag = nil
			c:Disconnect()
			App.ClampHud()
			local pos = App.HudCard.Position
			Cfg.HudPos = { pos.X.Offset, pos.Y.Offset }
			Store.Save()
		end
	end)
end)
On(S.UserInputService.InputChanged, function(input)
	local d = App.HudDrag
	if d and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		local delta = Vector2.new(input.Position.X, input.Position.Y) - d.From
		App.HudCard.Position = UDim2.fromOffset(d.Pos.X.Offset + delta.X, d.Pos.Y.Offset + delta.Y)
	end
end)
function App.UpdateHud()
	if App.Minimized then pcall(App.UpdateMiniHud) end
	if Live.Lobby then
		App.Hud.Enabled = false
		return
	end
	local show = Cfg.StatusHud and Live.Alive and not App.Visible and true or false
	App.Hud.Enabled = show
	local d = App.Data
	local mine = App.MineCount()
	if not show then return end
	App.HudKey.Text = Cfg.ToggleKey .. " to open"
	App.HudStat.Wave.Text = d.Wave ~= nil and tostring(d.Wave) or "–"
	App.HudStat.Cash.Text = d.Cash ~= nil and ("$" .. U.Short(d.Cash)) or "–"
	App.HudStat.Towers.Text = tostring(mine)
	-- auto-replace: what it's working on right now
	if not Cfg.AutoReplace then
		App.HudAR.Value.Text = "Off"
		App.HudAR.Dot.BackgroundColor3 = T.Muted
	else
		local lines = {}
		for _, w in ipairs(App.ARWork()) do
			table.insert(lines, (w.Busy and (w.Up and "Upgrading " or "Placing ") or "Waiting: ") .. w.Name .. ((not w.Busy and w.Why) and (" (" .. w.Why .. ")") or ""))
		end
		if #lines > 0 then
			-- at most 4 lines, so a long queue can't cover the screen
			local extra = #lines - 4
			if extra > 0 then
				for _ = 1, extra do table.remove(lines) end
				table.insert(lines, "+" .. extra .. " more")
			end
			App.HudAR.Value.Text = table.concat(lines, "\n")
			App.HudAR.Dot.BackgroundColor3 = T.Warn
		else
			App.HudAR.Value.Text = string.format("On  ·  %d replaced  ·  %d upgrades", AR.Stats.Replaced, AR.Stats.Upgrades)
			App.HudAR.Dot.BackgroundColor3 = T.Good
		end
	end
	-- strategy recorder / replay
	local P = SR.Play
	if SR.Recording and SR.Rec then
		App.HudSR.Row.Visible = true
		App.HudSR.Title.Text = "Recording"
		App.HudSR.Dot.BackgroundColor3 = T.Bad
		App.HudSR.Value.Text = U.Plural(#SR.Rec.Steps, "step") .. " so far"
	elseif SR.Playing() then
		App.HudSR.Row.Visible = true
		App.HudSR.Title.Text = P.State == "paused" and "Replay paused" or "Replaying"
		App.HudSR.Dot.BackgroundColor3 = P.State == "paused" and T.Warn or T.Good
		App.HudSR.Value.Text = string.format("Step %d of %d  ·  %s", math.min(P.I, #P.Rec.Steps), #P.Rec.Steps, tostring(P.Why or ""))
	else
		App.HudSR.Row.Visible = false
	end
	-- auto skip
	if not Cfg.AutoSkip then
		App.HudVS.Value.Text = "Off"
		App.HudVS.Dot.BackgroundColor3 = T.Muted
	else
		App.HudVS.Value.Text = tostring(VS.Why or "") .. "  ·  " .. U.Plural(VS.Votes, "vote")
		App.HudVS.Dot.BackgroundColor3 = T.Good
	end
	-- abilities: how many fired, and when the next one is ready
	if not Cfg.AutoAbility then
		App.HudAB.Value.Text = "Off"
		App.HudAB.Dot.BackgroundColor3 = T.Muted
	else
		local any, ready, soon = App.NextAbility()
		local nextTxt = (any and ready == 0 and soon < math.huge and soon > 0) and ("  ·  next in " .. math.ceil(soon) .. "s") or ""
		App.HudAB.Value.Text = any and ("On  ·  " .. AB.Used .. " used" .. nextTxt) or "On  ·  no abilities on your towers"
		App.HudAB.Dot.BackgroundColor3 = any and T.Good or T.Muted
	end
end

--// ==========================================================
--// WORLD LAYER: tags + glow
--// ==========================================================
function App.Adornee(m)
	if m:IsA("BasePart") then return m end
	return m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true)
end
function App.Tag(e)
	local t = App.Tags[e.M]
	if not t then
		local part = App.Adornee(e.M)
		if not part then return end
		local top = 3
		local ok, cf, size = pcall(function()
			if e.M:IsA("Model") then return e.M:GetBoundingBox() end
			return e.M.CFrame, e.M.Size
		end)
		if ok and cf and size then top = (cf.Position.Y + size.Y / 2) - part.Position.Y + 1.6 end
		t = {}
		t.Gui = U.New("BillboardGui", {
			Name = "WsprTag", Adornee = part, AlwaysOnTop = true, LightInfluence = 0, MaxDistance = 260,
			Size = UDim2.fromOffset(240, 30), StudsOffsetWorldSpace = Vector3.new(0, top, 0), ResetOnSpawn = false,
		})
		t.Pill = U.Frame({
			Parent = t.Gui, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(0, 26),
			AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = T.Card, BackgroundTransparency = 0.1,
		}, { U.Corner(UDim.new(1, 0)), U.Pad(0, 12, 0, 9), U.List(Enum.FillDirection.Horizontal, 7, nil, Enum.VerticalAlignment.Center) })
		t.Stroke = U.Stroke(0.85)
		t.Stroke.Parent = t.Pill
		t.Chip = U.Frame({ Parent = t.Pill, BackgroundTransparency = 0, Size = UDim2.fromOffset(8, 8), LayoutOrder = 1 }, { U.Corner(UDim.new(1, 0)) })
		t.Label = U.Text({ Parent = t.Pill, RichText = true, Font = T.Font, TextSize = 13, TextColor3 = T.Text, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 22), LayoutOrder = 2, TextTruncate = Enum.TextTruncate.None })
		t.Gui.Parent = App.Host
		App.Tags[e.M] = t
	end
	t.Seen = App.Frame
	t.Gui.Enabled = Cfg.Tags and App.Visible
	t.Chip.BackgroundColor3 = e.Color
	local txt = '<font color="' .. T.Hex(e.Color) .. '"><b>' .. (e.Hash ~= nil and ("#" .. U.Esc(tostring(e.Hash))) or "?") .. "</b></font>  " .. U.Esc(e.Name)
	if e.Level then txt = txt .. '  <font color="' .. T.Hex(T.Sub) .. '">' .. U.Esc(App.LevelText(e.Level)) .. "</font>" end
	if t.Label.Text ~= txt then t.Label.Text = txt end
	local hot = App.Sel == e.M or App.Hover == e.M
	t.Stroke.Color = hot and e.Color or T.White
	t.Stroke.Transparency = hot and 0.1 or 0.85
	t.Stroke.Thickness = hot and 1.6 or 1
end
function App.Light(e, rank)
	local h = App.Lights[e.M]
	if not Cfg.Glow or not App.Visible or rank > 31 then
		if h then h.Enabled = false App.LightSeen[e.M] = App.Frame end
		return
	end
	if not h then
		h = U.New("Highlight", { Name = "WsprGlow", Adornee = e.M, DepthMode = Enum.HighlightDepthMode.AlwaysOnTop, Parent = App.World })
		App.Lights[e.M] = h
	end
	local hot = App.Sel == e.M or App.Hover == e.M
	h.Enabled = true
	h.FillColor = e.Color
	h.OutlineColor = e.Color
	h.FillTransparency = hot and 0.45 or 0.84
	h.OutlineTransparency = hot and 0 or 0.4
	App.LightSeen[e.M] = App.Frame
end

--// ==========================================================
--// SYNC (tower list -> table, tags, glow, counters)
--// ==========================================================
App.SORTS = {
	Name = function(a, b) if a.Name ~= b.Name then return a.Name < b.Name end return tostring(a.Hash) < tostring(b.Hash) end,
	Level = function(a, b)
		local x, y = AR.ParseLevel(a.Level), AR.ParseLevel(b.Level)
		local sx, sy = 0, 0
		for _, v in ipairs(x or {}) do sx += v end
		for _, v in ipairs(y or {}) do sy += v end
		if sx ~= sy then return sx > sy end
		return a.Name < b.Name
	end,
	Stats = function(a, b)
		local function score(e)
			return (AB.Num(e.Obj, "DamageDealt") or 0) + (AB.Num(e.Obj, "CashEarned") or 0) * 4 + (AB.Num(e.Obj, "HealingDealt") or 0) * 4
		end
		local x, y = score(a), score(b)
		if x ~= y then return x > y end
		return a.Name < b.Name
	end,
}
function App.Sync()
	App.Frame += 1
	local shown, rows = {}, {}
	local total, mine, hashed = 0, 0, 0
	for _, e in ipairs(Reg.List) do
		if not e.Blocked then
			total += 1
			if e.Mine then   -- only your own towers are listed, tagged and glowed
				mine += 1
				if e.Hash ~= nil then hashed += 1 end
				table.insert(shown, e)
				local q = App.Query
				if q == "" or string.find(string.lower(e.Name), q, 1, true) or string.find("#" .. string.lower(tostring(e.Hash)), q, 1, true) then
					table.insert(rows, e)
				end
			end
		end
	end
	local sorter = App.SORTS[Cfg.Sort]
	if sorter then pcall(table.sort, rows, sorter) end
	-- glow (max 31): selected, hovered, then the rest
	local ranked = table.clone(shown)
	local function prio(e) return (e.M == App.Sel and 0) or (e.M == App.Hover and 1) or 2 end
	table.sort(ranked, function(a, b) return prio(a) < prio(b) end)
	for i, e in ipairs(ranked) do App.Light(e, i) end
	for m, h in pairs(App.Lights) do
		if App.LightSeen[m] ~= App.Frame then h:Destroy() App.Lights[m] = nil App.LightSeen[m] = nil end
	end
	for _, e in ipairs(shown) do App.Tag(e) end
	for m, t in pairs(App.Tags) do
		if t.Seen ~= App.Frame then t.Gui:Destroy() App.Tags[m] = nil end
	end
	-- table rows (pooled), only while the Towers page is on screen
	local compact = App.InspPane.Visible
	local tableShown = App.Visible ~= false and not App.Minimized and Cfg.Page == "Towers"
	App.RowsStale = not tableShown
	if tableShown then
		for i, e in ipairs(rows) do
			local r = App.Rows[i]
			if not r then
				r = App.NewRow()
				App.Rows[i] = r
				r.Btn.Parent = App.Rows.List
			end
			r.Btn.Visible = true
			App.FillRow(r, e, i, compact)
		end
		for i = #rows + 1, #App.Rows do
			App.Rows[i].Btn.Visible = false
			App.Rows[i].Model = nil
			App.Rows[i].Entry = nil
		end
		App.EmptyBox.Visible = #rows == 0
		if #rows == 0 and mine > 0 then
			App.EmptyTitle.Text = "No towers match \"" .. App.Search.Text .. "\""
			App.EmptyBody.Text = "Try a name, or a hash like #101."
		elseif #rows == 0 and total > 0 then
			App.EmptyTitle.Text = "None of the towers on the map are yours yet"
			App.EmptyBody.Text = "Place a tower and it shows up here straight away."
		elseif #rows == 0 then
			App.EmptyTitle.Text = "No towers yet"
			App.EmptyBody.Text = "Place a tower. Nothing after placing? Settings > Find tower list."
		end
	end
	App.PT.Sub.Text = string.format("%s placed  ·  %d with a hash", mine, hashed)
	App.NavBadge("Towers", mine > 0 and tostring(mine) or nil)
	-- inspector follows the selected tower (level changes, upgrades)
	if App.Sel then
		local e = App.FindEntry(App.Sel)
		if not e then
			-- the model was replaced (an upgrade): follow the same tower by hash. Only a tower with no hash is
			-- followed by position, so a neighbour is never shown in its place
			for _, x in ipairs(Reg.List) do
				if App.SelHash ~= nil and Hash.Same(x.Hash, App.SelHash) then e = x break end
			end
			if not e and App.SelHash == nil and App.SelPos then
				local bd = 3
				for _, x in ipairs(Reg.List) do
					local p = D.Pivot(x.M)
					if p and (p - App.SelPos).Magnitude < bd then e, bd = x, (p - App.SelPos).Magnitude end
				end
			end
			if e then
				local wasFocused = App.Focused == App.Sel
				App.Sel = e.M
				if wasFocused then App.Focused = nil App.Focus(e.M) end
			elseif not App.Sel.Parent or (App.SelHash ~= nil and next(Hash.Snap) ~= nil) then
				App.CloseInspector()
			end
		end
		if e then
			App.SelEntry = e
			App.SelHash = e.Hash
			App.SelPos = D.Pivot(e.M) or App.SelPos
			App.RenderInspector(e)
		end
	end
end

--// ==========================================================
--// CAMERA + PICK MODE
--// ==========================================================
function App.Focus(m)
	local part = m and App.Adornee(m)
	local cam = workspace.CurrentCamera
	if part and cam then
		App.Focused = m
		cam.CameraSubject = part
		App.Flash("Camera on " .. (App.SelEntry and App.SelEntry.Name or m.Name) .. ". Press Esc to come back.", T.Accent)
	end
end
function App.Unfocus()
	if not App.Focused then return end
	App.Focused = nil
	local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
	if hum and workspace.CurrentCamera then workspace.CurrentCamera.CameraSubject = hum end
end
function App.RayHit()
	local cam = workspace.CurrentCamera
	local mp = S.UserInputService:GetMouseLocation()
	local ray = cam:ViewportPointToRay(mp.X, mp.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { LP.Character, cam }
	local r = workspace:Raycast(ray.Origin, ray.Direction * 1500, params)
	if r and r.Instance then
		local m = D.TowerFrom(r.Instance)
		if m and m:IsA("Model") and D.Size(m) <= 90 then return m end
	end
	local best, bd = nil, 70
	for _, e in ipairs(Reg.List) do
		local p = D.Pivot(e.M)
		if p then
			local v, on = cam:WorldToViewportPoint(p)
			if on then
				local d = (Vector2.new(v.X, v.Y) - mp).Magnitude
				if d < bd then best, bd = e.M, d end
			end
		end
	end
	if best then return best end
	return r and r.Instance and D.TowerFrom(r.Instance) or nil
end
function App.BeginPick()
	App.Mode = "pick"
	App.Holder.Visible = false
	App.Flash("Click any tower in the world. Esc cancels.", T.Warn)
end
function App.EndPick()
	App.Mode = nil
	if not App.Minimized then App.Holder.Visible = App.Visible end
end

--// ==========================================================
--// REPORT / LAYOUT / VISIBILITY
--// ==========================================================
function App.Report()
	local out = { "Wspr " .. VERSION .. " report  " .. os.date("%Y-%m-%d %H:%M:%S") .. "  place " .. game.PlaceId }
	local pf = Perf.Summary()
	table.insert(out, string.format("performance (last %ds): %.2f ms per frame, %.1f ms per second, slowest %.1f ms, %d requests sent",
		pf.Secs, pf.PerFrame, pf.PerSec, pf.Worst, pf.Sent))
	table.insert(out, string.format("list: modules=%d tables=%d metas=%s swept=%d live=%d gc-objects=%d  |  remote hook=%s calls=%d",
		#Hash.Sources, #Hash.Registries, tostring(next(Hash.Metas) ~= nil), #Hash.Swept, Hash.Stats.Live, Hash.Stats.Gc, Hash.Stats.Spy, Hash.Stats.Calls))
	table.insert(out, string.format("settings: file=%s%s%s  ui-scale=%s  theme=%s  accent=%s  profile=%s", tostring(Store.Can),
		Store.LoadError and ("  load-error=" .. Store.LoadError) or "", Store.Skipped and ("  skipped=" .. Store.Skipped) or "", tostring(Cfg.UIScale), tostring(Cfg.Theme), tostring(Cfg.Accent), tostring(Cfg.Profile)))
	table.insert(out, "")
	table.insert(out, "CONTAINERS")
	for c, why in pairs(D.Containers) do
		if c.Parent then table.insert(out, "  " .. c:GetFullName() .. "  [" .. why .. "]  children=" .. #c:GetChildren()) end
	end
	table.insert(out, "")
	table.insert(out, "TOWERS")
	for _, e in ipairs(Reg.List) do
		table.insert(out, string.format("  #%s  %s  lv=%s  src=%s  mine=%s  blocked=%s  %s", tostring(e.Hash), e.Name, tostring(e.Level), e.Src, tostring(e.Mine), tostring(e.Blocked), e.M:GetFullName()))
	end
	table.insert(out, "")
	table.insert(out, "WORKSPACE (top level)")
	for _, c in ipairs(workspace:GetChildren()) do
		if not c:IsA("BasePart") then
			local kids = c:GetChildren()
			local sample = {}
			for i = 1, math.min(4, #kids) do
				local k = kids[i]
				local attrs = {}
				for a, v in pairs(k:GetAttributes()) do
					table.insert(attrs, a .. "=" .. U.Fmt(v))
					if #attrs >= 5 then break end
				end
				table.insert(sample, k.ClassName .. ":" .. k.Name .. (#attrs > 0 and ("{" .. table.concat(attrs, ",") .. "}") or ""))
			end
			table.insert(out, "  " .. c.ClassName .. " " .. c.Name .. "  (" .. #kids .. ")  " .. table.concat(sample, "  "))
		end
	end
	local rem = S.ReplicatedStorage:FindFirstChild("Remotes")
	if rem then
		local names = {}
		for _, r in ipairs(rem:GetChildren()) do if Hash.Watched(r) then table.insert(names, r.Name) end end
		table.insert(out, "")
		table.insert(out, "REMOTES: " .. table.concat(names, ", "))
	end
	table.insert(out, "")
	table.insert(out, "PLAYERS")
	for _, p in ipairs(S.Players:GetPlayers()) do
		local names, from, first = AR.LoadoutOf(p)
		table.insert(out, "  " .. p.Name .. ": " .. (names and (table.concat(names, ", ") .. "  (" .. tostring(from) .. ")") or (first and "looking..." or "not shared")))
	end
	table.insert(out, "")
	table.insert(out, "LOADOUT (" .. tostring(AR.LoadoutFrom) .. ")")
	for _, n in ipairs(AR.Loadout) do
		local m = AR.MinCash(n)
		table.insert(out, "  " .. n .. (AR.Allowed(n) and "" or "  (auto-replace off)") .. (m and ("  (min $" .. U.Short(m) .. ")") or ""))
	end
	table.insert(out, "")
	table.insert(out, string.format("AUTO-REPLACE  on=%s  re-upgrade=%s  replace-sold=%s  format=%s  hook=%s  game-checks=%s",
		tostring(Cfg.AutoReplace), tostring(Cfg.ReUpgrade), tostring(Cfg.ReplaceSold), AR.Tpl and (AR.TplSaved and "saved" or "learned") or "none",
		tostring(AR.Hooked()), AR.GameMods and "yes" or "no"))
	table.insert(out, string.format("  %d replaced  %d upgrades  %d died  %d sold  ·  tracking %d  ·  limbo %d  ·  cash %s",
		AR.Stats.Replaced, AR.Stats.Upgrades, AR.Stats.Died, AR.Stats.Sold, AR.Count(AR.Known), AR.Count(AR.Limbo), tostring(AR.Cash())))
	for _, q in ipairs(AR.Queue) do
		table.insert(out, string.format("  waiting: %s (%s)  tries=%d  %s", q.Name, tostring(q.PlaceName), q.Tries, q == AR.Placing and "placing now" or tostring(q.Why)))
	end
	for job in pairs(AR.UpJobs) do table.insert(out, "  upgrading: " .. job.Name .. " (" .. job.Why .. ")") end
	do
		local offs = {}
		for h in pairs(AR.NoReplace) do table.insert(offs, "#" .. h) end
		if #offs > 0 then table.insert(out, "  switched off this match: " .. table.concat(offs, ", ")) end
	end
	table.insert(out, "")
	table.insert(out, string.format("ABILITIES  on=%s  used=%d", tostring(Cfg.AutoAbility), AB.Used))
	table.insert(out, "")
	for key, cd in pairs(AB.FullCd) do
		if cd > 0 then table.insert(out, string.format("  %s  cooldown %.1fs%s", key, cd, AB.ChainLast[key] and "  chained" or "")) end
	end
	table.insert(out, "")
	table.insert(out, "CASH GOALS")
	for _, g in ipairs(App.Goals) do table.insert(out, "  " .. g.Label .. "  $" .. tostring(App.GoalCost(g))) end
	table.insert(out, "")
	table.insert(out, string.format("UPGRADE QUEUE  on=%s  bought=%d", tostring(Cfg.UpgradeQueue), UQ.Bought))
	for id, g in pairs(UQ.Groups()) do
		local f = UQ.GroupFirst(g)
		local placed = UQ.GroupCounts(id)
		table.insert(out, string.format("  by type: %s [%s] %s -> %s%s  %s  (%d in it)", g.Name, id, UQ.CountText(g), f and (UQ.Text(f) .. " first, then ") or "", UQ.Text(g.Target), g.On and "on" or "off", placed))
	end
	for i, q in ipairs(UQ.List) do
		local cur = AR.FindByHash(q.Hash)
		table.insert(out, string.format("  %d. %s #%s  %s -> %s  (%s)%s", i, q.Name, tostring(q.Hash), cur and tostring(cur.Level) or "?", UQ.Text(q.Target), tostring(q.Why), q.Group and "  [by type]" or ""))
	end
	table.insert(out, "")
	local P = SR.Play
	table.insert(out, string.format("PICTURES  on=%s  can=%s  downloaded=%d  failed=%d", tostring(Cfg.TowerPics), tostring(App.ImgCan()), App.Img.Got, App.Img.Failed))
	table.insert(out, string.format("STRATEGY  recording=%s  saved=%d  follow-waves=%s  place-call=%s  sell-call=%s", tostring(SR.Recording), #SR.Saved, tostring(Cfg.ReplayWaves),
		AR.Tpl and "learned" or (AR.DefaultTpl() and "default" or "none"), AR.SellTpl and "learned" or (AR.SellCall() and "default" or "none")))
	if SR.Rec then table.insert(out, string.format("  recording %s: %d steps, %d waiting to match", tostring(SR.Rec.Map), #SR.Rec.Steps, #SR.Pending)) end
	table.insert(out, string.format("  replay: acts=%s  skips=%s  skip-timing=%s  speed=%s  skip-missing=%s  catch-up=%s  give-up=%ss  gap=%ss  auto-play=%s  own-map=%s", tostring(Cfg.ReplayActs), tostring(Cfg.ReplaySkips), tostring(Cfg.ReplaySkipTiming), tostring(Cfg.ReplaySpeed),
		tostring(Cfg.ReplaySkipMissing), tostring(Cfg.ReplayCatchUp), tostring(Cfg.ReplayGiveUp), tostring(Cfg.ReplayGap), tostring(Cfg.AutoPlay), tostring(Cfg.AutoPlayMap)))
	table.insert(out, "  speed: " .. SR.SpeedStatus())
	local blr = BL.R and BL.R.Rec
	table.insert(out, string.format("BATTLE LOG  on=%s  saved=%d  keep=%s%s", tostring(Cfg.BattleLog), #BL.List, tostring(Cfg.BattleKeep),
		blr and string.format("  now: %s, mode %s, wave %s, %d steps, %d speed changes", tostring(blr.Map), tostring(blr.Mode), tostring(blr.Waves), #blr.Steps, #blr.SpeedLog) or ""))
	if P then
		table.insert(out, string.format("  replay %s: %s, step %d of %d, %d done, %d skipped  (%s)", P.Rec.Name, P.State, P.I, #P.Rec.Steps, P.Done, P.SkipCount, tostring(P.Why)))
		for i, why in pairs(P.Skipped) do table.insert(out, string.format("    skipped %d: %s", i, why)) end
	end
	local _, vsFrom = VS.Call()
	table.insert(out, string.format("AUTO SKIP  on=%s  mode=%s  waves=%s  votes=%d  vote=%s  (%s)", tostring(Cfg.AutoSkip), tostring(Cfg.SkipMode), Cfg.SkipWaves ~= "" and Cfg.SkipWaves or "-", VS.Votes, vsFrom, tostring(VS.Why)))
	table.insert(out, "")
	table.insert(out, "WAVE SOURCES" .. (Cfg.WaveSource and ("  (pinned: " .. Cfg.WaveSource .. ")") or ""))
	for _, c in ipairs(Tele.WaveCands) do
		local ok, v = pcall(c.Get)
		table.insert(out, string.format("  %s  %-6s %s%s", tostring(ok and v or "?"), c.Kind, c.Label,
			(c.Kind == "screen" and not Tele.Visible(c.Inst)) and "  (hidden)" or ""))
	end
	table.insert(out, "")
	table.insert(out, "ACTIVITY")
	for i = #Con.Activity, 1, -1 do local a = Con.Activity[i] table.insert(out, "  " .. a.Clock .. " " .. a.Kind .. " " .. a.Text) end
	table.insert(out, "")
	table.insert(out, "CONSOLE")
	for _, l in ipairs(Con.Lines) do table.insert(out, "  " .. l[3] .. " " .. l[1] .. " " .. l[2]) end
	local s = table.concat(out, "\n")
	print(s)
	U.Copy(s)
end
function App.Layout()
	for _, t in pairs(App.Tags) do t.Gui.Enabled = Cfg.Tags and App.Visible end
end
function App.SetVisible(v)
	App.Visible = v
	App.Root.Enabled = v
	pcall(App.UpdateHud)
	for _, t in pairs(App.Tags) do t.Gui.Enabled = Cfg.Tags and v end
	for _, h in pairs(App.Lights) do h.Enabled = Cfg.Glow and v end
	if v and App.PageUpdate[Cfg.Page] then U.Safe("page", App.PageUpdate[Cfg.Page]) end
	if v and App.RowsStale then pcall(App.Sync) end
end
-- after "Reset all settings": apply the defaults to everything that shows
function App.Rebuild()
	Theme.Recolor(function() T.SetTheme(Cfg.Theme) T.SetAccent(Cfg.Accent) end, App.ThemeRoots())
	for key, sets in pairs(App.Switches) do for _, set in ipairs(sets) do pcall(set, Cfg[key]) end end
	if App.HudCard then App.HudCard.Position = UDim2.fromOffset(16, 72) end
	App.Holder.Size = UDim2.fromOffset(App.WinSize())
	App.Holder.Position = UDim2.fromScale(0.5, 0.5)
	App.Fit()
	pcall(App.ApplyBigMin, false)
	if App.DevRow then App.DevRow.Visible = Cfg.DevMode and true or false end
	for k, b in pairs(App.KeyBtns) do b.Text = Cfg[k] end
	App.Go(Cfg.Page)
end

--// ==========================================================
--// INPUT
--// ==========================================================
On(S.UserInputService.InputBegan, function(input, gp)
	if App.ABBind and input.UserInputType == Enum.UserInputType.Keyboard then
		App.ABBindKey(input.KeyCode.Name)
		return
	end
	local bind = App.Binding
	if bind and input.UserInputType == Enum.UserInputType.Keyboard then
		App.Binding = nil
		local name = input.KeyCode.Name
		local WHAT = { ToggleKey = "show / hide", UnloadKey = "quit", GuideKey = "go to the guide's next step" }
		local LABEL = { ToggleKey = "Show / hide", UnloadKey = "Quit", GuideKey = "Guide: next step" }
		local clash
		for k, what in pairs(WHAT) do if k ~= bind.Key and Cfg[k] == name then clash = what end end
		if not clash and AB.KeyOwner(name) then clash = "use " .. AB.KeyOwner(name) end
		if name == "Escape" or name == "Unknown" then
			App.Flash("Key unchanged", T.Sub)
		elseif clash then
			App.Flash(name .. " is already the key to " .. clash, T.Warn)
		else
			Cfg[bind.Key] = name
			Store.Save()
			App.Flash((LABEL[bind.Key] or bind.Key) .. " is now " .. name, T.Good)
		end
		pcall(function() bind.Btn.Text = Cfg[bind.Key] end)
		pcall(function() App.AboutKeys.Toggle.Text = Cfg.ToggleKey App.AboutKeys.Quit.Text = Cfg.UnloadKey end)
		return
	end
	-- clicking anywhere else while a key is being picked cancels it
	if bind and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) and os.clock() - bind.At > 0.2 then
		task.defer(function()
			if App.Binding == bind then
				App.Binding = nil
				pcall(function() bind.Btn.Text = Cfg[bind.Key] end)
			end
		end)
	end
	if input.KeyCode.Name == Cfg.UnloadKey and not gp then
		G.Wspr.Unload()
		return
	end
	if input.KeyCode.Name == Cfg.ToggleKey and not gp then
		if App.Minimized and App.Visible then App.Restore() return end
		App.SetVisible(not App.Visible)
		return
	end
	if input.KeyCode.Name == Cfg.GuideKey and not gp and GD.On then
		GD.Next()
		return
	end
	-- ability keys work even when the game also uses the key (not while typing in chat)
	if input.UserInputType == Enum.UserInputType.Keyboard and not Live.Lobby and AB.OnKey(input.KeyCode.Name) then return end
	if input.KeyCode == Enum.KeyCode.Escape then
		if App.Mode then
			App.EndPick()
			App.Flash("Pick cancelled", T.Sub)
		elseif App.Focused then
			App.Unfocus()
		elseif App.Sel then
			App.CloseInspector()
		end
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		if App.Mode == "pick" then
			local m = App.RayHit()
			App.EndPick()
			if m then
				if App.Minimized then App.Restore() end
				App.Inspect(m)
				local h = Hash.Get(m)
				App.Flash(h ~= nil and ("Picked #" .. tostring(h)) or "Picked. This tower has no hash in the game's data.", h ~= nil and T.Good or T.Warn)
			else
				App.Flash("Nothing pickable there", T.Bad)
			end
			return
		end
	end
end)

--// ==========================================================
--// LOOP
--// ==========================================================
-- (no workspace-wide DescendantAdded here: a match adds ~170 parts a second - enemies, shots, effects - and each
-- one used to force a full rebuild. The list refreshes twice a second instead, sooner when Wspr changes something)
App.T = { Stats = 0, Scan = 0, Sweep = 0, AR = 0, Prune = os.clock() }
function App.Tick()
	local now = os.clock()
	local okT, wave, cash, hp, max = pcall(Tele.Read)
	local exact = AR.GameCash()
	if exact then cash = exact end
	App.Data = { Wave = okT and wave or nil, Cash = (okT or exact) and cash or nil, Hp = okT and hp or nil, Max = okT and max or nil }
	-- when this wave started (the first wave Wspr sees may have started before it loaded: that one isn't sure)
	local wNow = tonumber(App.Data.Wave)
	if wNow and wNow ~= SR.WaveNow then
		SR.WaveSure = SR.WaveNow ~= nil
		SR.WaveNow, SR.WaveAt = wNow, now
	end
	if #App.Goals > 0 then U.Safe("cash goals", App.CheckGoals, exact or App.Data.Cash) end
	local d = App.Data
	local okH, errH = pcall(App.UpdateHud)
	if not okH then Con.Log("WARN", "status card: " .. tostring(errH)) end
	-- status bar
	local sep = '<font color="' .. T.Hex(T.Muted) .. '">   ·   </font>'
	local bits = {}
	if d.Wave ~= nil then table.insert(bits, "Wave <b>" .. tostring(d.Wave) .. "</b>") end
	if d.Cash ~= nil then table.insert(bits, "Cash <b>$" .. U.Short(d.Cash) .. "</b>") end
	if d.Hp then table.insert(bits, "Base <b>" .. ((d.Max and d.Max > 0) and (math.floor(d.Hp / d.Max * 100) .. "%") or U.Short(d.Hp)) .. "</b>") end
	if #bits == 0 then bits[1] = "Waiting for a match" end
	App.StatusL.Text = table.concat(bits, sep)
	local function state(on, label, extra)
		local col = on and T.Good or T.Muted
		return '<font color="' .. T.Hex(col) .. '">●</font> ' .. label .. (extra or "")
	end
	App.StatusR.Text = state(Cfg.AutoReplace, "Auto-replace", (Cfg.AutoReplace and #AR.Queue > 0) and (" (" .. #AR.Queue .. " waiting)") or "") .. sep
		.. state(Cfg.AutoAbility, "Auto-ability") .. sep .. Cfg.ToggleKey .. " hides"
	local okAB, errAB = pcall(AB.Step)
	if not okAB then Con.Log("WARN", "auto-ability: " .. tostring(errAB)) end
	local okAim, errAim = pcall(AB.AimStep)
	if not okAim then Con.Log("WARN", "ability rules: " .. tostring(errAim)) end
	-- the page you're looking at
	if App.Visible and not App.Minimized then
		local fn = App.PageUpdate[Cfg.Page]
		if fn then
			local ok, err = pcall(fn)
			if not ok then Con.Log("WARN", "page " .. tostring(Cfg.Page) .. ": " .. tostring(err)) end
		end
	end
	if App.SelEntry then pcall(App.UpdateInspStats, App.SelEntry) end
	-- sidebar
	App.NavBadge("Players", tostring(#S.Players:GetPlayers()))
	App.NavBadge("Auto-replace", (Cfg.AutoReplace and #AR.Queue > 0) and tostring(#AR.Queue) or nil, T.Warn)
	App.NavDot("Auto-replace", Cfg.AutoReplace and T.Good or T.Muted)
	App.NavDot("Abilities", Cfg.AutoAbility and T.Good or T.Muted)
	App.NavBadge("Upgrades", #UQ.List > 0 and tostring(#UQ.List) or nil, (#UQ.List > 0 and Cfg.UpgradeQueue) and T.Accent or nil)
	App.NavDot("Strategy", SR.Recording and T.Bad or (SR.Playing() and (SR.Play.State == "paused" and T.Warn or T.Good)) or nil)
	App.NavDot("Battle log", BL.R and T.Bad or nil)   -- red: this match is being recorded
	pcall(SR.Autosave)
	pcall(BL.Tick)
	pcall(SR.TeachTick)
	local okMV, errMV = pcall(App.MV.Step)
	if not okMV then Con.Log("WARN", "map vote: " .. tostring(errMV)) end
	local okE, errE = pcall(App.End.Step)
	if not okE then Con.Log("WARN", "match end: " .. tostring(errE)) end
	local okVS, errVS = pcall(VS.Step)
	if not okVS then Con.Log("WARN", "auto skip: " .. tostring(errVS)) end
	local nC = AR.Count(D.Containers)
	local hasList = Hash.HasList()
	App.SideList.Dot.BackgroundColor3 = (hasList and Hash.Stats.Live > 0) and T.Good or (nC > 0 and T.Warn or T.Bad)
	App.SideList.Value.Text = Hash.Scanning and "searching..." or (hasList and ("live  ·  " .. Hash.Stats.Live) or (nC > 0 and "folders only" or "not found"))
	App.SideHook.Dot.BackgroundColor3 = AR.Hooked() and T.Good or T.Warn
	App.SideHook.Value.Text = AR.Hooked() and "armed" or Hash.Stats.Spy
	-- loadout: rescan now and then (sooner while it hasn't been found)
	if now - AR.LoadoutScanAt > (AR.LoadoutFrom == "not found yet" and 30 or 120) then task.spawn(AR.ScanLoadout) end
	if now - App.T.Prune > 30 then
		App.T.Prune = now
		Theme.Prune()
	end
end
function App.LobbyTick()
	App.Data = {}
	pcall(App.FarmCheck)   -- a limit reached: no next join
	if App.EQ.Teaching then U.Safe("equip learning", App.EQ.TeachTick) end
	if App.EQ.OpenTeaching then U.Safe("inventory teaching", App.EQ.OpenTick) end
	local okJ, errJ = pcall(AJ.Step)
	if not okJ then Con.Log("WARN", "auto join: " .. tostring(errJ)) end
	pcall(App.JoinCheck)
	if Cfg.AutoPlay and os.clock() - (AR.LoadoutScanAt or -math.huge) > 15 then task.spawn(AR.ScanLoadout) end
	pcall(App.UpdateHud)
	local sep = '<font color="' .. T.Hex(T.Muted) .. '">   ·   </font>'
	App.StatusL.Text = "Lobby" .. sep .. U.Esc(AJ.Why or "")
	local col = AJ.Teaching and T.Warn or (Cfg.AutoJoin and T.Good or T.Muted)
	App.StatusR.Text = '<font color="' .. T.Hex(col) .. '">●</font> Auto join' .. sep .. Cfg.ToggleKey .. " hides"
	if App.Visible and not App.Minimized then
		local fn = App.PageUpdate[Cfg.Page]
		if fn then
			local ok, err = pcall(fn)
			if not ok then Con.Log("WARN", "page " .. tostring(Cfg.Page) .. ": " .. tostring(err)) end
		end
	end
	App.NavDot("Auto join", col)
	App.SideList.Dot.BackgroundColor3 = T.Muted
	App.SideList.Value.Text = "in the lobby"
	App.SideHook.Dot.BackgroundColor3 = AR.Hooked() and T.Good or T.Warn
	App.SideHook.Value.Text = AR.Hooked() and "armed" or Hash.Stats.Spy
	local now = os.clock()
	if now - App.T.Prune > 30 then
		App.T.Prune = now
		Theme.Prune()
	end
end
function App.Beat()
	local now = os.clock()
	if Live.Lobby then
		-- no towers, waves or scans in the lobby
		if now - App.T.Stats > 0.5 then
			App.T.Stats = now
			local ok, err = pcall(App.LobbyTick)
			if not ok then Con.Log("WARN", "lobby tick: " .. tostring(err)) end
		end
		return
	end
	-- one heavy job per frame: they used to all land on the same frame every second (and every 5s with the scan).
	-- The tower list first, so the tick after it reads fresh towers; the rest wait a frame or two at most
	if (Reg.Dirty and now - Reg.Last > 0.25) or now - Reg.Last > 0.5 then
		local ok, err = pcall(Reg.Rebuild)
		if not ok then Con.Log("WARN", "rebuild: " .. tostring(err)) end
		ok, err = pcall(App.Sync)
		if not ok then Con.Log("WARN", "sync: " .. tostring(err)) end
		ok, err = pcall(AR.Track)
		if not ok then Con.Log("WARN", "auto-replace: " .. tostring(err)) end
		pcall(SR.Track)
		return
	end
	if now - App.T.Stats > 0.5 then
		App.T.Stats = now
		local ok, err = pcall(App.Tick)
		if not ok then Con.Log("WARN", "tick: " .. tostring(err)) end
		return
	end
	if now - App.T.AR > 1 then
		App.T.AR = now
		local ok, err = pcall(AR.Step)
		if not ok then Con.Log("WARN", "auto-replace step: " .. tostring(err)) end
		return
	end
	if now - App.T.Scan > 5 then
		App.T.Scan = now
		pcall(D.Scan)
		return
	end
	-- the slow fallback search through memory (getgc): only while the game's list isn't found, and not often
	if now - App.T.Sweep > 12 then
		App.T.Sweep = now
		pcall(Hash.Sweep)
	end
end
On(S.RunService.Heartbeat, function()
	if not Live.Alive then return end
	local t0 = os.clock()
	local ok, err = pcall(App.Beat)
	if not ok then Con.Log("WARN", "frame: " .. tostring(err)) end
	Perf.Add((os.clock() - t0) * 1000, true)
end)

--// ==========================================================
--// GUIDE MODE: a strategy shown as steps for YOU to do. Wspr sends nothing to the game here: it reads the match
--// (your towers, wave, cash) and shows the way: a card with the step to do now, a glowing ring on the spot to
--// place on, an outline on the tower to upgrade, and it moves on by itself when it sees you did it.
--// ==========================================================
GD.On, GD.Rev = false, 0
GD.LIMIT_WAIT = 4   -- seconds a place step waits at the game's limit before it's skipped
GD.NICE = { "Nice!", "Done!", "Clean!", "Perfect!", "Smooth!", "Got it!", "Easy!" }
function GD.Kind(k)
	if k == "place" then return "PLACE", T.Good end
	if k == "upgrade" then return "UPGRADE", T.Accent end
	if k == "sell" then return "SELL", T.Bad end
	if k == "act" then return "ABILITY", T.Violet end
	if k == "skip" then return "SKIP", T.Warn end
	if k == "speed" then return "SPEED", T.Info end
	return "STEP", T.Sub
end
-- a strategy's steps, ready to guide: upgrades in a row on the same tower become one goal ("Refractor to 2 · 4")
function GD.Build(rec)
	local out, cum = {}, {}
	for i, s in ipairs(rec.Steps) do
		local base = type(s.Ref) == "number" and rec.Steps[s.Ref]
		local tower = base and base.Tower
		if s.K == "place" then
			local p = type(s.Pos) == "table" and AR.Dec(s.Pos)
			local pos = typeof(p) == "CFrame" and p.Position or p
			if typeof(pos) == "Vector3" then
				table.insert(out, { K = "place", Ref = i, Tower = s.Tower, Pos = pos, Wave = s.Wave, Start = s.Start })
			end
		elseif s.K == "upgrade" and type(s.Ref) == "number" and type(s.Path) == "number" then
			cum[s.Ref] = cum[s.Ref] or {}
			cum[s.Ref][s.Path] = (cum[s.Ref][s.Path] or 0) + 1
			local last = out[#out]
			if not (last and last.K == "upgrade" and last.Ref == s.Ref) then
				last = { K = "upgrade", Ref = s.Ref, Tower = tower, Count = 0, Wave = s.Wave, Start = s.Start }
				table.insert(out, last)
			end
			last.Count += 1
			last.Want = table.clone(cum[s.Ref])
		elseif s.K == "sell" and type(s.Ref) == "number" then
			table.insert(out, { K = "sell", Ref = s.Ref, Tower = tower, Wave = s.Wave })
		elseif s.K == "act" and type(s.Ref) == "number" then
			table.insert(out, { K = "act", Ref = s.Ref, Tower = tower, Remote = s.Remote, Label = s.Label, Wave = s.Wave })
		elseif s.K == "skip" then
			table.insert(out, { K = "skip", Wave = s.Wave })
		elseif s.K == "speed" then
			local args = { n = tonumber(s.N) or 0 }
			for j = 1, args.n do
				local e = type(s.Args) == "table" and (s.Args[j] or s.Args[tostring(j)])
				if type(e) == "table" then args[j] = AR.Dec(e) end
			end
			table.insert(out, { K = "speed", Speed = SR.SpeedText(SR.SpeedValue(args, s.Remote)), Wave = s.Wave })
		end
	end
	return out
end
-- the levels an upgrade goal means, as a full list ({ 2, 4 }), for this many paths
function GD.Target(st, paths)
	local t = {}
	-- every path, even ones the strategy never touched ("3-0", not "3"): TDX towers have two
	local n = math.max(tonumber(paths) or 2, 2)
	for p in pairs(st.Want or {}) do if p > n then n = p end end
	for p = 1, n do t[p] = (st.Want or {})[p] or 0 end
	return t
end
-- levels the way players write them: 3-2
function GD.LvText(t) return table.concat(t, "-") end
-- the path to press next for an upgrade goal, and how many levels are left on it
function GD.NextPath(st, lv)
	if not lv then return nil end
	local t = GD.Target(st, #lv)
	for p = 1, #t do if (lv[p] or 0) < t[p] then return p, t[p] - (lv[p] or 0) end end
	return nil
end
function GD.Tower(st)
	local h = st.Ref and GD.Link[st.Ref]
	return h and AR.FindByHash(h) or nil, h
end
function GD.UpCost(e, path)
	local obj = e and e.Obj
	if type(obj) ~= "table" then return nil end
	local ok, cost = pcall(function()
		local g = AR.Game()
		local mult = (g and g.GC and type(g.GC.GetTowerCostMultiplier) == "function") and g.GC.GetTowerCostMultiplier(e.Name) or 1
		return obj.LevelHandler:GetLevelUpgradeCost(path, 1, obj.BuffHandler:GetDiscount(), mult, obj:GetDynamicPriceScalingData())
	end)
	return (ok and type(cost) == "number") and cost or nil
end
-- what the current step costs right now (nil: no cost, or not known)
function GD.Cost(st)
	if st.K == "place" then return AR.TowerCost(st.Tower) end
	if st.K == "upgrade" then
		local e = GD.Tower(st)
		local lv = e and AR.ParseLevel(e.Level)
		if not lv then return nil end
		local t = GD.Target(st, #lv)
		for p = 1, #t do if (lv[p] or 0) < t[p] then return GD.UpCost(e, p) end end
	end
	return nil
end
function GD.LinkTower(ref, e)
	local h = tostring(e.Hash)
	GD.Link[ref] = h
	GD.Linked[h] = ref
end
-- true: done; "drop": can't happen any more (its tower was skipped or is gone); false: not yet
function GD.IsDone(st)
	local w = tonumber((App.Data or {}).Wave)
	if st.K == "place" then
		if GD.Link[st.Ref] then return true end
		local key, best, bd, fresh = AR.Key(st.Tower), nil, 6, nil
		for _, e in ipairs(Reg.List) do
			if e.Mine and e.Hash ~= nil and e.Name and AR.Key(e.Name) == key and not GD.Linked[tostring(e.Hash)] then
				local p = D.Pivot(e.M)
				if p then
					local d = Vector2.new(p.X - st.Pos.X, p.Z - st.Pos.Z).Magnitude
					if d < bd then best, bd = e, d end
					if not fresh and not GD.Known[tostring(e.Hash)] then fresh = e end
				end
			end
		end
		-- on the spot, or a new one of that tower anywhere (you put it somewhere else: the guide follows it)
		best = best or fresh
		if best then GD.LinkTower(st.Ref, best) st.Limit = nil return true end
		-- a tower you didn't bring can't be placed: skipped at once, with its upgrades, sells and abilities
		if not App.IsEquipped(st.Tower) then
			GD.Unequipped += 1
			GD.UnequippedNames[st.Tower] = true
			return "drop", tostring(st.Tower) .. " isn't equipped"
		end
		-- the game won't let you place it (your team already has the most of it, or the tower limit): after a few
		-- seconds of that the step is skipped, with the steps for that tower. The next ones of that kind go at once
		local ok, why = AR.CanPlace(st.Tower)
		if ok == false and why and string.find(why, "limit", 1, true) then
			st.Limit = why
			st.LimitAt = st.LimitAt or os.clock()
			if GD.LimitHit[key] or os.clock() - st.LimitAt >= GD.LIMIT_WAIT then
				GD.LimitHit[key] = true
				GD.LimitN += 1
				return "drop", why
			end
		else
			st.Limit, st.LimitAt = nil, nil
			GD.LimitHit[key] = nil
		end
		return false
	end
	if st.K == "skip" then
		if not st.Wave then return true end
		if VS.YouVoted[st.Wave] or VS.Done[st.Wave] then return true end
		return (w and w > st.Wave) and true or false
	end
	if st.K == "speed" then
		if GD.SpeedSeen > 0 then GD.SpeedSeen -= 1 return true end
		return (st.Wave and w and w > st.Wave) and true or false
	end
	-- the rest are about one of the strategy's towers
	if not GD.Link[st.Ref] then return "drop", "its tower wasn't placed" end
	local e, h = GD.Tower(st)
	if st.K == "sell" then
		if e then return false end
		if SR.BeingReplaced(h) then return false end
		return true
	end
	if not e then
		if SR.BeingReplaced(h) then return false end
		return "drop", "its tower is gone"
	end
	if st.K == "upgrade" then
		local lv = AR.ParseLevel(e.Level)
		if not lv then return false end
		for p, n in pairs(st.Want or {}) do if (lv[p] or 0) < n then return false end end
		return true
	end
	if st.K == "act" then
		local seen = GD.ActSeen[h]
		if seen then
			for i, r in ipairs(seen) do
				if r == st.Remote then table.remove(seen, i) return true end
			end
		end
		return false
	end
	return false
end
-- your own clicks the guide waits for (an ability, a speed change), from the remote hook
function GD.OnAct(h, remote)
	GD.ActSeen[h] = GD.ActSeen[h] or {}
	table.insert(GD.ActSeen[h], remote)
	if #GD.ActSeen[h] > 20 then table.remove(GD.ActSeen[h], 1) end
end
function GD.OnSpeed() GD.SpeedSeen = math.min(GD.SpeedSeen + 1, 5) end
function GD.OnRemap(old, new)
	GD.Known[tostring(new)] = true   -- a tower auto-replace put back is never "one you just placed"
	for ref, h in pairs(GD.Link) do
		if h == tostring(old) then
			GD.Link[ref] = tostring(new)
			GD.Linked[tostring(old)] = nil
			GD.Linked[tostring(new)] = ref
		end
	end
end
function GD.Start(rec, title)
	if Live.Lobby then return false, "join a match first" end
	if SR.Playing() then return false, "stop the replay first" end
	local steps = GD.Build(rec)
	if #steps == 0 then return false, "this one has no steps to guide" end
	if GD.On then GD.Stop(true) end
	GD.Rec, GD.Title, GD.Steps = rec, title or rec.Name or "Strategy", steps
	GD.I, GD.DoneN, GD.DoneSet, GD.Paused, GD.Hold, GD.Finished = 1, 0, {}, false, false, false
	GD.Link, GD.Linked, GD.Known, GD.ActSeen, GD.SpeedSeen = {}, {}, {}, {}, 0
	GD.LimitHit, GD.LimitN, GD.Unequipped, GD.UnequippedNames = {}, 0, 0, {}
	GD.Since, GD.NextCheck = os.clock(), 0
	pcall(Reg.Rebuild)
	for _, e in ipairs(Reg.List) do if e.Mine and e.Hash ~= nil then GD.Known[tostring(e.Hash)] = true end end
	GD.On = true
	GD.BuildUI()
	-- started partway through: the towers you already have count as their place steps, and every step they
	-- already did (levels reached) is passed
	local linked = GD.CatchUp()
	GD.Check(true)
	GD.Show(false)
	if GD.I > 1 then
		App.Flash("Caught up: " .. U.Plural(GD.I - 1, "step") .. " passed" .. (linked > 0 and (" (" .. U.Plural(linked, "tower") .. " found)") or ""), T.Good)
	end
	-- towers the strategy uses that you didn't bring: say so now, their steps are skipped when they come up
	local missing, seen = {}, {}
	for _, st in ipairs(GD.Steps) do
		if st.K == "place" and not seen[AR.Key(st.Tower)] and not App.IsEquipped(st.Tower) then
			seen[AR.Key(st.Tower)] = true
			table.insert(missing, tostring(st.Tower))
		end
	end
	if #missing > 0 then
		task.delay(1.5, function()
			if GD.On then App.Flash("Not equipped: " .. table.concat(missing, ", ") .. ". Their steps will be skipped.", T.Warn) end
		end)
	end
	Con.Event("info", "Guide started: " .. GD.Title .. (GD.I > 1 and (" at step " .. GD.I) or ""))
	return true
end
-- pair the towers you already have with the strategy's place steps of the same kind: the first steps of that
-- kind, each with the nearest of your towers (they don't have to be on the exact spot). How many it linked
function GD.CatchUp()
	local byType, n = {}, 0
	for _, e in ipairs(Reg.List) do
		if e.Mine and e.Hash ~= nil and e.Name and e.M and not GD.Linked[tostring(e.Hash)] then
			local k = AR.Key(e.Name)
			byType[k] = byType[k] or {}
			table.insert(byType[k], e)
		end
	end
	for k, towers in pairs(byType) do
		local steps = {}
		for _, st in ipairs(GD.Steps) do
			if st.K == "place" and AR.Key(st.Tower) == k and not GD.Link[st.Ref] then table.insert(steps, st) end
		end
		local take = math.min(#towers, #steps)
		local open, free = {}, {}
		for i = 1, take do open[i] = steps[i] end
		for i, e in ipairs(towers) do free[i] = { E = e, P = D.Pivot(e.M) } end
		-- nearest pair first, until every one of those steps has a tower
		for _ = 1, take do
			local bi, bj, bd = nil, nil, math.huge
			for i, st in pairs(open) do
				for j, f in pairs(free) do
					local d = f.P and Vector2.new(f.P.X - st.Pos.X, f.P.Z - st.Pos.Z).Magnitude or 1e6
					if d < bd then bi, bj, bd = i, j, d end
				end
			end
			if not bi then break end
			GD.LinkTower(open[bi].Ref, free[bj].E)
			open[bi], free[bj] = nil, nil
			n += 1
		end
	end
	return n
end
function GD.Stop(quiet)
	GD.On = false
	if GD.Conn then Live.Drop(GD.Conn) GD.Conn = nil end
	if GD.Glow then pcall(function() GD.Glow:Destroy() end) GD.Glow = nil end
	if GD.C and GD.C.DragConn then Live.Drop(GD.C.DragConn) GD.C.DragConn = nil end
	local gui = GD.Gui
	GD.Gui = nil
	if gui then
		local i = table.find(App.Guis, gui)
		if i then table.remove(App.Guis, i) end
		local card = GD.C and GD.C.Card
		if card and not quiet then
			U.Tween(card, 0.25, { Position = card.Position + UDim2.fromOffset(40, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			task.delay(0.26, function() pcall(function() gui:Destroy() end) end)
		else
			pcall(function() gui:Destroy() end)
		end
	end
	GD.C = nil
end
-- move on: done (with a little party), or skipped
function GD.Advance(done, why)
	local st = GD.Steps[GD.I]
	if done and not GD.DoneSet[GD.I] then
		GD.DoneSet[GD.I] = true
		GD.DoneN += 1
	end
	if why then Con.Log("INFO", "guide: skipped step " .. GD.I .. " (" .. why .. ")") end
	GD.I += 1
	GD.Since = os.clock()
	GD.Hold = false
	if GD.I > #GD.Steps then
		GD.Finished = true
		GD.Show(true, "finish")
	else
		GD.Show(true, done and "done" or "skip")
	end
end
function GD.Next()
	if not GD.On then return end
	if GD.Finished then GD.Stop() return end
	local st = GD.Steps[GD.I]
	local ok = st and GD.IsDone(st)
	GD.Advance(ok == true, ok ~= true and "you skipped it" or nil)
end
function GD.Back()
	if not GD.On then return end
	if GD.Finished then GD.Finished = false GD.I = #GD.Steps + 1 end
	if GD.I > 1 then
		GD.I -= 1
		GD.Hold = true   -- an earlier step, just to look at: it waits for Next
		GD.Show(true, "back")
	end
end
function GD.Check(quiet)
	if not GD.On or GD.Paused or GD.Hold or GD.Finished then return end
	if os.clock() - (Reg.Last or 0) > 1 then pcall(Reg.Rebuild) end
	local moved = 0
	while GD.On and not GD.Finished and moved < (quiet and 5000 or 30) do
		local st = GD.Steps[GD.I]
		if not st then break end
		local ok, why = GD.IsDone(st)
		if ok == "drop" then
			moved += 1
			GD.Advance(false, why)
		elseif ok then
			moved += 1
			GD.Advance(true)
		else
			break
		end
	end
end

-- ---------- the look ----------
function GD.Burst(parent, at, n, spread)
	local cols = { T.Accent, T.Good, T.Warn, T.Info, T.Violet, rgb(255, 92, 138) }
	for _ = 1, n do
		local f = U.Frame({ Parent = parent, BackgroundColor3 = cols[math.random(#cols)], BackgroundTransparency = 0, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(at.X, at.Y), Size = UDim2.fromOffset(math.random(4, 7), math.random(7, 12)), Rotation = math.random(0, 360), ZIndex = 30 })
		if math.random() < 0.4 then U.Corner(UDim.new(1, 0)).Parent = f end
		local ang = math.random() * math.pi * 2
		local dist = (spread or 60) * (0.45 + math.random())
		local to = at + Vector2.new(math.cos(ang) * dist, math.sin(ang) * dist * 0.8 - 12)
		local t = 0.55 + math.random() * 0.45
		U.Tween(f, t, { Position = UDim2.fromOffset(to.X, to.Y + 26), Rotation = f.Rotation + math.random(-260, 260), BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)
		task.delay(t + 0.05, function() pcall(function() f:Destroy() end) end)
	end
end
-- "Nice!" rising out of the icon
function GD.Float(parent, at, text, col)
	local l = U.Text({ Parent = parent, Text = text, Font = T.Black, TextSize = 16, TextColor3 = col, TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(at.X, at.Y), Size = UDim2.fromOffset(120, 22), ZIndex = 31, TextTruncate = Enum.TextTruncate.None })
	U.New("UIStroke", { Parent = l, Color = T.Ink, Thickness = 1.5, Transparency = 0.3 })
	U.Tween(l, 0.9, { Position = UDim2.fromOffset(at.X, at.Y - 34), TextTransparency = 1 }, Enum.EasingStyle.Quad)
	task.delay(0.95, function() pcall(function() l:Destroy() end) end)
end
-- the outline on the tower a step is about
function GD.SetGlow(model, col)
	if not model then
		if GD.Glow then GD.Glow.Enabled = false end
		return
	end
	if not GD.Glow then
		GD.Glow = U.New("Highlight", { Name = "WsprGuideGlow", DepthMode = Enum.HighlightDepthMode.AlwaysOnTop, Parent = App.World })
	end
	GD.Glow.Adornee = model
	GD.Glow.FillColor, GD.Glow.OutlineColor = col, col
	GD.Glow.Enabled = true
end
-- an oval on the ground: the screen size of a circle of radius r around pos (nil when it's behind the camera)
function GD.Oval(cam, pos, r)
	local v = cam:WorldToViewportPoint(pos)
	if v.Z <= 0 then return nil, Vector2.new(v.X, v.Y), v.Z end
	local c = Vector2.new(v.X, v.Y)
	local a3 = cam:WorldToViewportPoint(pos + Vector3.new(r, 0, 0))
	local b3 = cam:WorldToViewportPoint(pos + Vector3.new(0, 0, r))
	local a, b = Vector2.new(a3.X, a3.Y) - c, Vector2.new(b3.X, b3.Y) - c
	local w = math.clamp(2 * math.sqrt(a.X * a.X + b.X * b.X), 14, 700)
	local h = math.clamp(2 * math.sqrt(a.Y * a.Y + b.Y * b.Y), 8, 700)
	return Vector2.new(w, h), c, v.Z
end
-- one marker: oval + ripple + beam + label, or an arrow at the screen's edge when it's off screen
function GD.NewMarker(parent, big)
	local M = {}
	M.Root = U.Frame({ Parent = parent, Size = UDim2.fromScale(1, 1), ZIndex = 2 })
	M.Fill = U.Frame({ Parent = M.Root, AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = T.Good, BackgroundTransparency = 0.82, ZIndex = 2 })
	U.Corner(UDim.new(1, 0)).Parent = M.Fill
	M.Ring = U.Frame({ Parent = M.Root, AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 3 })
	U.Corner(UDim.new(1, 0)).Parent = M.Ring
	M.RingS = U.New("UIStroke", { Parent = M.Ring, Thickness = big and 3 or 2, Color = T.Good })
	M.Ripple = U.Frame({ Parent = M.Root, AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 2 })
	U.Corner(UDim.new(1, 0)).Parent = M.Ripple
	M.RipS = U.New("UIStroke", { Parent = M.Ripple, Thickness = 2, Color = T.Good })
	if big then
		M.Beam = U.Frame({ Parent = M.Root, AnchorPoint = Vector2.new(0.5, 1), BackgroundColor3 = T.Good, BackgroundTransparency = 0, Size = UDim2.fromOffset(3, 70), ZIndex = 3 })
		U.New("UIGradient", { Parent = M.Beam, Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.6, 0.35), NumberSequenceKeypoint.new(1, 0.1) }) })
		M.Tag = U.Frame({ Parent = M.Root, AnchorPoint = Vector2.new(0.5, 1), BackgroundColor3 = T.Card, BackgroundTransparency = 0.05, Size = UDim2.fromOffset(170, 34), ZIndex = 5 })
		U.Corner(UDim.new(1, 0)).Parent = M.Tag
		M.TagS = U.New("UIStroke", { Parent = M.Tag, Thickness = 1.5, Color = T.Good, Transparency = 0.1 })
		M.TagIcon = U.Frame({ Parent = M.Tag, Position = UDim2.fromOffset(4, 4), Size = UDim2.fromOffset(26, 26), ZIndex = 6 })
		M.TagText = U.Text({ Parent = M.Tag, Text = "", Font = T.Bold, TextSize = 12, TextColor3 = T.Text, Position = UDim2.fromOffset(36, 0), Size = UDim2.new(1, -46, 1, 0), ZIndex = 6 })
		M.Arrow = U.Frame({ Parent = M.Root, AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = T.Good, BackgroundTransparency = 0.1, Size = UDim2.fromOffset(38, 38), Visible = false, ZIndex = 6 })
		U.Corner(UDim.new(1, 0)).Parent = M.Arrow
		U.New("UIStroke", { Parent = M.Arrow, Thickness = 2, Color = T.White, Transparency = 0.5 })
		M.Chev = U.Frame({ Parent = M.Arrow, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(14, 14), ZIndex = 7 })
		for _, rot in ipairs({ 45, -45 }) do
			U.Frame({ Parent = M.Chev, AnchorPoint = Vector2.new(1, 0.5), BackgroundColor3 = T.White, BackgroundTransparency = 0, Position = UDim2.new(1, -1, 0.5, rot > 0 and -3 or 3),
				Size = UDim2.fromOffset(10, 3), Rotation = rot, ZIndex = 7 })
		end
	else
		M.Num = U.Text({ Parent = M.Root, Text = "", Font = T.Black, TextSize = 12, TextColor3 = T.Text, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(24, 18), ZIndex = 4 })
		U.New("UIStroke", { Parent = M.Num, Color = T.Ink, Thickness = 1.5, Transparency = 0.2 })
	end
	return M
end
function GD.PaintMarker(M, col)
	if M.Col == col then return end
	M.Col = col
	M.Fill.BackgroundColor3, M.RingS.Color, M.RipS.Color = col, col, col
	if M.Beam then M.Beam.BackgroundColor3, M.TagS.Color, M.Arrow.BackgroundColor3 = col, col, col end
end
-- per frame: place it (pos = the ground point; up = how high the label floats above it)
function GD.PlaceMarker(M, cam, pos, r, t, up)
	if not pos then M.Root.Visible = false return end
	M.Root.Visible = true
	local size, c, z = GD.Oval(cam, pos, r)
	local vp = cam.ViewportSize
	local onScreen = size and c.X > -40 and c.X < vp.X + 40 and c.Y > -40 and c.Y < vp.Y + 40
	for _, k in ipairs({ "Fill", "Ring", "Ripple", "Beam", "Tag", "Num" }) do if M[k] then M[k].Visible = onScreen and true or false end end
	if M.Arrow then M.Arrow.Visible = not onScreen end
	if not onScreen then
		if M.Arrow then
			local mid = vp / 2
			local d = c - mid
			if z and z <= 0 then d = -d end
			if d.Magnitude < 1 then d = Vector2.new(0, 1) end
			local k = math.min((mid.X - 34) / math.max(math.abs(d.X), 1e-3), (mid.Y - 34) / math.max(math.abs(d.Y), 1e-3))
			local at = mid + d * k
			M.Arrow.Position = UDim2.fromOffset(at.X, at.Y)
			M.Arrow.Rotation = math.deg(math.atan2(d.Y, d.X))
			M.Arrow.Size = UDim2.fromOffset(38 + math.sin(t * 5) * 3, 38 + math.sin(t * 5) * 3)
		end
		return
	end
	local pulse = 1 + math.sin(t * 4) * 0.06
	local at = UDim2.fromOffset(c.X, c.Y)
	M.Fill.Position, M.Ring.Position, M.Ripple.Position = at, at, at
	M.Fill.Size = UDim2.fromOffset(size.X * pulse, size.Y * pulse)
	M.Ring.Size = UDim2.fromOffset(size.X * pulse, size.Y * pulse)
	M.RingS.Transparency = 0.1 + (math.sin(t * 4) + 1) * 0.12
	local ph = (t % 1.4) / 1.4
	M.Ripple.Size = UDim2.fromOffset(size.X * (1 + ph * 0.9), size.Y * (1 + ph * 0.9))
	M.RipS.Transparency = 0.15 + ph * 0.85
	if M.Beam then
		local top = cam:WorldToViewportPoint(pos + Vector3.new(0, up or 6, 0))
		local tipY = math.min(top.Y, c.Y - 40)
		local bob = math.sin(t * 2.6) * 4
		M.Beam.Position = UDim2.fromOffset(c.X, c.Y)
		M.Beam.Size = UDim2.fromOffset(3, math.max(0, c.Y - tipY + bob))
		M.Tag.Position = UDim2.fromOffset(c.X, tipY - bob)
	end
	if M.Num then M.Num.Position = UDim2.fromOffset(c.X, c.Y) end
end

function GD.BuildUI()
	if GD.Gui then pcall(function() GD.Gui:Destroy() end) end
	local gui = U.New("ScreenGui", { Name = "WsprGuide", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 61 })
	GD.Gui = gui
	table.insert(App.Guis, gui)
	local C = {}
	GD.C = C
	C.Marks = U.Frame({ Parent = gui, Size = UDim2.fromScale(1, 1) })
	C.Main = GD.NewMarker(C.Marks, true)
	C.Ghosts = { GD.NewMarker(C.Marks, false), GD.NewMarker(C.Marks, false) }
	-- the card
	local W, H = 344, 300
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local pos = type(Cfg.GuidePos) == "table" and Vector2.new(tonumber(Cfg.GuidePos[1]) or 0, tonumber(Cfg.GuidePos[2]) or 0) or Vector2.new(vp.X - W - 18, vp.Y * 0.5 - H / 2)
	pos = Vector2.new(math.clamp(pos.X, 0, math.max(0, vp.X - W)), math.clamp(pos.Y, 0, math.max(0, vp.Y - H)))
	-- box: what moves (the glow behind, the card on top); card: what you see
	local box = U.Frame({ Parent = gui, Size = UDim2.fromOffset(W, H), Position = UDim2.fromOffset(pos.X + 60, pos.Y), ZIndex = 10 })
	local glow = U.New("ImageLabel", { Parent = box, BackgroundTransparency = 1, Image = "rbxassetid://6014261993", ImageColor3 = T.Accent, ImageTransparency = 0.55,
		ScaleType = Enum.ScaleType.Slice, SliceCenter = Rect.new(49, 49, 450, 450), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 70, 1, 70), ZIndex = 9 })
	glow:SetAttribute("WsprFixed", true)
	local card = U.Frame({ Parent = box, BackgroundColor3 = T.Card, BackgroundTransparency = 0.04, Size = UDim2.fromScale(1, 1), ZIndex = 10 })
	C.Card, C.Home, C.Glow = box, pos, glow
	U.Corner(16).Parent = card
	C.Stroke = U.New("UIStroke", { Parent = card, Thickness = 1.6, Color = T.White, Transparency = 0 })
	C.StrokeG = U.New("UIGradient", { Parent = C.Stroke, Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, T.Accent), ColorSequenceKeypoint.new(0.35, T.Violet), ColorSequenceKeypoint.new(0.7, T.Info), ColorSequenceKeypoint.new(1, T.Accent) }) })
	-- header (drag it from here)
	local head = U.Text({ Class = "TextButton", Parent = card, Text = "", Size = UDim2.new(1, 0, 0, 44), ZIndex = 11 })
	U.Logo(card, 26, { Position = UDim2.fromOffset(14, 11), ZIndex = 12 })
	local ttl = U.Text({ Parent = card, Text = "GUIDE", Font = T.Black, TextSize = 13, TextColor3 = T.White, Position = UDim2.fromOffset(48, 9), Size = UDim2.fromOffset(120, 16), ZIndex = 12 })
	U.New("UIGradient", { Parent = ttl, Color = ColorSequence.new(T.AccentHi, T.Info) })
	C.Name = U.Text({ Parent = card, Text = GD.Title, Font = T.Regular, TextSize = 11, TextColor3 = T.Sub, Position = UDim2.fromOffset(48, 25), Size = UDim2.new(1, -150, 0, 13), ZIndex = 12 })
	C.Count = U.Text({ Parent = card, Text = "", Font = T.Bold, TextSize = 12, TextColor3 = T.Text, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -44, 0, 15), Size = UDim2.fromOffset(70, 14), ZIndex = 12 })
	local close = U.Text({ Class = "TextButton", Parent = card, Text = "", BackgroundColor3 = T.White, BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 10), Size = UDim2.fromOffset(28, 24), ZIndex = 12 })
	U.Corner(7).Parent = close
	local setX = App.WinIcon("close", close)
	close.MouseEnter:Connect(function() U.Look(close, { BackgroundTransparency = 0 }, true) close.BackgroundColor3 = rgb(232, 17, 35) setX(T.White) end)
	close.MouseLeave:Connect(function() U.Look(close, { BackgroundTransparency = 1 }, true) setX(T.Sub) end)
	close.MouseButton1Click:Connect(function() GD.Stop() App.Flash("Guide closed", T.Sub) end)
	-- progress
	local track = U.Frame({ Parent = card, BackgroundColor3 = T.Raised, BackgroundTransparency = 0, Position = UDim2.fromOffset(14, 46), Size = UDim2.new(1, -28, 0, 5), ZIndex = 11 })
	U.Corner(UDim.new(1, 0)).Parent = track
	C.Prog = U.Frame({ Parent = track, BackgroundColor3 = T.White, BackgroundTransparency = 0, Size = UDim2.fromScale(0, 1), ZIndex = 12 })
	U.Corner(UDim.new(1, 0)).Parent = C.Prog
	U.New("UIGradient", { Parent = C.Prog, Color = ColorSequence.new(T.Accent, T.Info) })
	-- the step (a CanvasGroup, so it can slide and fade as one piece)
	local main = U.New("CanvasGroup", { Parent = card, BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 58), Size = UDim2.new(1, 0, 0, 80), ZIndex = 11 })
	C.MainG = main
	C.Halo = U.Frame({ Parent = main, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(46, 40), Size = UDim2.fromOffset(66, 66), BackgroundColor3 = T.Good, BackgroundTransparency = 0.85, ZIndex = 11 })
	U.Corner(UDim.new(1, 0)).Parent = C.Halo
	C.HaloS = U.New("UIStroke", { Parent = C.Halo, Thickness = 2, Color = T.Good, Transparency = 0.2 })
	C.IconBox = U.Frame({ Parent = main, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(46, 40), Size = UDim2.fromOffset(52, 52), ZIndex = 12 })
	C.Chip = U.Text({ Parent = main, Text = "", Font = T.Black, TextSize = 10, TextColor3 = T.Good, BackgroundColor3 = T.Good, BackgroundTransparency = 0.82,
		TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(88, 6), Size = UDim2.fromOffset(70, 18), ZIndex = 12 })
	U.Corner(UDim.new(1, 0)).Parent = C.Chip
	C.Title = U.Text({ Parent = main, Text = "", Font = T.Black, TextSize = 18, TextColor3 = T.Text, Position = UDim2.fromOffset(88, 27), Size = UDim2.new(1, -100, 0, 22), ZIndex = 12 })
	C.Detail = U.Text({ Parent = main, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, Position = UDim2.fromOffset(88, 51), Size = UDim2.new(1, -100, 0, 26), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 12 })
	-- when / cash
	C.WaveChip = U.Frame({ Parent = card, BackgroundColor3 = T.Raised, BackgroundTransparency = 0, Position = UDim2.fromOffset(14, 148), Size = UDim2.fromOffset(98, 30), ZIndex = 11 })
	U.Corner(9).Parent = C.WaveChip
	C.WaveDot = U.Frame({ Parent = C.WaveChip, AnchorPoint = Vector2.new(0, 0.5), BackgroundColor3 = T.Warn, BackgroundTransparency = 0, Position = UDim2.new(0, 10, 0.5, 0), Size = UDim2.fromOffset(8, 8), ZIndex = 12 })
	U.Corner(UDim.new(1, 0)).Parent = C.WaveDot
	C.WaveT = U.Text({ Parent = C.WaveChip, Text = "", Font = T.Bold, TextSize = 12, TextColor3 = T.Text, Position = UDim2.fromOffset(24, 0), Size = UDim2.new(1, -28, 1, 0), ZIndex = 12 })
	C.CashTrack = U.Frame({ Parent = card, BackgroundColor3 = T.Raised, BackgroundTransparency = 0, Position = UDim2.fromOffset(120, 148), Size = UDim2.new(1, -134, 0, 30), ZIndex = 11, ClipsDescendants = true })
	U.Corner(9).Parent = C.CashTrack
	C.CashFill = U.Frame({ Parent = C.CashTrack, BackgroundColor3 = T.Good, BackgroundTransparency = 0.55, Size = UDim2.fromScale(0, 1), ZIndex = 12 })
	U.Corner(9).Parent = C.CashFill
	C.Shine = U.New("UIGradient", { Parent = C.CashFill, Rotation = 0, Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(0.45, 0.6), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(0.55, 0.6), NumberSequenceKeypoint.new(1, 0.6) }) })
	C.CashT = U.Text({ Parent = C.CashTrack, Text = "", Font = T.Bold, TextSize = 12, TextColor3 = T.Text, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 13 })
	-- up next
	U.Text({ Parent = card, Text = "UP NEXT", Font = T.Black, TextSize = 10, TextColor3 = T.Muted, Position = UDim2.fromOffset(16, 188), Size = UDim2.fromOffset(100, 12), ZIndex = 11 })
	C.Next = {}
	for i = 1, 2 do
		local y = 204 + (i - 1) * 22
		local dot = U.Frame({ Parent = card, BackgroundColor3 = T.Muted, BackgroundTransparency = 0, Position = UDim2.fromOffset(18, y + 6), Size = UDim2.fromOffset(7, 7), ZIndex = 11 })
		U.Corner(UDim.new(1, 0)).Parent = dot
		local txt = U.Text({ Parent = card, Text = "", Font = T.Regular, TextSize = 12, TextColor3 = T.Sub, Position = UDim2.fromOffset(32, y), Size = UDim2.new(1, -46, 0, 18), ZIndex = 11 })
		C.Next[i] = { Dot = dot, Text = txt }
	end
	-- buttons
	local bar = U.Frame({ Parent = card, Position = UDim2.fromOffset(14, 256), Size = UDim2.new(1, -28, 0, 30), ZIndex = 11 })
	U.List(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center).Parent = bar
	U.Button(bar, "Back", "ghost", function() GD.Back() end, 62, 1)
	C.PauseB = U.Button(bar, "Pause", nil, function()
		GD.Paused = not GD.Paused
		C.PauseB.Text = GD.Paused and "Resume" or "Pause"
		GD.Show(false)
	end, 84, 2)
	C.NextB = U.Button(bar, "Skip  ›", "primary", function() GD.Next() end, W - 28 - 62 - 84 - 16, 3)
	-- drag
	local drag
	head.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			drag = { From = Vector2.new(input.Position.X, input.Position.Y), Pos = Vector2.new(box.Position.X.Offset, box.Position.Y.Offset) }
			local c
			c = input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					drag = nil
					c:Disconnect()
					C.Home = Vector2.new(box.Position.X.Offset, box.Position.Y.Offset)
					Cfg.GuidePos = { C.Home.X, C.Home.Y }
					Store.Save()
				end
			end)
		end
	end)
	C.DragConn = S.UserInputService.InputChanged:Connect(function(input)
		if drag and GD.C == C and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local d = Vector2.new(input.Position.X, input.Position.Y) - drag.From
			box.Position = UDim2.fromOffset(drag.Pos.X + d.X, drag.Pos.Y + d.Y)
		end
	end)
	table.insert(Live.Conns, C.DragConn)
	gui.Parent = App.Host
	-- slide in
	U.Tween(box, 0.45, { Position = UDim2.fromOffset(pos.X, pos.Y) })
	-- per frame: the shine, the pulse and the markers; four times a second: what's done
	local t0 = os.clock()
	GD.Conn = S.RunService.RenderStepped:Connect(function(dt)
		if not GD.On or GD.C ~= C or not Live.Alive then return end
		local t = os.clock() - t0
		pcall(GD.Frame, C, t, dt)
		if os.clock() >= (GD.NextCheck or 0) then
			GD.NextCheck = os.clock() + 0.25
			pcall(GD.Check)
			pcall(GD.Refresh)
		end
	end)
	table.insert(Live.Conns, GD.Conn)
end
-- the steps after the current one, for "up next"
function GD.Upcoming(n)
	local out = {}
	for i = GD.I + 1, math.min(#GD.Steps, GD.I + n) do table.insert(out, GD.Steps[i]) end
	return out
end
function GD.StepText(st)
	local wave = (st.Wave and not st.Start) and ("  ·  wave " .. st.Wave) or ""
	if st.K == "place" then return "Place " .. tostring(st.Tower) .. wave end
	if st.K == "upgrade" then return "Upgrade " .. tostring(st.Tower) .. " to " .. GD.LvText(GD.Target(st)) .. wave end
	if st.K == "sell" then return "Sell " .. tostring(st.Tower) .. wave end
	if st.K == "act" then return tostring(st.Tower) .. ": " .. tostring(st.Label or "ability") .. wave end
	if st.K == "skip" then return "Vote to skip" .. wave end
	if st.K == "speed" then return "Speed " .. tostring(st.Speed) .. wave end
	return "?"
end
-- fill the card with the current step (animate: slide the old one out first)
function GD.Show(animate, how)
	local C = GD.C
	if not C then return end
	GD.ShowTok = (GD.ShowTok or 0) + 1
	local tok = GD.ShowTok
	local function fill()
		if GD.C ~= C then return end
		local st = GD.Steps[GD.I]
		C.Count.Text = math.min(GD.I, #GD.Steps) .. " / " .. #GD.Steps
		U.Tween(C.Prog, 0.45, { Size = UDim2.fromScale(math.clamp((GD.I - 1) / math.max(1, #GD.Steps), 0, 1), 1) })
		for _, c in ipairs(C.IconBox:GetChildren()) do c:Destroy() end
		if GD.Finished or not st then
			C.Chip.Text, C.Chip.TextColor3, C.Chip.BackgroundColor3 = "DONE", T.Good, T.Good
			C.Title.Text = "Strategy complete!"
			C.Detail.Text = U.Plural(GD.DoneN, "step") .. " done out of " .. #GD.Steps .. ". GG!"
				.. ((GD.LimitN or 0) > 0 and ("  " .. U.Plural(GD.LimitN, "tower") .. " skipped (game limit).") or "")
				.. ((GD.Unequipped or 0) > 0 and ("  " .. U.Plural(GD.Unequipped, "tower") .. " skipped (not equipped).") or "")
			U.Logo(C.IconBox, 52, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
			C.Kind = T.Good
			C.NextB.Text = "Close"
			for _, row in ipairs(C.Next) do row.Dot.Visible, row.Text.Visible = false, false end
			GD.Refresh()
			return
		end
		local name, col = GD.Kind(st.K)
		C.Kind = col
		C.Chip.Text, C.Chip.TextColor3, C.Chip.BackgroundColor3 = name, col, col
		C.Chip.Size = UDim2.fromOffset(U.TextWidth(name, 10, T.Black) + 20, 18)
		if st.Tower then
			App.TowerIcon(C.IconBox, st.Tower, 52, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
		else
			local tile = U.Frame({ Parent = C.IconBox, BackgroundColor3 = col, BackgroundTransparency = 0.8, Size = UDim2.fromScale(1, 1) })
			U.Corner(14).Parent = tile
			U.Stroke(0.5, col, 1).Parent = tile
			U.Text({ Parent = tile, Text = st.K == "skip" and "»" or tostring(st.Speed or "x"), Font = T.Black, TextSize = st.K == "skip" and 26 or 16, TextColor3 = col:Lerp(T.White, 0.3),
				TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), TextTruncate = Enum.TextTruncate.None })
		end
		if st.K == "place" then
			C.Title.Text = tostring(st.Tower)
			C.Detail.Text = "Place it on the glowing ring."
		elseif st.K == "upgrade" then
			C.Title.Text = tostring(st.Tower)
			local e = GD.Tower(st)
			local lv = e and AR.ParseLevel(e.Level)
			local np, left = GD.NextPath(st, lv)
			C.Detail.Text = "Upgrade to " .. GD.LvText(GD.Target(st, lv and #lv)) .. (lv and ("  (now " .. GD.LvText(lv) .. ")") or "")
				.. (np and ("\nNext: path " .. np .. (left > 1 and (", " .. left .. " levels") or "")) or "")
		elseif st.K == "sell" then
			C.Title.Text = tostring(st.Tower)
			C.Detail.Text = "Sell the outlined tower."
		elseif st.K == "act" then
			C.Title.Text = tostring(st.Tower)
			C.Detail.Text = "Use: " .. tostring(st.Label or "its ability")
		elseif st.K == "skip" then
			C.Title.Text = "Vote to skip"
			C.Detail.Text = "Skip wave " .. tostring(st.Wave or "?") .. " when the vote comes up."
		elseif st.K == "speed" then
			C.Title.Text = "Speed " .. tostring(st.Speed)
			C.Detail.Text = "Press >>>, pick " .. tostring(st.Speed) .. ", then vote."
		end
		if GD.Hold then C.Detail.Text = "An earlier step - press Next to go on." elseif GD.Paused then C.Detail.Text = "Paused - press Resume." end
		C.NextB.Text = GD.Hold and "Next  ›" or "Skip  ›"
		local up = GD.Upcoming(2)
		for i, row in ipairs(C.Next) do
			local s = up[i]
			row.Dot.Visible, row.Text.Visible = s ~= nil, s ~= nil
			if s then
				local _, c2 = GD.Kind(s.K)
				row.Dot.BackgroundColor3 = c2
				row.Text.Text = GD.StepText(s) .. ((s.K == "place" and not App.IsEquipped(s.Tower)) and "  (not equipped, skipped)" or "")
			end
		end
		if #up == 0 then C.Next[1].Text.Visible = true C.Next[1].Text.Text = "That's the last one!" end
		GD.Refresh()
	end
	if not animate then fill() return end
	local C0 = C
	local at = Vector2.new(46, 98)
	if how == "done" or how == "finish" then
		GD.Burst(C0.Card, at, how == "finish" and 46 or 22, how == "finish" and 150 or 70)
		GD.Float(C0.Card, at - Vector2.new(0, 20), how == "finish" and "GG!" or GD.NICE[math.random(#GD.NICE)], T.Good)
		U.Tween(C0.Glow, 0.15, { ImageTransparency = 0.2 }, Enum.EasingStyle.Quad)
		task.delay(0.2, function() if C0.Glow.Parent then U.Tween(C0.Glow, 0.6, { ImageTransparency = 0.55 }) end end)
	end
	local dir = how == "back" and 1 or -1
	U.Tween(C0.MainG, 0.13, { GroupTransparency = 1, Position = UDim2.fromOffset(dir * 22, 58) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	task.delay(0.14, function()
		if GD.ShowTok ~= tok or GD.C ~= C0 then return end
		fill()
		C0.MainG.Position = UDim2.fromOffset(-dir * 26, 58)
		U.Tween(C0.MainG, 0.32, { GroupTransparency = 0, Position = UDim2.fromOffset(0, 58) })
	end)
end
-- four times a second: wave and cash, markers' targets
function GD.Refresh()
	local C = GD.C
	if not C then return end
	local st = not GD.Finished and GD.Steps[GD.I] or nil
	local w = tonumber((App.Data or {}).Wave)
	-- wave
	local waveOk = true
	if not st then
		C.WaveT.Text = "All done"
	elseif st.Start or not st.Wave then
		C.WaveT.Text = "Any time"
	else
		waveOk = w ~= nil and w >= st.Wave
		C.WaveT.Text = "Wave " .. st.Wave
	end
	U.Look(C.WaveDot, { BackgroundColor3 = waveOk and T.Good or T.Warn }, true)
	-- a place step at the game's limit says so, and when it'll be skipped
	if st and st.K == "place" and not GD.Hold and not GD.Paused then
		local txt = "Place it on the glowing ring."
		if st.Limit then
			local left = math.max(0, math.ceil(GD.LIMIT_WAIT - (os.clock() - (st.LimitAt or os.clock()))))
			txt = "Can't place: " .. st.Limit .. ". Skipping it in " .. left .. "s."
		end
		if C.Detail.Text ~= txt then C.Detail.Text = txt end
	end
	-- cash
	local cost = st and GD.Cost(st)
	local cash = AR.Cash()
	local frac, ready = 1, waveOk
	if st and cost and cost > 0 then
		frac = cash and math.clamp(cash / cost, 0, 1) or 0
		ready = ready and frac >= 1
		C.CashT.Text = frac >= 1 and ("Ready  ·  $" .. U.Short(math.ceil(cost))) or ("$" .. U.Short(math.floor(cash or 0)) .. " / $" .. U.Short(math.ceil(cost)))
	else
		C.CashT.Text = st and (st.K == "place" or st.K == "upgrade") and "Cost unknown" or "No cost"
	end
	U.Tween(C.CashFill, 0.3, { Size = UDim2.fromScale(frac, 1), BackgroundColor3 = (frac >= 1) and T.Good or (C.Kind or T.Accent) }, Enum.EasingStyle.Quad)
	C.Ready = ready and st ~= nil and not GD.Paused and not GD.Hold
	-- what the markers point at
	C.Target, C.TargetUp, C.TargetR, C.TargetText, C.TargetTower = nil, nil, nil, nil, nil
	local glowModel
	if st and not GD.Paused then
		if st.K == "place" then
			C.Target, C.TargetUp, C.TargetR = st.Pos, 7, 2.6
			C.TargetText = "Place " .. tostring(st.Tower)
			C.TargetTower = st.Tower
		elseif st.Ref then
			local e = GD.Tower(st)
			if e and e.M then
				local p = D.Pivot(e.M)
				if p then
					C.Target, C.TargetUp, C.TargetR = p, 7, 3
					C.TargetText = (st.K == "upgrade" and ("Upgrade to " .. GD.LvText(GD.Target(st, #(AR.ParseLevel(e.Level) or {})))))
						or (st.K == "sell" and "Sell this") or tostring(st.Label or "Use ability")
					C.TargetTower = st.Tower
					glowModel = e.M
				end
			end
		end
	end
	GD.SetGlow(glowModel, C.Kind or T.Accent)
	-- the next places, faint, with their number
	C.GhostPos = {}
	local n = 0
	for i = GD.I + 1, math.min(#GD.Steps, GD.I + 6) do
		local s = GD.Steps[i]
		if s.K == "place" and n < #C.Ghosts then
			n += 1
			C.GhostPos[n] = { Pos = s.Pos, N = i - GD.I + 1 }
		end
	end
	-- the label on the marker
	if C.TargetText ~= C.MarkText or C.TargetTower ~= C.MarkTower then
		C.MarkText, C.MarkTower = C.TargetText, C.TargetTower
		local M = C.Main
		M.TagText.Text = C.TargetText or ""
		for _, c in ipairs(M.TagIcon:GetChildren()) do c:Destroy() end
		if C.TargetTower then App.TowerIcon(M.TagIcon, C.TargetTower, 26, {}) end
		M.Tag.Size = UDim2.fromOffset(math.min(260, U.TextWidth(C.TargetText or "", 12, T.Bold) + 52), 34)
	end
end
-- every frame
function GD.Frame(C, t, dt)
	local cam = workspace.CurrentCamera
	if not cam then return end
	local col = C.Kind or T.Accent
	-- the card: the border's colours go round, faster when you can do the step
	C.StrokeG.Rotation = (C.StrokeG.Rotation + dt * (C.Ready and 140 or 45)) % 360
	local p = (math.sin(t * (C.Ready and 6 or 3)) + 1) / 2
	local hs = 62 + p * (C.Ready and 10 or 4)
	C.Halo.Size = UDim2.fromOffset(hs, hs)
	C.Halo.BackgroundColor3, C.HaloS.Color = col, col
	C.HaloS.Transparency = C.Ready and (0.05 + p * 0.3) or 0.45
	C.Halo.BackgroundTransparency = C.Ready and (0.7 + p * 0.15) or 0.88
	C.Shine.Offset = Vector2.new(((t * 0.7) % 2) - 1, 0)
	C.Shine.Enabled = C.Ready and true or false
	-- markers
	GD.PaintMarker(C.Main, col)
	GD.PlaceMarker(C.Main, cam, C.Target, C.TargetR or 2.6, t, C.TargetUp)
	for i, M in ipairs(C.Ghosts) do
		local g = C.GhostPos and C.GhostPos[i]
		GD.PaintMarker(M, T.Sub)
		GD.PlaceMarker(M, cam, g and g.Pos, 2, t + i, nil)
		if g and M.Num then M.Num.Text = tostring(g.N) end
		if g then M.RingS.Transparency, M.Fill.BackgroundTransparency, M.RipS.Transparency = 0.55, 0.94, 1 end
	end
	if GD.Glow and GD.Glow.Enabled then
		GD.Glow.FillTransparency = 0.6 + p * 0.25
		GD.Glow.OutlineTransparency = p * 0.3
	end
end
--// ==========================================================
--// ABILITY KEYS: one key per ability ("EDJ · Encore" on F). The key uses it straight away, no tower to click
--// first. With several towers of that kind: the next one that's ready (or all of them). An ability you aim
--// (Jet Trooper's relocate) starts the game's own aiming, as if you clicked its icon: then you click the spot.
--// ==========================================================
AB.KEYS_SHORT = { One = "1", Two = "2", Three = "3", Four = "4", Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9", Zero = "0",
	LeftBracket = "[", RightBracket = "]", Semicolon = ";", Quote = "'", Comma = ",", Period = ".", Slash = "/", BackSlash = "\\",
	Minus = "-", Equals = "=", Backquote = "`", LeftShift = "LShift", RightShift = "RShift", LeftControl = "LCtrl", RightControl = "RCtrl",
	LeftAlt = "LAlt", RightAlt = "RAlt", Space = "Space", Tab = "Tab", CapsLock = "Caps" }
function AB.KeyShort(name) return AB.KEYS_SHORT[name] or tostring(name) end
function AB.Binds()
	if type(Cfg.AbilityKeys) ~= "table" then Cfg.AbilityKeys = {} end
	return Cfg.AbilityKeys
end
function AB.BindOf(key) return AB.Binds()[key] end
-- which ability a key is for (nil if none)
function AB.KeyOwner(name)
	for k, b in pairs(AB.Binds()) do if b.K == name then return k end end
	return nil
end
function AB.SetBind(key, name, all)
	local b = AB.Binds()
	if name == nil then b[key] = nil
	else b[key] = { K = name, All = all and true or nil } end
	Store.Save()
	App.ABarSig = nil
end
-- the game's own ability icon for this ability (the ones on the left of the screen), if there is one
AB.BtnCache = {}
function AB.IconOf(ab)
	for _, k in ipairs({ "Icon", "Image", "IconId", "ImageId", "Thumbnail" }) do
		local v = rawget(ab, k)
		if type(v) == "string" and v ~= "" then return v end
		if type(v) == "number" then return "rbxassetid://" .. v end
	end
	return nil
end
function AB.Shown(o)
	while o and o:IsA("GuiObject") do
		if not o.Visible then return false end
		o = o.Parent
	end
	return true
end
function AB.FindButton(g, ab)
	local c = AB.BtnCache[g.Key]
	if c and c.Parent and AB.Shown(c) then return c end
	local pg = LP:FindFirstChildOfClass("PlayerGui")
	if not pg then return nil end
	local names = {}
	for _, n in ipairs({ g.Name, rawget(ab, "Name"), rawget(ab, "DisplayName") }) do
		if type(n) == "string" and n ~= "" then names[AR.Key(n)] = true end
	end
	local icon = AB.IconOf(ab)
	local iconNum = icon and string.match(icon, "%d+")
	local function matches(o)
		if names[AR.Key(o.Name)] then return true end
		if (o:IsA("TextLabel") or o:IsA("TextButton")) and names[AR.Key(o.Text)] then return true end
		if iconNum and (o:IsA("ImageLabel") or o:IsA("ImageButton")) and string.match(o.Image, "%d+") == iconNum then return true end
		return false
	end
	for _, o in ipairs(pg:GetDescendants()) do
		if o:IsA("GuiButton") and not App.Own(o) and AB.Shown(o) then
			local hit = matches(o)
			if not hit then
				for _, d in ipairs(o:GetDescendants()) do if matches(d) then hit = true break end end
			end
			if hit then AB.BtnCache[g.Key] = o return o end
		end
	end
	return nil
end
-- press a game button the way a click does (its own handlers run)
function AB.PressButton(btn)
	if typeof(getconnections) == "function" then
		for _, sig in ipairs({ "Activated", "MouseButton1Click", "MouseButton1Down" }) do
			local okS, signal = pcall(function() return btn[sig] end)
			local okC, conns = false, nil
			if okS and signal then okC, conns = pcall(getconnections, signal) end
			local fired = false
			if okC and type(conns) == "table" then
				for _, c in ipairs(conns) do if pcall(function() c:Fire() end) then fired = true end end
			end
			if fired then return true end
		end
	end
	if typeof(firesignal) == "function" then
		for _, sig in ipairs({ "Activated", "MouseButton1Click" }) do
			if pcall(firesignal, btn[sig]) then return true end
		end
	end
	return false
end
-- use one ability now. Aimed ones try the game's icon first (that's what starts its aiming), others Use()
function AB.UseNow(g, ab)
	local function direct()
		local ok, res = pcall(function() return ab:Use() end)
		return ok and res ~= false, ok and res or res
	end
	local function button()
		local b = AB.FindButton(g, ab)
		return b ~= nil and AB.PressButton(b)
	end
	local how
	if g.Auto then
		local ok = direct()
		how = ok and "use" or (button() and "button") or nil
	else
		how = (button() and "button") or (direct() and "use") or nil
	end
	if how then
		AB.Used += 1
		AB.LastUsed = os.clock()
		if not AB.HowSeen[g.Key] then
			AB.HowSeen[g.Key] = how
			Con.Log("INFO", "ability key: " .. g.Key .. " works through " .. (how == "use" and "the ability itself" or "the game's ability icon"))
		end
	else
		Con.Log("WARN", "ability key: couldn't use " .. g.Key)
	end
	return how ~= nil
end
AB.HowSeen = {}
-- a key was pressed: true if it was an ability key (so nothing else uses it)
function AB.OnKey(name)
	local key = AB.KeyOwner(name)
	if not key then return false end
	if not App.IsEquipped(string.match(key, "^(.-)%s*·") or key) then return false end   -- that tower isn't equipped: the game gets the key
	if S.UserInputService:GetFocusedTextBox() then return false end   -- typing in chat
	AB.Fire(key, true)
	return true
end
function AB.Fire(key, fromKey)
	local g
	for _, x in ipairs(AB.Collect()) do if x.Key == key then g = x break end end
	local b = AB.BindOf(key) or {}
	local label = string.match(key, "·%s*(.+)$") or key
	if not g then App.Flash("No " .. (string.match(key, "^(.-)%s*·") or "tower") .. " with " .. label .. " placed", T.Sub) return false end
	local ready, readyAt, soonest = {}, {}, math.huge
	for ai, ab in ipairs(g.Items) do
		if not AB.Busy[ab] and AB.Ready(ab) then table.insert(ready, ab) readyAt[ab] = ai else soonest = math.min(soonest, AB.Cooldown(ab)) end
	end
	if #ready == 0 then
		local rec = AB.AimRecent[key]
		if rec and os.clock() - rec.T < 4 then
			-- the rule got there first (it checks twice a second): say so, not "isn't ready"
			App.Flash(label .. " just went on " .. rec.Name .. " (rule)", T.Violet)
		else
			App.Flash(label .. (soonest < math.huge and soonest > 0 and (" ready in " .. math.ceil(soonest) .. "s") or " isn't ready"), T.Sub)
		end
		App.ABarPop(key, false)
		return false
	end
	local list = b.All and ready or { ready[1] }
	-- a learned aimed ability with targets picked: the key aims by the rule (switched on or not), so Uber lands
	-- on your Phaser at once. No target of those kinds: the game's own aiming starts, you click the tower
	local rule, call = AB.AimRules()[key], AB.AimCalls()[key]
	if call then
		-- learned: the rule's towers first (1 Phaser, 2 Refractor), else the tower under your mouse. Never the
		-- game's own aiming (the icon can't be found for these, so it would do nothing)
		local names, aimed = {}, 0
		for _, ab in ipairs(list) do
			local ai = readyAt[ab]
			local okA = rule and #(rule.Targets or {}) > 0 and AB.AimOne(g, ai, rule, true)
			if not okA then
				local pointed = AB.TowerAtMouse(g.Hashes[ai])
				if pointed then okA = AB.AimOne(g, ai, nil, true, pointed) end
			end
			if okA then
				aimed += 1
				table.insert(names, (AB.AimRecent[key] or {}).Name or "?")
			end
		end
		if aimed > 0 then
			App.Flash(label .. "  →  " .. table.concat(names, ", "), T.Violet)
			App.ABarPop(key, true)
			return true
		end
		local want = (rule and #(rule.Targets or {}) > 0) and ("no " .. table.concat(rule.Targets, " / ") .. " free") or "no target picked"
		App.Flash(label .. ": point at a tower and press again (" .. want .. ")", T.Warn)
		App.ABarPop(key, false)
		return false
	end
	for _, ab in ipairs(list) do
		AB.Busy[ab] = true
		task.spawn(function()
			Perf.Sent()
			AB.UseNow(g, ab)
			task.wait(0.6)
			AB.Busy[ab] = nil
		end)
	end
	App.ABarPop(key, true)
	return true
end

--// ==========================================================
--// ABILITY RULES: abilities you aim at a tower (a Medic's Uber). Wspr learns the call once from you (use it by
--// hand on any tower while Learn is on), then a rule uses it on the towers you picked, first in your order:
--// "Phaser, then Refractor". With the rule on, it goes as soon as it's ready (from the wave you set); the
--// ability's key also aims by the rule instead of starting the game's aiming.
--// ==========================================================
AB.AimLast, AB.AimBad, AB.AimTurn, AB.AimDone, AB.AimRecent = {}, {}, {}, {}, {}
-- the tower your mouse is pointing at (yours or a teammate's): the one whose middle is nearest the cursor on
-- screen, within 50 pixels. Not the tower using the ability
function AB.TowerAtMouse(notHash)
	local cam = workspace.CurrentCamera
	if not cam then return nil end
	local mp = S.UserInputService:GetMouseLocation()
	local best, bd = nil, 50
	for _, e in ipairs(Reg.List) do
		if e.Hash ~= nil and e.M and not e.Blocked and not Hash.Same(e.Hash, notHash) then
			local p = D.Pivot(e.M)
			if p then
				local v, on = cam:WorldToViewportPoint(p)
				if on then
					local d = (Vector2.new(v.X, v.Y) - mp).Magnitude
					if d < bd then best, bd = e, d end
				end
			end
		end
	end
	return best
end
AB.AIM_HOLD = 10   -- seconds a tower that just got one isn't picked again
function AB.AimCalls()
	if type(Cfg.AimCalls) ~= "table" then Cfg.AimCalls = {} end
	return Cfg.AimCalls
end
-- an ability a rule that's on looks after: auto-ability leaves it alone
function AB.RuleOwns(key)
	local r = type(Cfg.AimRules) == "table" and Cfg.AimRules[key]
	return r and r.On and type(Cfg.AimCalls) == "table" and Cfg.AimCalls[key] ~= nil or false
end
function AB.AimRules()
	if type(Cfg.AimRules) ~= "table" then Cfg.AimRules = {} end
	return Cfg.AimRules
end
function AB.Rule(key)
	local r = AB.AimRules()[key]
	if not r then
		r = { On = false, Targets = {}, Wave = 0 }
		AB.AimRules()[key] = r
	end
	return r
end
-- one of your towers or a teammate's, by hash or model: its entry
function AB.TowerEntry(v)
	if typeof(v) == "Instance" then
		for _, e in ipairs(Reg.List) do if e.M == v and e.Hash ~= nil then return e, true end end
		return nil
	end
	if type(v) == "string" or (type(v) == "number" and math.abs(v) >= 100) then
		local e = AR.FindByHash(v)
		if e then return e, false end
	end
	return nil
end
-- learning: the next call that carries one of your towers of this kind and another tower
function AB.StartAimTeach(g)
	if Live.Lobby then return false, "join a match first" end
	AB.AimTeach = { Key = g.Key, Tower = g.Tower, Until = os.clock() + 60 }
	G.WsprAimTeach = true
	return true
end
function AB.StopAimTeach()
	AB.AimTeach, G.WsprAimTeach = nil, nil
end
function AB.OnAimTeachCall(remote, method, args)
	local t = AB.AimTeach
	if not t then return end
	if os.clock() > t.Until then AB.StopAimTeach() App.Flash("Didn't see the ability used in 60s - press Learn again", T.Warn) return end
	if not SR.ActOk(remote.Name) then return end
	local n = args.n or #args
	if n == 0 or n > 8 then return end
	local selfIdx, targetIdx, selfModel, targetModel
	local key = AR.Key(t.Tower)
	for i = 1, n do
		local e, model = AB.TowerEntry(args[i])
		if e then
			if not selfIdx and e.Mine and AR.Key(e.Name) == key then
				selfIdx, selfModel = i, model
			elseif not targetIdx then
				targetIdx, targetModel = i, model
			end
		end
	end
	-- the ability's own tower may not be in the call (the game knows it): the other tower is the target then
	if not targetIdx then return end
	local enc = {}
	for i = 1, n do
		if i == selfIdx then enc[i] = { t = "self" }
		elseif i == targetIdx then enc[i] = { t = "target" }
		else
			local x = AR.Enc(args[i])
			if not x then return end
			enc[i] = x
		end
	end
	AB.AimCalls()[t.Key] = { Remote = remote:GetFullName(), Method = method, N = n, Args = enc, Self = selfIdx, Target = targetIdx,
		SelfModel = selfModel or nil, TargetModel = targetModel or nil, Learned = os.date("%Y-%m-%d %H:%M") }
	Store.Save()
	AB.StopAimTeach()
	Con.Log("INFO", "learned how to aim " .. t.Key .. ": " .. remote.Name)
	App.Flash("Learned " .. (string.match(t.Key, "·%s*(.+)$") or t.Key) .. ". Pick its targets and switch the rule on.", T.Good)
	App.ARuleSig = nil
end
-- send a learned aimed ability: from this tower (hash), at that tower (entry)
function AB.SendAim(call, selfE, selfHash, target)
	local inst = game
	for part in string.gmatch(tostring(call.Remote or ""), "[^%.]+") do inst = inst and inst:FindFirstChild(part) end
	if not (inst and inst ~= game and (inst:IsA("RemoteEvent") or inst:IsA("RemoteFunction"))) then return false end
	if not SR.ActOk(inst.Name) then return false end
	local n = math.clamp(tonumber(call.N) or 0, 0, 8)
	local args = { n = n }
	for i = 1, n do
		local x = type(call.Args) == "table" and (call.Args[i] or call.Args[tostring(i)])
		if type(x) == "table" then
			if x.t == "self" then args[i] = call.SelfModel and (selfE and selfE.M) or selfHash
			elseif x.t == "target" then args[i] = call.TargetModel and target.M or target.Hash
			else args[i] = AR.Dec(x) end
		end
	end
	local method = inst:IsA("RemoteFunction") and "InvokeServer" or "FireServer"
	task.spawn(function()
		Perf.Sent()
		AR.MarkOwn(inst, args, "aim")
		local ok, err = pcall(inst[method], inst, table.unpack(args, 1, n))
		AR.Own = nil
		if not ok then Con.Log("WARN", "ability rule: " .. tostring(err)) end
	end)
	return true
end
-- the best target for one tower's aimed ability: your towers of the rule's kinds, first kind first, nearest first,
-- not one that just got it, not one the game refused from this tower a moment ago
function AB.PickTarget(rule, selfE, selfHash)
	local from = selfE and selfE.M and D.Pivot(selfE.M)
	for _, name in ipairs(rule.Targets or {}) do
		local key, best, bd = AR.Key(name), nil, math.huge
		for _, e in ipairs(Reg.List) do
			local h = e.Hash ~= nil and tostring(e.Hash)
			if h and e.Mine and e.Name and AR.Key(e.Name) == key and h ~= tostring(selfHash) and not e.Blocked
				and not (AB.AimLast[h] and os.clock() - AB.AimLast[h] < AB.AIM_HOLD)
				and not (AB.AimBad[tostring(selfHash) .. ">" .. h] and os.clock() - AB.AimBad[tostring(selfHash) .. ">" .. h] < 20) then
				local p = e.M and D.Pivot(e.M)
				local d = (from and p) and (p - from).Magnitude or 0
				if d < bd then best, bd = e, d end
			end
		end
		if best then return best end
	end
	return nil
end
-- use one tower's aimed ability on the rule's best target. true if it went
function AB.AimOne(g, ai, rule, quiet, chosen)
	local call = AB.AimCalls()[g.Key]
	local ab = g.Items[ai]
	local selfHash = g.Hashes and g.Hashes[ai]
	if not (call and ab and selfHash ~= nil) then return false end
	local selfE = AR.FindByHash(selfHash)
	local target = chosen or (rule and AB.PickTarget(rule, selfE, selfHash))
	if not target then return false, "no target" end
	if not AB.SendAim(call, selfE, selfHash, target) then return false end
	local th = tostring(target.Hash)
	AB.AimLast[th] = os.clock()
	AB.AutoFired[tostring(selfHash)] = os.clock()   -- recordings leave Wspr's own uses out
	AB.Busy[ab] = true
	AB.Used += 1
	AB.LastUsed = os.clock()
	AB.AimDone[g.Key] = (AB.AimDone[g.Key] or 0) + 1
	AB.AimRecent[g.Key] = { T = os.clock(), Name = tostring(target.Name) }
	local label = string.match(g.Key, "·%s*(.+)$") or g.Key
	if not quiet then App.Flash(label .. "  →  " .. tostring(target.Name), T.Violet) end
	Con.Event("ability", label .. " on " .. tostring(target.Name))
	-- the game said no (out of range?) when it's still ready a moment later: try another target next time
	task.delay(1.2, function()
		if AB.Ready(ab) then AB.AimBad[tostring(selfHash) .. ">" .. th] = os.clock() AB.AimLast[th] = nil end
		AB.Busy[ab] = nil
	end)
	return true
end
-- twice a second: every rule that's on
function AB.AimStep()
	if AB.AimTeach and os.clock() > AB.AimTeach.Until then
		AB.StopAimTeach()
		App.ARuleSig = nil
		App.Flash("Didn't see the ability used in 60s - press Learn again", T.Warn)
	end
	if Live.Lobby then return end
	local rules = AB.AimRules()
	if not next(rules) then return end
	local w = tonumber((App.Data or {}).Wave)
	for _, g in ipairs(AB.Collect()) do
		local rule = rules[g.Key]
		if rule and rule.On and #(rule.Targets or {}) > 0 and AB.AimCalls()[g.Key] and (tonumber(rule.Wave) or 0) <= (w or 0) then
			-- several towers with it take turns: one every 1.5s, so two never pick the same target at once
			if os.clock() - (AB.AimTurn[g.Key] or 0) > 1.5 then
				for ai, ab in ipairs(g.Items) do
					if not AB.Busy[ab] and AB.Ready(ab) then
						if AB.AimOne(g, ai, rule) then AB.AimTurn[g.Key] = os.clock() break end
					end
				end
			end
		end
	end
end

-- ---------- the hotbar: your bound abilities at the bottom of the screen ----------
App.ABarGui = U.New("ScreenGui", { Name = "WsprAbilityBar", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 58 })
table.insert(App.Guis, App.ABarGui)
App.ABar = U.Frame({ Parent = App.ABarGui, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -140), Size = UDim2.fromOffset(0, 70), AutomaticSize = Enum.AutomaticSize.X })
U.List(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Bottom).Parent = App.ABar
App.ABarSlots, App.ABarSig = {}, nil
if type(Cfg.AbilityBarPos) == "table" then
	App.ABar.Position = UDim2.new(0, tonumber(Cfg.AbilityBarPos[1]) or 0, 0, tonumber(Cfg.AbilityBarPos[2]) or 0)
end
function App.ABarBuild()
	for _, s in pairs(App.ABarSlots) do pcall(function() s.F:Destroy() end) end
	App.ABarSlots = {}
	if App.ABarGrip then App.ABarGrip:Destroy() App.ABarGrip = nil end
	local list = {}
	for key, b in pairs(App.ABarBinds()) do table.insert(list, { Key = key, B = b }) end
	table.sort(list, function(a, b) return a.B.K < b.B.K end)
	if #list == 0 then return end
	-- a grip to drag the bar
	local grip = U.Text({ Class = "TextButton", Parent = App.ABar, Text = "", BackgroundColor3 = T.Card, BackgroundTransparency = 0.25, Size = UDim2.fromOffset(14, 58), LayoutOrder = 0 })
	App.ABarGrip = grip
	U.Corner(7).Parent = grip
	for i = 1, 3 do
		local d = U.Frame({ Parent = grip, BackgroundColor3 = T.Muted, BackgroundTransparency = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, (i - 2) * 9), Size = UDim2.fromOffset(4, 4) })
		U.Corner(UDim.new(1, 0)).Parent = d
	end
	grip.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
		local abs = App.ABar.AbsolutePosition
		local sz = App.ABar.AbsoluteSize
		App.ABarDrag = { From = Vector2.new(input.Position.X, input.Position.Y), Pos = Vector2.new(abs.X + sz.X * 0.5, abs.Y + sz.Y) }
		local c
		c = input.Changed:Connect(function()
			if input.UserInputState == Enum.UserInputState.End then
				App.ABarDrag = nil
				c:Disconnect()
				local p = App.ABar.Position
				Cfg.AbilityBarPos = { p.X.Offset, p.Y.Offset }
				Store.Save()
			end
		end)
	end)
	for i, x in ipairs(list) do
		local key = x.Key
		local tower = string.match(key, "^(.-)%s*·") or key
		local f = U.Text({ Class = "TextButton", Parent = App.ABar, Text = "", BackgroundColor3 = T.Card, BackgroundTransparency = 0.08, Size = UDim2.fromOffset(58, 58), LayoutOrder = i })
		U.Corner(14).Parent = f
		local st = U.New("UIStroke", { Parent = f, Thickness = 2, Color = T.Accent, Transparency = 0.6 })
		local sc = U.New("UIScale", { Parent = f, Scale = 1 })
		local icon = App.TowerIcon(f, tower, 42, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
		-- cooldown: a dark curtain that slides up as it charges, and the seconds left
		local curtain = U.Frame({ Parent = f, BackgroundColor3 = T.Ink, BackgroundTransparency = 0.35, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, 0), ZIndex = 3 })
		U.Corner(14).Parent = curtain
		local cd = U.Text({ Parent = f, Text = "", Font = T.Black, TextSize = 15, TextColor3 = T.Text, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 4 })
		U.New("UIStroke", { Parent = cd, Color = T.Ink, Thickness = 1.5, Transparency = 0.2 })
		local kc = U.Text({ Parent = f, Text = AB.KeyShort(x.B.K), Font = T.Black, TextSize = 11, TextColor3 = T.White, BackgroundColor3 = T.Accent, BackgroundTransparency = 0,
			TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 4, 0, -4), Size = UDim2.fromOffset(math.max(18, U.TextWidth(AB.KeyShort(x.B.K), 11, T.Black) + 10), 18), ZIndex = 5, TextTruncate = Enum.TextTruncate.None })
		U.Corner(UDim.new(1, 0)).Parent = kc
		local count = U.Text({ Parent = f, Text = "", Font = T.Black, TextSize = 10, TextColor3 = T.Text, BackgroundColor3 = T.Raised, BackgroundTransparency = 0,
			TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, -4, 1, 4), Size = UDim2.fromOffset(22, 16), ZIndex = 5, Visible = false })
		U.Corner(UDim.new(1, 0)).Parent = count
		f.MouseButton1Click:Connect(function() AB.Fire(key) end)
		App.ABarSlots[key] = { F = f, Stroke = st, Scale = sc, Curtain = curtain, Cd = cd, Count = count, Icon = icon }
	end
end
-- a press: a little squash, green when it fired, a shake of grey when it wasn't ready
function App.ABarPop(key, ok)
	local s = App.ABarSlots[key]
	if not s then return end
	s.Scale.Scale = ok and 0.84 or 0.94
	U.Tween(s.Scale, ok and 0.35 or 0.2, { Scale = 1 }, ok and Enum.EasingStyle.Back or Enum.EasingStyle.Quad)
	if ok then
		s.Stroke.Color, s.Stroke.Transparency = T.Good, 0
		U.Tween(s.Stroke, 0.5, { Transparency = 0.6 })
		task.delay(0.5, function() if s.Stroke.Parent then s.Stroke.Color = T.Accent end end)
	end
end
-- the keys to show on the hotbar: abilities of towers you have equipped (a Medic key stays saved without a Medic)
function App.ABarBinds()
	local out = {}
	for k, b in pairs(AB.Binds()) do
		if App.IsEquipped(string.match(k, "^(.-)%s*·") or k) then out[k] = b end
	end
	return out
end
function App.ABarTick(t)
	local binds = App.ABarBinds()
	local show = Cfg.AbilityBar and not Live.Lobby and next(binds) ~= nil
	App.ABarGui.Enabled = show and true or false
	if not show then return end
	local keys = {}
	for k, b in pairs(binds) do table.insert(keys, k .. "=" .. b.K) end
	table.sort(keys)
	local sig = table.concat(keys, "|")
	if sig ~= App.ABarSig then
		App.ABarSig = sig
		App.ABarBuild()
	end
	local byKey = {}
	for _, g in ipairs(AB.Collect()) do byKey[g.Key] = g end
	for key, s in pairs(App.ABarSlots) do
		local g = byKey[key]
		local ready, soonest = 0, math.huge
		if g then
			for _, ab in ipairs(g.Items) do
				if AB.Ready(ab) then ready += 1 else soonest = math.min(soonest, AB.Cooldown(ab)) end
			end
		end
		local full = g and AB.FullCooldown(g) or 0
		local frac = (not g) and 1 or (ready > 0 and 0 or (full > 0 and soonest < math.huge and math.clamp(soonest / full, 0, 1) or 1))
		s.Curtain.Size = UDim2.fromScale(1, frac)
		s.Cd.Text = (g and ready == 0 and soonest < math.huge and soonest > 0) and tostring(math.ceil(soonest)) or ""
		s.Count.Visible = g ~= nil and #g.Items > 1
		if g then s.Count.Text = ready .. "/" .. #g.Items end
		s.F.BackgroundTransparency = g and 0.08 or 0.5
		if ready > 0 and s.Stroke.Color ~= T.Good then
			s.Stroke.Transparency = 0.15 + (math.sin(t * 5) + 1) * 0.2   -- ready: it breathes
		elseif ready == 0 and s.Stroke.Color ~= T.Good then
			s.Stroke.Transparency = 0.75
		end
	end
end
On(S.UserInputService.InputChanged, function(input)
	local d = App.ABarDrag
	if d and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		local p = d.Pos + (Vector2.new(input.Position.X, input.Position.Y) - d.From)
		App.ABar.AnchorPoint = Vector2.new(0.5, 1)
		App.ABar.Position = UDim2.fromOffset(p.X, p.Y)
	end
end)
do
	local t0, nextT = os.clock(), 0
	On(S.RunService.RenderStepped, function()
		if not Live.Alive then return end
		local now = os.clock()
		if now < nextT then return end
		nextT = now + 0.1
		pcall(App.ABarTick, now - t0)
	end)
end
-- picking a key for an ability: the next key you press (Esc cancels, Backspace clears)
function App.ABBindKey(name)
	local bind = App.ABBind
	App.ABBind = nil
	if not bind then return end
	local label = string.match(bind.Key, "·%s*(.+)$") or bind.Key
	if name == "Escape" or name == "Unknown" then
		App.Flash("Key unchanged", T.Sub)
	elseif name == "Backspace" or name == "Delete" then
		AB.SetBind(bind.Key, nil)
		App.Flash(label .. " has no key now", T.Sub)
	elseif name == Cfg.ToggleKey or name == Cfg.UnloadKey or name == Cfg.GuideKey then
		App.Flash(name .. " is one of Wspr's own keys (Settings > Keyboard)", T.Warn)
	else
		local other = AB.KeyOwner(name)
		if other and other ~= bind.Key then AB.SetBind(other, nil) end
		local old = AB.BindOf(bind.Key)
		AB.SetBind(bind.Key, name, old and old.All)
		App.Flash(label .. " is on " .. AB.KeyShort(name) .. (other and other ~= bind.Key and ("  (taken from " .. other .. ")") or ""), T.Good)
	end
	App.ABSig = nil
	pcall(App.PageUpdate.Abilities)
end
-- the Guide buttons (Strategy page, battle log)
function App.StartGuide(rec, title)
	local ok, why = GD.Start(rec, title)
	if not ok then App.Flash("Can't guide: " .. tostring(why), T.Warn) return end
	App.Flash("Guide on: do each step yourself, Wspr follows along. " .. Cfg.GuideKey .. " skips a step.", T.Good)
end

--// ==========================================================
--// UNLOAD + BOOT
--// ==========================================================
G.Wspr = {
	Unload = function()
		if not Live.Alive then return end
		Live.Alive = false
		for _, c in ipairs(Live.Conns) do pcall(function() c:Disconnect() end) end
		G.WsprSpy = nil
		G.WsprCapture = nil
		G.WsprSpeedTeach = nil
		G.WsprAimTeach = nil
		G.WsprEquipTeach = nil
		G.WsprWatch = nil
		for _, q in ipairs(AR.Queue) do q.Cancelled = true end
		if SR.Recording then pcall(SR.Stop) end
		pcall(BL.SaveNow)   -- the next Wspr files it with the other battles
		pcall(AJ.StopTeach)
		pcall(AJ.Cancel)   -- a join still pressing the game's menus stops
		pcall(GD.Stop, true)
		pcall(App.Unfocus)
		pcall(Store.Flush)
		for _, t in pairs(App.Tags) do pcall(function() t.Gui:Destroy() end) end
		for _, g in ipairs({ App.Root, App.ToastGui, App.Hud, App.World, App.ABarGui }) do pcall(function() g:Destroy() end) end
		print("[Wspr] unloaded")
	end,
	Hash = Hash, Registry = Reg, Containers = D.Containers, Version = VERSION, AR = AR, AB = AB, App = App, Con = Con, Cfg = Cfg, Tele = Tele, D = D, UQ = UQ, SR = SR, VS = VS, AJ = AJ,
}

App.Root.Parent = App.Host
App.ToastGui.Parent = App.Host
App.Hud.Parent = App.Host
App.World.Parent = App.Host
App.ABarGui.Parent = App.Host
App.Go(Cfg.Page)

Con.Log("INFO", "Wspr " .. VERSION .. " loaded  ·  " .. Cfg.ToggleKey .. " hides  ·  " .. Cfg.UnloadKey .. " quits")
local execInfo = string.format("hook %s  ·  gc %s  ·  clipboard %s",
	typeof(hookmetamethod) == "function" and "yes" or "no", typeof(getgc) == "function" and "yes" or "no",
	(typeof(setclipboard) == "function" or typeof(toclipboard) == "function") and "yes" or "no")
Con.Log("INFO", "executor: " .. execInfo)
if Store.Renamed then Con.Log("INFO", "renamed your old settings file " .. Store.OldFile .. " to " .. Store.File) end
if Store.LoadError then Con.Log("WARN", "couldn't read " .. Store.File .. " (" .. Store.LoadError .. ") - using the defaults") end
if Store.Skipped then Con.Log("INFO", "ignored " .. Store.Skipped .. " setting(s) in " .. Store.File .. " that weren't valid") end
-- always watch the tower remotes (cheap: only place / upgrade / sell calls are looked at), so the placement format,
-- sells and upgrade paths are learned before auto-replace is ever switched on
if Cfg.PlaceFormat and not Live.Lobby then
	local okT, loaded = pcall(AR.LoadTpl)
	Con.Log("INFO", (okT and loaded) and "auto-replace remembered the placement format from last time" or "the saved placement format no longer fits - place one tower by hand")
end
if not Hash.InstallSpy() then Con.Log("INFO", "no remote hook on this executor (" .. Hash.Stats.Spy .. ") - auto-replace can only replace towers seen at low health") end
do
	local rem = S.ReplicatedStorage:FindFirstChild("Remotes")
	if rem then
		local names = {}
		for _, r in ipairs(rem:GetChildren()) do if Hash.Watched(r) then table.insert(names, r.Name) end end
		if #names > 0 then Con.Log("INFO", "tower remotes: " .. table.concat(names, ", ")) end
	end
end
-- teaching the inventory button (lobby): what you click
On(S.UserInputService.InputBegan, function(input)
	if not App.EQ.OpenTeaching then return end
	local ty = input.UserInputType
	if ty == Enum.UserInputType.MouseButton1 or ty == Enum.UserInputType.Touch then
		local ok, err = pcall(App.EQ.OnOpenClick, Vector2.new(input.Position.X, input.Position.Y))
		if not ok then Con.Log("WARN", "inventory teaching: " .. tostring(err)) end
	end
end)
if not Live.Lobby then
	-- teaching the map vote: which of the game's buttons you press
	On(S.UserInputService.InputBegan, function(input)
		if not App.MV.Teaching then return end
		local ty = input.UserInputType
		if ty == Enum.UserInputType.MouseButton1 or ty == Enum.UserInputType.Touch then
			local ok, err = pcall(App.MV.OnClick, Vector2.new(input.Position.X, input.Position.Y))
			if not ok then Con.Log("WARN", "map vote: " .. tostring(err)) end
		end
	end)
	-- ...or the E you press at a map screen
	pcall(function()
		On(S.ProximityPromptService.PromptTriggered, function(prompt)
			if not App.MV.Teaching then return end
			local ok, err = pcall(App.MV.OnPrompt, prompt)
			if not ok then Con.Log("WARN", "map vote: " .. tostring(err)) end
		end)
	end)
end
if Live.Lobby then
	pcall(function() On(LP.OnTeleport, AJ.OnTeleport) end)
	-- teaching Play Group step by step: which of the game's buttons you press
	On(S.UserInputService.InputBegan, function(input)
		if not (AJ.Teaching and AJ.Teaching.Guided) then return end
		local ty = input.UserInputType
		if ty == Enum.UserInputType.MouseButton1 or ty == Enum.UserInputType.Touch then
			local ok, err = pcall(AJ.OnClick, Vector2.new(input.Position.X, input.Position.Y))
			if not ok then Con.Log("WARN", "auto join: " .. tostring(err)) end
		end
	end)
	AJ.Reset()
	pcall(App.LobbyTick)
	-- Auto was switched off (maybe in an older Wspr) but what it switched on is still on: off too, no join by itself
	if not Cfg.AutoPlay and (Cfg.FarmOn or (Cfg.JoinFollowAuto and Cfg.AutoJoin)) and App.FarmOff() then
		task.delay(1, function() App.Flash("Auto is off, so auto join is off too. Press Auto on a strategy to farm again.", T.Sub) end)
	end
	if Cfg.FarmOn and App.EQ.WillFix(App.EQ.AutoRecs()) and (App.EQ.Readable() or not App.EQ.RecentlyOK(App.EQ.AutoRecs())) then task.spawn(function() App.EQ.Report(App.EQ.Fix(App.EQ.AutoRecs())) end) end
	if Cfg.AutoJoin and AJ.Get(Cfg.JoinPick) then
		task.delay(1, function() App.Flash("Auto join: " .. Cfg.JoinPick .. " in " .. (tonumber(Cfg.JoinDelay) or 10) .. "s. Cancel is on the Auto join page.", T.Accent) end)
	end
else
	pcall(D.Scan)
	pcall(Reg.Rebuild)
	pcall(App.Sync)
	pcall(App.Tick)
end
App.Scale.Scale = (App.BaseScale or 1) * 0.96
U.Tween(App.Scale, 0.34, { Scale = App.BaseScale or 1 })
task.delay(0.6, function() App.Flash("Wspr " .. VERSION .. " is ready. " .. Cfg.ToggleKey .. " hides the window.", T.Good) end)
if not Live.Lobby then
	task.delay(1.5, function() if Live.Alive then Hash.DeepScan(true) end end)
	task.spawn(function() if Live.Alive then AR.ScanLoadout() end end)
	task.spawn(UQ.Loop)
	task.spawn(SR.PlayLoop)
	task.spawn(SR.AutoPlayLoop)
end
Live.Booted = true
G.WsprBooting = nil
-- the game fills in / changes the loadout slots on you: pick that up straight away
On(LP.AttributeChanged, function(attr)
	if not Live.Lobby and string.match(attr, "^Loadout") then
		AR.LoadoutScanAt = -math.huge
		task.defer(AR.ScanLoadout)
	end
end)