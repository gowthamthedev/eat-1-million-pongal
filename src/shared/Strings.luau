--!strict
-- Localized UI strings for Eat 1 Million Pongal (English, Tamil, Tanglish).
-- Owner: agy. Pure Luau so CLI tests can load it without Roblox globals.

local Strings = {}

export type Lang = "en" | "ta" | "tanglish"

-- What the language button cycles through. Tamil ("ta") is off: Roblox has no Tamil font, so every
-- letter draws as an empty box. The translations stay; put "ta" back when Roblox adds a font.
Strings.LANGUAGES = { "en", "tanglish" } :: { Lang }

Strings.LANGUAGE_LABELS = {
	en = "EN",
	ta = "தமிழ்",
	tanglish = "Tanglish",
}

local DATA: { [string]: { en: string, ta: string, tanglish: string } } = {
	-- Game & HUD headers
	Hud_Title = {
		en = "EAT 1 MILLION PONGAL",
		ta = "10 லட்சம் பொங்கல் சாப்பிடு",
		tanglish = "10 LAKH PONGAL SAAPDU",
	},
	Hud_PongalCounter = {
		en = "{eaten} / {goal}",
		ta = "{eaten} / {goal}",
		tanglish = "{eaten} / {goal}",
	},
	Hud_FloorBadge = {
		en = "Floor {floor}/3 · {pct}%",
		ta = "தளம் {floor}/3 · {pct}%",
		tanglish = "Floor {floor}/3 · {pct}%",
	},
	Hud_Syncing = {
		en = "Serving fresh pongal...",
		ta = "சூடான பொங்கல் தயாராகிறது...",
		tanglish = "Chooda pongal ready aaguthu...",
	},

	-- Vayiru & Currencies
	Hud_Vayiru = {
		en = "Sugar: {cur} mg/dL",
		ta = "சர்க்கரை: {cur} mg/dL",
		tanglish = "Sugar: {cur} mg/dL",
	},
	Hud_SugarRush = {
		en = "Sugar: {cur} mg/dL · RUSH!",
		ta = "சர்க்கரை: {cur} mg/dL  வேகம்!",
		tanglish = "Sugar: {cur} mg/dL · RUSH!",
	},
	Hud_Full = {
		en = "SUGAR 500! See the Doctor!",
		ta = "சர்க்கரை 500! டாக்டரிடம் போ!",
		tanglish = "Sugar 500 da! Doctor kitta po!",
	},
	Hud_Rupees = {
		en = "₹{amount}",
		ta = "₹{amount}",
		tanglish = "₹{amount}",
	},
	Hud_CashMult = {
		en = "Doctor {mult}x",
		ta = "டாக்டர் {mult}x",
		tanglish = "Doctor {mult}x",
	},
	Hud_Thanga = {
		en = "Thanga Kaasu: {amount}",
		ta = "தங்கக் காசு: {amount}",
		tanglish = "Thanga Kaasu: {amount}",
	},
	Hud_Karumbu = {
		en = "Karumbu: {amount}",
		ta = "கரும்பு: {amount}",
		tanglish = "Karumbu: {amount}",
	},
	Hud_NeiFeverActive = {
		en = "NEI FEVER! {seconds}s",
		ta = "நெய் ஃபீவர்! {seconds}வி",
		tanglish = "NEI FEVER! {seconds}s",
	},

	-- Buttons & Controls
	Hud_Upgrades = {
		en = "Upgrades",
		ta = "மேம்பாடுகள்",
		tanglish = "Upgrades",
	},
	Hud_Graphics = {
		en = "Graphics",
		ta = "கிராபிக்ஸ்",
		tanglish = "Graphics",
	},
	Hud_Close = {
		en = "Close",
		ta = "மூடு",
		tanglish = "Close",
	},
	Hud_SprintOn = {
		en = "Sprint: ON",
		ta = "ஓட்டம்: ON",
		tanglish = "Sprint: ON",
	},
	Hud_SprintOff = {
		en = "Sprint: OFF",
		ta = "ஓட்டம்: OFF",
		tanglish = "Sprint: OFF",
	},
	Hud_Cam1P = {
		en = "View: 1P",
		ta = "பார்வை: 1P",
		tanglish = "View: 1P",
	},
	Hud_Cam3P = {
		en = "View: 3P",
		ta = "பார்வை: 3P",
		tanglish = "View: 3P",
	},
	Controls_Hint_PC = {
		en = "Hold Click: Eat • 1-5/Scroll: Tool • Shift: Sprint • Ctrl: Mouse • V: 1P",
		ta = "அழுத்திப் பிடி: சாப்பிடு • 1-5: கருவி • Shift: ஓடு • Ctrl: மவுஸ் • V: 1P",
		tanglish = "Hold Click: Saapdu • 1-5/Scroll: Tool • Shift: Sprint • Ctrl: Mouse • V: 1P",
	},
	Controls_Hint_Touch = {
		en = "Hold pile to eat • Tap tools below",
		ta = "பொங்கலை அழுத்திச் சாப்பிடு • கீழே கருவி எடு",
		tanglish = "Pongal mela hold panni saapdu • Keezha tool maathu",
	},

	-- Tools
	Tool_Hand = {
		en = "Kai (Hand)",
		ta = "கை",
		tanglish = "Kai",
	},
	Tool_Spoon = {
		en = "Spoon",
		ta = "கரண்டி",
		tanglish = "Spoon",
	},
	Tool_Kadai = {
		en = "Kadai",
		ta = "கடாய்",
		tanglish = "Kadai",
	},
	Tool_Anda = {
		en = "Anda",
		ta = "அண்டா",
		tanglish = "Anda",
	},
	Tool_Cooker = {
		en = "Cooker",
		ta = "குக்கர்",
		tanglish = "Cooker",
	},

	-- Upgrade Tabs & Cards
	Hud_Tab_Vayiru = {
		en = "Sugar",
		ta = "சர்க்கரை",
		tanglish = "Sugar",
	},
	Hud_Tab_Spoon = {
		en = "Spoon",
		ta = "கரண்டி",
		tanglish = "Spoon",
	},
	Hud_Tab_Kadai = {
		en = "Kadai",
		ta = "கடாய்",
		tanglish = "Kadai",
	},
	Hud_Tab_Anda = {
		en = "Anda",
		ta = "அண்டா",
		tanglish = "Anda",
	},
	Hud_Buy = {
		en = "Buy ₹{cost}",
		ta = "வாங்கு ₹{cost}",
		tanglish = "Vaangu ₹{cost}",
	},
	Hud_Max = {
		en = "MAX",
		ta = "முழுமை",
		tanglish = "MAX",
	},
	Hud_Locked = {
		en = "LOCKED",
		ta = "பூட்டியது",
		tanglish = "LOCKED",
	},
	Hud_NeedUnlock = {
		en = "Requires {req}",
		ta = "{req} தேவை",
		tanglish = "{req} venum",
	},
	Hud_NeedMax = {
		en = "Max {req} first",
		ta = "முதலில் {req} முழுமையாக்கு",
		tanglish = "First {req} max pannu",
	},
	Hud_Level = {
		en = "Lv.{cur}/{max}",
		ta = "நிலை {cur}/{max}",
		tanglish = "Lv.{cur}/{max}",
	},
	Hud_StatArrow = {
		en = "{cur} → {next}",
		ta = "{cur} → {next}",
		tanglish = "{cur} → {next}",
	},

	-- Individual Upgrades (matching Config.UPGRADES)
	Upg_Vayiru_Name = {
		en = "Sweet Tooth",
		ta = "இனிப்புப் பிரியர்",
		tanglish = "Sweet Tooth",
	},
	Upg_Vayiru_Desc = {
		en = "Eat more pongal before you need the doctor.",
		ta = "டாக்டரிடம் போகும் முன் அதிக சர்க்கரைப் பொங்கல் சாப்பிடலாம்.",
		tanglish = "Doctor kitta pora munnaadi innum neraya saapdu.",
	},
	Upg_CashBonus_Name = {
		en = "Doctor Bonus",
		ta = "டாக்டர் போனஸ்",
		tanglish = "Doctor Bonus",
	},
	Upg_CashBonus_Desc = {
		en = "The doctor pays more for every sugar check.",
		ta = "ஒவ்வொரு சர்க்கரை சோதனைக்கும் டாக்டர் அதிக ரூபாய் தருவார்.",
		tanglish = "Ovvoru check-kum doctor extra rupees kudupaaru.",
	},
	Upg_Unlock_Spoon_Name = {
		en = "Unlock Spoon",
		ta = "கரண்டி திற",
		tanglish = "Spoon Unlock",
	},
	Upg_Unlock_Spoon_Desc = {
		en = "Scoops a sphere of pongal wherever you aim.",
		ta = "நீங்கள் குறிவைக்கும் இடத்தைச் சுற்றி வாரி எடுக்கும்.",
		tanglish = "Aim panra idathula round-ah pongal scoop pannum.",
	},
	Upg_Spoon_Size_Name = {
		en = "Spoon Size",
		ta = "கரண்டி அளவு",
		tanglish = "Spoon Size",
	},
	Upg_Spoon_Size_Desc = {
		en = "Bigger scoop radius.",
		ta = "பெரிய வட்ட அளவு.",
		tanglish = "Innum periya scoop.",
	},
	Upg_Spoon_Speed_Name = {
		en = "Spoon Speed",
		ta = "கரண்டி வேகம்",
		tanglish = "Spoon Speed",
	},
	Upg_Spoon_Speed_Desc = {
		en = "Scoop faster between bites.",
		ta = "வேகமாக அள்ளிச் சாப்பிடு.",
		tanglish = "Fast-ah scoop pannu.",
	},
	Upg_Unlock_Kadai_Name = {
		en = "Unlock Kadai",
		ta = "கடாய் திற",
		tanglish = "Kadai Unlock",
	},
	Upg_Unlock_Kadai_Desc = {
		en = "Sweep a wide cone in front of you.",
		ta = "உங்கள் முன்னால் உள்ள பொங்கலை அகலமாக வாரும்.",
		tanglish = "Munnaadi irukkura pongal full-ah sweep pannum.",
	},
	Upg_Kadai_Reach_Name = {
		en = "Kadai Reach",
		ta = "கடாய் தூரம்",
		tanglish = "Kadai Reach",
	},
	Upg_Kadai_Reach_Desc = {
		en = "Reaches farther forward.",
		ta = "மேலும் தூரம் வரை எட்டும்.",
		tanglish = "Innum dooram varaikum scoop pannum.",
	},
	Upg_Kadai_Width_Name = {
		en = "Kadai Width",
		ta = "கடாய் அகலம்",
		tanglish = "Kadai Width",
	},
	Upg_Kadai_Width_Desc = {
		en = "Wider cone angle.",
		ta = "அகலமான வீச்சு.",
		tanglish = "Wide-ah sweep pannum.",
	},
	Upg_Kadai_Speed_Name = {
		en = "Kadai Speed",
		ta = "கடாய் வேகம்",
		tanglish = "Kadai Speed",
	},
	Upg_Kadai_Speed_Desc = {
		en = "Swing the Kadai faster.",
		ta = "கடாயை வேகமாகச் சுழற்று.",
		tanglish = "Kadai-ya vegama veesu.",
	},
	Upg_Unlock_Anda_Name = {
		en = "Unlock Anda",
		ta = "அண்டா திற",
		tanglish = "Anda Unlock",
	},
	Upg_Unlock_Anda_Desc = {
		en = "Slam down to bore straight through floors.",
		ta = "நேராகக் கீழே துளைத்துச் செல்லும் பெரிய அண்டா.",
		tanglish = "Keela straight-ah bore panni pogum mass tool.",
	},
	Upg_Anda_Radius_Name = {
		en = "Anda Size",
		ta = "அண்டா அளவு",
		tanglish = "Anda Size",
	},
	Upg_Anda_Radius_Desc = {
		en = "Wider shaft.",
		ta = "அகலமான குழி.",
		tanglish = "Periya ota podum.",
	},
	Upg_Anda_Depth_Name = {
		en = "Anda Depth",
		ta = "அண்டா ஆழம்",
		tanglish = "Anda Depth",
	},
	Upg_Anda_Depth_Desc = {
		en = "Digs deeper per slam.",
		ta = "ஒவ்வொரு அடியிலும் அதிக ஆழம்.",
		tanglish = "Ovvoru slam-kum romba aazham pogum.",
	},
	Upg_Anda_Speed_Name = {
		en = "Anda Speed",
		ta = "அண்டா வேகம்",
		tanglish = "Anda Speed",
	},
	Upg_Anda_Speed_Desc = {
		en = "Slam more often.",
		ta = "விரைவாக மீண்டும் அடிக்கலாம்.",
		tanglish = "Fast-ah slam pannu.",
	},

	-- Graphics menu
	Graphics_Title = {
		en = "Graphics Quality",
		ta = "கிராபிக்ஸ் தரம்",
		tanglish = "Graphics Quality",
	},
	Graphics_Auto = {
		en = "Auto",
		ta = "தானியங்கி (Auto)",
		tanglish = "Auto",
	},
	Graphics_Low = {
		en = "Low",
		ta = "குறைவு (Low)",
		tanglish = "Low",
	},
	Graphics_Medium = {
		en = "Medium",
		ta = "நடுத்தரம் (Med)",
		tanglish = "Medium",
	},
	Graphics_High = {
		en = "High",
		ta = "உயர் (High)",
		tanglish = "High",
	},
	Graphics_Ultra = {
		en = "Ultra",
		ta = "அல்ட்ரா (Ultra)",
		tanglish = "Ultra",
	},
	Graphics_CurrentTier = {
		en = "Active: {tier} ({fps} FPS)",
		ta = "தற்போது: {tier} ({fps} FPS)",
		tanglish = "Active: {tier} ({fps} FPS)",
	},

	-- Server Announce banners (matching Net.EVENTS.Announce)
	FloorUncovered = {
		en = "FLOOR CLEARED! Floor {floor} is open: take the lift down!",
		ta = "தளம் முடிந்தது! தளம் {floor} திறந்தது: லிஃப்டில் இறங்குங்கள்!",
		tanglish = "FLOOR CLEAR! Floor {floor} open aayiduchu: lift-la keela po!",
	},
	LiftRide = {
		en = "Floor {floor}",
		ta = "தளம் {floor}",
		tanglish = "Floor {floor}",
	},
	VayiruFull = {
		en = "SUGAR 500! Run to Doctor Mama!",
		ta = "சர்க்கரை 500! டாக்டர் மாமாவிடம் ஓடு!",
		tanglish = "Sugar 500 da! Doctor Mama kitta odu!",
	},
	NeiFever = {
		en = "NEI FEVER! 2x Scoop Speed for {seconds}s!",
		ta = "நெய் ஃபீவர்! {seconds} வினாடி 2x வேகம்!",
		tanglish = "NEI FEVER! {seconds}s ku 2x fast scoop!",
	},
	Deposit = {
		en = "Doctor Mama: \"Aiyo, {sugar}?!\" +₹{rupees}",
		ta = "டாக்டர் மாமா: \"ஐயோ, {sugar}-ஆ?!\" +₹{rupees}",
		tanglish = "Doctor Mama: \"Aiyo, {sugar}-ah?!\" +₹{rupees}",
	},
	UpgradeBought = {
		en = "Upgraded {id} to Lv.{level}!",
		ta = "{id} நிலை {level}-க்கு உயர்ந்தது!",
		tanglish = "{id} Lv.{level} ku upgrade aayiduchu!",
	},
	UpgradeFailed = {
		en = "Cannot upgrade {id}: {reason}",
		ta = "{id} மேம்படுத்த முடியவில்லை: {reason}",
		tanglish = "{id} upgrade mudiyala: {reason}",
	},
	Reason_Maxed = {
		en = "Already maxed",
		ta = "ஏற்கனவே முழுமை",
		tanglish = "Already max",
	},
	Reason_Locked = {
		en = "Requirements not met",
		ta = "பூட்டப்பட்டுள்ளது",
		tanglish = "Lock aagiyirukku",
	},
	Reason_InsufficientRupees = {
		en = "Not enough rupees",
		ta = "போதுமான ரூபாய் இல்லை",
		tanglish = "Rupees podhala",
	},
	VaultReady = {
		en = "GIANT PAANAI READY! Open the Vault on Floor 1!",
		ta = "பெரிய பானை தயார்! தளம் 1-ல் உள்ள பெட்டகத்தைத் திற!",
		tanglish = "GIANT PAANAI READY! Floor 1 Vault kitta po!",
	},
	PongaloPongal = {
		en = "PONGALO PONGAL! {name} boiled over the Giant Paanai!",
		ta = "பொங்கலோ பொங்கல்! {name} பெரிய பானையைப் பொங்க வைத்தார்!",
		tanglish = "PONGALO PONGAL! {name} Giant Paanai-ya pongavechitaanga!",
	},
	AdminBroadcast = {
		en = "ADMIN: {msg}",
		ta = "நிர்வாகி: {msg}",
		tanglish = "ADMIN: {msg}",
	},

	-- Floating popups & Tanglish combo hype
	Popup_Semma = {
		en = "Nice!",
		ta = "செம்ம!",
		tanglish = "Semma!",
	},
	Popup_VeraLevel = {
		en = "Awesome!",
		ta = "வேற லெவல்!",
		tanglish = "Vera level!",
	},
	Popup_Mass = {
		en = "Mega Scoop!",
		ta = "மாஸ்!",
		tanglish = "Mass!",
	},
	Popup_Karumbu = {
		en = "+{amount} Karumbu!",
		ta = "+{amount} கரும்பு!",
		tanglish = "+{amount} Karumbu!",
	},
	Popup_Nei = {
		en = "NEI FEVER!",
		ta = "நெய் ஃபீவர்!",
		tanglish = "NEI FEVER!",
	},
	Popup_Full = {
		en = "SUGAR 500!",
		ta = "சர்க்கரை 500!",
		tanglish = "SUGAR 500!",
	},

	-- Results Screen
	Results_Title = {
		en = "PONGALO PONGAL!",
		ta = "பொங்கலோ பொங்கல்!",
		tanglish = "PONGALO PONGAL!",
	},
	Results_Subtitle = {
		en = "The Giant Paanai boiled over!",
		ta = "பெரிய பானை பொங்கி வழிந்தது!",
		tanglish = "Giant Paanai pongi vazhinjuduchu!",
	},
	Results_NewBest = {
		en = "NEW BEST TIME!",
		ta = "புதிய சாதனை நேரம்!",
		tanglish = "NEW BEST TIME!",
	},
	Results_Time = {
		en = "Run Time",
		ta = "நேரம்",
		tanglish = "Run Time",
	},
	Results_Eaten = {
		en = "Pongal Eaten",
		ta = "சாப்பிட்ட பொங்கல்",
		tanglish = "Saapitta Pongal",
	},
	Results_Thanga = {
		en = "Vault Bonus",
		ta = "பெட்டக போனஸ்",
		tanglish = "Vault Bonus",
	},
	Results_ThangaValue = {
		en = "+{thanga} Thanga Kaasu",
		ta = "+{thanga} தங்கக் காசு",
		tanglish = "+{thanga} Thanga Kaasu",
	},
	Results_Resetting = {
		en = "Next pot cooking soon...",
		ta = "அடுத்த பானை விரைவில் தயாராகும்...",
		tanglish = "Adutha pot seekiram ready aagum...",
	},
	-- Robux shop (Claude, Dec 29)
	Shop_Button = { en = "Shop", ta = "கடை", tanglish = "Kadai" },
	Shop_Title = { en = "Pongal Shop", ta = "பொங்கல் கடை", tanglish = "Pongal Kadai" },
	Shop_Passes = { en = "Yours forever", ta = "என்றும் உனக்கே", tanglish = "Eppovum unakku thaan" },
	Shop_Products = { en = "This run only", ta = "இந்த ஓட்டத்துக்கு மட்டும்", tanglish = "Indha run-ku mattum" },
	Shop_Owned = { en = "OWNED", ta = "உன்னிடம் உள்ளது", tanglish = "IRUKKU" },
	Shop_Soon = { en = "SOON", ta = "விரைவில்", tanglish = "SEEKIRAM" },
	Shop_FreeTest = { en = "TEST FREE", ta = "சோதனை இலவசம்", tanglish = "TEST FREE" },
	Shop_DoubleRupees_Name = { en = "2x Rupees", ta = "2x ரூபாய்", tanglish = "2x Rupees" },
	Shop_DoubleRupees_Desc = { en = "Doctor Mama pays double, every visit.", ta = "டாக்டர் மாமா ஒவ்வொரு முறையும் இரட்டிப்பு தருவார்.", tanglish = "Doctor Mama double-a tharuvaaru, every time." },
	Shop_AutoSell_Name = { en = "Auto-Sell", ta = "தானாக விற்பனை", tanglish = "Auto-Sell" },
	Shop_AutoSell_Desc = { en = "A full belly sells itself. No running to the clinic.", ta = "வயிறு நிரம்பினால் தானாக விற்கும். கிளினிக்கு ஓட வேண்டாம்.", tanglish = "Vayiru full aana thaana sell aagum. Clinic-ku oda vendaam." },
	Shop_VIP_Name = { en = "VIP Belly", ta = "VIP வயிறு", tanglish = "VIP Vayiru" },
	Shop_VIP_Desc = { en = "Your belly holds 50% more pongal.", ta = "உன் வயிறு 50% கூடுதல் பொங்கல் பிடிக்கும்.", tanglish = "Un vayiru 50% extra pongal pudikkum." },
	Shop_StarterPack_Name = { en = "Starter Pack", ta = "தொடக்க பெட்டி", tanglish = "Starter Pack" },
	Shop_StarterPack_Desc = { en = "+₹1,500 and 3 pressure cooker blasts.", ta = "+₹1,500 மற்றும் 3 குக்கர் வெடிப்புகள்.", tanglish = "+₹1,500 um 3 cooker blast-um." },
	Shop_SpoonNow_Name = { en = "Spoon Now", ta = "உடனே கரண்டி", tanglish = "Udane Spoon" },
	Shop_SpoonNow_Desc = { en = "Unlock the Spoon right away.", ta = "கரண்டியை இப்போதே திற.", tanglish = "Spoon-a ippove unlock pannu." },
	Shop_KadaiNow_Name = { en = "Kadai Now", ta = "உடனே கடாய்", tanglish = "Udane Kadai" },
	Shop_KadaiNow_Desc = { en = "Unlock the Spoon and the Kadai right away.", ta = "கரண்டி, கடாய் இரண்டையும் இப்போதே திற.", tanglish = "Spoon-um Kadai-um ippove unlock." },
	Shop_CookerBlast_Name = { en = "Cooker Blasts", ta = "குக்கர் வெடிப்பு", tanglish = "Cooker Blast" },
	Shop_CookerBlast_Desc = { en = "+5 pressure cooker blasts. Whistle!", ta = "+5 குக்கர் வெடிப்புகள். விசில்!", tanglish = "+5 cooker blast. Whistle podu!" },
	ShopThanks = { en = "{item} is yours! Nandri!", ta = "{item} உனக்கு! நன்றி!", tanglish = "{item} unakku! Nandri!" },
	ShopFailed = { en = "{reason}", ta = "{reason}", tanglish = "{reason}" },
	ShopReason_Owned = { en = "You already have that.", ta = "அது ஏற்கனவே உன்னிடம் உள்ளது.", tanglish = "Adhu already irukku." },
	ShopReason_NotNow = { en = "Wait for the next run to start.", ta = "அடுத்த ஓட்டம் தொடங்கும் வரை காத்திரு.", tanglish = "Next run start aagura varaikkum wait pannu." },
	ShopReason_Soon = { en = "The shop opens at launch!", ta = "வெளியீட்டில் கடை திறக்கும்!", tanglish = "Launch-la kadai open aagum!" },

	-- First-time guide (Claude, Dec 29)
	Guide_Eat = { en = "Hold click on the sweet pongal to eat it!", ta = "சர்க்கரை பொங்கலை சாப்பிட கிளிக்கை அழுத்திப் பிடி!", tanglish = "Pongal mela click-a pudichu saapdu!" },
	Guide_EatTouch = { en = "Hold your finger on the sweet pongal to eat it!", ta = "பொங்கலின் மேல் விரலை வைத்து சாப்பிடு!", tanglish = "Pongal mela finger vechu saapdu!" },
	Guide_Sell = { en = "Sugar rising! Go to Doctor Mama and sell your pongal for rupees.", ta = "சர்க்கரை ஏறுது! டாக்டர் மாமாவிடம் போய் பொங்கலை ரூபாய்க்கு விற்.", tanglish = "Sugar yerudhu! Doctor Mama kitta poi pongal-a rupees-ku vithudu." },
	Guide_Upgrade = { en = "Open Upgrades and buy Sweet Tooth to eat more.", ta = "மேம்பாடுகளைத் திறந்து அதிகம் சாப்பிட இனிப்புப் பல்லை வாங்கு.", tanglish = "Upgrades open panni Sweet Tooth vaangu, innum neraya saapdalaam." },
	Guide_Done = { en = "You're ready! Eat 1 million pongal together and open the vault!", ta = "தயார்! எல்லோரும் சேர்ந்து 10 லட்சம் பொங்கல் சாப்பிட்டு பெட்டகத்தைத் திற!", tanglish = "Ready! Ellarum serndhu 10 lakh pongal saapdu, vault-a open pannu!" },
	Guide_Skip = { en = "Skip", ta = "தவிர்", tanglish = "Skip" },
	Guide_Doctor = { en = "DOCTOR MAMA", ta = "டாக்டர் மாமா", tanglish = "DOCTOR MAMA" },

	-- Sound (Claude, Dec 29)
	Hud_MusicOn = { en = "Music: On", ta = "இசை: ஆன்", tanglish = "Music: On" },
	Hud_MusicOff = { en = "Music: Off", ta = "இசை: ஆஃப்", tanglish = "Music: Off" },
}

Strings.DATA = DATA

function Strings.nextLanguage(current: string?): Lang
	for i, lang in Strings.LANGUAGES do
		if lang == current then
			local nextIdx = (i % #Strings.LANGUAGES) + 1
			return Strings.LANGUAGES[nextIdx]
		end
	end
	return "en"
end

function Strings.get(key: string, lang: string?, args: { [string]: any }?): string
	local entry = DATA[key]
	if not entry then
		return key
	end

	local chosenLang = if lang == "ta" or lang == "tanglish" or lang == "en" then lang else "en"
	local template = (entry :: any)[chosenLang] or entry.en or key

	if not args then
		return template
	end

	local out = string.gsub(template, "{([%w_]+)}", function(argName: string): string
		local val = args[argName]
		if val == nil then
			return "{" .. argName .. "}"
		end
		return tostring(val)
	end)
	return out
end

return Strings
