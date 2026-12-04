-- Hyuga : sceau de l'oiseau en cage - code partage (serveur + client)

HYUGA = HYUGA or {}
HYUGA.Rites = HYUGA.Rites or {}   -- [cible] = ceremonie en cours (serveur : etat, client : copie + rendu)

local C = HYUGA.Config

function HYUGA.IsSealed(ply)
	return IsValid(ply) and ply:GetNW2Bool("HyugaSeal")
end

-- Duree de chaque etape
function HYUGA.PhaseTime(phase)
	if phase == HYUGA.PH_PREP then return C.PrepTime end
	if phase == HYUGA.PH_AURA then return C.AuraTime end
	if phase == HYUGA.PH_MARK then return C.MarkTime end
	if phase == HYUGA.PH_SEALED then return C.SealTime end
	if phase == HYUGA.PH_ASK then return C.ConsentTime end
	return 0
end

-- Ceremonie a laquelle participe ce joueur (comme cible ou comme ancien), une fois lancee
function HYUGA.RiteOf(ply)
	local r = HYUGA.Rites[ply]
	if r and r.phase >= HYUGA.PH_PREP then return r, true end
	for _, rite in pairs(HYUGA.Rites) do
		if rite.caster == ply and rite.phase >= HYUGA.PH_PREP then return rite, false end
	end
end

-- Avancement du dessin du sceau (0 -> 1), en douceur
function HYUGA.MarkProgress(rite, now)
	if rite.phase < HYUGA.PH_MARK then return 0 end
	if rite.phase > HYUGA.PH_MARK then return 1 end
	local x = math.Clamp((now - rite.phaseStart) / C.MarkTime, 0, 1)
	return x * x * (3 - 2 * x)
end

-- La cible et l'ancien ne bougent pas pendant la ceremonie
hook.Add("StartCommand", "HyugaSeal_Freeze", function(ply, cmd)
	if not HYUGA.RiteOf(ply) then return end
	cmd:ClearMovement()
	cmd:RemoveKey(IN_JUMP)
	cmd:RemoveKey(IN_DUCK)
	cmd:RemoveKey(IN_SPEED)
	cmd:RemoveKey(IN_ATTACK)
	cmd:RemoveKey(IN_ATTACK2)
end)
