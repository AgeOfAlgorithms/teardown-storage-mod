-- Storage's options (Mod Manager). In multiplayer the host's choice counts.

function draw()
	UiTranslate(UiCenter(), 200)
	UiAlign("center middle")
	UiFont("bold.ttf", 48)
	UiText("Storage")
	UiTranslate(0, 110)
	UiFont("regular.ttf", 28)
	UiText("The game's own furniture holds items (beds, toilets, desks, drawers, chests, crates, sofas, counters ..)")
	UiTranslate(0, 55)
	UiFont("bold.ttf", 30)
	local off = GetInt("savegame.mod.furniture") == 2
	for i, name in ipairs({"On", "Off"}) do
		UiPush()
		UiTranslate((i - 1.5) * 170, 0)
		if (i == 2) == off then UiColor(0.75, 0.9, 1) else UiColor(0.55, 0.55, 0.55) end
		if UiTextButton(name, 150, 46) then SetInt("savegame.mod.furniture", i) end
		UiPop()
	end
	UiTranslate(0, 70)
	UiFont("regular.ttf", 22)
	UiColor(0.7, 0.7, 0.7)
	UiText("Only the models the game ships. Furniture a modder made themselves works when their map marks it as storage.")
	UiTranslate(0, 90)
	UiColor(1, 1, 1)
	UiFont("regular.ttf", 28)
	UiText("The back of a vehicle is a boot that holds items (cars, vans, trucks)")
	UiTranslate(0, 55)
	UiFont("bold.ttf", 30)
	local voff = GetInt("savegame.mod.vehicles") == 2
	for i, name in ipairs({"On", "Off"}) do
		UiPush()
		UiTranslate((i - 1.5) * 170, 0)
		if (i == 2) == voff then UiColor(0.75, 0.9, 1) else UiColor(0.55, 0.55, 0.55) end
		if UiTextButton(name, 150, 46) then SetInt("savegame.mod.vehicles", i) end
		UiPop()
	end
	UiTranslate(0, 110)
	UiColor(1, 1, 1)
	UiFont("bold.ttf", 32)
	if UiTextButton("Close", 200, 50) then Menu() end
end
