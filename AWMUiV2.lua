-- AWM UI v2. Port of ui/preview/awm-lib-v2.html (hydra project): 860x560 window, 44px title bar with
-- the logo, 200px sidebar with search and grouped tabs, page header with icon tile and "active" chip,
-- two columns of section cards, launcher pill when minimized, stats strip, toasts with a timer bar,
-- and the Christmas theme (snow, logo with a Santa hat). Returns Library.
--
-- API: Library.createWindow(spec) -> window; window:addTab(spec) -> tab; tab:addSection(title, icon, side)
-- -> section; section:addToggle/addSlider/addDropdown/addInput/addKeybind/addColor(flag, spec),
-- section:addButton/addParagraph(spec), section:addCustom(height, build); tab:addHero(spec);
-- window:dialog(spec); Library.notify(spec); Library.addSettingsTab(window, group); Library.restore();
-- Library.destroy(). Values live in Library.flags[flag]; Library.elements[flag].set(value) changes them.
local cloneref = cloneref or function(instance)
	return instance
end
local Players = cloneref(game:GetService("Players"))
local UserInputService = cloneref(game:GetService("UserInputService"))
local TweenService = cloneref(game:GetService("TweenService"))
local RunService = cloneref(game:GetService("RunService"))
local HttpService = cloneref(game:GetService("HttpService"))
local Lighting = cloneref(game:GetService("Lighting"))

local rgb = Color3.fromRGB
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

-- Colours from the HTML's :root.
local Theme = {
	window = rgb(21, 22, 26), -- --panel
	panel = rgb(26, 27, 32), -- --panel-2 (section cards, toasts)
	bar = rgb(31, 32, 38), -- --panel-3 (title bar top)
	field = rgb(17, 18, 22),
	line = rgb(38, 39, 46),
	lineSoft = rgb(30, 31, 37),
	lineHover = rgb(54, 55, 63),
	text = rgb(233, 234, 239),
	sub = rgb(141, 143, 153),
	dim = rgb(92, 94, 104),
	off = rgb(42, 43, 49), -- switch and track background
	knobOff = rgb(154, 156, 166),
	good = rgb(95, 211, 155),
	warn = rgb(232, 181, 70),
	bad = rgb(239, 91, 91),
	close = rgb(229, 72, 77),
	soft = 0.87, -- transparency that turns the accent into --accent-soft
}
local SIZE = Vector2.new(860, 560)
local TITLE_H = 44
-- layout of assets/xeta-anim.png: 24 frames of 170px in 6 columns, 70ms each (from the source animation)
local LOGO_FRAMES = { count = 24, columns = 6, size = 170, duration = 0.07 }
local SIDEBAR_W = 200
local HEADER_H = 59
local CONTROL_W = 130
local TOAST_W = 280
local MAX_TOASTS = 5
local STATS_INTERVAL = 0.5
local BLUR_SIZE = 12
local AUTOSAVE_DELAY = 1
local LAUNCHER_SHOWN = UDim2.new(0.5, 0, 0, 12)
local LAUNCHER_HIDDEN = UDim2.new(0.5, 0, 0, -70)
local STATS_OPEN = UDim2.new(0.5, 0, 0, 12)
local STATS_MINIMIZED = UDim2.new(0.5, 0, 0, 64)
local FAST = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local SLIDE = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local TAGS = {
	new = { "NOVO", Theme.good },
	beta = { "BETA", Theme.warn },
	risky = { "ARRISCADO", Theme.bad },
}
local ACCENT_PRESETS = { rgb(139, 92, 246), rgb(47, 123, 255), rgb(236, 72, 153), rgb(239, 68, 68), rgb(245, 158, 11), rgb(16, 185, 129), WHITE }
-- assets/snow-*.png are seamless 512px tiles (real crystals: Wilson Bentley micrographs, public domain).
-- speed in px/s; far layers are slower, which gives the depth. Offsets are whole pixels, so slow speeds or a
-- sideways sway read as stutter: keep them falling straight and above ~40 px/s
local SNOW_TILE = 512
local SNOW_LAYERS = {
	{ file = "snow-far.png", speed = 45 },
	{ file = "snow-mid.png", speed = 70 },
	{ file = "snow-near.png", speed = 105 },
}
local KEY_SHORT = { RightShift = "RShift", LeftShift = "LShift", RightControl = "RCtrl", LeftControl = "LCtrl", RightAlt = "RAlt", LeftAlt = "LAlt" }
local ASSET_URL = "https://raw.githubusercontent.com/0x2004c/AWMUi/main/assets/"

local FILES = typeof(writefile) == "function" and typeof(readfile) == "function" and typeof(isfile) == "function"
	and typeof(isfolder) == "function" and typeof(makefolder) == "function"

-- Fonts: Builder Sans for text, Roboto Mono for values, Gotham Heavy for the brand.
local SANS = "rbxasset://fonts/families/BuilderSans.json"
local MONO = "rbxasset://fonts/families/RobotoMono.json"
local BRAND = "rbxasset://fonts/families/GothamSSm.json"
local WEIGHTS = {
	regular = Enum.FontWeight.Regular,
	medium = Enum.FontWeight.Medium,
	semibold = Enum.FontWeight.SemiBold,
	bold = Enum.FontWeight.Bold,
}
local function font(weight)
	if weight == "mono" then
		return Font.new(MONO, Enum.FontWeight.Medium)
	elseif weight == "monobold" then
		return Font.new(MONO, Enum.FontWeight.Bold)
	elseif weight == "brand" then
		return Font.new(BRAND, Enum.FontWeight.Heavy)
	end
	return Font.new(SANS, WEIGHTS[weight] or Enum.FontWeight.Regular)
end

-- Hugeicons: icon font whose stylesheet maps .hgi-<name>::before to a glyph. Uses fonts/hugeicons.ttf and
-- fonts/icons.css in the executor workspace, downloaded once from the CDN when missing. Without file
-- functions (Studio) icons are blank.
local ICON_CDN = "https://cdn.hugeicons.com/font/hgi-stroke-rounded"
local function ensureFolder(path)
	local current = ""
	for segment in string.gmatch(path, "[^/]+") do
		current = if current == "" then segment else `{current}/{segment}`
		if not isfolder(current) then
			makefolder(current)
		end
	end
end

local ICON_FAMILY = nil
local Glyphs = {}
if FILES and typeof(getcustomasset) == "function" then
	pcall(function()
		ensureFolder("fonts")
		if not isfile("fonts/hugeicons.ttf") then
			local ttf = game:HttpGet(`{ICON_CDN}.ttf`)
			assert(string.sub(ttf, 1, 4) == "\0\1\0\0", "icon font download is not a TTF")
			writefile("fonts/hugeicons.ttf", ttf)
		end
		if not isfile("fonts/icons.css") then
			local css = game:HttpGet(`{ICON_CDN}.css`)
			assert(string.find(css, ".hgi-", 1, true), "icon stylesheet has no icons")
			writefile("fonts/icons.css", css)
		end
		writefile("fonts/Hugeicons.json", HttpService:JSONEncode({
			name = "Hugeicons",
			faces = { { name = "Regular", weight = 400, style = "normal", assetId = getcustomasset("fonts/hugeicons.ttf") } },
		}))
		ICON_FAMILY = getcustomasset("fonts/Hugeicons.json")
		for name, block in string.gmatch(readfile("fonts/icons.css"), "%.hgi%-([%w%-]+)%s*::?before%s*{(.-)}") do
			-- The CDN stylesheet holds the glyph itself; other builds escape it ("\e9a1").
			local quoted = string.match(block, "content%s*:%s*['\"](.-)['\"]")
			if quoted then
				local hex = string.match(quoted, "^\\(%x+)$")
				Glyphs[name] = if hex then utf8.char(tonumber(hex, 16)) else quoted
			end
		end
	end)
end

-- Short names used by the library and hubs -> Hugeicons names. Anything else is looked up directly.
local ICON_NAMES = {
	bolt = "flash",
	check = "tick-02",
	clock = "clock-01",
	down = "arrow-down-01",
	download = "download-01",
	eye = "view",
	gauge = "dashboard-speed-01",
	gem = "diamond",
	home = "home-01",
	info = "information-circle",
	minus = "minus-sign",
	palette = "paint-board",
	play = "play",
	power = "logout-03",
	rocket = "rocket-01",
	save = "floppy-disk",
	search = "search-01",
	settings = "settings-01",
	sliders = "sliders-horizontal",
	sword = "sword-01",
	target = "target-01",
	trash = "delete-02",
	["trash-2"] = "delete-02",
	up = "arrow-up-01",
	users = "user-group",
	wifi = "wifi-01",
	x = "cancel-01",
	box = "package",
}
local function glyph(name)
	if type(name) ~= "string" then
		return ""
	end
	return Glyphs[ICON_NAMES[name] or name] or ""
end

local Library = {
	flags = {},
	elements = {},
	connections = {},
	keybinds = {},
	searchIndex = {},
	painters = {},
	accent = rgb(47, 123, 255),
	folder = "awm",
	restored = false,
	saveQueued = false,
	unloaded = false,
	capturing = nil, -- function(keyCode) while a keybind waits for a key
	dragging = nil, -- function(point) while a slider, picker or the window is held
	window = nil,
	parent = nil, -- optional ScreenGui parent override (Studio previews)
	onError = nil, -- optional function(message): takes the errors of the window and of its callbacks
}

local function guard(callback)
	return function(...)
		if Library.onError then
			xpcall(callback, Library.onError, ...)
		else
			callback(...)
		end
	end
end

-- Translation ------------------------------------------------------------------------------------

