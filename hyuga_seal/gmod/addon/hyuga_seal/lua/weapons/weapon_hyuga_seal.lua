-- Juinjutsu : Kago no Tori (sceau de l'oiseau en cage, branche principale Hyuga)
--   Clic gauche : grave le sceau sur le front du joueur vise (il doit accepter)
--   Clic droit  : efface le sceau du joueur vise (si AllowRemove = true ; le sceau est a vie par defaut)
AddCSLuaFile()

SWEP.PrintName = "Sceau de l'oiseau en cage"
SWEP.Author = "Hyuga Seal pack"
SWEP.Category = "Naruto - Clan Hyuga"
SWEP.Instructions = "Clic gauche : apposer le sceau au joueur vise. Le sceau est a vie."
SWEP.Spawnable = true
SWEP.AdminOnly = true
SWEP.Slot = 4
SWEP.SlotPos = 4
SWEP.DrawAmmo = false
SWEP.DrawCrosshair = true
SWEP.UseHands = true
SWEP.ViewModel = "models/weapons/c_arms.mdl"
SWEP.WorldModel = ""
SWEP.HoldType = "normal"

SWEP.Primary.ClipSize = -1
SWEP.Primary.DefaultClip = -1
SWEP.Primary.Automatic = false
SWEP.Primary.Ammo = "none"
SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic = false
SWEP.Secondary.Ammo = "none"

function SWEP:Initialize()
	self:SetHoldType(self.HoldType)
end

local function Aimed(ply)
	local tr = util.TraceLine({ start = ply:EyePos(), endpos = ply:EyePos() + ply:GetAimVector() * HYUGA.Config.Range,
		filter = ply, mask = MASK_SHOT })
	if IsValid(tr.Entity) and tr.Entity:IsPlayer() then return tr.Entity end
end

function SWEP:PrimaryAttack()
	self:SetNextPrimaryFire(CurTime() + 1)
	if CLIENT then return end
	local ply = self:GetOwner()
	local t = Aimed(ply)
	if t then HYUGA.Request(ply, t) else ply:ChatPrint("[Hyuga] Vise le joueur a qui tu veux apposer le sceau.") end
end

function SWEP:SecondaryAttack()
	self:SetNextSecondaryFire(CurTime() + 1)
	if CLIENT then return end
	local ply = self:GetOwner()
	local t = Aimed(ply)
	if t then HYUGA.Remove(ply, t) end
end

function SWEP:Reload() end

function SWEP:Holster()
	if SERVER and IsValid(self:GetOwner()) then HYUGA.Cancel(self:GetOwner()) end
	return true
end

function SWEP:DrawHUD()
	if HYUGA.RiteOf(self:GetOwner()) then return end
	draw.SimpleTextOutlined("Sceau de l'oiseau en cage", "DermaLarge", ScrW() / 2, ScrH() - 140,
		Color(200, 255, 180), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 2, Color(0, 0, 0, 200))
	draw.SimpleTextOutlined(HYUGA.Config.AllowRemove and "Clic gauche : apposer le sceau au joueur vise    Clic droit : l'effacer"
		or "Clic gauche : apposer le sceau au joueur vise    Le sceau est a vie", "DermaDefault",
		ScrW() / 2, ScrH() - 110, Color(210, 215, 205), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, Color(0, 0, 0, 200))
end
