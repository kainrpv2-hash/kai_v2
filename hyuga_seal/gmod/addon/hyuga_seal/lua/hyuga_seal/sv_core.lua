-- Hyuga : sceau de l'oiseau en cage - logique serveur

util.AddNetworkString("hyuga_seal_state")

local C = HYUGA.Config
local Rites = HYUGA.Rites
local PDATA = "hyuga_branch_seal"

local function Snd(ent, key, lvl, pitch)
	local s = C.Sounds[key]
	if s and s ~= "" and IsValid(ent) then ent:EmitSound(s, lvl or 75, pitch or 100) end
end

local function SendState(rite, to)
	net.Start("hyuga_seal_state")
	net.WriteEntity(rite.target)
	net.WriteEntity(IsValid(rite.caster) and rite.caster or NULL)
	net.WriteUInt(rite.phase, 3)
	net.WriteFloat(rite.phaseStart)
	if to then net.Send(to) else net.Broadcast() end
end

local function SetPhase(rite, phase)
	rite.phase = phase
	rite.phaseStart = CurTime()
	SendState(rite)
end

local function StopLoop(rite)
	if rite.loop then
		rite.loop:FadeOut(0.8)
		rite.loop = nil
	end
end

local function EndRite(rite)
	StopLoop(rite)
	if Rites[rite.target] == rite then Rites[rite.target] = nil end
	if IsValid(rite.target) then
		rite.phase = HYUGA.PH_NONE
		rite.phaseStart = CurTime()
		SendState(rite)
	end
end

-- ---------------------------------------------------------------- sceau pose / retire

function HYUGA.SetSealed(ply, on)
	if not IsValid(ply) then return end
	ply:SetNW2Bool("HyugaSeal", on and true or false)
	if C.Persist then
		if on then ply:SetPData(PDATA, "1") else ply:RemovePData(PDATA) end
	end
end

-- a chaque reapparition, on reapplique le sceau sauvegarde (certains gamemodes remettent les variables a zero)
hook.Add("PlayerSpawn", "HyugaSeal_Respawn", function(ply)
	if C.Persist and ply:GetPData(PDATA) == "1" and not ply:GetNW2Bool("HyugaSeal") then ply:SetNW2Bool("HyugaSeal", true) end
end)

hook.Add("PlayerInitialSpawn", "HyugaSeal_Restore", function(ply)
	if C.Persist and ply:GetPData(PDATA) == "1" then ply:SetNW2Bool("HyugaSeal", true) end
	-- un joueur qui arrive pendant une ceremonie la voit aussi
	timer.Simple(2, function()
		if not IsValid(ply) then return end
		for _, rite in pairs(Rites) do
			if IsValid(rite.target) then SendState(rite, ply) end
		end
	end)
end)

-- ---------------------------------------------------------------- autorisations

function HYUGA.CanApply(caster)
	if not IsValid(caster) then return false end
	if #C.AllowedGroups == 0 then return true end
	for _, g in ipairs(C.AllowedGroups) do
		if caster:IsUserGroup(g) then return true end
	end
	return caster:IsSuperAdmin()
end

local function Busy(ply)
	if Rites[ply] then return true end
	for _, rite in pairs(Rites) do
		if rite.caster == ply then return true end
	end
	return false
end

-- ---------------------------------------------------------------- lancement

-- L'ancien vient se placer juste devant la cible, a portee de bras de son front
local function PlaceElder(rite)
	local c, t = rite.caster, rite.target
	local dir = c:GetPos() - t:GetPos()
	dir.z = 0
	if dir:LengthSqr() < 1 then dir = t:GetForward() end
	dir:Normalize()
	local want = t:GetPos() + dir * C.ElderDistance
	local tr = util.TraceHull({ start = want + Vector(0, 0, 24), endpos = want - Vector(0, 0, 48),
		mins = c:OBBMins(), maxs = c:OBBMaxs(), filter = { c, t } })
	if not tr.StartSolid then c:SetPos(tr.Hit and tr.HitPos or want) end
	c:SetVelocity(-c:GetVelocity())
	local yaw = (-dir):Angle().y
	c:SetEyeAngles(Angle(0, yaw, 0))
	t:SetEyeAngles(Angle(0, yaw + 180, 0))
end

local function Begin(rite)
	PlaceElder(rite)
	SetPhase(rite, HYUGA.PH_PREP)
	Snd(rite.target, "Rise", 80)
end