-- Interface text is written in English and translated on screen. LocalizationService only translates what a
-- LocalizationTable holds, so the strings ship here; "#" stands for any number.
do
	local LocalizationService = cloneref(game:GetService("LocalizationService"))
	local LOCALES = { "pt-br", "es-es", "fr-fr", "de-de", "ru-ru", "id-id" }
	local NAMES = { "Português", "Español", "Français", "Deutsch", "Русский", "Bahasa Indonesia" }
	-- English, then one column per entry of LOCALES.
	local STRINGS = {
		{ "Search...", "Buscar...", "Buscar...", "Rechercher...", "Suchen...", "Поиск...", "Cari..." },
		{ "Filter...", "Filtrar...", "Filtrar...", "Filtrer...", "Filtern...", "Фильтр...", "Saring..." },
		{ "Nothing here.", "Nada aqui.", "Nada aquí.", "Rien ici.", "Hier ist nichts.", "Здесь пусто.", "Tidak ada apa-apa." },
		{ "Search", "Busca", "Búsqueda", "Recherche", "Suche", "Поиск", "Pencarian" },
		{ "No matches.", "Nada encontrado.", "Sin resultados.", "Aucun résultat.", "Keine Treffer.", "Ничего не найдено.", "Tidak ada hasil." },
		{ "None", "Nenhum", "Ninguno", "Aucun", "Keine", "Нет", "Tidak ada" },
		{ "# selected", "# selecionado(s)", "# seleccionado(s)", "# sélectionné(s)", "# ausgewählt", "Выбрано: #", "# dipilih" },
		{ "# / # selected", "# / # selecionados", "# / # seleccionados", "# / # sélectionnés", "# / # ausgewählt", "Выбрано # / #", "# / # dipilih" },
		{ "Unload hub?", "Descarregar o hub?", "¿Descargar el hub?", "Décharger le hub ?", "Hub entladen?", "Выгрузить хаб?", "Lepas hub?" },
		{ "Every feature stops and the window is removed.", "Todas as funções param e a janela é removida.", "Todas las funciones se detienen y la ventana se cierra.", "Toutes les fonctions s'arrêtent et la fenêtre est supprimée.", "Alle Funktionen stoppen und das Fenster wird entfernt.", "Все функции остановятся, окно будет закрыто.", "Semua fitur berhenti dan jendela dihapus." },
		{ "Cancel", "Cancelar", "Cancelar", "Annuler", "Abbrechen", "Отмена", "Batal" },
		{ "Unload", "Descarregar", "Descargar", "Décharger", "Entladen", "Выгрузить", "Lepas" },
		{ "Open", "Abrir", "Abrir", "Ouvrir", "Öffnen", "Открыть", "Buka" },
		{ "Players", "Jogadores", "Jugadores", "Joueurs", "Spieler", "Игроки", "Pemain" },
		{ "Time", "Tempo", "Tiempo", "Temps", "Zeit", "Время", "Waktu" },
		{ "Settings", "Configurações", "Ajustes", "Paramètres", "Einstellungen", "Настройки", "Pengaturan" },
		{ "Interface, shortcuts and saved profiles.", "Interface, atalhos e perfis salvos.", "Interfaz, atajos y perfiles guardados.", "Interface, raccourcis et profils enregistrés.", "Oberfläche, Tasten und gespeicherte Profile.", "Интерфейс, клавиши и сохранённые профили.", "Antarmuka, pintasan, dan profil tersimpan." },
		{ "Interface", "Interface", "Interfaz", "Interface", "Oberfläche", "Интерфейс", "Antarmuka" },
		{ "Menu key", "Tecla do menu", "Tecla del menú", "Touche du menu", "Menütaste", "Клавиша меню", "Tombol menu" },
		{ "Shows or hides the window.", "Mostra ou esconde a janela.", "Muestra u oculta la ventana.", "Affiche ou masque la fenêtre.", "Zeigt oder versteckt das Fenster.", "Показывает или скрывает окно.", "Menampilkan atau menyembunyikan jendela." },
		{ "Accent color", "Cor de destaque", "Color de acento", "Couleur d'accent", "Akzentfarbe", "Цвет акцента", "Warna aksen" },
		{ "Presets", "Predefinidas", "Predefinidos", "Préréglages", "Vorlagen", "Наборы", "Preset" },
		{ "Background opacity", "Opacidade do fundo", "Opacidad del fondo", "Opacité du fond", "Hintergrunddeckkraft", "Прозрачность фона", "Opasitas latar" },
		{ "Blur background", "Desfocar fundo", "Desenfocar fondo", "Flouter le fond", "Hintergrund weichzeichnen", "Размыть фон", "Buramkan latar" },
		{ "Blurs the game while the window is open.", "Borra o jogo com a janela aberta.", "Desenfoca el juego con la ventana abierta.", "Floute le jeu quand la fenêtre est ouverte.", "Verwischt das Spiel bei offenem Fenster.", "Размывает игру, пока окно открыто.", "Memburamkan game saat jendela terbuka." },
		{ "Status bar", "Barra de status", "Barra de estado", "Barre d'état", "Statusleiste", "Строка состояния", "Bilah status" },
		{ "FPS, ping and more on screen.", "FPS, ping e mais na tela.", "FPS, ping y más en pantalla.", "FPS, ping et plus à l'écran.", "FPS, Ping und mehr auf dem Bildschirm.", "FPS, пинг и другое на экране.", "FPS, ping, dan lainnya di layar." },
		{ "Christmas theme", "Tema de Natal", "Tema navideño", "Thème de Noël", "Weihnachtsdesign", "Новогодняя тема", "Tema Natal" },
		{ "Snow, lights and the animated logo.", "Neve, luzes e o logo animado.", "Nieve, luces y el logo animado.", "Neige, lumières et logo animé.", "Schnee, Lichter und animiertes Logo.", "Снег, огни и анимированный логотип.", "Salju, lampu, dan logo animasi." },
		{ "Profiles", "Perfis", "Perfiles", "Profils", "Profile", "Профили", "Profil" },
		{ "Profile name", "Nome do perfil", "Nombre del perfil", "Nom du profil", "Profilname", "Имя профиля", "Nama profil" },
		{ "my profile", "meu perfil", "mi perfil", "mon profil", "mein Profil", "мой профиль", "profil saya" },
		{ "Save profile", "Salvar perfil", "Guardar perfil", "Enregistrer le profil", "Profil speichern", "Сохранить профиль", "Simpan profil" },
		{ "Type a name first.", "Digite um nome primeiro.", "Escribe un nombre primero.", "Saisissez d'abord un nom.", "Gib zuerst einen Namen ein.", "Сначала введите имя.", "Ketik nama dulu." },
		{ "Profile saved", "Perfil salvo", "Perfil guardado", "Profil enregistré", "Profil gespeichert", "Профиль сохранён", "Profil disimpan" },
		{ "Load profile", "Carregar perfil", "Cargar perfil", "Charger le profil", "Profil laden", "Загрузить профиль", "Muat profil" },
		{ "Profile loaded", "Perfil carregado", "Perfil cargado", "Profil chargé", "Profil geladen", "Профиль загружен", "Profil dimuat" },
		{ "Profile not found.", "Perfil não encontrado.", "Perfil no encontrado.", "Profil introuvable.", "Profil nicht gefunden.", "Профиль не найден.", "Profil tidak ditemukan." },
		{ "Session", "Sessão", "Sesión", "Session", "Sitzung", "Сессия", "Sesi" },
		{ "Unload hub", "Descarregar hub", "Descargar hub", "Décharger le hub", "Hub entladen", "Выгрузить хаб", "Lepas hub" },
		{ "Other", "Outros", "Otros", "Autres", "Sonstiges", "Прочее", "Lainnya" },
		{ "Main", "Principal", "Principal", "Principal", "Hauptmenü", "Главное", "Utama" },
		{ "MAIN", "PRINCIPAL", "PRINCIPAL", "PRINCIPAL", "HAUPTMENÜ", "ГЛАВНОЕ", "UTAMA" },
		{ "OTHER", "OUTROS", "OTROS", "AUTRES", "SONSTIGES", "ПРОЧЕЕ", "LAINNYA" },
		{ "Language", "Idioma", "Idioma", "Langue", "Sprache", "Язык", "Bahasa" },
		{ "Status", "Status", "Estado", "Statut", "Status", "Статус", "Status" },
		{ "Farm", "Farm", "Farmeo", "Farm", "Farmen", "Фарм", "Farm" },
		{ "Kaitun", "Kaitun", "Kaitun", "Kaitun", "Kaitun", "Кайтун", "Kaitun" },
		{ "Spins", "Giros", "Tiradas", "Tirages", "Drehungen", "Крутки", "Putaran" },
		{ "Styles", "Estilos", "Estilos", "Styles", "Stile", "Стили", "Gaya" },
		{ "Abilities", "Habilidades", "Habilidades", "Capacités", "Fähigkeiten", "Способности", "Kemampuan" },
		{ "Style", "Estilo", "Estilo", "Style", "Stil", "Стиль", "Gaya" },
		{ "Ability", "Habilidade", "Habilidad", "Capacité", "Fähigkeit", "Способность", "Kemampuan" },
		{ "Level farm", "Farm de nível", "Farmeo de nivel", "Farm de niveau", "Level-Farm", "Фарм уровня", "Farm level" },
		{ "Stop at level", "Parar no nível", "Parar en el nivel", "Arrêter au niveau", "Bei Level stoppen", "Остановить на уровне", "Berhenti di level" },
		{ "# = never stop.", "# = nunca parar.", "# = no parar nunca.", "# = ne jamais arrêter.", "# = nie stoppen.", "# = не останавливать.", "# = jangan berhenti." },
		{ "# = off.", "# = desligado.", "# = desactivado.", "# = désactivé.", "# = aus.", "# = выкл.", "# = mati." },
		{ "Rewards", "Recompensas", "Recompensas", "Récompenses", "Belohnungen", "Награды", "Hadiah" },
		{ "Claim level rewards", "Coletar prêmios de nível", "Reclamar premios de nivel", "Réclamer les récompenses de niveau", "Level-Belohnungen abholen", "Забирать награды за уровень", "Klaim hadiah level" },
		{ "Redeem codes", "Resgatar códigos", "Canjear códigos", "Utiliser les codes", "Codes einlösen", "Вводить коды", "Tukar kode" },
		{ "Requires level #.", "Requer nível #.", "Requiere nivel #.", "Niveau # requis.", "Benötigt Level #.", "Нужен уровень #.", "Butuh level #." },
		{ "Snipe", "Alvo", "Objetivo", "Cible", "Ziel", "Цель", "Target" },
		{ "State", "Estado", "Estado", "État", "Zustand", "Состояние", "Kondisi" },
		{ "Auto spin style", "Girar estilo sozinho", "Tirar estilo automático", "Tirage de style auto", "Stil automatisch drehen", "Автокрутка стиля", "Putar gaya otomatis" },
		{ "Auto spin ability", "Girar habilidade sozinho", "Tirar habilidad automática", "Tirage de capacité auto", "Fähigkeit automatisch drehen", "Автокрутка способности", "Putar kemampuan otomatis" },
		{ "Lucky spins", "Giros da sorte", "Tiradas de la suerte", "Tirages chanceux", "Glücksdrehungen", "Удачные крутки", "Putaran hoki" },
		{ "Used last, after the normal spins and Yen.", "Usados por último, depois dos giros normais e do Yen.", "Se usan al final, tras las tiradas normales y el Yen.", "Utilisés en dernier, après les tirages normaux et le Yen.", "Zuletzt genutzt, nach normalen Drehungen und Yen.", "Тратятся последними, после обычных круток и йен.", "Dipakai terakhir, setelah putaran biasa dan Yen." },
		{ "Spins per batch", "Giros por lote", "Tiradas por tanda", "Tirages par série", "Drehungen pro Durchgang", "Круток за раз", "Putaran per sesi" },
		{ "Use Yen", "Usar Yen", "Usar Yen", "Utiliser le Yen", "Yen verwenden", "Тратить йены", "Pakai Yen" },
		{ "When the spins run out, keeps rolling with Yen.", "Quando os giros acabam, continua girando com Yen.", "Cuando se acaban las tiradas, sigue con Yen.", "Quand les tirages sont épuisés, continue avec du Yen.", "Sind die Drehungen leer, geht es mit Yen weiter.", "Когда крутки кончатся, крутит за йены.", "Saat putaran habis, lanjut pakai Yen." },
		{ "Max Yen", "Yen máximo", "Yen máximo", "Yen max.", "Max. Yen", "Макс. йен", "Yen maks" },
		{ "Yen it may spend per server, like the spins per batch (# = none).", "Yen que pode gastar por servidor, como os giros por lote (# = nada).", "Yen que puede gastar por servidor, como las tiradas por tanda (# = nada).", "Yen dépensable par serveur, comme les tirages par série (# = rien).", "Yen pro Server, wie Drehungen pro Durchgang (# = keine).", "Сколько йен тратить на сервере, как крутки за раз (# = нисколько).", "Yen yang boleh dipakai per server, seperti putaran per sesi (# = tidak ada)." },
		{ "Slot #", "Slot #", "Ranura #", "Emplacement #", "Platz #", "Слот #", "Slot #" },
		{ "# owned", "# seus", "# tuyas", "# possédés", "# vorhanden", "Есть: #", "# dimiliki" },
		{ "#/# done", "#/# pegos", "#/# logrados", "#/# obtenus", "#/# erledigt", "Готово #/#", "#/# selesai" },
		{ "Not owned", "Não possui", "No la tienes", "Non possédé", "Nicht vorhanden", "Не куплен", "Belum dimiliki" },
		{ "saved for other accounts", "salvo para outras contas", "guardado para otras cuentas", "gardé pour d'autres comptes", "für andere Konten gespeichert", "для других аккаунтов", "disimpan untuk akun lain" },
		{ "Empty", "Vazio", "Vacío", "Vide", "Leer", "Пусто", "Kosong" },
		{ "nothing yet", "nada ainda", "nada aún", "rien pour l'instant", "noch nichts", "пока пусто", "belum ada" },
		{ "equipped", "equipado", "equipado", "équipé", "ausgerüstet", "надет", "dipakai" },
		{ "✓ got it", "✓ pego", "✓ logrado", "✓ obtenu", "✓ erhalten", "✓ есть", "✓ dapat" },
		{ "# wanted", "# alvo(s)", "# objetivo(s)", "# visé(s)", "# gesucht", "Целей: #", "# diincar" },
		{ "+ pick", "+ escolher", "+ elegir", "+ choisir", "+ wählen", "+ выбрать", "+ pilih" },
		{ "+ Add slot", "+ Adicionar slot", "+ Añadir ranura", "+ Ajouter", "+ Platz hinzufügen", "+ Добавить слот", "+ Tambah slot" },
		{ "− Remove slot", "− Remover slot", "− Quitar ranura", "− Retirer", "− Platz entfernen", "− Убрать слот", "− Hapus slot" },
		{ "Search name or rarity...", "Buscar nome ou raridade...", "Buscar nombre o rareza...", "Nom ou rareté...", "Name oder Seltenheit...", "Имя или редкость...", "Cari nama atau kelangkaan..." },
		{ "Pick any number: getting one of them completes the slot", "Escolha quantos quiser: pegar um deles completa o slot", "Elige los que quieras: con uno se completa la ranura", "Choisissez-en plusieurs : en obtenir un suffit", "Beliebig viele wählen: einer davon genügt", "Выберите сколько угодно: хватит одного", "Pilih sebanyak apa pun: dapat satu sudah cukup" },
		{ "Priority", "Prioridade", "Prioridad", "Priorité", "Priorität", "Приоритет", "Prioritas" },
		{ "Now", "Agora", "Ahora", "Maintenant", "Jetzt", "Сейчас", "Sekarang" },
		{ "both", "os dois", "ambos", "les deux", "beides", "оба", "keduanya" },
		{ "level farm", "farm de nível", "farmeo de nivel", "farm de niveau", "Level-Farm", "фарм уровня", "farm level" },
		{ "level farm first", "farm de nível primeiro", "primero el nivel", "le niveau d'abord", "erst Level-Farm", "сначала уровень", "farm level dulu" },
		{ "spinning first", "girando primeiro", "primero las tiradas", "les tirages d'abord", "erst drehen", "сначала крутки", "putar dulu" },
		{ "waiting for spins", "esperando giros", "esperando tiradas", "en attente de tirages", "wartet auf Drehungen", "ждёт круток", "menunggu putaran" },
		{ "Server", "Servidor", "Servidor", "Serveur", "Server", "Сервер", "Server" },
		{ "Server #", "Servidor #", "Servidor #", "Serveur #", "Server #", "Сервер #", "Server #" },
		{ "Beginner server", "Servidor iniciante", "Servidor de novatos", "Serveur débutant", "Anfängerserver", "Сервер новичков", "Server pemula" },
		{ "On a regular server, teleports to the beginner one.", "Em um servidor normal, vai para o de iniciante.", "En un servidor normal, va al de novatos.", "Depuis un serveur normal, va au serveur débutant.", "Wechselt vom normalen zum Anfängerserver.", "С обычного сервера переносит на сервер новичков.", "Dari server biasa, pindah ke server pemula." },
		{ "Private server", "Servidor privado", "Servidor privado", "Serveur privé", "Privatserver", "Приватный сервер", "Server privat" },
		{ "Paste the link", "Cole o link", "Pega el enlace", "Collez le lien", "Link einfügen", "Вставьте ссылку", "Tempel tautan" },
		{ "connected", "conectado", "conectado", "connecté", "verbunden", "подключено", "terhubung" },
		{ "press + and paste a link", "aperte + e cole um link", "pulsa + y pega un enlace", "appuyez sur + et collez un lien", "drücke + und füge einen Link ein", "нажмите + и вставьте ссылку", "tekan + dan tempel tautan" },
		{ "could not read the server type", "não deu para ler o tipo de servidor", "no se pudo leer el tipo de servidor", "type de serveur illisible", "Servertyp nicht lesbar", "не удалось определить тип сервера", "tipe server tidak terbaca" },
		{ "servers full or closed", "servidores cheios ou fechados", "servidores llenos o cerrados", "serveurs pleins ou fermés", "Server voll oder geschlossen", "серверы полны или закрыты", "server penuh atau tutup" },
		{ "Performance", "Desempenho", "Rendimiento", "Performances", "Leistung", "Производительность", "Performa" },
		{ "Optimizer game", "Otimizar jogo", "Optimizar juego", "Optimiser le jeu", "Spiel optimieren", "Оптимизация игры", "Optimalkan game" },
		{ "Reduces graphics. Rejoin to restore.", "Reduz os gráficos. Reentre para restaurar.", "Reduce gráficos. Vuelve a entrar para restaurar.", "Réduit les graphismes. Rejoignez pour restaurer.", "Weniger Grafik. Neu beitreten zum Zurücksetzen.", "Снижает графику. Перезайдите для восстановления.", "Grafis dikurangi. Masuk ulang untuk memulihkan." },
		{ "FPS cap", "Limite de FPS", "Límite de FPS", "Limite de FPS", "FPS-Limit", "Лимит FPS", "Batas FPS" },
		{ "Optimizer", "Otimizador", "Optimizador", "Optimiseur", "Optimierer", "Оптимизатор", "Pengoptimal" },
		{ "Level", "Nível", "Nivel", "Niveau", "Level", "Уровень", "Level" },
		{ "Round", "Rodada", "Ronda", "Manche", "Runde", "Раунд", "Ronde" },
		{ "Team", "Time", "Equipo", "Équipe", "Team", "Команда", "Tim" },
		{ "Claimed", "Coletados", "Reclamados", "Réclamés", "Abgeholt", "Получено", "Diklaim" },
		{ "Gems", "Gemas", "Gemas", "Gemmes", "Edelsteine", "Гемы", "Permata" },
		{ "Style spins", "Giros de estilo", "Tiradas de estilo", "Tirages de style", "Stil-Drehungen", "Крутки стиля", "Putaran gaya" },
		{ "Lucky style", "Estilo da sorte", "Estilo de la suerte", "Style chanceux", "Glücks-Stil", "Удачный стиль", "Gaya hoki" },
		{ "Ability spins", "Giros de habilidade", "Tiradas de habilidad", "Tirages de capacité", "Fähigkeits-Drehungen", "Крутки способностей", "Putaran kemampuan" },
		{ "Lucky ability", "Habilidade da sorte", "Habilidad de la suerte", "Capacité chanceuse", "Glücks-Fähigkeit", "Удачная способность", "Kemampuan hoki" },
		{ "off", "desligado", "apagado", "désactivé", "aus", "выкл.", "mati" },
		{ "none", "nenhum", "ninguno", "aucun", "keins", "нет", "tidak ada" },
		{ "paused", "pausado", "en pausa", "en pause", "pausiert", "пауза", "dijeda" },
		{ "playing", "jogando", "jugando", "en jeu", "spielt", "играет", "bermain" },
		{ "goal hit", "meta atingida", "meta lograda", "objectif atteint", "Ziel erreicht", "цель достигнута", "target tercapai" },
		{ "joining", "entrando", "entrando", "connexion", "tritt bei", "заходит", "bergabung" },
		{ "waiting", "esperando", "esperando", "en attente", "wartet", "ждёт", "menunggu" },
		{ "spinning", "girando", "tirando", "tirage en cours", "dreht", "крутит", "memutar" },
		{ "rejoining", "reentrando", "reconectando", "reconnexion", "neu verbinden", "перезаход", "masuk ulang" },
	}

	local translator
	local states = setmetatable({}, { __mode = "k" })

	local function phrase(value)
		local numbers = {}
		local key = string.gsub(value, "%d+", function(number)
			table.insert(numbers, number)
			return "#"
		end)
		local ok, result = pcall(translator.Translate, translator, game, key)
		if not ok or result == key then
			return nil
		end
		local index = 0
		return (string.gsub(result, "#", function()
			index += 1
			return numbers[index]
		end))
	end

	local function translate(value)
		if not translator or value == "" then
			return value
		end
		local whole = phrase(value)
		if whole then
			return whole
		end
		local parts = string.split(value, " · ")
		for index, part in parts do
			parts[index] = phrase(part) or part
		end
		return table.concat(parts, " · ")
	end

	local function apply(object)
		local state = states[object]
		local value = object[state.property]
		if value ~= state.shown then
			state.original = value -- written by the hub, not by us
		end
		state.shown = translate(state.original)
		if state.shown ~= value then
			object[state.property] = state.shown
		end
	end

	local function track(object)
		-- A TextBox's Text is what the user typed: only its placeholder is ours.
		local property = if object:IsA("TextBox")
			then "PlaceholderText"
			elseif object:IsA("TextLabel") or object:IsA("TextButton") then "Text"
			else nil
		if not property or states[object] or (property == "Text" and object.RichText) then
			return
		end
		states[object] = { property = property, original = object[property], shown = object[property] }
		object:GetPropertyChangedSignal(property):Connect(guard(function()
			apply(object)
		end))
		apply(object)
	end

	Library.languages = { "English", table.unpack(NAMES) }

	-- The player's Roblox language, when it is one of ours.
	function Library.defaultLanguage()
		local prefix = string.sub(LocalizationService.RobloxLocaleId, 1, 2)
		for index, locale in LOCALES do
			if string.sub(locale, 1, 2) == prefix then
				return NAMES[index]
			end
		end
		return "English"
	end

	function Library.setLanguage(name)
		local index = table.find(NAMES, name)
		translator = nil
		if index then
			local entries = {}
			for _, row in STRINGS do
				table.insert(entries, {
					Key = "",
					Source = row[1],
					Context = "",
					Example = "",
					Values = { [LOCALES[index]] = row[index + 1] },
				})
			end
			local source = Instance.new("LocalizationTable")
			source:SetEntries(entries)
			translator = source:GetTranslator(LOCALES[index])
		end
		for object in states do
			apply(object)
		end
	end

	-- Translates everything under gui, including what is created later.
	function Library.watch(gui)
		for _, object in gui:GetDescendants() do
			track(object)
		end
		table.insert(Library.connections, gui.DescendantAdded:Connect(guard(track)))
	end
