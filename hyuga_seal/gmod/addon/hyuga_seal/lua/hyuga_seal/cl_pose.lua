-- Hyuga : poses de la ceremonie par cinematique inverse.
--   La cible : assise en seiza (a genoux, assise sur les talons), mains sur les cuisses.
--   L'ancien : sceau a une main devant la poitrine, puis bras tendu, index et majeur
--              poses sur le front de la cible pendant que le sceau se grave.
-- Aucune animation de GMod ne fait ces gestes : on part de l'animation de repos et on
-- replace les os dans BuildBonePositions, en coordonnees monde a partir des positions
-- reelles des os (marche sur tous les modeles ValveBiped). Outils repris de l'addon Nara.

HYUGA = HYUGA or {}

local BONE = {
	pelvis = "ValveBiped.Bip01_Pelvis",
	spine  = "ValveBiped.Bip01_Spine",
	spine2 = "ValveBiped.Bip01_Spine2",
	spine4 = "ValveBiped.Bip01_Spine4",
	neck   = "ValveBiped.Bip01_Neck1",
	head   = "ValveBiped.Bip01_Head1",
}
for _, s in ipairs({ "R", "L" }) do
	BONE[s .. "thigh"] = "ValveBiped.Bip01_" .. s .. "_Thigh"
	BONE[s .. "calf"]  = "ValveBiped.Bip01_" .. s .. "_Calf"
	BONE[s .. "foot"]  = "ValveBiped.Bip01_" .. s .. "_Foot"
	BONE[s .. "toe"]   = "ValveBiped.Bip01_" .. s .. "_Toe0"
	BONE[s .. "upper"] = "ValveBiped.Bip01_" .. s .. "_UpperArm"
	BONE[s .. "fore"]  = "ValveBiped.Bip01_" .. s .. "_Forearm"
	BONE[s .. "hand"]  = "ValveBiped.Bip01_" .. s .. "_Hand"
	for f = 0, 4 do
		BONE[s .. "f" .. f .. "a"] = "ValveBiped.Bip01_" .. s .. "_Finger" .. f
		BONE[s .. "f" .. f .. "b"] = "ValveBiped.Bip01_" .. s .. "_Finger" .. f .. "1"
		BONE[s .. "f" .. f .. "c"] = "ValveBiped.Bip01_" .. s .. "_Finger" .. f .. "2"
	end
end

-- ---------------------------------------------------------------- maths

-- Rotation 3x3 (formule de Rodrigues), axe normalise, angle en radians
local function RotAxis(k, a)
	local c, s = math.cos(a), math.sin(a)
	local t = 1 - c
	local x, y, z = k.x, k.y, k.z
	return {
		{ c + x * x * t,     x * y * t - z * s, x * z * t + y * s },
		{ y * x * t + z * s, c + y * y * t,     y * z * t - x * s },
		{ z * x * t - y * s, z * y * t + x * s, c + z * z * t     },
	}
end

local function MulRV(R, v)
	return Vector(R[1][1] * v.x + R[1][2] * v.y + R[1][3] * v.z,
		R[2][1] * v.x + R[2][2] * v.y + R[2][3] * v.z,
		R[3][1] * v.x + R[3][2] * v.y + R[3][3] * v.z)
end

-- Plus petite rotation qui amene la direction a sur la direction b
local function RotBetween(a, b, w)
	a = a:GetNormalized()
	b = b:GetNormalized()
	local axis = a:Cross(b)
	local s = axis:Length()
	local c = math.Clamp(a:Dot(b), -1, 1)
	if s < 1e-6 then
		if c > 0 then return nil end
		-- demi-tour : n'importe quel axe perpendiculaire
		axis = math.abs(a.z) < 0.9 and a:Cross(Vector(0, 0, 1)) or a:Cross(Vector(1, 0, 0))
		axis:Normalize()
		return RotAxis(axis, math.pi * (w or 1))
	end
	return RotAxis(axis / s, math.atan2(s, c) * (w or 1))
end

-- Rotation qui amene le repere (f1, p1) sur (f2, p2), ponderee par w (axe-angle)
local function Comps(v) return { v.x, v.y, v.z } end