function HYUGA.Request(caster, target)
	if not HYUGA.CanApply(caster) then
		caster:ChatPrint("[Hyuga] Seuls les membres de la branche principale peuvent apposer ce sceau.")
		return
	end
	if not IsValid(target) or not target:IsPlayer() or not target:Alive() or target == caster then return end
	if HYUGA.IsSealed(target) then
		caster:ChatPrint("[Hyuga] " .. target:Nick() .. " porte deja le sceau de l'oiseau en cage.")
		return
	end
	if Busy(caster) or Busy(target) then return end
	if caster:GetPos():Distance(target:GetPos()) > C.Range then
		caster:ChatPrint("[Hyuga] Approche-toi de " .. target:Nick() .. ".")
		return
	end

	local rite = { caster = caster, target = target, phase = HYUGA.PH_NONE, phaseStart = CurTime() }
	Rites[target] = rite
	if C.RequireConsent and not target:IsBot() then
		SetPhase(rite, HYUGA.PH_ASK)
		caster:ChatPrint("[Hyuga] En attente de l'accord de " .. target:Nick() .. "...")
	else
		Begin(rite)
	end
end

-- Interrompt la ceremonie a laquelle participe ce joueur (arme rangee, mort...)
function HYUGA.Cancel(ply)
	for _, rite in pairs(Rites) do
		if rite.target == ply or rite.caster == ply then EndRite(rite) end
	end
end

function HYUGA.Remove(caster, target)
	if not HYUGA.IsSealed(target) then return end
	if not C.AllowRemove then
		caster:ChatPrint("[Hyuga] Le sceau de l'oiseau en cage est a vie : il ne s'efface pas.")
		return
	end
	if not HYUGA.CanApply(caster) then return end
	HYUGA.SetSealed(target, false)
	caster:ChatPrint("[Hyuga] Le sceau de " .. target:Nick() .. " a ete efface.")
	target:ChatPrint("[Hyuga] Ton sceau a ete efface.")
end

-- La cible accepte avec Utiliser (E) ou refuse avec Recharger (R)
hook.Add("KeyPress", "HyugaSeal_Consent", function(ply, key)
	local rite = Rites[ply]
	if not rite or rite.phase ~= HYUGA.PH_ASK then return end
	if key == IN_USE then
		Begin(rite)
	elseif key == IN_RELOAD then
		if IsValid(rite.caster) then rite.caster:ChatPrint("[Hyuga] " .. ply:Nick() .. " a refuse le sceau.") end
		EndRite(rite)
	end
end)

-- ---------------------------------------------------------------- deroulement

hook.Add("Think", "HyugaSeal_Think", function()
	local now = CurTime()
	for target, rite in pairs(Rites) do
		local c = rite.caster
		if not IsValid(target) or not target:Alive() or not IsValid(c) or not c:Alive()
			or c:GetPos():Distance(target:GetPos()) > C.Range * 1.6 then
			EndRite(rite)
		elseif now - rite.phaseStart >= HYUGA.PhaseTime(rite.phase) then
			local p = rite.phase
			if p == HYUGA.PH_ASK then
				if IsValid(c) then c:ChatPrint("[Hyuga] " .. target:Nick() .. " n'a pas repondu.") end
				EndRite(rite)
			elseif p == HYUGA.PH_PREP then
				SetPhase(rite, HYUGA.PH_AURA)
				local loop = C.Sounds.Loop
				if loop and loop ~= "" then
					rite.loop = CreateSound(target, loop)
					rite.loop:PlayEx(0.7, 100)
				end
			elseif p == HYUGA.PH_AURA then
				SetPhase(rite, HYUGA.PH_MARK)
				Snd(target, "Seal", 82)
			elseif p == HYUGA.PH_MARK then
				SetPhase(rite, HYUGA.PH_SEALED)
				HYUGA.SetSealed(target, true)
				StopLoop(rite)
				Snd(target, "Flash", 90)
			elseif p == HYUGA.PH_SEALED then
				Snd(target, "Fade", 70)
				EndRite(rite)
				target:ChatPrint("[Hyuga] Le sceau de l'oiseau en cage est grave sur ton front.")
			end
		end
	end
end)

hook.Add("PlayerDisconnected", "HyugaSeal_Leave", function(ply)
	for target, rite in pairs(Rites) do
		if target == ply or rite.caster == ply then EndRite(rite) end
	end
end)

-- ---------------------------------------------------------------- commandes admin

local function FindPlayer(name)
	name = string.lower(name or "")
	if name == "" then return nil end
	for _, p in ipairs(player.GetAll()) do
		if string.find(string.lower(p:Nick()), name, 1, true) then return p end
	end
end

concommand.Add("hyuga_seal_remove", function(ply, _, args)
	if IsValid(ply) and not ply:IsSuperAdmin() then return end
	local t = FindPlayer(args[1])
	if not t then return end
	HYUGA.SetSealed(t, false)
	local msg = "[Hyuga] Sceau retire a " .. t:Nick()
	if IsValid(ply) then ply:ChatPrint(msg) else print(msg) end
end)

concommand.Add("hyuga_seal_give", function(ply, _, args)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local t = FindPlayer(args[1])
	if not t then return end
	HYUGA.SetSealed(t, true)
	local msg = "[Hyuga] Sceau donne a " .. t:Nick() .. " (sans ceremonie)"
	if IsValid(ply) then ply:ChatPrint(msg) else print(msg) end
end)