end

-- Instance helpers --------------------------------------------------------------------------------

local function new(class, properties, parent)
	local object = Instance.new(class)
	for key, value in properties do
		object[key] = value
	end
	object.Parent = parent
	return object
end

local function frame(parent, properties)
	properties.BackgroundTransparency = properties.BackgroundTransparency or 1
	properties.BorderSizePixel = 0
	return new("Frame", properties, parent)
end

local function button(parent, properties)
	properties.Text = ""
	properties.AutoButtonColor = false
	properties.BorderSizePixel = 0
	properties.BackgroundColor3 = properties.BackgroundColor3 or WHITE
	properties.BackgroundTransparency = properties.BackgroundTransparency or 1
	return new("TextButton", properties, parent)
end

local function text(parent, content, size, color, weight, properties)
	properties = properties or {}
	properties.BackgroundTransparency = 1
	properties.Text = content
	properties.TextSize = size
	properties.TextColor3 = color
	properties.FontFace = font(weight)
	properties.TextXAlignment = properties.TextXAlignment or Enum.TextXAlignment.Left
	return new("TextLabel", properties, parent)
end

local function icon(parent, name, size, color, properties)
	properties = properties or {}
	properties.BackgroundTransparency = 1
	properties.Size = UDim2.fromOffset(size, size)
	properties.Text = glyph(name)
	properties.TextSize = size
	properties.TextColor3 = color
	if ICON_FAMILY then
		properties.FontFace = Font.new(ICON_FAMILY)
	end
	return new("TextLabel", properties, parent)
end

local function corner(object, radius)
	return new("UICorner", { CornerRadius = if radius then UDim.new(0, radius) else UDim.new(1, 0) }, object)
end

local function stroke(object, color, transparency, thickness)
	return new("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Color = color,
		Transparency = transparency or 0,
		Thickness = thickness or 1,
	}, object)
end

local function pad(object, left, right, top, bottom)
	return new("UIPadding", {
		PaddingLeft = UDim.new(0, left),
		PaddingRight = UDim.new(0, right or left),
		PaddingTop = UDim.new(0, top or 0),
		PaddingBottom = UDim.new(0, bottom or top or 0),
	}, object)
end

local function list(object, direction, gap, vertical, horizontal)
	return new("UIListLayout", {
		FillDirection = direction,
		Padding = UDim.new(0, gap or 0),
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = vertical or Enum.VerticalAlignment.Top,
		HorizontalAlignment = horizontal or Enum.HorizontalAlignment.Left,
	}, object)
end

local function tween(object, properties, info)
	local playing = TweenService:Create(object, info or FAST, properties)
	playing:Play()
	return playing
end

local function connect(signal, callback)
	local connection = signal:Connect(guard(callback))
	table.insert(Library.connections, connection)
	return connection
end

local function fire(callback, ...)
	if callback then
		task.spawn(guard(callback), ...)
	end
end

local function hex(color)
	return "#" .. string.upper(color:ToHex())
end

local function lighter(color)
	return color:Lerp(WHITE, 0.3)
end

-- Runs fn(accent) now and on every Library.setAccent. Only for long-lived objects.
local function onAccent(fn)
	fn(Library.accent)
	table.insert(Library.painters, fn)
end

-- Accent fill: --accent-2 to --accent, the gradient of primary buttons and slider fills.
local function accentGradient(object, rotation)
	local gradient = new("UIGradient", { Rotation = rotation or 0 }, object)
	onAccent(function(color)
		gradient.Color = if rotation == 90 then ColorSequence.new(lighter(color), color) else ColorSequence.new(color, lighter(color))
	end)
	return gradient
end

function Library.setAccent(color)
	Library.accent = color
	for _, fn in Library.painters do
		pcall(fn, color)
	end
end

local function pointer(input)
	return Vector2.new(input.Position.X, input.Position.Y)
end

local function isPress(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function hover(object, rest, over)
	object.MouseEnter:Connect(guard(function()
		tween(object, over)
	end))
	object.MouseLeave:Connect(guard(function()
		tween(object, rest)
	end))
end

-- Flags and storage ------------------------------------------------------------------------------

function Library.register(flag, element, default)
	Library.elements[flag] = element
	element.get = function()
		return Library.flags[flag]
	end
	local set = element.set
	set(default, true)
	element.set = function(value, silent)
		set(value, silent)
		Library.changed(flag)
	end
	return element
end

local function snapshot()
	local data = {}
	for flag, value in Library.flags do
		if string.sub(flag, 1, 9) ~= "__profile" then
			data[flag] = if typeof(value) == "Color3" then { color = value:ToHex() } else value
		end
	end
	return data
end

local function applyData(data)
	for flag, value in data do
		local element = Library.elements[flag]
		if element then
			if type(value) == "table" and value.color then
				value = Color3.fromHex(value.color)
			end
			element.set(value)
		end
	end
end

local memory = {} -- profiles without file functions (Studio): this session only
local function writeJson(name, data)
	if not FILES then
		memory[name] = data
		return
	end
	ensureFolder(Library.folder)
	writefile(`{Library.folder}/{name}.json`, HttpService:JSONEncode(data))
end

local function readJson(name)
	if not FILES then
		return memory[name]
	end
	local path = `{Library.folder}/{name}.json`
	if not isfile(path) then
		return nil
	end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, readfile(path))
	return if ok then data else nil
end

-- Schedules the auto save. Nothing is written before Library.restore, so building the window with its
-- defaults never overwrites the saved state.
function Library.changed()
	if not Library.restored or Library.saveQueued then
		return
	end
	Library.saveQueued = true
	task.delay(AUTOSAVE_DELAY, guard(function()
		Library.saveQueued = false
		if not Library.unloaded then
			writeJson("autosave", snapshot())
		end
	end))
end

-- Call once after every tab is built: applies the last session's values, then starts auto saving.
function Library.restore()
	local saved = readJson("autosave")
	if saved then
		applyData(saved)
	end
	Library.restored = true
end

function Library.saveProfile(name)
	writeJson(`profile_{name}`, snapshot())
end

function Library.loadProfile(name)
	local data = readJson(`profile_{name}`)
	if data then
		applyData(data)
	end
	return data ~= nil
end

local function repoImage(name)
	if not (FILES and typeof(getcustomasset) == "function") then
		return nil
	end
	local ok, asset = pcall(function()
		local path = `awm/{name}`
		if not isfile(path) then
			ensureFolder("awm")
			local data = game:HttpGet(ASSET_URL .. name)
			assert(string.sub(data, 2, 4) == "PNG", "not a png")
			writefile(path, data)
		end
		return getcustomasset(path)
	end)
	return if ok then asset else nil
end

-- Shared row pieces --------------------------------------------------------------------------------

-- Title (with optional tag pill) and description. Returns the label frame.
local function makeLabel(parent, spec, width)
	local label = frame(parent, { Name = "Label", Size = UDim2.new(1, -width, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
	list(label, Enum.FillDirection.Vertical, 1)
	local line = frame(label, { Name = "Title", Size = UDim2.new(1, 0, 0, if spec.description then 18 else 24), LayoutOrder = 1 })
	list(line, Enum.FillDirection.Horizontal, 6, Enum.VerticalAlignment.Center)
	local title = text(line, spec.title or "", 13, Theme.text, "medium", {
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 1,
	})
	local tag = TAGS[spec.tag]
	if tag then
		local pill = frame(line, {
			Size = UDim2.fromOffset(0, 15),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = tag[2],
			BackgroundTransparency = 0.88,
			LayoutOrder = 2,
		})
		corner(pill, 4)
		stroke(pill, tag[2], 0.75)
		pad(pill, 5)
		text(pill, spec.tagText or tag[1], 9, tag[2], "bold", { Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X })
	end
	local description
	if spec.description then
		description = text(label, spec.description, 12, Theme.dim, "regular", {
			Name = "Description",
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			TextWrapped = true,
			LayoutOrder = 2,
		})
	end
	return label, title, description
end

local function fieldBox(parent, properties)
	properties.BackgroundColor3 = Theme.field
	properties.BackgroundTransparency = 0
	local object = if properties.Text == nil then button(parent, properties) else new("TextBox", properties, parent)
	corner(object, 7)
	return object, stroke(object, Theme.line)
end

-- Classes ------------------------------------------------------------------------------------------

local Window = {}
Window.__index = Window
local Tab = {}
Tab.__index = Tab
local Section = {}
Section.__index = Section

-- Sections -----------------------------------------------------------------------------------------

function Section:nextOrder()
	self.order += 1
	return self.order
end

function Section:index(title, row)
	if title and title ~= "" then
		table.insert(Library.searchIndex, { title = title, tab = self.tab, row = row })
	end
end

-- A row with the label on the left and a control slot of controlWidth on the right.
function Section:row(spec, controlWidth)
	local row = button(self.rows, {
		Name = spec.title or "Row",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = self:nextOrder(),
	})
	pad(row, 12, 12, 8, 8)
	hover(row, { BackgroundTransparency = 1 }, { BackgroundTransparency = 0.98 })
	local label, title = makeLabel(row, spec, controlWidth + 10)
	-- Centred on the label by offset: a scale-centred child would make the auto-sized row grow.
	local control = frame(row, {
		Name = "Control",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0, if spec.description then 17 else 12),
		Size = UDim2.fromOffset(controlWidth, 28),
	})
	self:index(spec.title, row)
	return row, control, label, title
end

-- "on/total" in the header, then the tab's badge and chip. Flags starting with "__" don't count.
function Section:updateCount()
	local on = 0
	for _, flag in self.toggles do
		if Library.flags[flag] then
			on += 1
		end
	end
	self.count.Visible = false -- on/total counter removed from the design
	self.count.Text = `{on}/{#self.toggles}`
	self.count.TextColor3 = if on > 0 then Library.accent else Theme.dim
	self.tab:updateCount()
end

function Section:addToggle(flag, spec)
	spec = spec or {}
	local row, control = self:row(spec, 34)
	local switch = frame(control, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(34, 20),
		BackgroundColor3 = Theme.off,
		BackgroundTransparency = 0,
	})
	corner(switch)
	local knob = frame(switch, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 3, 0.5, 0),
		Size = UDim2.fromOffset(14, 14),
		BackgroundColor3 = Theme.knobOff,
		BackgroundTransparency = 0,
	})
	corner(knob)
	-- .row.is-on::before: 2px accent bar on the row's left edge (outside the padding).
	local bar = frame(row, { Position = UDim2.new(0, -12, 0, 2), Size = UDim2.new(0, 2, 1, -4), BackgroundTransparency = 0, Visible = false })
	corner(bar, 1)
	onAccent(function(color)
		bar.BackgroundColor3 = color
		if Library.flags[flag] then
			switch.BackgroundColor3 = color
		end
	end)
	if string.sub(flag, 1, 2) ~= "__" then
		table.insert(self.toggles, flag)
	end

	local element = {}
	function element.set(value, silent)
		value = value == true
		Library.flags[flag] = value
		tween(switch, { BackgroundColor3 = if value then Library.accent else Theme.off })
		tween(knob, {
			Position = if value then UDim2.new(0, 17, 0.5, 0) else UDim2.new(0, 3, 0.5, 0),
			BackgroundColor3 = if value then WHITE else Theme.knobOff,
		}, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out))
		bar.Visible = false -- row "on" side bar removed from the design
		self:updateCount()
		if not silent then
			fire(spec.callback, value)
		end
	end
	row.Activated:Connect(guard(function()
		element.set(not Library.flags[flag])
	end))
	return Library.register(flag, element, spec.default == true)
end

