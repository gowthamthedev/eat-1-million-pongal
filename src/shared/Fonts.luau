--!strict
-- Every font in the game comes from here. Owner: Claude.
-- One family throughout: Builder Extended for titles, Builder Sans for everything else. Both have
-- a real ₹ in matching weight (Fredoka One, used before Dec 29, borrowed a thin one).
-- Roblox has no Tamil font: Tamil text draws as empty boxes, so don't put any in a text label.

local Fonts = {}

local EXTENDED = "rbxasset://fonts/families/BuilderExtended.json"
local SANS = "rbxasset://fonts/families/BuilderSans.json"
local MONO = "rbxasset://fonts/families/BuilderMono.json"

Fonts.Title = Font.new(EXTENDED, Enum.FontWeight.Bold) -- window titles and world signs only
Fonts.Strong = Font.new(SANS, Enum.FontWeight.ExtraBold) -- buttons, names, numbers
Fonts.Body = Font.new(SANS, Enum.FontWeight.Medium) -- sentences and small labels
Fonts.Mono = Font.new(MONO, Enum.FontWeight.Bold) -- instrument screens and logs

-- Draw the text at `size`, and only shrink it if it doesn't fit the box. Plain TextScaled grows
-- each label to fill its box, so neighbouring labels all end up different sizes.
function Fonts.fit(label: TextLabel | TextButton, size: number)
	label.TextScaled = true
	local limit = label:FindFirstChildOfClass("UITextSizeConstraint") or Instance.new("UITextSizeConstraint")
	limit.MinTextSize = math.min(9, size)
	limit.MaxTextSize = size
	limit.Parent = label
end

return Fonts
