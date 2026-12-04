-- Hyuga : sceau de l'oiseau en cage (Kago no Tori no Juin) - chargement
-- Fan-made, non commercial. Naruto (c) Masashi Kishimoto / Shueisha / Studio Pierrot.

HYUGA = HYUGA or {}

local SHARED = { "hyuga_seal/sh_config.lua", "hyuga_seal/sh_core.lua" }
local CLIENT_FILES = { "hyuga_seal/cl_pose.lua", "hyuga_seal/cl_fx.lua", "hyuga_seal/cl_view.lua" }

if SERVER then
	for _, f in ipairs(SHARED) do AddCSLuaFile(f) end
	for _, f in ipairs(CLIENT_FILES) do AddCSLuaFile(f) end
	-- Serveur dedie : si tu publies l'addon sur le Workshop, ajoute ici resource.AddWorkshop("<ID>")
	-- pour que les joueurs telechargent les textures et les sons automatiquement.
end

for _, f in ipairs(SHARED) do include(f) end

if SERVER then
	include("hyuga_seal/sv_core.lua")
else
	for _, f in ipairs(CLIENT_FILES) do include(f) end
	language.Add("weapon_hyuga_seal", "Sceau de l'oiseau en cage")
end