function Section:addSlider(flag, spec)
	spec = spec or {}
	local min, max, step = spec.min or 0, spec.max or 100, spec.step or 1
	local decimals = #(string.match(tostring(step), "%.(%d+)") or "")
	local holder = button(self.rows, {
		Name = spec.title or "Slider",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = self:nextOrder(),
	})
	pad(holder, 12, 12, 8, 12)
	hover(holder, { BackgroundTransparency = 1 }, { BackgroundTransparency = 0.98 })
	list(holder, Enum.FillDirection.Vertical, 4)
	local top = frame(holder, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1 })
	makeLabel(top, spec, 74)
	local box = fieldBox(top, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(64, 24),
		Text = "",
		TextSize = 12,
		TextColor3 = Theme.text,
		FontFace = font("mono"),
		ClearTextOnFocus = false,
	})
	local track = button(holder, { Name = "Track", Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 2 })
	local rail = frame(track, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.new(1, 0, 0, 5),
		BackgroundColor3 = Theme.off,
		BackgroundTransparency = 0,
	})
	corner(rail, 3)
	local fill = frame(rail, { Size = UDim2.fromScale(0, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0 })
	corner(fill, 3)
	accentGradient(fill)
	local knob = frame(track, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(14, 14),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0,
		ZIndex = 2,
	})
	corner(knob)
	local ring = stroke(knob, Library.accent, Theme.soft, 4)
	onAccent(function(color)
		ring.Color = color
	end)
	local ticks = frame(holder, { Size = UDim2.new(1, 0, 0, 12), LayoutOrder = 3 })
	local mid = min + (max - min) / 2
	for index, value in { min, mid, max } do
		local shown = if decimals == 0 then tostring(math.round(value)) else string.format(`%.{decimals}f`, value)
		text(ticks, shown, 10, Theme.dim, "mono", {
			Size = UDim2.fromScale(1, 1),
			TextXAlignment = ({ Enum.TextXAlignment.Left, Enum.TextXAlignment.Center, Enum.TextXAlignment.Right })[index],
		})
	end
	self:index(spec.title, holder)

	local element = {}
	function element.set(value, silent)
		value = tonumber(value) or min
		value = math.clamp(min + math.round((value - min) / step) * step, min, max)
		value = tonumber(string.format(`%.{decimals}f`, value))
		local alpha = if max > min then (value - min) / (max - min) else 0
		fill.Size = UDim2.fromScale(alpha, 1)
		knob.Position = UDim2.fromScale(alpha, 0.5)
		box.Text = string.format(`%.{decimals}f`, value) .. (spec.suffix or "")
		if Library.flags[flag] == value and not silent then
			return
		end
		Library.flags[flag] = value
		if not silent then
			fire(spec.callback, value)
		end
	end
	track.InputBegan:Connect(guard(function(input)
		if not isPress(input) then
			return
		end
		local function move(point)
			local alpha = math.clamp((point.X - rail.AbsolutePosition.X) / rail.AbsoluteSize.X, 0, 1)
			element.set(min + alpha * (max - min))
		end
		Library.dragging = move
		move(pointer(input))
	end))
	box.Focused:Connect(guard(function()
		box.Text = tostring(Library.flags[flag])
	end))
	box.FocusLost:Connect(guard(function()
		local typed = tonumber(string.match(box.Text, "[-%d%.]+"))
		element.set(typed or Library.flags[flag])
	end))
	return Library.register(flag, element, spec.default or min)
end

function Section:addDropdown(flag, spec)
	spec = spec or {}
	local multi = spec.multi == true
	local row, control = self:row(spec, CONTROL_W)
	local field, outline = fieldBox(control, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(CONTROL_W, 28),
	})
	local shown = text(field, "", 13, Theme.sub, "regular", {
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -32, 1, 0),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	icon(field, "down", 12, Theme.sub, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0) })
	hover(field, {}, {})

	local function values()
		local source = spec.values or spec.options
		return (if type(source) == "function" then source() else source) or {}
	end

	local element = {}
	function element.set(value, silent)
		if multi then
			local copy = {}
			for _, item in (if type(value) == "table" then value else {}) do
				table.insert(copy, item)
			end
			value = copy
			shown.Text = if #value > 0 then table.concat(value, ", ") else "None"
		else
			shown.Text = if value ~= nil then tostring(value) else "None"
		end
		Library.flags[flag] = value
		if not silent then
			fire(spec.callback, value)
		end
	end
	function element.refresh(newValues)
		spec.values = newValues
	end
	field.Activated:Connect(guard(function()
		local window = self.tab.window
		outline.Color = Library.accent
		if spec.grid and multi then
			window:openGrid(spec, values(), function(option)
				return table.find(Library.flags[flag], option) ~= nil
			end, function(option)
				local current = table.clone(Library.flags[flag])
				local at = table.find(current, option)
				if at then
					table.remove(current, at)
				else
					table.insert(current, option)
				end
				element.set(current)
			end, function()
				outline.Color = Theme.line
			end)
			return
		end
		window:openMenu(field, values(), function(option)
			local current = Library.flags[flag]
			if multi then
				return table.find(current, option) ~= nil
			end
			return current == option
		end, function(option)
			if multi then
				local current = table.clone(Library.flags[flag])
				local at = table.find(current, option)
				if at then
					table.remove(current, at)
				else
					table.insert(current, option)
				end
				element.set(current)
			else
				element.set(option)
			end
		end, multi, function()
			outline.Color = Theme.line
		end, spec.icons, spec.input)
	end))
	return Library.register(flag, element, spec.default or (if multi then {} else nil))
end

-- Dropdown that opens as a tree (Dex-like): branches fold, leaves are picked; a filter box searches leaves.
-- spec: title, description, nodes (array or function returning one), default, callback(value),
-- single (at most one picked leaf per branch: picking one unpicks its siblings).
-- node: { text, icon, children } for a branch, { text, value } for a leaf; icon = rbxassetid / asset id.
-- The value is { [leaf value] = true }.
function Section:addTree(flag, spec)
	spec = spec or {}
	local row, control = self:row(spec, CONTROL_W)
	local field, outline = fieldBox(control, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(CONTROL_W, 28),
	})
	local shown = text(field, "", 13, Theme.sub, "regular", {
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -32, 1, 0),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	icon(field, "down", 12, Theme.sub, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0) })
	hover(field, {}, {})

	local element = { open = {} } -- branch text -> unfolded, kept between openings
	function element.set(value, silent)
		value = table.clone(type(value) == "table" and value or {})
		local count = 0
		for _ in value do
			count += 1
		end
		shown.Text = if count == 0 then "None" else `{count} selected`
		shown.TextColor3 = if count == 0 then Theme.dim else Theme.text
		Library.flags[flag] = value
		if not silent then
			fire(spec.callback, value)
		end
	end
	field.Activated:Connect(guard(function()
		outline.Color = Library.accent
		self.tab.window:openTree(field, spec, element, flag, function()
			outline.Color = Theme.line
		end)
	end))
	return Library.register(flag, element, spec.default or {})
end

function Window:openTree(anchor, spec, element, flag, onClose)
	local width = math.max(240, anchor.AbsoluteSize.X)
	local height = 260
	local popover = self:popover(width)
	self.menuClose = onClose
	list(popover, Enum.FillDirection.Vertical, 4)
	local filter = fieldBox(popover, {
		Size = UDim2.new(1, 0, 0, 28),
		Text = "",
		PlaceholderText = "Filter...",
		PlaceholderColor3 = Theme.dim,
		FontFace = font("regular"),
		TextSize = 12,
		TextColor3 = Theme.text,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
		LayoutOrder = 1,
	})
	pad(filter, 8, 8, 0, 0)
	local scroller = new("ScrollingFrame", {
		Size = UDim2.new(1, 0, 0, height - 32),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = Theme.off,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		LayoutOrder = 2,
	}, popover)
	list(scroller, Enum.FillDirection.Vertical, 2)

	local nodes = (if type(spec.nodes) == "function" then spec.nodes() else spec.nodes) or {}
	local function picked(value)
		return (Library.flags[flag] or {})[value] == true
	end
	local function toggleLeaf(branch, leaf)
		local value = table.clone(Library.flags[flag] or {})
		if value[leaf.value] then
			value[leaf.value] = nil
		else
			if spec.single and branch then
				for _, sibling in branch.children or {} do
					value[sibling.value] = nil
				end
			end
			value[leaf.value] = true
		end
		element.set(value)
	end

	local render
	local function leafRow(branch, leaf, order, depth)
		local on = picked(leaf.value)
		local hit = button(scroller, {
			Size = UDim2.new(1, 0, 0, 26),
			LayoutOrder = order,
			BackgroundColor3 = Library.accent,
			BackgroundTransparency = if on then Theme.soft else 1,
		})
		corner(hit, 6)
		text(hit, tostring(leaf.text), 12, if on then Theme.text else Theme.sub, "regular", {
			Position = UDim2.fromOffset(10 + depth * 14, 0),
			Size = UDim2.new(1, -(36 + depth * 14), 1, 0),
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		icon(hit, "check", 12, Library.accent, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Visible = on })
		hit.Activated:Connect(guard(function()
			toggleLeaf(branch, leaf)
			render()
		end))
	end

	render = function()
		for _, child in scroller:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local term = string.lower(filter.Text)
		local order = 0
		for _, node in nodes do
			if not node.children then
				if term == "" or string.find(string.lower(tostring(node.text)), term, 1, true) then
					order += 1
					leafRow(nil, node, order, 0)
				end
				continue
			end
			local matches = {}
			for _, leaf in node.children do
				if term == "" or string.find(string.lower(tostring(leaf.text)), term, 1, true) then
					table.insert(matches, leaf)
				end
			end
			if term ~= "" and #matches == 0 then
				continue
			end
			local open = term ~= "" or element.open[node.text] == true
			local count = 0
			for _, leaf in node.children do
				if picked(leaf.value) then
					count += 1
				end
			end
			order += 1
			local head = button(scroller, { Size = UDim2.new(1, 0, 0, 28), LayoutOrder = order })
			corner(head, 6)
			hover(head, { BackgroundTransparency = 1 }, { BackgroundTransparency = 0.97 })
			local arrow = icon(head, "down", 11, Theme.sub, { Position = UDim2.new(0, 6, 0.5, -5), Rotation = if open then 0 else -90 })
			arrow.Size = UDim2.fromOffset(11, 11)
			local x = 22
			if node.icon then
				local image = tostring(node.icon)
				new("ImageLabel", {
					BackgroundTransparency = 1,
					Image = if string.match(image, "^%d+$") then "rbxassetid://" .. image else image,
					ScaleType = Enum.ScaleType.Fit,
					Position = UDim2.new(0, x, 0.5, -9),
					Size = UDim2.fromOffset(18, 18),
				}, head)
				x += 24
			end
			text(head, tostring(node.text), 13, Theme.text, "medium", {
				Position = UDim2.fromOffset(x, 0),
				Size = UDim2.new(1, -(x + 40), 1, 0),
				TextTruncate = Enum.TextTruncate.AtEnd,
			})
			if count > 0 then
				text(head, tostring(count), 11, Library.accent, "monobold", {
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.new(1, -8, 0, 0),
					Size = UDim2.new(0, 30, 1, 0),
					TextXAlignment = Enum.TextXAlignment.Right,
				})
			end
			head.Activated:Connect(guard(function()
				element.open[node.text] = not element.open[node.text]
				render()
			end))
			if open then
				for _, leaf in matches do
					order += 1
					leafRow(node, leaf, order, 1)
				end
			end
		end
		if order == 0 then
			text(scroller, "Nothing here.", 12, Theme.dim, "regular", { Size = UDim2.new(1, 0, 0, 28), TextXAlignment = Enum.TextXAlignment.Center })
		end
	end
	filter:GetPropertyChangedSignal("Text"):Connect(guard(render))
	render()
	self:placePopover(popover, anchor, width, height + 8)
end

function Section:addInput(flag, spec)
	spec = spec or {}
	local _, control = self:row(spec, CONTROL_W)
	local box, outline = fieldBox(control, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(CONTROL_W, 28),
		Text = "",
		PlaceholderText = spec.placeholder or "",
		PlaceholderColor3 = Theme.dim,
		TextColor3 = Theme.text,
		TextSize = 13,
		FontFace = font("regular"),
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	pad(box, 10)
	box.Focused:Connect(guard(function()
		outline.Color = Library.accent
	end))
	local element = {}
	function element.set(value, silent)
		value = if value == nil then "" else tostring(value)
		Library.flags[flag] = value
		box.Text = value
		if not silent then
			fire(spec.callback, value)
		end
	end
	box.FocusLost:Connect(guard(function()
		outline.Color = Theme.line
		element.set(box.Text)
	end))
	return Library.register(flag, element, spec.default or "")
end

function Section:addKeybind(flag, spec)
	spec = spec or {}
	local _, control = self:row(spec, 80)
	local key, outline = fieldBox(control, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(44, 26),
		AutomaticSize = Enum.AutomaticSize.X,
	})
	key:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0, 6)
	pad(key, 8)
	list(key, Enum.FillDirection.Horizontal, 0, Enum.VerticalAlignment.Center, Enum.HorizontalAlignment.Center)
	local label = text(key, "", 12, Theme.text, "mono", { Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X })
	local blink

	local element = {}
	function element.set(value, silent)
		if typeof(value) == "EnumItem" then
			value = value.Name
		end
		value = if type(value) == "string" and value ~= "" then value else "None"
		Library.flags[flag] = value
		label.Text = KEY_SHORT[value] or value
		if not silent then
			fire(spec.changed, value)
		end
	end
	key.Activated:Connect(guard(function()
		label.Text = "..."
		label.TextColor3 = Library.accent
		outline.Color = Library.accent
		blink = tween(label, { TextTransparency = 0.5 }, TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true))
		Library.capturing = function(keyCode)
			blink:Cancel()
			label.TextTransparency = 0
			label.TextColor3 = Theme.text
			outline.Color = Theme.line
			element.set(if keyCode == Enum.KeyCode.Escape then "None" else keyCode.Name)
		end
	end))
	Library.keybinds[flag] = spec
	return Library.register(flag, element, spec.default)
end

function Section:addColor(flag, spec)
	spec = spec or {}
	local _, control = self:row(spec, 100)
	local swatch = button(control, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(28, 20),
		BackgroundTransparency = 0,
	})
	corner(swatch, 6)
	stroke(swatch, WHITE, 0.85)
	local code = text(control, "", 11, Theme.dim, "mono", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -36, 0.5, 0),
		Size = UDim2.fromOffset(64, 20),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local element = {}
	function element.set(value, silent)
		if type(value) == "string" then
			value = Color3.fromHex(value)
		end
		value = if typeof(value) == "Color3" then value else Library.accent
		Library.flags[flag] = value
		swatch.BackgroundColor3 = value
		code.Text = hex(value)
		if not silent then
			fire(spec.callback, value)
		end
	end
	swatch.Activated:Connect(guard(function()
		self.tab.window:openColor(swatch, Library.flags[flag], function(color)
			element.set(color)
		end)
	end))
	return Library.register(flag, element, spec.default or Library.accent)
end

