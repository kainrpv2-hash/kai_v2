-- Hyuga : sceau de l'oiseau en cage - camera de cinema, bandes noires, accord de la cible, effets d'image

HYUGA = HYUGA or {}
local C = HYUGA.Config
local Rites = HYUGA.Rites

local function ease(x) x = math.Clamp(x, 0, 1) return x * x * (3 - 2 * x) end

surface.CreateFont("HyugaSeal_Title", { font = "Roboto", size = ScreenScale(7), weight = 600, antialias = true })
surface.CreateFont("HyugaSeal_Big", { font = "Roboto", size = ScreenScale(10), weight = 700, antialias = true })
surface.CreateFont("HyugaSeal_Small", { font = "Roboto", size = ScreenScale(6.5), weight = 500, antialias = true })

-- ---------------------------------------------------------------- corps

hook.Add("CalcMainActivity", "HyugaSeal_Base", function(ply)
	local p = ply.HyugaPose
	if p and ((p.wSeiza or 0) > 0.01 or (p.wElder or 0) > 0.01) then
		-- base debout immobile : la cinematique inverse fait le reste
		local seq = ply:LookupSequence("idle_all_01")
		if seq and seq >= 0 then return ACT_HL2MP_IDLE, seq end
	end
end)

-- La cible et l'ancien restent face a face, quoi que fasse la camera
hook.Add("PrePlayerDraw", "HyugaSeal_Face", function(ply)
	local rite, isTarget = HYUGA.RiteOf(ply)
	if not rite then return end
	local other = isTarget and rite.caster or rite.target
	if not IsValid(other) then return end
	local yaw = (other:GetPos() - ply:GetPos()):Angle().y
	ply:SetRenderAngles(Angle(0, yaw, 0))
	for _, p in ipairs({ "aim_yaw", "aim_pitch", "head_yaw", "head_pitch", "move_x", "move_y" }) do
		ply:SetPoseParameter(p, 0)
	end
	ply:InvalidateBoneCache()
end)

-- ---------------------------------------------------------------- camera de cinema

local cam = { blend = 0 }

-- Plan voulu pour l'etape en cours (meme mise en scene que la preview).
-- La camera se place du cote oppose au bras droit de l'ancien : rien ne cache le front.
local function Shot(rite, now)
	local t, c = rite.target, rite.caster
	local tp, cp = t:GetPos(), c:GetPos()
	local axis = tp - cp
	axis.z = 0
	axis:Normalize()
	local side = -axis:Cross(Vector(0, 0, 1))
	local mid = (tp + cp) * 0.5
	local el = now - (rite.localStart or now)
	local p = rite.phase
	local fc, f = HYUGA.ForeheadFrame(t)
	if not fc then return end
	local function diag(deg)
		local r = math.rad(deg)
		return (f * math.cos(r) + side * math.sin(r)):GetNormalized()
	end

	if p == HYUGA.PH_PREP then
		-- plan large : les deux personnages, la cible qui s'agenouille
		return mid + side * 150 + Vector(0, 0, 58), mid + Vector(0, 0, 38), 44
	elseif p == HYUGA.PH_AURA then
		-- travelling qui tourne et se rapproche de la cible dans son aura
		local k = ease(el / C.AuraTime)
		local dir = LerpVector(k, side, diag(40)):GetNormalized()
		return tp + dir * Lerp(k, 140, 95) + Vector(0, 0, Lerp(k, 56, 44)), tp + Vector(0, 0, Lerp(k, 34, 30)), Lerp(k, 44, 40)
	elseif p == HYUGA.PH_MARK then
		-- gros plan sur le front pendant que le sceau se grave
		local k = ease(el / C.MarkTime)
		return fc + diag(Lerp(k, 40, 26)) * Lerp(k, 34, 20) - Vector(0, 0, 1.2), fc - Vector(0, 0, Lerp(k, 1.2, 0.4)), Lerp(k, 30, 27)
	elseif p == HYUGA.PH_SEALED then
		-- recul : on decouvre la cible marquee, l'aura qui se dissipe
		local k = ease(el / C.SealTime)
		return fc + diag(Lerp(k, 26, 55)) * Lerp(k, 20, 85) + Vector(0, 0, Lerp(k, -1.2, 14)), LerpVector(k, fc, tp + Vector(0, 0, 30)), Lerp(k, 27, 40)
	end
end

