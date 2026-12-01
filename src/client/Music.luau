--!strict
-- Musique du jeu (AUDIO-001, partie lecteur) : lit Config/Audio et gère une piste par lieu (bureau, hub, match),
-- avec fondu enchaîné, coupure pendant les écrans de chargement, baisse sous les cinématiques (intro, recrutement)
-- et jingles but / super-technique / victoire / défaite.
-- Ids vides dans Config/Audio = silence total, sans erreur. Respecte « Réduire les animations » (fondu instantané).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local AudioConfig = require(Config:WaitForChild("Audio"))
local Theme = require(script.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local matchEvent = remotes:WaitForChild("MatchEvent") :: RemoteEvent

local CINEMATIC_DUCK = 0.35
local CINEMATIC_GUIS: { [string]: boolean } = {
	Intro = true,
	RecruitCinematic = true,
	PackOpening = true,
	RecruitParade = true,
}

local Music = {}
local started = false

local function makeSound(looped: boolean): Sound
	local sound = Instance.new("Sound")
	sound.Looped = looped
	sound.Parent = SoundService
	return sound
end

local slots = { makeSound(true), makeSound(true) }
local jingle = makeSound(false)
local activeSlot = 1
local currentId: AudioConfig.TrackId? = nil
local loading = false
local duck = 1
local matchActive = false
local matchStory = false
local matchActions = 0
local matchTrack: AudioConfig.TrackId? = nil

local loadingGui: ScreenGui? = nil

local function fadeFor(fallback: number): number
	return if Theme.reducedMotion then 0 else fallback
end

local function targetVolume(track: AudioConfig.Track): number
	return track.volume * duck
end

local function setVolume(sound: Sound, volume: number, fade: number)
	if fade <= 0 then
		sound.Volume = volume
		return
	end
	TweenService:Create(sound, TweenInfo.new(fade), { Volume = volume }):Play()
end

local function stopAll(fade: number)
	local stopping = false
	for _, sound in slots do
		if sound.IsPlaying then
			stopping = true
			setVolume(sound, 0, fade)
		end
	end
	currentId = nil
	if fade > 0 and stopping then
		task.delay(fade, function()
			if currentId == nil then
				for _, sound in slots do
					sound:Stop()
				end
			end
		end)
	elseif stopping then
		for _, sound in slots do
			sound:Stop()
		end
	end
end

local function retune()
	if currentId == nil then
		return
	end
	local sound = slots[activeSlot]
	if sound.IsPlaying then
		setVolume(sound, targetVolume(AudioConfig.get(currentId)), fadeFor(0.3))
	end
end

local function playTrack(id: AudioConfig.TrackId)
	local track = AudioConfig.get(id)
	if track.id == "" then
		-- Piste pas encore téléversée : silence, jamais d'erreur.
		if currentId ~= nil then
			stopAll(fadeFor(0.4))
		end
		return
	end
	if currentId == id then
		retune()
		return
	end
	local fade = fadeFor(track.fade)
	local oldIndex = activeSlot
	local old = slots[oldIndex]
	if old.IsPlaying then
		setVolume(old, 0, fade)
	end
	activeSlot = 3 - activeSlot
	local new = slots[activeSlot]
	new:Stop()
	new.SoundId = track.id
	new.Looped = track.loop
	new.Volume = 0
	new.TimePosition = 0
	new:Play()
	setVolume(new, targetVolume(track), fade)
	currentId = id
	if fade > 0 then
		task.delay(fade, function()
			if activeSlot ~= oldIndex then
				old:Stop()
			end
		end)
	end
end

local function loadingOpen(): boolean
	return loadingGui ~= nil and loadingGui.Enabled
end

local function cinematicOpen(): boolean
	for name in CINEMATIC_GUIS do
		local gui = playerGui:FindFirstChild(name)
		if gui and gui:IsA("ScreenGui") and gui.Enabled then
			return true
		end
	end
	return false
end

local function locationTrack(): AudioConfig.TrackId
	local location = player:GetAttribute("Location")
	if location == "Office" then
		return "office"
	end
	return "hub"
end

local function desiredTrack(): AudioConfig.TrackId?
	if loading then
		return nil
	end
	if matchActive then
		return matchTrack
	end
	return locationTrack()
end

local function refresh()
	loading = loadingOpen()
	duck = if cinematicOpen() then CINEMATIC_DUCK else 1
	local desired = desiredTrack()
	if desired == nil then
		if currentId ~= nil or slots[1].IsPlaying or slots[2].IsPlaying then
			stopAll(fadeFor(0.4))
		end
		return
	end
	playTrack(desired)
end

local function playJingle(id: AudioConfig.TrackId)
	local track = AudioConfig.get(id)
	if track.id == "" then
		return
	end
	jingle:Stop()
	jingle.SoundId = track.id
	jingle.Looped = false
	jingle.Volume = track.volume
	jingle:Play()
end

local function watchGui(gui: Instance)
	if gui:IsA("ScreenGui") and CINEMATIC_GUIS[gui.Name] then
		gui:GetPropertyChangedSignal("Enabled"):Connect(refresh)
	end
end

local function onMatchEvent(event: unknown)
	if type(event) ~= "table" then
		return
	end
	local e = event :: { [string]: any }
	local kind = e.type
	if kind == "start" then
		matchActive = true
		matchStory = e.story ~= nil
		matchActions = tonumber(e.actions) or 0
		matchTrack = if matchStory then "match_first" else "quick4v4"
		refresh()
	elseif kind == "phase" and matchActive and matchStory and matchTrack == "match_first" then
		local action = tonumber(e.action) or 0
		if action > matchActions / 2 then
			matchTrack = "match_second"
			refresh()
		end
	elseif kind == "goal" then
		playJingle("goal")
	elseif kind == "duel" then
		local homeStrike = e.homeStrike
		local awayStrike = e.awayStrike
		local technique = (type(homeStrike) == "table" and homeStrike.technique)
			or (type(awayStrike) == "table" and awayStrike.technique)
		if technique then
			playJingle("technique")
		end
	elseif kind == "end" then
		-- L'écran de fin reste affiché : on coupe la musique de match et on laisse le jingle de résultat.
		matchTrack = nil
		local outcome = e.outcome
		playJingle(if outcome == "loss" then "defeat" else "victory")
		refresh()
	end
end

function Music.start()
	if started then
		return
	end
	started = true

	local loadingCandidate = playerGui:FindFirstChild("Loading")
	if loadingCandidate and loadingCandidate:IsA("ScreenGui") then
		local gui = loadingCandidate :: ScreenGui
		loadingGui = gui
		gui:GetPropertyChangedSignal("Enabled"):Connect(refresh)
	end
	local matchCandidate = playerGui:FindFirstChild("Match")
	if matchCandidate and matchCandidate:IsA("ScreenGui") then
		local gui = matchCandidate :: ScreenGui
		gui:GetPropertyChangedSignal("Enabled"):Connect(function()
			if not gui.Enabled and matchActive then
				-- Retour au hub après l'écran de fin : la musique du lieu reprend.
				matchActive = false
				matchTrack = nil
				refresh()
			end
		end)
	end
	for _, gui in playerGui:GetChildren() do
		watchGui(gui)
	end
	playerGui.ChildAdded:Connect(watchGui)
	player:GetAttributeChangedSignal("Location"):Connect(refresh)
	matchEvent.OnClientEvent:Connect(onMatchEvent)
	Theme.onReducedMotion(function()
		refresh()
	end)
	refresh()
end

return Music
