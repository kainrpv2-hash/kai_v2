-- Hyuga : sceau de l'oiseau en cage - reception reseau, aura de chakra et sceau sur le front

HYUGA = HYUGA or {}
local C = HYUGA.Config
local Rites = HYUGA.Rites

local MAT = {
	seal  = Material("hyuga_seal/seal"),
	sglow = Material("hyuga_seal/seal_glow"),
	flame = "hyuga_seal/flame",
	glow  = Material("hyuga_seal/glow"),
	spark = "hyuga_seal/spark",
	ring  = Material("hyuga_seal/ring"),
	bolt  = Material("hyuga_seal/bolt"),
}
local UP = Vector(0, 0, 1)

CreateClientConVar("hyuga_seal_draw", "1", true, false, "Afficher le sceau de l'oiseau en cage sur le front des joueurs")

local function ease(x) x = math.Clamp(x, 0, 1) return x * x * (3 - 2 * x) end

-- ---------------------------------------------------------------- reseau

net.Receive("hyuga_seal_state", function()
	local target = net.ReadEntity()
	local caster = net.ReadEntity()
	local phase = net.ReadUInt(3)
	local t0 = net.ReadFloat()
	if not IsValid(target) then return end
	local rite = Rites[target]
	if not rite then
		rite = { target = target, bolts = {}, nextBolt = 0, nextCrackle = 0 }
		Rites[target] = rite
	end
	local prev = rite.phase
	rite.caster = IsValid(caster) and caster or rite.caster
	rite.phase, rite.phaseStart, rite.localStart = phase, t0, CurTime()
	if prev ~= phase then
		if phase == HYUGA.PH_SEALED then rite.flashStart = CurTime() end
		if phase == HYUGA.PH_NONE then rite.endStart = CurTime() end
	end
	HYUGA.EnsurePoseCallback(target)
	if IsValid(rite.caster) then HYUGA.EnsurePoseCallback(rite.caster) end
end)

-- ---------------------------------------------------------------- le sceau sur le front

-- Repere du front : attache "eyes" du modele (marche quelle que soit la taille du personnage)
function HYUGA.ForeheadFrame(ply)
	local id = ply:LookupAttachment("eyes")
	local att = id and id > 0 and ply:GetAttachment(id)
	if not att then
		local b = ply:LookupBone("ValveBiped.Bip01_Head1")
		if not b then return end
		local p = ply:GetBonePosition(b)
		local a = Angle(0, ply:GetRenderAngles().y, 0)
		att = { Pos = p + a:Forward() * 3.5 + UP * 1.5, Ang = a }
	end
	local f, r, u = att.Ang:Forward(), att.Ang:Right(), att.Ang:Up()
	return att.Pos + u * C.SealUp, f, r, u
end

-- Dessine le sceau epousant la courbure du front, de u = 0 a u = progress (gauche -> droite vu de face)
local function DrawSealStrip(center, f, r, u, progress, mat, col, alpha, grow)
	if progress <= 0 then return end
	local R = C.HeadRadius + C.SealOut
	local hc = center - f * C.HeadRadius
	local W = C.SealWidth * (grow or 1)
	local H = W / 4
	local half = (W / 2) / C.HeadRadius
	local N = 24
	local cols = math.ceil(progress * N)
	local function P(uu, vv)
		local th = (0.5 - uu) * 2 * half
		return hc + (f * math.cos(th) + r * math.sin(th)) * R + u * ((0.5 - vv) * H)
	end
	render.SetMaterial(mat)
	mesh.Begin(MATERIAL_QUADS, cols)
	for i = 0, cols - 1 do
		local u1 = i / N
		local u2 = math.min(progress, (i + 1) / N)
		mesh.Position(P(u1, 0)) mesh.TexCoord(0, u1, 0) mesh.Color(col.r, col.g, col.b, alpha) mesh.AdvanceVertex()
		mesh.Position(P(u2, 0)) mesh.TexCoord(0, u2, 0) mesh.Color(col.r, col.g, col.b, alpha) mesh.AdvanceVertex()
		mesh.Position(P(u2, 1)) mesh.TexCoord(0, u2, 1) mesh.Color(col.r, col.g, col.b, alpha) mesh.AdvanceVertex()
		mesh.Position(P(u1, 1)) mesh.TexCoord(0, u1, 1) mesh.Color(col.r, col.g, col.b, alpha) mesh.AdvanceVertex()
	end
	mesh.End()
	return P(progress, 0.5)
end
HYUGA.DrawSealStrip = DrawSealStrip

local WHITE = Color(255, 255, 255)