hook.Add("CalcView", "HyugaSeal_Cinema", function(ply, origin, angles, fov)
	if not C.Cinematic then return end
	local now = CurTime()
	local rite = HYUGA.RiteOf(ply)
	if rite and IsValid(rite.target) and IsValid(rite.caster) then
		local pos, look, f = Shot(rite, now)
		if not pos then return end
		local ang = (look - pos):Angle()
		-- tremblement a l'eclat final
		if rite.flashStart and now - rite.flashStart < 0.5 then
			local s = (1 - (now - rite.flashStart) / 0.5) * 1.2
			ang = ang + Angle(math.Rand(-s, s), math.Rand(-s, s), 0)
		end
		-- transition douce d'un plan a l'autre
		if cam.phase ~= rite.phase then
			cam.phase = rite.phase
			cam.from = cam.cur or { pos = origin, ang = angles, fov = fov }
			cam.change = now
		end
		local k = ease((now - (cam.change or now)) / 0.9)
		if cam.from and k < 1 then
			pos = LerpVector(k, cam.from.pos, pos)
			ang = LerpAngle(k, cam.from.ang, ang)
			f = Lerp(k, cam.from.fov, f)
		end
		cam.cur = { pos = pos, ang = ang, fov = f }
		cam.leave = nil
		return { origin = pos, angles = ang, fov = f, drawviewer = true }
	end
	-- retour en douceur dans les yeux du joueur
	if cam.cur then
		cam.leave = cam.leave or now
		cam.phase = nil
		local k = ease((now - cam.leave) / 0.8)
		if k >= 1 then
			cam.cur = nil
			return
		end
		return { origin = LerpVector(k, cam.cur.pos, origin), angles = LerpAngle(k, cam.cur.ang, angles),
			fov = Lerp(k, cam.cur.fov, fov), drawviewer = k < 0.9 }
	end
end)

local function InCinema()
	return C.Cinematic and (HYUGA.RiteOf(LocalPlayer()) ~= nil or cam.cur ~= nil)
end

hook.Add("PreDrawViewModel", "HyugaSeal_HideVM", function(vm, ply)
	if ply == LocalPlayer() and InCinema() then return true end
end)

local HIDE = { CHudCrosshair = true, CHudHealth = true, CHudBattery = true, CHudAmmo = true,
	CHudSecondaryAmmo = true, CHudWeaponSelection = true }
hook.Add("HUDShouldDraw", "HyugaSeal_HideHUD", function(name)
	if HIDE[name] and InCinema() then return false end
end)

-- ---------------------------------------------------------------- image : bloom + teinte froide pres de l'aura

hook.Add("RenderScreenspaceEffects", "HyugaSeal_Screen", function()
	local eye = EyePos()
	local best = 0
	for target, rite in pairs(Rites) do
		if IsValid(target) and rite.phase >= HYUGA.PH_PREP then
			local d = eye:Distance(target:GetPos())
			local k = math.Clamp(1 - (d - 200) / 900, 0, 1)
			if rite.phase == HYUGA.PH_PREP then k = k * ease((CurTime() - rite.localStart) / C.PrepTime) end
			best = math.max(best, k)
		end
	end
	if best <= 0.01 then return end
	DrawBloom(0.68, 1.6 * best, 9, 9, 2, 1.2, 0.75, 0.85, 1)
	DrawColorModify({
		["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0.015 * best,
		["$pp_colour_brightness"] = -0.03 * best, ["$pp_colour_contrast"] = 1 + 0.1 * best,
		["$pp_colour_colour"] = 1 - 0.12 * best,
		["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0,
	})
end)

-- ---------------------------------------------------------------- HUD : bandes noires, titre, accord

local bars = 0
hook.Add("HUDPaint", "HyugaSeal_HUD", function()
	local ply = LocalPlayer()
	local sw, sh = ScrW(), ScrH()
	local now = CurTime()

	-- bandes noires 2.35:1
	local want = (C.Letterbox and InCinema()) and 1 or 0
	bars = Lerp(math.min(1, FrameTime() * 4), bars, want)
	if bars > 0.005 then
		local h = math.max(0, (sh - sw / 2.35) / 2) * bars
		surface.SetDrawColor(0, 0, 0, 255)
		surface.DrawRect(0, 0, sw, h)
		surface.DrawRect(0, sh - h, sw, h)
		local rite = HYUGA.RiteOf(ply)
		if rite and rite.phase >= HYUGA.PH_AURA then
			local a = 200 * bars * ease((now - rite.localStart) / 0.8)
			if rite.phase > HYUGA.PH_AURA then a = 200 * bars end
			draw.SimpleText("JUINJUTSU  ·  KAGO NO TORI", "HyugaSeal_Title", sw * 0.05, sh - h / 2, Color(210, 220, 235, a),
				TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
	end

	-- la cible doit accepter
	local rite = Rites[ply]
	if rite and rite.phase == HYUGA.PH_ASK and IsValid(rite.caster) then
		local left = math.max(0, C.ConsentTime - (now - rite.phaseStart))
		local w, h = sw * 0.42, sh * 0.15
		local x, y = (sw - w) / 2, sh * 0.62
		draw.RoundedBox(6, x, y, w, h, Color(8, 10, 16, 220))
		draw.SimpleText(rite.caster:Nick() .. " veut graver sur ton front", "HyugaSeal_Small", sw / 2, y + h * 0.22,
			Color(190, 200, 215), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText("le sceau de l'oiseau en cage", "HyugaSeal_Big", sw / 2, y + h * 0.45,
			Color(170, 255, 140), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText(string.format("[%s] Accepter      [%s] Refuser      %d s", string.upper(input.LookupBinding("+use") or "E"),
			string.upper(input.LookupBinding("+reload") or "R"), math.ceil(left)), "HyugaSeal_Small", sw / 2, y + h * 0.76,
			Color(235, 235, 235), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end)