function Section:addButton(spec)
	spec = spec or {}
	local variant = spec.variant or "normal"
	local holder = frame(self.rows, { Name = spec.title or "Button", Size = UDim2.new(1, 0, 0, 44), LayoutOrder = self:nextOrder() })
	local action = button(holder, {
		Position = UDim2.fromOffset(12, 6),
		Size = UDim2.new(1, -24, 0, 32),
		BackgroundColor3 = Theme.field,
		BackgroundTransparency = 0,
	})
	corner(action, 7)
	local outline = stroke(action, Theme.line)
	local content = frame(action, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = Enum.AutomaticSize.X,
	})
	list(content, Enum.FillDirection.Horizontal, 8, Enum.VerticalAlignment.Center)
	local color = if variant == "primary" then WHITE elseif variant == "danger" then Theme.bad else Theme.text
	local glyphLabel = icon(content, spec.icon or "play", 14, color, { LayoutOrder = 1 })
	local title = text(content, spec.title or "", 13, color, "semibold", { Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 2 })
	if variant == "primary" then
		action.BackgroundColor3 = WHITE
		outline.Transparency = 1
		accentGradient(action, 90)
		hover(action, { BackgroundTransparency = 0 }, { BackgroundTransparency = 0.1 })
	elseif variant == "danger" then
		action.MouseEnter:Connect(guard(function()
			tween(action, { BackgroundColor3 = Theme.field:Lerp(Theme.bad, 0.12) })
			tween(outline, { Color = Theme.bad })
		end))
		action.MouseLeave:Connect(guard(function()
			tween(action, { BackgroundColor3 = Theme.field })
			tween(outline, { Color = Theme.line })
		end))
	else
		action.MouseEnter:Connect(guard(function()
			tween(action, { BackgroundColor3 = Theme.field:Lerp(Library.accent, 0.13) })
			tween(outline, { Color = Library.accent })
		end))
		action.MouseLeave:Connect(guard(function()
			tween(action, { BackgroundColor3 = Theme.field })
			tween(outline, { Color = Theme.line })
		end))
	end
	action.Activated:Connect(guard(function()
		fire(spec.callback)
	end))
	self:index(spec.title, holder)
	return {
		setTitle = function(value)
			title.Text = value
		end,
		setIcon = function(name)
			glyphLabel.Text = glyph(name)
		end,
	}
end

function Section:addParagraph(spec)
	spec = spec or {}
	local holder = frame(self.rows, {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = self:nextOrder(),
	})
	pad(holder, 12, 12, 8, 8)
	list(holder, Enum.FillDirection.Vertical, 2)
	local title = text(holder, spec.title or "", 13, Theme.text, "semibold", { Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 1 })
	local content = text(holder, spec.content or "", 12, Theme.sub, "regular", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		LayoutOrder = 2,
	})
	return {
		setTitle = function(value)
			title.Text = value
		end,
		setContent = function(value)
			content.Text = value
		end,
	}
end

-- A read-only value on the right (.stat in the HTML).
function Section:addStat(spec)
	spec = spec or {}
	local _, control = self:row(spec, 110)
	local value = text(control, tostring(spec.value or ""), 12, spec.color or Theme.sub, "mono", {
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	return {
		set = function(content, color)
			value.Text = tostring(content)
			if color then
				value.TextColor3 = color
			end
		end,
	}
end

-- A thin progress bar (.progress). set(alpha) takes 0..1.
function Section:addProgress(spec)
	spec = spec or {}
	local holder = frame(self.rows, { Size = UDim2.new(1, 0, 0, 14), LayoutOrder = self:nextOrder() })
	local rail = frame(holder, {
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -24, 0, 4),
		BackgroundColor3 = Theme.off,
		BackgroundTransparency = 0,
	})
	corner(rail, 2)
	local fill = frame(rail, { Size = UDim2.fromScale(spec.value or 0, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0 })
	corner(fill, 2)
	accentGradient(fill)
	return {
		set = function(alpha)
			tween(fill, { Size = UDim2.fromScale(math.clamp(alpha, 0, 1), 1) })
		end,
	}
end

function Section:addCustom(height, build)
	local holder = frame(self.rows, { Size = UDim2.new(1, 0, 0, height), LayoutOrder = self:nextOrder() })
	pad(holder, 12, 12, 0, 0)
	build(holder)
	return holder
end

-- Tabs ---------------------------------------------------------------------------------------------

function Tab:updateCount()
	local on, total = 0, 0
	for _, section in self.sections do
		for _, flag in section.toggles do
			total += 1
			if Library.flags[flag] then
				on += 1
			end
		end
	end
	self.on, self.total = on, total
	self.badge.Visible = false -- tab count badge removed from the design
	self.badgeText.Text = tostring(on)
	local window = self.window
	if window.current == self then
		window:showChip(self)
	end
	window:updateLauncher()
end

-- side: "left", "right" or "full"; by default sections alternate between the columns.
function Tab:addSection(title, iconName, side)
	if type(title) == "table" then
		title, iconName, side = title.title, title.icon, title.side
	end
	self.sectionCount += 1
	local column = if side == "full" then self.bottom
		elseif side == "right" then self.right
		elseif side == "left" then self.left
		elseif self.sectionCount % 2 == 1 then self.left
		else self.right
	local card = frame(column, {
		Name = title or "Section",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.panel,
		BackgroundTransparency = 0,
		LayoutOrder = self.sectionCount,
	})
	corner(card, 10)
	stroke(card, Theme.lineSoft)
	list(card, Enum.FillDirection.Vertical, 0)
	local head = button(card, { Name = "Header", Size = UDim2.new(1, 0, 0, 36), LayoutOrder = 1 })
	if iconName then
		icon(head, iconName, 14, Theme.sub, { Position = UDim2.new(0, 12, 0.5, -7) })
	end
	text(head, title or "", 13, Theme.text, "semibold", {
		Position = UDim2.fromOffset(if iconName then 34 else 12, 0),
		Size = UDim2.new(1, -110, 1, 0),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local count = text(head, "", 11, Theme.dim, "mono", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -34, 0.5, 0),
		Size = UDim2.fromOffset(40, 16),
		TextXAlignment = Enum.TextXAlignment.Right,
		Visible = false,
	})
	local chevron = icon(head, "up", 14, Theme.dim, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0) })
	local divider = frame(card, { Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = Theme.lineSoft, BackgroundTransparency = 0, LayoutOrder = 2 })
	local rows = frame(card, { Name = "Rows", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 3 })
	pad(rows, 0, 0, 4, 4)
	list(rows, Enum.FillDirection.Vertical, 0)

	local section = setmetatable({ tab = self, rows = rows, count = count, toggles = {}, order = 0 }, Section)
	head.Activated:Connect(guard(function()
		local open = not rows.Visible
		rows.Visible = open
		divider.Visible = open
		tween(chevron, { Rotation = if open then 0 else 180 })
	end))
	table.insert(self.sections, section)
	return section
end

-- Status card across the top of the page (.hero). spec: title, subtitle, value ("75%"), progress (0..1),
-- kpis = { { name, value, good } }. Returns { set(spec) }.
function Tab:addHero(spec)
	local card = frame(self.top, {
		Name = "Hero",
		Size = UDim2.new(1, 0, 0, 72),
		BackgroundColor3 = Theme.panel,
		BackgroundTransparency = 0,
		ClipsDescendants = true,
	})
	corner(card, 10)
	local outline = stroke(card, Library.accent, 0.78)
	local wash = frame(card, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0 })
	corner(wash, 10)
	new("UIGradient", {
		Rotation = 20,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.84),
			NumberSequenceKeypoint.new(0.55, 0.97),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, wash)
	onAccent(function(color)
		outline.Color = color
		wash.BackgroundColor3 = color
	end)
	local ring = frame(card, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 16, 0.5, 0),
		Size = UDim2.fromOffset(42, 42),
	})
	corner(ring)
	local ringStroke = stroke(ring, Library.accent, 0, 4)
	local ringText = text(ring, "", 12, Theme.text, "monobold", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
	local meta = frame(card, { Position = UDim2.fromOffset(74, 0), Size = UDim2.new(1, -74, 1, 0) })
	list(meta, Enum.FillDirection.Vertical, 2, Enum.VerticalAlignment.Center)
	local title = text(meta, "", 14, Theme.text, "bold", { Size = UDim2.new(0.5, 0, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd })
	local subtitle = text(meta, "", 12, Theme.sub, "regular", { Size = UDim2.new(0.5, 0, 0, 15), TextTruncate = Enum.TextTruncate.AtEnd, LayoutOrder = 2 })
	local kpis = frame(card, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(0, 44),
		AutomaticSize = Enum.AutomaticSize.X,
	})
	list(kpis, Enum.FillDirection.Horizontal, 6)

	local hero = {}
	function hero.set(data)
		for key, value in data do
			spec[key] = value
		end
		title.Text = spec.title or ""
		subtitle.Text = spec.subtitle or ""
		ringText.Text = spec.value or ""
		local active = (spec.progress or 0) > 0
		ringStroke.Color = if active then Library.accent else Theme.off
		for _, child in kpis:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		for index, kpi in spec.kpis or {} do
			local box = frame(kpis, {
				Size = UDim2.fromOffset(78, 44),
				BackgroundColor3 = BLACK,
				BackgroundTransparency = 0.82,
				LayoutOrder = index,
			})
			corner(box, 8)
			stroke(box, Theme.lineSoft)
			pad(box, 10, 10, 6, 6)
			text(box, string.upper(kpi[1]), 10, Theme.dim, "semibold", { Size = UDim2.new(1, 0, 0, 13) })
			text(box, tostring(kpi[2]), 13, if kpi[3] then Theme.good else Theme.text, "monobold", {
				Position = UDim2.fromOffset(0, 14),
				Size = UDim2.new(1, 0, 0, 17),
			})
		end
	end
	hero.set({})
	return hero
end

-- Window -------------------------------------------------------------------------------------------

function Library.createWindow(spec)
	spec = spec or {}
	-- Only one window at a time: a window from an earlier run (this or another hub) is destroyed first,
	-- which also fires its onUnload so that hub cleans up.
	local shared = if typeof(getgenv) == "function" then getgenv() else _G
	local previous = shared.AWMUiActive
	if previous and previous ~= Library and not previous.unloaded then
		pcall(previous.destroy)
	end
	shared.AWMUiActive = Library
	if spec.config then
		Library.folder = `awm/{spec.config}`
	end
	local self = setmetatable({
		tabs = {},
		visible = true,
		order = 0,
		title = spec.title or "Xeta",
		suffix = spec.suffix or "",
		subtitle = spec.subtitle or "",
		logos = {},
		stats = {},
	}, Window)
	Library.window = self
	-- the Christmas one is a sprite sheet (see LOGO_FRAMES); a custom spec.logo is always static
	self.baseLogo = spec.logo or repoImage("xeta.png")
	self.xmasLogo = (not spec.logo and repoImage("xeta-anim.png")) or self.baseLogo

	local parent = Library.parent
		or (if typeof(gethui) == "function" then gethui() else Players.LocalPlayer:WaitForChild("PlayerGui"))
	-- leftovers from runs made before AWMUiActive existed (or whose library errored mid-build)
	for _, child in parent:GetChildren() do
		if child.Name == "AWM" and child:IsA("ScreenGui") then
			child:Destroy()
		end
	end
	self.gui = new("ScreenGui", {
		Name = "AWM",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 999,
	}, parent)

	self.root = frame(self.gui, {
		Name = "Window",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(SIZE.X, SIZE.Y),
		BackgroundColor3 = Theme.window,
		BackgroundTransparency = 0,
		ClipsDescendants = true,
	})
	corner(self.root, 12)
	stroke(self.root, Theme.line)
	local camera = workspace.CurrentCamera
	local viewport = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	new("UIScale", { Scale = math.min(1, (viewport.X - 24) / SIZE.X, (viewport.Y - 24) / SIZE.Y) }, self.root)

	self:buildTitlebar()
	self:buildSidebar()
	self:buildPage()
	self:buildXmas()

	self.overlay = button(self.gui, { Name = "Overlay", Size = UDim2.fromScale(1, 1), ZIndex = 50, Visible = false })
	self.overlay.MouseButton1Down:Connect(guard(function()
		self:closeMenu()
	end))
	self.toasts = frame(self.gui, {
		Name = "Toasts",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -20, 1, -20),
		Size = UDim2.new(0, TOAST_W, 1, -40),
		ZIndex = 40,
	})
	list(self.toasts, Enum.FillDirection.Vertical, 8, Enum.VerticalAlignment.Bottom)
	self:buildLauncher()
	self:buildStats()
	self:bindInput()
	self:setXmas(true)
	Library.watch(self.gui)
	-- Starts minimized (launcher pill showing); spec.minimized = false opens it right away.
	if spec.minimized ~= false then
		self:setVisible(false)
	end
	return self
end

function Window:logo(parent, size, properties)
	properties = properties or {}
	properties.BackgroundTransparency = 1
	properties.Size = UDim2.fromOffset(size, size)
	properties.Image = self.baseLogo or ""
	properties.ScaleType = Enum.ScaleType.Fit
	local image = new("ImageLabel", properties, parent)
	table.insert(self.logos, image)
	return image
end

function Window:brandText()
	return `{self.title}<font color="{hex(Library.accent)}">{self.suffix}</font>`
end

function Window:buildTitlebar()
	local bar = frame(self.root, {
		Name = "Titlebar",
		Size = UDim2.new(1, 0, 0, TITLE_H),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0,
	})
	corner(bar, 12)
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Theme.bar, Theme.panel) }, bar)
	-- squares the bar's bottom corners (only the window's top corners are round)
	frame(bar, { Size = UDim2.new(1, 0, 0, 12), Position = UDim2.new(0, 0, 1, -12), BackgroundColor3 = Theme.panel, BackgroundTransparency = 0 })
	frame(bar, { Size = UDim2.new(1, 0, 0, 1), Position = UDim2.new(0, 0, 1, -1), BackgroundColor3 = Theme.line, BackgroundTransparency = 0 })
	local glow = frame(bar, { Size = UDim2.new(1, 0, 0, 1), Position = UDim2.new(0, 0, 1, -1), BackgroundColor3 = WHITE, BackgroundTransparency = 0 })
	new("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0.45),
			NumberSequenceKeypoint.new(0.7, 0.45),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, glow)
	onAccent(function(color)
		glow.BackgroundColor3 = color
	end)

	self.titleLogo = self:logo(bar, 40, { Position = UDim2.new(0, 10, 0.5, -20), ZIndex = 2 })
	local brand = text(bar, "", 15, Theme.text, "brand", {
		Position = UDim2.fromOffset(if self.baseLogo then 56 else 16, 0),
		Size = UDim2.new(0, 200, 1, 0),
		RichText = true,
	})
	onAccent(function()
		brand.Text = self:brandText()
	end)
	if not self.baseLogo then
		self.titleLogo.Visible = false
	end
	self.brand = brand

	local function windowButton(name, offset, danger, callback)
		local hit = button(bar, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, offset, 0.5, 0),
			Size = UDim2.fromOffset(32, 30),
			BackgroundColor3 = if danger then Theme.close else WHITE,
		})
		corner(hit, 7)
		local glyphLabel = icon(hit, name, 14, Theme.sub, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
		hit.MouseEnter:Connect(guard(function()
			tween(hit, { BackgroundTransparency = if danger then 0 else 0.95 })
			glyphLabel.TextColor3 = if danger then WHITE else Theme.text
		end))
		hit.MouseLeave:Connect(guard(function()
			tween(hit, { BackgroundTransparency = 1 })
			glyphLabel.TextColor3 = Theme.sub
		end))
		hit.Activated:Connect(guard(callback))
		return hit
	end
	windowButton("x", -6, true, function()
		self:confirmUnload()
	end)
	windowButton("minus", -40, false, function()
		self:setVisible(false)
	end)
	local language = {}
	function language.set(value)
		value = if table.find(Library.languages, value) then value else "English"
		Library.flags.__language = value
		Library.setLanguage(value)
	end
	Library.register("__language", language, Library.defaultLanguage())
	local globe
	globe = windowButton("globe-02", -74, false, function()
		self:openMenu(globe, Library.languages, function(option)
			return Library.flags.__language == option
		end, language.set)
	end)

	bar.InputBegan:Connect(guard(function(input)
		if not isPress(input) then
			return
		end
		local start = pointer(input)
		local origin = self.root.Position
		Library.dragging = function(point)
			local delta = point - start
			self.root.Position = origin + UDim2.fromOffset(delta.X, delta.Y)
		end
	end))
end

function Window:buildSidebar()
	local side = frame(self.root, {
		Name = "Sidebar",
		Position = UDim2.fromOffset(0, TITLE_H),
		Size = UDim2.new(0, SIDEBAR_W, 1, -TITLE_H),
	})
	frame(side, { Size = UDim2.new(0, 1, 1, 0), Position = UDim2.new(1, -1, 0, 0), BackgroundColor3 = Theme.line, BackgroundTransparency = 0 })

	local search = frame(side, {
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.new(1, -20, 0, 32),
		BackgroundColor3 = Theme.field,
		BackgroundTransparency = 0,
	})
	corner(search, 8)
	local outline = stroke(search, Theme.line)
	icon(search, "search", 14, Theme.dim, { Position = UDim2.new(0, 10, 0.5, -7) })
	local box = new("TextBox", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(32, 0),
		Size = UDim2.new(1, -64, 1, 0),
		Text = "",
		PlaceholderText = "Search...",
		PlaceholderColor3 = Theme.dim,
		TextColor3 = Theme.text,
		TextSize = 13,
		FontFace = font("regular"),
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
	}, search)
	local enter = text(search, "Enter", 9, Theme.dim, "monobold", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -7, 0.5, 0),
		Size = UDim2.fromOffset(32, 16),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	corner(enter, 4)
	stroke(enter, Theme.line)
	box.Focused:Connect(guard(function()
		outline.Color = Library.accent
	end))
	box.FocusLost:Connect(guard(function(enterPressed)
		outline.Color = Theme.line
		if enterPressed then
			self:search(box.Text)
		end
	end))

	self.nav = new("ScrollingFrame", {
		Name = "Tabs",
		Position = UDim2.fromOffset(0, 46),
		Size = UDim2.new(1, -1, 1, -46),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = Theme.off,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
	}, side)
	pad(self.nav, 8, 8, 0, 8)
	list(self.nav, Enum.FillDirection.Vertical, 2)