hook.Add("PostPlayerDraw", "HyugaSeal_Forehead", function(ply)
	if not GetConVar("hyuga_seal_draw"):GetBool() then return end
	local rite = Rites[ply]
	local drawing = rite and rite.phase == HYUGA.PH_MARK
	if not HYUGA.IsSealed(ply) and not drawing then return end
	local c, f, r, u = HYUGA.ForeheadFrame(ply)
	if not c then return end
	local now = CurTime()
	local progress = drawing and HYUGA.MarkProgress(rite, now) or 1

	-- le sceau pose prend la lumiere ambiante ; pendant qu'il se grave, il brille
	local glowing = rite and (rite.phase == HYUGA.PH_MARK or rite.phase == HYUGA.PH_SEALED)
	local col = WHITE
	if not glowing then
		local l = render.ComputeLighting(c, f) + render.GetAmbientLightColor() * 0.5
		local k = math.Clamp(0.3 + (l.x + l.y + l.z) / 3 * 1.4, 0.3, 1)
		col = Color(255 * k, 255 * k, 255 * k)
	end
	local edge = DrawSealStrip(c, f, r, u, progress, MAT.seal, col, 255)

	-- halo vert : fort pendant la gravure, puis s'eteint vers une lueur faible
	local ga = C.SealGlowIdle
	if rite and rite.phase == HYUGA.PH_MARK then
		ga = 180
	elseif rite and rite.phase == HYUGA.PH_SEALED then
		ga = Lerp(ease((now - (rite.flashStart or now)) / C.SealTime), 255, C.SealGlowIdle)
	end
	if ga > 0 then
		local pulse = 0.85 + 0.15 * math.sin(now * 5)
		DrawSealStrip(c, f, r, u, progress, MAT.sglow, C.SealColor, ga * pulse, 1.06)
	end
	-- point lumineux qui trace le sceau
	if drawing and edge and progress < 1 then
		render.SetMaterial(MAT.glow)
		local sc = C.SealColor
		render.DrawSprite(edge + f * 0.6, 4.5 + math.random() * 1.5, 4.5 + math.random() * 1.5, Color(sc.r, sc.g, sc.b, 255))
		render.DrawSprite(edge + f * 0.6, 1.8, 1.8, Color(255, 255, 255, 255))
	end
end)

-- ---------------------------------------------------------------- l'aura de chakra