local function RotFrames(f1, p1, f2, p2, w)
	local c1 = { Comps(f1), Comps(p1), Comps(f1:Cross(p1)) }
	local c2 = { Comps(f2), Comps(p2), Comps(f2:Cross(p2)) }
	local R = { { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 } }
	for i = 1, 3 do
		for j = 1, 3 do
			local v = 0
			for k = 1, 3 do v = v + c2[k][i] * c1[k][j] end
			R[i][j] = v
		end
	end
	if w >= 0.999 then return R end
	local tr = R[1][1] + R[2][2] + R[3][3]
	local ang = math.acos(math.Clamp((tr - 1) / 2, -1, 1))
	if ang < 1e-4 then return nil end
	local axis = Vector(R[3][2] - R[2][3], R[1][3] - R[3][1], R[2][1] - R[1][2])
	if axis:Length() < 1e-5 then return R end
	axis:Normalize()
	return RotAxis(axis, ang * w)
end

-- ---------------------------------------------------------------- squelette

local Subtrees = {}

local function Subtree(ent, bone)
	local mdl = ent:GetModel() or ""
	Subtrees[mdl] = Subtrees[mdl] or {}
	local list = Subtrees[mdl][bone]
	if list then return list end
	list = {}
	local stack = { bone }
	while #stack > 0 do
		local b = table.remove(stack)
		list[#list + 1] = b
		for _, c in ipairs(ent:GetChildBones(b) or {}) do stack[#stack + 1] = c end
	end
	Subtrees[mdl][bone] = list
	return list
end

local function Pos(ent, b)
	local m = b and ent:GetBoneMatrix(b)
	return m and m:GetTranslation()
end

-- Tourne l'os et tous ses enfants autour du point pivot
local function ApplyRot(ent, bone, R, pivot)
	if not R or not bone then return end
	local rp = MulRV(R, pivot)
	local D = Matrix({
		{ R[1][1], R[1][2], R[1][3], pivot.x - rp.x },
		{ R[2][1], R[2][2], R[2][3], pivot.y - rp.y },
		{ R[3][1], R[3][2], R[3][3], pivot.z - rp.z },
		{ 0, 0, 0, 1 },
	})
	for _, b in ipairs(Subtree(ent, bone)) do
		local m = ent:GetBoneMatrix(b)
		if m then ent:SetBoneMatrix(b, D * m) end
	end
end

local function Translate(ent, roots, offset)
	local D = Matrix()
	D:SetTranslation(offset)
	for _, r in ipairs(roots) do
		for _, b in ipairs(Subtree(ent, r)) do
			local m = ent:GetBoneMatrix(b)
			if m then ent:SetBoneMatrix(b, D * m) end
		end
	end
end

-- Oriente l'os pour que (enfant - os) pointe vers dir
local function Aim(ent, bone, child, dir, w)
	local p, c = Pos(ent, bone), Pos(ent, child)
	if not p or not c then return end
	ApplyRot(ent, bone, RotBetween(c - p, dir, w), p)
end

-- IK a deux os (cuisse/mollet ou bras/avant-bras). pole = direction du coude / genou.
local function TwoBone(ent, bA, bB, bC, target, pole, w)
	local A, B, C = Pos(ent, bA), Pos(ent, bB), Pos(ent, bC)
	if not A or not B or not C then return end
	local L1, L2 = A:Distance(B), B:Distance(C)
	local T = LerpVector(w, C, target)
	local toT = T - A
	local d = math.Clamp(toT:Length(), math.abs(L1 - L2) + 0.05, (L1 + L2) * 0.999)
	local dir = toT:GetNormalized()
	local cur = (B - A) - dir * (B - A):Dot(dir)
	local pl = pole - dir * pole:Dot(dir)
	if cur:LengthSqr() > 1e-6 then
		cur:Normalize()
		if pl:LengthSqr() > 1e-6 then pl = LerpVector(w, cur, pl:GetNormalized()) else pl = cur end
	end
	if pl:LengthSqr() < 1e-6 then return end
	pl:Normalize()
	local a = (L1 * L1 - L2 * L2 + d * d) / (2 * d)
	local h = math.sqrt(math.max(0, L1 * L1 - a * a))
	local knee = A + dir * a + pl * h
	ApplyRot(ent, bA, RotBetween(B - A, knee - A), A)
	local B2, C2 = Pos(ent, bB), Pos(ent, bC)
	ApplyRot(ent, bB, RotBetween(C2 - B2, A + dir * d - B2), B2)
end

-- Axes de l'os : X le long de la phalange, Z = charniere de flexion (squelette ValveBiped)
local function Axis(ent, b, which)
	local m = ent:GetBoneMatrix(b)
	if not m then return end
	local v = which == "x" and m:GetForward() or m:GetUp()
	return v:GetNormalized()
end

-- Normale de la paume (cote interieur de la main), d'apres la position des doigts
local function PalmOf(ent, b, s)
	local hp, mid = Pos(ent, b[s .. "hand"]), Pos(ent, b[s .. "f2a"])
	local idx, pky = Pos(ent, b[s .. "f1a"]), Pos(ent, b[s .. "f4a"])
	if not (hp and mid and idx and pky) then return end
	local f = (mid - hp):GetNormalized()
	local across = idx - pky
	local palm = s == "R" and -f:Cross(across) or f:Cross(across)
	return (palm - f * palm:Dot(f)):GetNormalized(), f
end

-- Pose des doigts. Chaque phalange plie autour de sa propre charniere (axe Z de l'os, oriente
-- vers la paume) jusqu'a l'angle voulu par rapport a la phalange precedente : le resultat ne
-- depend pas de l'animation en cours, et un doigt tres replie ne se rouvre pas vers l'avant.
-- angs[k] = { base, milieu, bout } en degres pour le doigt k (1 = index ... 4 = auriculaire).
local function Fingers(ent, b, s, angs, w)
	local palm, f = PalmOf(ent, b, s)
	if not palm then return end
	for k = 1, 4 do
		local ids = { b[s .. "f" .. k .. "a"], b[s .. "f" .. k .. "b"], b[s .. "f" .. k .. "c"] }
		local a = angs[k]
		if a and ids[1] and ids[2] and ids[3] then
			local k0 = Axis(ent, ids[1], "x"):Cross(palm):GetNormalized()
			local prev = f
			for i = 1, 3 do
				local X, Z = Axis(ent, ids[i], "x"), Axis(ent, ids[i], "z")
				local d = Z:Dot(k0)
				local hinge = math.abs(d) > 0.7 and (d > 0 and Z or -Z) or k0
				local bend = math.atan2(hinge:Dot(prev:Cross(X)), prev:Dot(X))
				ApplyRot(ent, ids[i], RotAxis(hinge, (math.rad(a[i]) - bend) * w), Pos(ent, ids[i]))
				prev = Axis(ent, ids[i], "x")
			end
		end
	end
end

-- Sceau a une main : le pouce vient se poser sur l'annulaire replie
local function ThumbOver(ent, b, s, w)
	local t1, t2, t3, ring = b[s .. "f0a"], b[s .. "f0b"], b[s .. "f0c"], b[s .. "f3b"]
	local palm = PalmOf(ent, b, s)
	if not (t1 and t2 and t3 and ring and palm) then return end
	local goal = Pos(ent, ring) + palm * 0.9
	Aim(ent, t1, t2, goal - Pos(ent, t1), w)
	Aim(ent, t2, t3, goal - Pos(ent, t2), w)
end

-- Poses des doigts : { base, milieu, bout } en degres, de l'index (1) a l'auriculaire (4)
local FLAT = { { 4, 6, 3 }, { 4, 6, 3 }, { 5, 7, 3 }, { 6, 8, 4 } }             -- a plat sur les cuisses
local SEAL = { { 0, 2, 2 }, { 0, 2, 2 }, { 88, 100, 62 }, { 86, 96, 60 } }      -- index et majeur tendus, poing ferme

-- ---------------------------------------------------------------- les poses

local function Bones(ent)
	local b = {}
	for k, name in pairs(BONE) do
		local id = ent:LookupBone(name)
		if id and id >= 0 then b[k] = id end
	end
	return b
end

local function Roots(ent)
	local roots = {}
	for i = 0, ent:GetBoneCount() - 1 do
		if ent:GetBoneParent(i) < 0 then roots[#roots + 1] = i end
	end
	return roots
end

local function Frame(ent)
	local F = Angle(0, ent:GetRenderAngles().y, 0):Forward()
	local U = Vector(0, 0, 1)
	return ent:GetPos(), F, F:Cross(U), U
end

-- Oriente la main (doigts vers dir, paume vers palmT) puis place les doigts
local function Hand(ent, b, s, dir, palmT, w, extend)
	local side = s == "R" and 1 or -1
	local hp, mid = Pos(ent, b[s .. "hand"]), Pos(ent, b[s .. "f2a"])
	local idx, pky = Pos(ent, b[s .. "f1a"]), Pos(ent, b[s .. "f4a"])
	if not (hp and mid and idx and pky) then return end
	local f = (mid - hp):GetNormalized()
	local across = idx - pky
	local palm = side > 0 and -f:Cross(across) or f:Cross(across)
	palm = (palm - f * palm:Dot(f)):GetNormalized()
	dir = dir:GetNormalized()
	palmT = (palmT - dir * palmT:Dot(dir)):GetNormalized()
	ApplyRot(ent, b[s .. "hand"], RotFrames(f, palm, dir, palmT, w), hp)
	if extend then
		-- index et majeur tendus, les autres replies, pouce pose dessus (sceau a une main / doigts poses)
		Fingers(ent, b, s, SEAL, w)
		ThumbOver(ent, b, s, w)
	else
		-- main posee a plat, doigts a peine flechis
		Fingers(ent, b, s, FLAT, w)
	end
end

-- Seiza : a genoux, assis sur les talons, buste droit, mains sur les cuisses.
-- look : 0 = tete legerement baissee, 1 = tete relevee vers l'ancien (pendant le sceau)
local function Seiza(ent, w, look, shake)
	local b = Bones(ent)
	if not (b.pelvis and b.Rthigh and b.Lthigh and b.Rcalf and b.Lcalf and b.Rfoot and b.Lfoot) then return end
	local O, F, Rt, U = Frame(ent)
	local hip0 = Pos(ent, b.Rthigh)
	local L1 = hip0:Distance(Pos(ent, b.Rcalf))
	local L2 = Pos(ent, b.Rcalf):Distance(Pos(ent, b.Rfoot))

	-- le bassin descend jusqu'a reposer sur les talons
	local seat = 10.5
	local drop = math.max(0, (hip0.z - O.z) - seat)
	Translate(ent, Roots(ent), (-U * drop + F * (-L1 * 0.35)) * w)

	for _, s in ipairs({ "R", "L" }) do
		local side = s == "R" and 1 or -1
		local hip = Pos(ent, b[s .. "thigh"])
		-- genou devant au sol, tibia couche vers l'arriere, cheville sous les fesses
		local knee = Vector(hip.x, hip.y, O.z + 3) + F * (L1 * 0.97) + Rt * side * 2.5
		local ankle = knee - F * (L2 * 0.97) + U * 1.5 + Rt * side * 0.5
		TwoBone(ent, b[s .. "thigh"], b[s .. "calf"], b[s .. "foot"], ankle, (knee - hip):GetNormalized(), w)
		if b[s .. "toe"] then
			Aim(ent, b[s .. "foot"], b[s .. "toe"], -F * 0.95 - U * 0.3, w)   -- dessus du pied a plat
		end
	end

	-- buste droit, tete baissee puis relevee, tremblement de douleur pendant le sceau
	local lean = U:Cross(F):GetNormalized()
	if b.spine then ApplyRot(ent, b.spine, RotAxis(lean, math.rad(4) * w), Pos(ent, b.spine)) end
	if b.head then
		local tilt = Lerp(look or 0, 10, -12)
		local p = Pos(ent, b.head)
		ApplyRot(ent, b.head, RotAxis(lean, math.rad(tilt) * w), p)
		if shake and shake > 0 then
			local t = CurTime() * 31
			ApplyRot(ent, b.head, RotAxis(U, math.rad(math.sin(t) * 2.5 * shake)), p)
			ApplyRot(ent, b.head, RotAxis(lean, math.rad(math.sin(t * 1.37) * 1.8 * shake)), p)
		end
	end

	-- mains a plat sur les cuisses, coudes legerement ecartes
	for _, s in ipairs({ "R", "L" }) do
		local side = s == "R" and 1 or -1
		if b[s .. "upper"] and b[s .. "fore"] and b[s .. "hand"] then
			local hip = Pos(ent, b[s .. "thigh"])
			local wrist = hip + F * (L1 * 0.45) + U * 4.5 + Rt * side * 1.2
			TwoBone(ent, b[s .. "upper"], b[s .. "fore"], b[s .. "hand"], wrist, Rt * side - F * 0.4, w)
			Hand(ent, b, s, F - U * 0.25, -U, w, false)
		end
	end
end

-- L'ancien : main droite en sceau devant la poitrine (reach = 0), puis tendue vers le front (reach = 1).
-- hover : la main touche le front (0) puis se releve un peu (1) pour laisser voir le sceau qui apparait.
local function Elder(ent, w, reach, forehead, hover)
	local b = Bones(ent)
	if not (b.Rupper and b.Rfore and b.Rhand and b.neck and b.spine) then return end
	local O, F, Rt, U = Frame(ent)
	local neck = Pos(ent, b.neck)
	local up = (neck - Pos(ent, b.spine)):GetNormalized()
	local fw = (F - up * F:Dot(up)):GetNormalized()
	local rt = fw:Cross(up)

	-- l'ancien se penche un peu vers la cible pour atteindre son front
	if reach > 0 then
		ApplyRot(ent, b.spine, RotAxis(Vector(0, 0, 1):Cross(F):GetNormalized(), math.rad(14) * reach * w), Pos(ent, b.spine))
		neck = Pos(ent, b.neck)
		up = (neck - Pos(ent, b.spine)):GetNormalized()
	end

	-- sceau a une main : poignet devant le sternum, doigts vers le haut, paume vers la gauche
	local sealWrist = neck - up * 9 + fw * 11 + rt * 1.5
	local wrist, dir, palm = sealWrist, up * 0.95 + fw * 0.3, -rt
	if reach > 0 and forehead then
		-- bras tendu : le bout de l'index et du majeur vient toucher le front
		local toF = (forehead - sealWrist):GetNormalized()
		hover = hover or 0
		local touch = forehead - toF * (6.5 + 6 * hover) + up * (3 * hover)
		wrist = LerpVector(reach, sealWrist, touch)
		dir = LerpVector(reach, dir, toF + up * 0.15)
		palm = LerpVector(reach, palm, -up * 0.6 - rt * 0.4)
	end
	TwoBone(ent, b.Rupper, b.Rfore, b.Rhand, wrist, rt - up * 0.8 - fw * 0.2, w)
	Hand(ent, b, "R", dir, palm, w, true)

	-- main gauche dans le dos, comme un ancien qui officie
	if b.Lupper and b.Lfore and b.Lhand then
		local back = Pos(ent, b.pelvis or b.spine) - fw * 6 + up * 4 - rt * 1
		TwoBone(ent, b.Lupper, b.Lfore, b.Lhand, back, -rt - fw * 0.5, w * 0.85)
	end
end

HYUGA.Seiza = Seiza
HYUGA.Elder = Elder

-- ---------------------------------------------------------------- application

local function PoseCallback(ent)
	local rec = ent.HyugaPose
	if not rec then return end
	if (rec.wSeiza or 0) > 0.001 then Seiza(ent, rec.wSeiza, rec.look or 0, rec.shake or 0) end
	if (rec.wElder or 0) > 0.001 then Elder(ent, rec.wElder, rec.reach or 0, rec.forehead, rec.hover or 0) end
end

function HYUGA.EnsurePoseCallback(ply)
	if not IsValid(ply) or ply.HyugaPoseCB then return end
	ply.HyugaPoseCB = ply:AddCallback("BuildBonePositions", PoseCallback)
end