end

function Window:buildPage()
	local page = frame(self.root, {
		Name = "Page",
		Position = UDim2.fromOffset(SIDEBAR_W, TITLE_H),
		Size = UDim2.new(1, -SIDEBAR_W, 1, -TITLE_H),
	})
	-- page header (tile, title, description, chip) removed from the design; kept hidden so callers still work
	local head = frame(page, { Name = "Header", Size = UDim2.new(1, 0, 0, HEADER_H), Visible = false })
	frame(head, { Size = UDim2.new(1, 0, 0, 1), Position = UDim2.new(0, 0, 1, -1), BackgroundColor3 = Theme.lineSoft, BackgroundTransparency = 0 })
	local tile = frame(head, {
		Position = UDim2.new(0, 16, 0.5, -17),
		Size = UDim2.fromOffset(34, 34),
		BackgroundTransparency = Theme.soft,
	})
	corner(tile, 9)
	local tileStroke = stroke(tile, Library.accent, 0.75)
	self.headIcon = icon(tile, "", 17, Library.accent, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
	self.headTitle = text(head, "", 15, Theme.text, "bold", { Position = UDim2.fromOffset(62, 11), Size = UDim2.new(1, -220, 0, 19) })
	self.headDesc = text(head, "", 12, Theme.dim, "regular", {
		Position = UDim2.fromOffset(62, 30),
		Size = UDim2.new(1, -220, 0, 16),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local chip = frame(head, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 0),
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.field,
		BackgroundTransparency = 0,
		Visible = false,
	})
	corner(chip)
	stroke(chip, Theme.line)
	pad(chip, 10)
	list(chip, Enum.FillDirection.Horizontal, 6, Enum.VerticalAlignment.Center)
	local chipIcon = icon(chip, "bolt", 12, Library.accent)
	self.chipText = text(chip, "", 12, Theme.sub, "medium", {
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		RichText = true,
		LayoutOrder = 2,
	})
	self.chip = chip
	onAccent(function(color)
		tile.BackgroundColor3 = color
		tileStroke.Color = color
		self.headIcon.TextColor3 = color
		chipIcon.TextColor3 = color
		if self.current then
			self:showChip(self.current)
		end
	end)
	self.pages = frame(page, { Name = "Pages", Size = UDim2.fromScale(1, 1) })
end

function Window:showChip(tab)
	self.chip.Visible = false -- "N / M ativos" chip removed from the design
	self.chipText.Text = `<font color="{hex(Library.accent)}" face="RobotoMono" weight="bold">{tab.on}</font>/ {tab.total} ativos`
end

function Window:nextOrder()
	self.order += 1
	return self.order
end

-- spec: title, icon, group, description. Tabs of one group are listed under its heading.
function Window:addTab(spec)
	if type(spec) == "string" then
		spec = { title = spec }
	end
	local group = spec.group or "Geral"
	if group ~= self.lastGroup then
		self.lastGroup = group
		local heading = frame(self.nav, { Name = group, Size = UDim2.new(1, 0, 0, 32), LayoutOrder = self:nextOrder() })
		local label = text(heading, string.upper(group), 11, Theme.dim, "bold", {
			Position = UDim2.fromOffset(10, 14),
			Size = UDim2.fromOffset(0, 12),
			AutomaticSize = Enum.AutomaticSize.X,
		})
		local rule = frame(heading, { Size = UDim2.new(1, -30, 0, 1), BackgroundColor3 = Theme.lineSoft, BackgroundTransparency = 0 })
		local function place()
			rule.Position = UDim2.fromOffset(18 + label.TextBounds.X, 20)
			rule.Size = UDim2.new(1, -(28 + label.TextBounds.X), 0, 1)
		end
		label:GetPropertyChangedSignal("TextBounds"):Connect(guard(place))
		place()
	end

	local hit = button(self.nav, { Name = spec.title, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = self:nextOrder() })
	corner(hit, 7)
	local active = frame(hit, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0, Visible = false })
	corner(active, 7)
	new("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, Theme.soft),
			NumberSequenceKeypoint.new(0.85, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, active)
	local marker = frame(hit, { Position = UDim2.fromOffset(0, 7), Size = UDim2.new(0, 3, 1, -14), BackgroundTransparency = 0, Visible = false })
	corner(marker, 2)
	local markerGlow = stroke(marker, Library.accent, 0.6, 2)
	local glyphLabel = icon(hit, spec.icon, 16, Theme.sub, { Position = UDim2.new(0, 10, 0.5, -8) })
	local title = text(hit, spec.title or "", 13, Theme.sub, "medium", { Position = UDim2.fromOffset(36, 0), Size = UDim2.new(1, -72, 1, 0) })
	local badge = frame(hit, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(18, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = Theme.soft,
		Visible = false,
	})
	corner(badge, 9)
	pad(badge, 5)
	list(badge, Enum.FillDirection.Horizontal, 0, Enum.VerticalAlignment.Center, Enum.HorizontalAlignment.Center)
	local badgeText = text(badge, "", 10, Library.accent, "monobold", { Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X })

	local page = new("ScrollingFrame", {
		Name = spec.title,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Theme.off,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Visible = false,
	}, self.pages)
	pad(page, 12, 12, 12, 12)
	list(page, Enum.FillDirection.Vertical, 12)
	local function stack(order)
		local holder = frame(page, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order })
		list(holder, Enum.FillDirection.Vertical, 12)
		return holder
	end
	local top = stack(1)
	local columns = frame(page, { Name = "Columns", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 })
	list(columns, Enum.FillDirection.Horizontal, 12)
	local function column(order)
		local holder = frame(columns, { Size = UDim2.new(0.5, -6, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order })
		list(holder, Enum.FillDirection.Vertical, 12)
		return holder
	end
	local tab = setmetatable({
		window = self,
		spec = spec,
		page = page,
		top = top,
		left = column(1),
		right = column(2),
		bottom = stack(3),
		sections = {},
		sectionCount = 0,
		on = 0,
		total = 0,
		hit = hit,
		active = active,
		marker = marker,
		glyph = glyphLabel,
		title = title,
		badge = badge,
		badgeText = badgeText,
	}, Tab)
	onAccent(function(color)
		active.BackgroundColor3 = color
		marker.BackgroundColor3 = color
		markerGlow.Color = color
		badge.BackgroundColor3 = color
		badgeText.TextColor3 = color
		if self.current == tab then
			glyphLabel.TextColor3 = color
		end
	end)
	hit.MouseEnter:Connect(guard(function()
		if self.current ~= tab then
			tween(hit, { BackgroundTransparency = 0.97 })
			title.TextColor3 = Theme.text
		end
	end))
	hit.MouseLeave:Connect(guard(function()
		tween(hit, { BackgroundTransparency = 1 })
		if self.current ~= tab then
			title.TextColor3 = Theme.sub
		end
	end))
	hit.Activated:Connect(guard(function()
		self:selectTab(tab)
	end))
	table.insert(self.tabs, tab)
	if not self.current then
		self:selectTab(tab)
	end
	return tab
end

function Window:selectTab(tab)
	self:closeMenu()
	for _, other in self.tabs do
		local on = other == tab
		other.page.Visible = on
		other.active.Visible = on
		other.marker.Visible = false -- active-tab side bar removed from the design
		other.title.TextColor3 = if on then Theme.text else Theme.sub
		other.glyph.TextColor3 = if on then Library.accent else Theme.sub
		other.hit.BackgroundTransparency = 1
	end
	self.current = tab
	self.headIcon.Text = glyph(tab.spec.icon)
	self.headTitle.Text = tab.spec.title or ""
	self.headDesc.Text = tab.spec.description or ""
	self:showChip(tab)
end

function Window:search(term)
	term = string.lower(string.gsub(term or "", "^%s+", ""))
	if term == "" then
		return
	end
	for _, entry in Library.searchIndex do
		if string.find(string.lower(entry.title), term, 1, true) and entry.row.Parent then
			self:selectTab(entry.tab)
			task.defer(guard(function()
				local page = entry.tab.page
				local offset = entry.row.AbsolutePosition.Y - page.AbsolutePosition.Y + page.CanvasPosition.Y
				page.CanvasPosition = Vector2.new(0, math.max(0, offset - page.AbsoluteSize.Y / 2))
				entry.row.BackgroundColor3 = Library.accent
				entry.row.BackgroundTransparency = Theme.soft
				task.delay(1.4, guard(function()
					tween(entry.row, { BackgroundTransparency = 1 })
				end))
			end))
			return
		end
	end
	Library.notify({ title = "Search", content = "No matches.", icon = "search" })
end

-- Popovers ------------------------------------------------------------------------------------------

-- Places a popover under anchor, right-aligned with it, flipped above when it would leave the screen.
function Window:placePopover(popover, anchor, width, height)
	local origin = self.gui.AbsolutePosition
	local position = anchor.AbsolutePosition - origin
	local x = position.X + anchor.AbsoluteSize.X - width
	local y = position.Y + anchor.AbsoluteSize.Y + 6
	if y + height > self.gui.AbsoluteSize.Y - 8 then
		y = position.Y - height - 6
	end
	popover.Position = UDim2.fromOffset(math.max(8, x), y)
end

function Window:popover(width)
	self:closeMenu()
	self.overlay.Visible = true
	local popover = button(self.overlay, {
		Name = "Popover",
		Size = UDim2.fromOffset(width, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.window,
		BackgroundTransparency = 0,
	})
	corner(popover, 9)
	stroke(popover, Theme.line)
	pad(popover, 4, 4, 4, 4)
	self.menu = popover
	return popover
end

-- Grid picker (modal card): search box, "n / m selected", two-column cards with icon, title, a colored
-- subtitle and a checkbox. Multi select, stays open until closed.
-- cards: option -> { subtitle = string, color = Color3 }; icons: option -> asset id / url / Instance (Model).
local function drawCardIcon(parent, source, size)
	if typeof(source) == "Instance" then
		local viewport = new("ViewportFrame", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 8, 0.5, 0),
			Size = UDim2.fromOffset(size, size),
			Ambient = Color3.fromRGB(190, 190, 190),
			LightColor = WHITE,
		}, parent)
		local copy = source:Clone()
		for _, item in copy:GetDescendants() do
			if item:IsA("LuaSourceContainer") or (item:IsA("BasePart") and (item.Name == "Hitbox" or string.match(item.Name, "^Crack"))) then
				item:Destroy()
			end
		end
		copy.Parent = viewport
		local camera = new("Camera", {}, viewport)
		viewport.CurrentCamera = camera
		local ok, center, extent = pcall(function()
			return copy:GetBoundingBox()
		end)
		if ok then
			local distance = math.max(extent.Magnitude * 0.95, 1)
			camera.CFrame = CFrame.lookAt(center.Position + Vector3.new(1, 0.8, 1).Unit * distance, center.Position)
		end
	elseif source then
		local image = tostring(source)
		new("ImageLabel", {
			BackgroundTransparency = 1,
			Image = if string.match(image, "^%d+$") then "rbxassetid://" .. image else image,
			ScaleType = Enum.ScaleType.Fit,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 8, 0.5, 0),
			Size = UDim2.fromOffset(size, size),
		}, parent)
	end
end