-- Intensite de l'aura selon l'etape (0 -> 1, avec une poussee a l'eclat final)
local function AuraLevel(rite, now)
	local el = now - (rite.localStart or now)
	local p = rite.phase
	if p == HYUGA.PH_PREP then return 0.3 * ease(el / C.PrepTime) end
	if p == HYUGA.PH_AURA then return Lerp(ease(el / C.AuraTime), 0.3, 1) end
	if p == HYUGA.PH_MARK then return Lerp(ease(el / 0.8), 1, 0.6) end   -- l'aura se calme : on voit le sceau se graver
	if p == HYUGA.PH_SEALED then
		local k = el / C.SealTime
		return (k < 0.12 and Lerp(k / 0.12, 0.6, 1.3) or 1.3 * (1 - ease((k - 0.12) / 0.88)))
	end
	return 0
end

local emitter
local function Emitter(pos)
	if not emitter or not emitter:IsValid() then emitter = ParticleEmitter(pos, false) end
	emitter:SetPos(pos)
	return emitter
end

local function LerpColor(t, a, b)
	return Lerp(t, a.r, b.r), Lerp(t, a.g, b.g), Lerp(t, a.b, b.b)
end

-- Langues de flamme qui montent autour du corps
local function EmitFlames(rite, base, level, dt)
	rite.accFlame = (rite.accFlame or 0) + dt * 110 * level
	rite.accSpark = (rite.accSpark or 0) + dt * 30 * level
	local em = Emitter(base)
	while rite.accFlame >= 1 do
		rite.accFlame = rite.accFlame - 1
		local a = math.Rand(0, math.pi * 2)
		local rr = C.AuraRadius * math.Rand(0.45, 1)
		local h = math.Rand(0, C.AuraHeight * 0.55)
		local pos = base + Vector(math.cos(a) * rr, math.sin(a) * rr, h)
		local p = em:Add(MAT.flame, pos)
		if p then
			local swirl = Vector(-math.sin(a), math.cos(a), 0) * math.Rand(10, 30)
			p:SetVelocity(UP * math.Rand(70, 140) * (0.6 + 0.4 * level) + swirl - Vector(math.cos(a), math.sin(a), 0) * 8)
			p:SetDieTime(math.Rand(0.45, 0.8))
			p:SetStartAlpha(math.min(255, 210 * level))
			p:SetEndAlpha(0)
			p:SetStartSize(math.Rand(5, 9))
			p:SetEndSize(math.Rand(1, 3))
			p:SetStartLength(math.Rand(22, 42) * (0.7 + 0.3 * level))
			p:SetEndLength(math.Rand(6, 14))
			local rr2, gg, bb = LerpColor(math.Rand(0, 0.6), C.AuraColor, C.AuraCore)
			p:SetColor(rr2, gg, bb)
			p:SetAirResistance(30)
			p:SetLighting(false)
		end
	end
	while rite.accSpark >= 1 do
		rite.accSpark = rite.accSpark - 1
		local a = math.Rand(0, math.pi * 2)
		local pos = base + Vector(math.cos(a) * C.AuraRadius * 0.9, math.sin(a) * C.AuraRadius * 0.9, math.Rand(0, C.AuraHeight * 0.8))
		local p = em:Add(MAT.spark, pos)
		if p then
			p:SetVelocity(UP * math.Rand(40, 110) + VectorRand() * 20)
			p:SetDieTime(math.Rand(0.6, 1.3))
			p:SetStartAlpha(255)
			p:SetEndAlpha(0)
			p:SetStartSize(math.Rand(0.8, 1.8))
			p:SetEndSize(0)
			p:SetColor(C.AuraCore.r, C.AuraCore.g, C.AuraCore.b)
			p:SetGravity(UP * 30)
			p:SetLighting(false)
		end
	end
end

-- Eclairs : lignes brisees qui montent le long de l'aura, regenerees tres vite
local function NewBolt(base)
	local a = math.Rand(0, math.pi * 2)
	local h = math.Rand(0, C.AuraHeight * 0.5)
	local pts = {}
	local n = math.random(6, 9)
	local len = math.Rand(30, 70)
	for i = 0, n do
		local t = i / n
		local aa = a + math.Rand(-0.35, 0.35) + t * math.Rand(-0.6, 0.6)
		local rr = C.AuraRadius * math.Rand(0.55, 1.05)
		pts[#pts + 1] = base + Vector(math.cos(aa) * rr, math.sin(aa) * rr, h + t * len + math.Rand(-3, 3))
	end
	return { pts = pts, die = CurTime() + math.Rand(0.05, 0.11), w = math.Rand(1.2, 2.4) }
end

local function DrawBolts(rite, base, level, now)
	if now >= rite.nextBolt and level > 0.25 then
		rite.nextBolt = now + math.Rand(0.04, 0.09) / level
		for _ = 1, math.random(1, 3) do rite.bolts[#rite.bolts + 1] = NewBolt(base) end
		if now >= rite.nextCrackle then
			rite.nextCrackle = now + math.Rand(0.3, 0.8)
			local s = C.Sounds.Crackle
			if s and s ~= "" and IsValid(rite.target) then rite.target:EmitSound(s, 62, math.random(90, 125), 0.55) end
		end
	end
	render.SetMaterial(MAT.bolt)
	for i = #rite.bolts, 1, -1 do
		local b = rite.bolts[i]
		if now > b.die then
			table.remove(rite.bolts, i)
		else
			for pass = 1, 2 do
				local wide = pass == 1
				render.StartBeam(#b.pts)
				for k, p in ipairs(b.pts) do
					local t = (k - 1) / (#b.pts - 1)
					local w = (wide and 7 or b.w) * (1 - t * 0.6)
					local c = wide and C.AuraColor or C.AuraCore
					render.AddBeam(p, w, t, Color(c.r, c.g, c.b, (wide and 110 or 255) * math.min(1, level)))
				end
				render.EndBeam()
			end
		end
	end
end

hook.Add("PostDrawTranslucentRenderables", "HyugaSeal_Aura", function(depth, sky)
	if depth or sky then return end
	local now = CurTime()
	local dt = FrameTime()
	for target, rite in pairs(Rites) do
		if IsValid(target) and rite.phase >= HYUGA.PH_PREP then
			local level = AuraLevel(rite, now)
			local base = target:GetPos()
			if level > 0.01 then
				local flick = 0.9 + 0.1 * math.sin(now * 23) * math.sin(now * 7.3)
				-- coeur lumineux et colonne de chakra
				render.SetMaterial(MAT.glow)
				local ac, cc = C.AuraColor, C.AuraCore
				for k = 0, 3 do
					local h = 10 + k * 18
					local s = (70 - k * 8) * level * flick
					render.DrawSprite(base + UP * h, s, s * 1.3, Color(ac.r, ac.g, ac.b, 90 * math.min(1, level)))
				end
				render.DrawSprite(base + UP * 32, 34 * level, 46 * level, Color(cc.r, cc.g, cc.b, 120 * math.min(1, level)))
				-- anneau au sol
				render.SetMaterial(MAT.ring)
				local rr = (C.AuraRadius * 1.7) * (0.85 + 0.15 * math.min(1, level)) * (1 + 0.04 * math.sin(now * 6))
				render.DrawQuadEasy(base + UP * 1, UP, rr * 2, rr * 2, Color(ac.r, ac.g, ac.b, 200 * math.min(1, level)), now * 20 % 360)
				DrawBolts(rite, base, level, now)
				EmitFlames(rite, base, math.min(1, level), dt)

				-- lumiere dynamique : l'aura eclaire les alentours
				local dl = DynamicLight(target:EntIndex() + 4096)
				if dl then
					dl.pos = base + UP * 40
					dl.r, dl.g, dl.b = ac.r, ac.g, ac.b
					dl.brightness = 3.2 * level * flick
					dl.decay = 1500
					dl.size = 300 * math.min(1.2, level)
					dl.dietime = now + 0.1
				end
			end

			-- pendant la gravure : lueur verte au front
			if rite.phase == HYUGA.PH_MARK then
				local c, f = HYUGA.ForeheadFrame(target)
				if c then
					local dl = DynamicLight(target:EntIndex() + 8192)
					if dl then
						dl.pos = c + f * 6
						dl.r, dl.g, dl.b = C.SealColor.r, C.SealColor.g, C.SealColor.b
						dl.brightness = 2
						dl.decay = 1000
						dl.size = 90
						dl.dietime = now + 0.1
					end
				end
			end

			-- eclat final : onde de choc et flash au front
			if rite.flashStart and now - rite.flashStart < 0.8 then
				local k = (now - rite.flashStart) / 0.8
				render.SetMaterial(MAT.ring)
				local rr = Lerp(ease(k), 20, 170)
				render.DrawQuadEasy(base + UP * 2, UP, rr * 2, rr * 2, Color(C.AuraCore.r, C.AuraCore.g, C.AuraCore.b, 255 * (1 - k)), 0)
				local c = HYUGA.ForeheadFrame(target)
				if c then
					render.SetMaterial(MAT.glow)
					local s = 60 * (1 - ease(k * 1.6))
					render.DrawSprite(c, s, s, Color(C.SealColor.r, C.SealColor.g, C.SealColor.b, 255 * (1 - k)))
					render.DrawSprite(c, s * 0.4, s * 0.4, Color(255, 255, 255, 255 * (1 - k)))
				end
				if not rite.burstDone then
					rite.burstDone = true
					local em = Emitter(base)
					for _ = 1, 70 do
						local p = em:Add(MAT.spark, base + UP * math.Rand(5, 60))
						if p then
							local d = VectorRand()
							d.z = math.abs(d.z) * 0.6
							p:SetVelocity(d:GetNormalized() * math.Rand(120, 320))
							p:SetDieTime(math.Rand(0.6, 1.4))
							p:SetStartAlpha(255)
							p:SetEndAlpha(0)
							p:SetStartSize(math.Rand(1, 2.4))
							p:SetEndSize(0)
							p:SetColor(C.AuraCore.r, C.AuraCore.g, C.AuraCore.b)
							p:SetAirResistance(120)
							p:SetGravity(UP * -60)
							p:SetLighting(false)
						end
					end
				end
			end
		end
	end
end)

-- ---------------------------------------------------------------- poses (mise a jour des poids)

hook.Add("Think", "HyugaSeal_ClientThink", function()
	local now = CurTime()
	local dt = FrameTime()
	for target, rite in pairs(Rites) do
		if not IsValid(target) then
			Rites[target] = nil
		else
			local active = rite.phase >= HYUGA.PH_PREP
			local tp = target.HyugaPose or {}
			target.HyugaPose = tp
			tp.wSeiza = Lerp(math.min(1, dt * 4), tp.wSeiza or 0, active and 1 or 0)
			local wantLook = rite.phase == HYUGA.PH_MARK and 1 or (rite.phase == HYUGA.PH_SEALED and 0.4 or 0)
			tp.look = Lerp(math.min(1, dt * 5), tp.look or 0, wantLook)
			tp.shake = Lerp(math.min(1, dt * 6), tp.shake or 0, rite.phase == HYUGA.PH_MARK and 1 or 0)

			local c = rite.caster
			if IsValid(c) then
				local cp = c.HyugaPose or {}
				c.HyugaPose = cp
				cp.wElder = Lerp(math.min(1, dt * 5), cp.wElder or 0, active and 1 or 0)
				cp.reach = Lerp(math.min(1, dt * 4), cp.reach or 0, rite.phase == HYUGA.PH_MARK and 1 or 0)
				cp.hover = rite.phase == HYUGA.PH_MARK and math.Clamp((now - rite.localStart - 0.35) / 0.6, 0, 1) or 0
				cp.forehead = HYUGA.ForeheadFrame(target)
			end

			if rite.phase == HYUGA.PH_NONE and tp.wSeiza < 0.01 then
				Rites[target] = nil
				target.HyugaPose = nil
				if IsValid(c) then c.HyugaPose = nil end
			end
		end
	end
end)
