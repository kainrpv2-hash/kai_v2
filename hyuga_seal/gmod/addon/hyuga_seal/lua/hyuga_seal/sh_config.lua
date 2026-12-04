-- Hyuga : sceau de l'oiseau en cage (Kago no Tori no Juin) - reglages
-- Toutes les distances sont en unites Source (1 u = 1 pouce ; un joueur fait 72 u).

HYUGA = HYUGA or {}

HYUGA.Config = {
	-- ------------------------------------------------------------ ceremonie
	Range          = 130,   -- distance max entre l'ancien et la cible pour lancer la ceremonie
	ElderDistance  = 27,    -- l'ancien se place a cette distance devant la cible (bras tendu jusqu'au front)
	RequireConsent = true,  -- la cible doit accepter (touche Utiliser / E). Les bots acceptent seuls.
	ConsentTime    = 15,    -- temps pour accepter (s)
	AllowedGroups  = {},    -- groupes autorises a apposer le sceau ; vide = quiconque a l'arme
	Persist        = true,  -- le sceau reste apres deconnexion (sauvegarde serveur)

	-- Durees des etapes (s)
	PrepTime       = 1.3,   -- la cible s'assoit en seiza, l'ancien forme le sceau
	AuraTime       = 2.2,   -- l'aura de chakra bleu monte, eclairs
	MarkTime       = 2.6,   -- le sceau se dessine de gauche a droite sur le front
	SealTime       = 1.8,   -- eclat final, l'aura se dissipe

	-- ------------------------------------------------------------ le sceau sur le front
	SealWidth      = 6.6,   -- largeur du sceau (u)
	SealUp         = 2.3,   -- hauteur au-dessus de l'attache "eyes" du modele
	SealOut        = 0.35,  -- decollement de la peau (evite le scintillement)
	HeadRadius     = 3.9,   -- courbure du front (le sceau epouse la tete)
	SealGlowIdle   = 35,    -- halo permanent une fois pose (0 = aucun, 255 = plein)

	-- ------------------------------------------------------------ l'aura
	AuraRadius     = 24,
	AuraHeight     = 96,
	AuraColor      = Color(60, 140, 255),
	AuraCore       = Color(190, 230, 255),
	SealColor      = Color(170, 255, 140),   -- lueur verte du sceau qui se grave

	-- ------------------------------------------------------------ mise en scene
	Cinematic      = true,  -- camera de cinema pour la cible et l'ancien pendant la ceremonie
	Letterbox      = true,  -- bandes noires 2.35:1 pendant la ceremonie

	Sounds = {
		Rise    = "hyuga_seal/rise.wav",
		Loop    = "hyuga_seal/aura_loop.wav",
		Crackle = "hyuga_seal/crackle.wav",
		Seal    = "hyuga_seal/seal.wav",
		Flash   = "hyuga_seal/flash.wav",
		Fade    = "hyuga_seal/fade.wav",
	},
}

-- Etapes reseau de la ceremonie
HYUGA.PH_NONE   = 0
HYUGA.PH_ASK    = 1   -- en attente de l'accord de la cible
HYUGA.PH_PREP   = 2
HYUGA.PH_AURA   = 3
HYUGA.PH_MARK   = 4
HYUGA.PH_SEALED = 5