function Window:openGrid(spec, options, isOn, pick, onClose)
	self:closeMenu()
	self.overlay.Visible = true
	self.menuClose = onClose
	local width = math.min(560, self.gui.AbsoluteSize.X - 24)
	local height = math.min(440, self.gui.AbsoluteSize.Y - 24)
	local modal = button(self.overlay, {
		Name = "GridPicker",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(width, height),
		BackgroundColor3 = Theme.window,
		BackgroundTransparency = 0,
	})
	corner(modal, 10)
	stroke(modal, Theme.line)
	pad(modal, 14, 14, 12, 12)
	self.menu = modal

	local title = text(modal, spec.title or "Select", 18, Theme.text, "bold", { Size = UDim2.new(1, -200, 0, 28) })
	local counter = text(modal, "", 13, Theme.sub, "semibold", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -34, 0, 0),
		Size = UDim2.fromOffset(150, 28),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local close = button(modal, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(26, 26),
		BackgroundColor3 = Theme.close,
		BackgroundTransparency = 0,
	})
	corner(close, 6)
	text(close, "X", 13, WHITE, "bold", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
	close.Activated:Connect(guard(function()
		self:closeMenu()
	end))

	local search = fieldBox(modal, {
		Position = UDim2.fromOffset(0, 36),
		Size = UDim2.new(1, 0, 0, 30),
		Text = "",
		PlaceholderText = "Search...",
		PlaceholderColor3 = Theme.dim,
		TextColor3 = Theme.text,
		TextSize = 13,
		FontFace = font("semibold"),
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	pad(search, 10, 10, 0, 0)

	local scroller = new("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 74),
		Size = UDim2.new(1, 0, 1, -74),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = Theme.off,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
	}, modal)
	new("UIGridLayout", {
		CellSize = UDim2.new(0.5, -4, 0, 54),
		CellPadding = UDim2.fromOffset(8, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, scroller)

	local cards = {}
	local function render()
		local on = 0
		for option, card in cards do
			local picked = isOn(option)
			if picked then
				on += 1
			end
			card.mark.BackgroundColor3 = if picked then Theme.good else Theme.off
			card.bar.Visible = picked
			card.stroke.Color = if picked then Theme.good else Theme.line
		end
		counter.Text = ("%d / %d selected"):format(on, #options)
	end
	for index, option in options do
		local info = spec.cards and spec.cards[option] or {}
		local hit = button(scroller, { LayoutOrder = index, BackgroundColor3 = Theme.panel, BackgroundTransparency = 0 })
		corner(hit, 6)
		local border = stroke(hit, Theme.line)
		local bar = frame(hit, { Size = UDim2.new(0, 3, 1, 0), BackgroundColor3 = Theme.good, BackgroundTransparency = 0 })
		drawCardIcon(hit, spec.icons and spec.icons[option], 38)
		text(hit, tostring(option), 15, Theme.text, "bold", {
			Position = UDim2.fromOffset(54, 8),
			Size = UDim2.new(1, -100, 0, 18),
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		text(hit, info.subtitle or "", 12, info.color or Theme.sub, "bold", {
			Position = UDim2.fromOffset(54, 28),
			Size = UDim2.new(1, -100, 0, 16),
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		local mark = frame(hit, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.fromOffset(24, 24),
			BackgroundTransparency = 0,
		})
		corner(mark, 4)
		cards[option] = { hit = hit, mark = mark, bar = bar, stroke = border, search = string.lower(tostring(option) .. " " .. (info.subtitle or "")) }
		hit.Activated:Connect(guard(function()
			pick(option)
			render()
		end))
	end
	search:GetPropertyChangedSignal("Text"):Connect(guard(function()
		local term = string.lower(search.Text)
		for _, card in cards do
			card.hit.Visible = term == "" or string.find(card.search, term, 1, true) ~= nil
		end
	end))
	render()
	return modal
end

-- options: list of strings; isOn(option) -> bool; pick(option); keepOpen for multi select;
-- icons: optional option -> rbxassetid string or asset id, or an Instance (Model) drawn in a ViewportFrame.
-- input: optional { get(option) -> text, set(option, text), placeholder } adds a text box to each row.
function Window:openMenu(anchor, options, isOn, pick, keepOpen, onClose, icons, input)
	local width = math.max(if input then 260 else 160, anchor.AbsoluteSize.X)
	local popover = self:popover(width)
	self.menuClose = onClose
	local height = math.min(#options * 30, 240)
	local scroller = new("ScrollingFrame", {
		Size = UDim2.new(1, 0, 0, height),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = Theme.off,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
	}, popover)
	list(scroller, Enum.FillDirection.Vertical, 2)
	local rows = {}
	local function render()
		for option, parts in rows do
			local on = isOn(option)
			parts.hit.BackgroundColor3 = Library.accent
			parts.hit.BackgroundTransparency = if on then Theme.soft else 1
			parts.label.TextColor3 = if on then Theme.text else Theme.sub
			parts.check.Visible = on
		end
	end
	for index, option in options do
		local hit = button(scroller, { Size = UDim2.new(1, 0, 0, 28), LayoutOrder = index })
		corner(hit, 6)
		local label = text(hit, tostring(option), 13, Theme.sub, "regular", {
			Position = UDim2.fromOffset(8, 0),
			Size = UDim2.new(1, -36, 1, 0),
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		local source = icons and icons[option]
		if typeof(source) == "Instance" then
			-- Model como icone: clone dentro de um ViewportFrame com a camera enquadrando o bounding box.
			-- Hitbox e Crack* sao pecas de gameplay (invisiveis/de dano), ficam de fora.
			local viewport = new("ViewportFrame", {
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, 6, 0.5, 0),
				Size = UDim2.fromOffset(22, 22),
				Ambient = Color3.fromRGB(190, 190, 190),
				LightColor = Color3.fromRGB(255, 255, 255),
			}, hit)
			local copy = source:Clone()
			for _, item in copy:GetDescendants() do
				if item:IsA("LuaSourceContainer") then
					item:Destroy()
				elseif item:IsA("BasePart") and (item.Name == "Hitbox" or string.match(item.Name, "^Crack")) then
					item:Destroy()
				end
			end
			copy.Parent = viewport
			local camera = new("Camera", {}, viewport)
			viewport.CurrentCamera = camera
			local ok, center, size = pcall(function()
				local cf, extent = copy:GetBoundingBox()
				return cf, extent
			end)
			if ok then
				local focus = center.Position
				local distance = math.max(size.Magnitude * 0.95, 1)
				camera.CFrame = CFrame.lookAt(focus + Vector3.new(1, 0.8, 1).Unit * distance, focus)
			end
			label.Position = UDim2.fromOffset(34, 0)
			label.Size = UDim2.new(1, -62, 1, 0)
		end
		local image = typeof(source) ~= "Instance" and source and tostring(source)
		if image then
			new("ImageLabel", {
				BackgroundTransparency = 1,
				Image = if string.match(image, "^%d+$") then "rbxassetid://" .. image else image,
				ScaleType = Enum.ScaleType.Fit,
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, 6, 0.5, 0),
				Size = UDim2.fromOffset(20, 20),
			}, hit)
			label.Position = UDim2.fromOffset(32, 0)
			label.Size = UDim2.new(1, -60, 1, 0)
		end
		local check = icon(hit, "check", 12, Library.accent, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0) })
		if input then
			label.Size -= UDim2.fromOffset(46, 0)
			local box = fieldBox(hit, {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -28, 0.5, 0),
				Size = UDim2.fromOffset(40, 22),
				Text = input.get(option),
				PlaceholderText = input.placeholder or "",
				PlaceholderColor3 = Theme.dim,
				TextColor3 = Theme.text,
				TextSize = 12,
				FontFace = font("mono"),
				ClearTextOnFocus = false,
			})
			-- On every change: closing the menu destroys the box and FocusLost may not run.
			box:GetPropertyChangedSignal("Text"):Connect(guard(function()
				input.set(option, box.Text)
			end))
		end
		rows[option] = { hit = hit, label = label, check = check }
		hit.MouseEnter:Connect(guard(function()
			if not isOn(option) then
				hit.BackgroundColor3 = WHITE
				hit.BackgroundTransparency = 0.97
				label.TextColor3 = Theme.text
			end
		end))
		hit.MouseLeave:Connect(guard(render))
		hit.Activated:Connect(guard(function()
			pick(option)
			if keepOpen then
				render()
			else
				self:closeMenu()
			end
		end))
	end
	if #options == 0 then
		text(scroller, "Nothing here.", 12, Theme.dim, "regular", { Size = UDim2.new(1, 0, 0, 28), TextXAlignment = Enum.TextXAlignment.Center })
		scroller.Size = UDim2.new(1, 0, 0, 28)
		height = 28
	end
	render()
	self:placePopover(popover, anchor, width, height + 8)
end

-- Saturation/value square, hue bar and the accent presets.
function Window:openColor(anchor, color, pick)
	local width = 212
	local popover = self:popover(width)
	popover:FindFirstChildOfClass("UIPadding"):Destroy()
	pad(popover, 8, 8, 8, 8)
	list(popover, Enum.FillDirection.Vertical, 8)
	local hue, saturation, value = color:ToHSV()

	local square = button(popover, { Size = UDim2.new(1, 0, 0, 120), BackgroundTransparency = 0, LayoutOrder = 1 })
	corner(square, 6)
	local whiteLayer = frame(square, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0 })
	corner(whiteLayer, 6)
	new("UIGradient", { Transparency = NumberSequence.new(0, 1) }, whiteLayer)
	local blackLayer = frame(square, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = BLACK, BackgroundTransparency = 0 })
	corner(blackLayer, 6)
	new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0) }, blackLayer)
	local cursor = frame(square, { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(10, 10), ZIndex = 2 })
	corner(cursor)
	stroke(cursor, WHITE, 0, 2)

	local hueBar = button(popover, { Size = UDim2.new(1, 0, 0, 10), BackgroundTransparency = 0, LayoutOrder = 2 })
	corner(hueBar)
	local keypoints = {}
	for step = 0, 6 do
		table.insert(keypoints, ColorSequenceKeypoint.new(step / 6, Color3.fromHSV(step / 6 % 1, 1, 1)))
	end
	new("UIGradient", { Color = ColorSequence.new(keypoints) }, hueBar)
	local hueKnob = frame(hueBar, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(12, 12),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0,
	})
	corner(hueKnob)
	stroke(hueKnob, BLACK, 0.6)

	local presets = frame(popover, { Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 3 })
	list(presets, Enum.FillDirection.Horizontal, 7, Enum.VerticalAlignment.Center)

	local function update(fireIt)
		square.BackgroundColor3 = Color3.fromHSV(hue, 1, 1)
		cursor.Position = UDim2.fromScale(saturation, 1 - value)
		hueKnob.Position = UDim2.fromScale(hue, 0.5)
		if fireIt then
			pick(Color3.fromHSV(hue, saturation, value))
		end
	end
	for index, preset in ACCENT_PRESETS do
		local dot = button(presets, { Size = UDim2.fromOffset(18, 18), BackgroundColor3 = preset, BackgroundTransparency = 0, LayoutOrder = index })
		corner(dot)
		dot.Activated:Connect(guard(function()
			hue, saturation, value = preset:ToHSV()
			update(true)
		end))
	end
	local function drag(object, move)
		object.InputBegan:Connect(guard(function(input)
			if isPress(input) then
				Library.dragging = move
				move(pointer(input))
			end
		end))
	end
	drag(square, function(point)
		saturation = math.clamp((point.X - square.AbsolutePosition.X) / square.AbsoluteSize.X, 0, 1)
		value = 1 - math.clamp((point.Y - square.AbsolutePosition.Y) / square.AbsoluteSize.Y, 0, 1)
		update(true)
	end)
	drag(hueBar, function(point)
		hue = math.clamp((point.X - hueBar.AbsolutePosition.X) / hueBar.AbsoluteSize.X, 0, 0.999)
		update(true)
	end)
	update(false)
	self:placePopover(popover, anchor, width, 190)
end

function Window:closeMenu()
	if self.menu then
		self.menu:Destroy()
		self.menu = nil
	end
	if self.overlay then
		self.overlay.Visible = false
	end
	local onClose = self.menuClose
	self.menuClose = nil
	if onClose then
		onClose()
	end
end

-- Dialog: spec.title, content, icon, buttons = { { title, variant, callback } }.
function Window:dialog(spec)
	local danger = false
	for _, choice in spec.buttons or {} do
		danger = danger or choice.variant == "danger"
	end
	local scrim = button(self.gui, { Name = "Dialog", Size = UDim2.fromScale(1, 1), BackgroundColor3 = BLACK, BackgroundTransparency = 0.47, ZIndex = 60 })
	local box = button(scrim, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(330, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.window,
		BackgroundTransparency = 0,
	})
	corner(box, 11)
	stroke(box, Theme.line)
	pad(box, 16, 16, 16, 16)
	list(box, Enum.FillDirection.Vertical, 6)
	local head = frame(box, { Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 1 })
	local tone = if danger then Theme.bad else Library.accent
	local tile = frame(head, { Size = UDim2.fromOffset(30, 30), BackgroundColor3 = tone, BackgroundTransparency = Theme.soft })
	corner(tile, 8)
	stroke(tile, tone, 0.75)
	icon(tile, spec.icon or (if danger then "power" else "info"), 15, tone, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
	text(head, spec.title or "", 14, Theme.text, "bold", { Position = UDim2.fromOffset(40, 0), Size = UDim2.new(1, -40, 1, 0) })
	local body = frame(box, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 })
	pad(body, 40, 0, 0, 8)
	text(body, spec.content or "", 13, Theme.sub, "regular", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true })
	local actions = frame(box, { Size = UDim2.new(1, 0, 0, 32), LayoutOrder = 3 })
	list(actions, Enum.FillDirection.Horizontal, 8, Enum.VerticalAlignment.Center, Enum.HorizontalAlignment.Right)
	for index, choice in spec.buttons or { { title = "OK" } } do
		local variant = choice.variant or "normal"
		local action = button(actions, {
			Size = UDim2.fromOffset(0, 32),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = Theme.field,
			BackgroundTransparency = 0,
			LayoutOrder = index,
		})
		corner(action, 7)
		local outline = stroke(action, Theme.line)
		pad(action, 14)
		local color = if variant == "danger" then Theme.bad elseif variant == "primary" then WHITE else Theme.text
		text(action, choice.title or "", 13, color, "semibold", { Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X })
		if variant == "primary" then
			action.BackgroundColor3 = WHITE
			outline.Transparency = 1
			new("UIGradient", { Rotation = 90, Color = ColorSequence.new(lighter(Library.accent), Library.accent) }, action)
		end
		local hoverColor = if variant == "danger" then Theme.bad else Library.accent
		action.MouseEnter:Connect(guard(function()
			if variant ~= "primary" then
				outline.Color = hoverColor
			end
		end))
		action.MouseLeave:Connect(guard(function()
			outline.Color = Theme.line
		end))
		action.Activated:Connect(guard(function()
			scrim:Destroy()
			fire(choice.callback)
		end))
	end
	scrim.Activated:Connect(guard(function()
		scrim:Destroy()
	end))
	return scrim
end

function Window:confirmUnload()
	self:dialog({
		title = "Unload hub?",
		content = "Every feature stops and the window is removed.",
		icon = "power",
		buttons = {
			{ title = "Cancel" },
			{ title = "Unload", variant = "danger", callback = Library.destroy },
		},
	})
end

-- Toasts ---------------------------------------------------------------------------------------------

-- spec: title, content, icon, duration (seconds, default 2.6). A string is the title.
function Library.notify(spec)
	if type(spec) == "string" then
		spec = { title = spec }
	end
	local window = Library.window
	if not window or Library.unloaded then
		return
	end
	local duration = spec.duration or 2.6
	window.toastOrder = (window.toastOrder or 0) + 1
	local toasts = {}
	for _, child in window.toasts:GetChildren() do
		if child:IsA("Frame") then
			table.insert(toasts, child)
		end
	end
	if #toasts >= MAX_TOASTS then
		table.sort(toasts, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		toasts[1]:Destroy()
	end
	local toast = frame(window.toasts, {
		Name = "Toast",
		Size = UDim2.fromOffset(TOAST_W, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.panel,
		BackgroundTransparency = 0,
		ClipsDescendants = true,
		LayoutOrder = window.toastOrder,
	})
	corner(toast, 9)
	stroke(toast, Theme.line)
	local inner = frame(toast, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
	pad(inner, 12, 12, 10, 12)
	local tile = frame(inner, { Size = UDim2.fromOffset(28, 28), BackgroundColor3 = Library.accent, BackgroundTransparency = Theme.soft })
	corner(tile, 8)
	stroke(tile, Library.accent, 0.75)
	icon(tile, spec.icon or "info", 14, Library.accent, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
	local words = frame(inner, { Position = UDim2.fromOffset(38, 0), Size = UDim2.new(1, -38, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
	list(words, Enum.FillDirection.Vertical, 1)
	text(words, spec.title or "", 13, Theme.text, "semibold", { Size = UDim2.new(1, 0, 0, 17), TextTruncate = Enum.TextTruncate.AtEnd })
	if spec.content and spec.content ~= "" then
		text(words, spec.content, 12, Theme.sub, "regular", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			TextWrapped = true,
			LayoutOrder = 2,
		})
	end
	local timer = frame(toast, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 2),
		BackgroundColor3 = Library.accent,
		BackgroundTransparency = 0,
	})
	tween(timer, { Size = UDim2.new(0, 0, 0, 2) }, TweenInfo.new(duration, Enum.EasingStyle.Linear))
	task.delay(duration, guard(function()
		if toast.Parent then
			toast:Destroy()
		end
	end))
end

-- Launcher and stats ---------------------------------------------------------------------------------

function Window:buildLauncher()
	local launcher = button(self.gui, {
		Name = "Launcher",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = LAUNCHER_HIDDEN,
		Size = UDim2.fromOffset(0, 46),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.window,
		BackgroundTransparency = 0,
		Visible = false,
	})
	corner(launcher)
	local outline = stroke(launcher, Theme.line)
	pad(launcher, 10, 8)
	list(launcher, Enum.FillDirection.Horizontal, 10, Enum.VerticalAlignment.Center)
	local logo = self:logo(launcher, 36, { LayoutOrder = 1 })
	logo.Visible = self.baseLogo ~= nil
	local names = frame(launcher, { Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 2 })
	list(names, Enum.FillDirection.Vertical, 0, Enum.VerticalAlignment.Center)
	local brand = text(names, "", 13, Theme.text, "brand", { Size = UDim2.fromOffset(0, 15), AutomaticSize = Enum.AutomaticSize.X, RichText = true })
	onAccent(function()
		brand.Text = self:brandText()
	end)
	frame(launcher, { Size = UDim2.fromOffset(1, 22), BackgroundColor3 = Theme.line, BackgroundTransparency = 0, LayoutOrder = 3 })
	local chip = frame(launcher, {
		Size = UDim2.fromOffset(0, 24),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.field,
		BackgroundTransparency = 0,
		LayoutOrder = 4,
	})
	corner(chip)
	stroke(chip, Theme.line)
	pad(chip, 9)
	list(chip, Enum.FillDirection.Horizontal, 5, Enum.VerticalAlignment.Center)
	icon(chip, "keyboard", 12, Theme.sub)
	self.launcherKey = text(chip, "", 11, Theme.sub, "semibold", { Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 2 })
	local open = frame(launcher, {
		Size = UDim2.fromOffset(0, 32),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0,
		LayoutOrder = 5,
	})
	corner(open)
	accentGradient(open, 90)
	pad(open, 14)
	list(open, Enum.FillDirection.Horizontal, 6, Enum.VerticalAlignment.Center)
	text(open, "Open", 12, WHITE, "semibold", { Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X })
	icon(open, "down", 14, WHITE, { LayoutOrder = 2 })
	launcher.MouseEnter:Connect(guard(function()
		outline.Color = Library.accent
	end))
	launcher.MouseLeave:Connect(guard(function()
		outline.Color = Theme.line
	end))
	launcher.Activated:Connect(guard(function()
		self:setVisible(true)
	end))
	self.launcher = launcher
	self:updateLauncher()
end

function Window:menuKey()
	return Library.flags.__menuKey or "RightShift"
end

function Window:updateLauncher()
	if not self.launcherKey then
		return
	end
	local key = self:menuKey()
	self.launcherKey.Text = KEY_SHORT[key] or key
end

-- read() returns text and an optional grade: "good", "fair" or "bad".
function Library.addStat(name, read, iconName)
	local window = Library.window
	if not window then
		return
	end
	if #window.stats > 0 then
		frame(window.statsBar, { Size = UDim2.fromOffset(1, 18), BackgroundColor3 = Theme.lineSoft, BackgroundTransparency = 0, LayoutOrder = #window.stats * 2 })
	end
	local item = frame(window.statsBar, { Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = #window.stats * 2 + 1 })
	pad(item, 10)
	list(item, Enum.FillDirection.Horizontal, 6, Enum.VerticalAlignment.Center)
	icon(item, iconName, 13, Theme.dim)
	text(item, name, 11, Theme.dim, "medium", { Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 2 })
	local value = text(item, "", 12, Theme.text, "mono", { Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 3 })
	table.insert(window.stats, { read = read, value = value })
end

local GRADES = { good = Theme.good, fair = Theme.warn, bad = Theme.bad }

function Window:buildStats()
	local bar = frame(self.gui, {
		Name = "Stats",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = STATS_OPEN,
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.window,
		BackgroundTransparency = 0,
	})
	corner(bar, 9)
	stroke(bar, Theme.line)
	pad(bar, 6)
	list(bar, Enum.FillDirection.Horizontal, 0, Enum.VerticalAlignment.Center)
	self.statsBar = bar
	-- full size from 1280x720 up; below that it shrinks with the screen, down to 60% to stay readable
	local scale = new("UIScale", {}, bar)
	local camera = workspace.CurrentCamera
	if camera then
		local function fit()
			local viewport = camera.ViewportSize
			scale.Scale = math.clamp(math.min(viewport.X / 1280, viewport.Y / 720), 0.6, 1)
		end
		fit()
		connect(camera:GetPropertyChangedSignal("ViewportSize"), fit)
	end

	local frames, fps, last = 0, 0, os.clock()
	connect(RunService.Heartbeat, function()
		frames += 1
		local now = os.clock()
		if now - last >= 1 then
			fps, frames, last = frames, 0, now
		end
	end)
	local started = os.clock()
	Library.addStat("FPS", function()
		return tostring(fps), if fps >= 50 then "good" elseif fps >= 30 then "fair" else "bad"
	end, "gauge")
	Library.addStat("Ping", function()
		local player = Players.LocalPlayer
		local ok, ping = pcall(function()
			return math.round(player:GetNetworkPing() * 1000)
		end)
		if not ok then
			return "-"
		end
		return `{ping}ms`, if ping <= 100 then "good" elseif ping <= 200 then "fair" else "bad"
	end, "wifi")
	Library.addStat("Players", function()
		return `{#Players:GetPlayers()}/{Players.MaxPlayers}`
	end, "users")
	Library.addStat("Time", function()
		local seconds = math.floor(os.clock() - started)
		return string.format("%d:%02d", seconds // 60, seconds % 60)
	end, "clock")
	task.spawn(guard(function()
		while not Library.unloaded do
			if bar.Visible then
				for _, stat in self.stats do
					local ok, content, grade = pcall(stat.read)
					if ok then
						stat.value.Text = tostring(content)
						stat.value.TextColor3 = GRADES[grade] or Theme.text
					end
				end
			end
			task.wait(STATS_INTERVAL)
		end
	end))
end

-- Christmas -----------------------------------------------------------------------------------------

function Window:buildXmas()
	-- ZIndex 0: behind the sidebar, the cards and the title bar, over the window background
	local snow = frame(self.root, { Name = "Snow", Size = UDim2.fromScale(1, 1), ZIndex = 0 })
	local layers = {}
	for _, spec in SNOW_LAYERS do
		local image = repoImage(spec.file)
		if image then
			local label = new("ImageLabel", {
				Name = spec.file,
				BackgroundTransparency = 1,
				-- one spare tile in each direction, so moving it never uncovers an edge
				Size = UDim2.new(1, SNOW_TILE * 2, 1, SNOW_TILE),
				Position = UDim2.fromOffset(-SNOW_TILE, -SNOW_TILE),
				Image = image,
				ScaleType = Enum.ScaleType.Tile,
				TileSize = UDim2.fromOffset(SNOW_TILE, SNOW_TILE),
			}, snow)
			table.insert(layers, { label = label, spec = spec })
		end
	end

	-- string of lights: assets/lights.png from the repo (432x86, transparent), tiled under the titlebar
	local lightsImage = repoImage("lights.png")
	local lights = new("ImageLabel", {
		Name = "Lights",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, TITLE_H - 6),
		Size = UDim2.new(1, 0, 0, 18),
		ZIndex = 11,
		Image = lightsImage or "",
		ScaleType = Enum.ScaleType.Tile,
		TileSize = UDim2.fromOffset(90, 18),
		Visible = lightsImage ~= nil,
	}, self.root)
	if lightsImage then
		tween(lights, { ImageTransparency = 0.3 }, TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true))
	end

	self.snow, self.lights = snow, lights
	-- PreRender: positions are written right before the frame is drawn. Heartbeat runs after it, so the flakes
	-- showed one frame late with an uneven delta, the visible micro stutter.
	local shown
	connect(RunService.PreRender, function()
		if self.animatedLogo then
			local index = math.floor(os.clock() / LOGO_FRAMES.duration) % LOGO_FRAMES.count
			if index ~= shown then
				shown = index
				local cell = Vector2.new(index % LOGO_FRAMES.columns, index // LOGO_FRAMES.columns)
				for _, logo in self.logos do
					logo.ImageRectOffset = cell * LOGO_FRAMES.size
				end
			end
		end
		if not self.xmas or not self.root.Visible then
			return
		end
		local now = os.clock()
		for _, layer in layers do
			local spec = layer.spec
			local fall = math.floor((now * spec.speed) % SNOW_TILE)
			layer.label.Position = UDim2.fromOffset(-SNOW_TILE, fall - SNOW_TILE)
		end
	end)
end

function Window:setXmas(on)
	self.xmas = on
	self.snow.Visible = on
	self.lights.Visible = on and self.lights.Image ~= ""
	self.titleLogo.Rotation = 0
	local image = if on then self.xmasLogo else self.baseLogo
	self.animatedLogo = on and self.xmasLogo ~= self.baseLogo
	local rect = if self.animatedLogo then Vector2.one * LOGO_FRAMES.size else Vector2.zero
	for _, logo in self.logos do
		logo.Image = image or ""
		logo.ImageRectSize = rect
		logo.ImageRectOffset = Vector2.zero
	end
end

-- Visibility and input --------------------------------------------------------------------------------

function Window:setVisible(visible)
	self.visible = visible
	self:closeMenu()
	self.root.Visible = visible
	self:updateLauncher()
	if visible then
		tween(self.launcher, { Position = LAUNCHER_HIDDEN }, SLIDE).Completed:Connect(guard(function()
			if self.visible then
				self.launcher.Visible = false
			end
		end))
	else
		self.launcher.Visible = true
		tween(self.launcher, { Position = LAUNCHER_SHOWN }, SLIDE)
	end
	tween(self.statsBar, { Position = if visible then STATS_OPEN else STATS_MINIMIZED }, SLIDE)
	self:updateBlur()
end

function Window:updateBlur()
	local on = Library.flags.__blur == true and self.visible
	if on and not self.blur then
		self.blur = new("BlurEffect", { Name = "AWMBlur", Size = BLUR_SIZE }, Lighting)
	elseif not on and self.blur then
		self.blur:Destroy()
		self.blur = nil
	end
end

function Window:bindInput()
	connect(UserInputService.InputBegan, function(input, processed)
		if Library.capturing and input.UserInputType == Enum.UserInputType.Keyboard then
			local capture = Library.capturing
			Library.capturing = nil
			capture(input.KeyCode)
			return
		end
		if processed or input.UserInputType ~= Enum.UserInputType.Keyboard or UserInputService:GetFocusedTextBox() then
			return
		end
		local name = input.KeyCode.Name
		if name == self:menuKey() then
			self:setVisible(not self.visible)
			return
		end
		for flag, spec in Library.keybinds do
			if Library.flags[flag] == name then
				fire(spec.callback, name)
			end
		end
	end)
	connect(UserInputService.InputChanged, function(input)
		if Library.dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			Library.dragging(pointer(input))
		end
	end)
	connect(UserInputService.InputEnded, function(input)
		if isPress(input) then
			Library.dragging = nil
		end
	end)
end

-- Settings ------------------------------------------------------------------------------------------

function Library.addSettingsTab(window, group)
	local tab = window:addTab({ title = "Settings", icon = "settings", group = group or "Other", description = "Interface, shortcuts and saved profiles." })
	local interface = tab:addSection("Interface", "sliders", "left")
	interface:addKeybind("__menuKey", {
		title = "Menu key",
		description = "Shows or hides the window.",
		default = "RightShift",
		changed = function()
			window:updateLauncher()
		end,
	})
	local accent = interface:addColor("__accent", { title = "Accent color", default = Library.accent, callback = Library.setAccent })
	interface:addCustom(40, function(holder)
		text(holder, "Presets", 13, Theme.text, "medium", { Size = UDim2.fromScale(0.4, 1) })
		local row = frame(holder, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5), Size = UDim2.fromOffset(0, 18), AutomaticSize = Enum.AutomaticSize.X })
		list(row, Enum.FillDirection.Horizontal, 7, Enum.VerticalAlignment.Center)
		for index, preset in ACCENT_PRESETS do
			local dot = button(row, { Size = UDim2.fromOffset(18, 18), BackgroundColor3 = preset, BackgroundTransparency = 0, LayoutOrder = index })
			corner(dot)
			local ring = stroke(dot, if preset == WHITE then rgb(120, 120, 120) else preset, 1, 2)
			onAccent(function(color)
				ring.Transparency = if color == preset then 0 else 1
			end)
			dot.Activated:Connect(guard(function()
				accent.set(preset)
			end))
		end
	end)
	interface:addSlider("__opacity", {
		title = "Background opacity",
		min = 40,
		max = 100,
		default = 100,
		suffix = "%",
		callback = function(percent)
			window.root.BackgroundTransparency = 1 - percent / 100
		end,
	})
	interface:addToggle("__blur", {
		title = "Blur background",
		description = "Blurs the game while the window is open.",
		callback = function()
			window:updateBlur()
		end,
	})
	interface:addToggle("__stats", {
		title = "Status bar",
		description = "FPS, ping and more on screen.",
		default = true,
		callback = function(on)
			window.statsBar.Visible = on
		end,
	})
	interface:addToggle("__xmas", {
		title = "Christmas theme",
		tag = "new",
		description = "Snow, lights and the animated logo.",
		default = true,
		callback = function(on)
			window:setXmas(on)
		end,
	})

	local profiles = tab:addSection("Profiles", "save", "right")
	profiles:addInput("__profileName", { title = "Profile name", placeholder = "my profile" })
	local function profileName()
		local name = string.gsub(Library.flags.__profileName or "", "[^%w%-_ ]", "")
		return if name ~= "" then name else nil
	end
	profiles:addButton({
		title = "Save profile",
		icon = "save",
		variant = "primary",
		callback = function()
			local name = profileName()
			if not name then
				Library.notify({ title = "Profiles", content = "Type a name first.", icon = "info" })
				return
			end
			Library.saveProfile(name)
			Library.notify({ title = "Profile saved", content = name, icon = "check" })
		end,
	})
	profiles:addButton({
		title = "Load profile",
		icon = "download",
		callback = function()
			local name = profileName()
			if name and Library.loadProfile(name) then
				Library.notify({ title = "Profile loaded", content = name, icon = "check" })
			else
				Library.notify({ title = "Profiles", content = "Profile not found.", icon = "x" })
			end
		end,
	})
	local session = tab:addSection("Session", "power", "right")
	session:addButton({
		title = "Unload hub",
		icon = "power",
		variant = "danger",
		callback = function()
			window:confirmUnload()
		end,
	})
	return tab
end

Library.onUnload = nil

function Library.destroy()
	if Library.unloaded then
		return
	end
	Library.unloaded = true
	for _, connection in Library.connections do
		connection:Disconnect()
	end
	table.clear(Library.connections)
	local window = Library.window
	if window then
		if window.blur then
			window.blur:Destroy()
		end
		window.gui:Destroy()
	end
	fire(Library.onUnload)
end

return Library
