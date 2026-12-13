-- Hyprland-Hauptconfig: Monitore, Tastenkuerzel-Anbindung der Shell und
-- rice.lua mit allen Einstellungen (Aussehen, Regeln, Autostart, Keybinds).

local home = os.getenv("HOME")

-- ~/.local/bin (dynamic-island, theme-set) fuer alles, was
-- Hyprland startet. Arch/EndeavourOS nehmen den Ordner nicht von selbst in
-- den PATH, und Hyprland bekommt beim Start aus dem Display-Manager keine
-- Shell-rc zu sehen; ohne das finden Autostart und Keybinds die CLI nicht.
local localBin = home .. "/.local/bin"
local path     = os.getenv("PATH") or "/usr/local/bin:/usr/bin"
if not (":" .. path .. ":"):find(":" .. localBin .. ":", 1, true) then
    hl.env("PATH", localBin .. ":" .. path)
end

--------------------------------------------------------------------------------
-- Monitore
--------------------------------------------------------------------------------
-- Stehen pro Rechner in monitors.lua (git-ignoriert, Vorlage monitors.example.lua);
-- ohne die Datei: bevorzugte Aufloesung, Workspace-Gruppen automatisch.
package.loaded["monitor-setup"] = nil
local monitors = require("monitor-setup")
monitors.apply()
if monitors.error then
    hl.on("hyprland.start", function()
        hl.exec_cmd("notify-send -u critical 'Hyprland: monitors.lua kaputt' "
            .. "'Nehme die Standard-Monitore. ./install.sh --monitors legt sie neu an.'")
    end)
end

-- systemd graphical session (Portale, deckhand.service & andere User-Services);
-- ohne das startet nichts mit WantedBy=graphical-session.target.
hl.on("hyprland.start", function()
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE HYPRLAND_INSTANCE_SIGNATURE && systemctl --user start hyprland-session.target")
end)

--------------------------------------------------------------------------------
-- Klickbare Tastenkuerzel-Uebersicht der Shell (dynamic-island, SUPER + K)
--------------------------------------------------------------------------------
-- Binds mit Beschreibung ("Gruppe|Text") legen ueber bind_described ihre
-- Aktion unter genau dieser Beschreibung ab; ein Klick in der Uebersicht
-- loest sie aus:  hyprctl eval 'run_keybind([==[Gruppe|Text]==])'
-- Global, weil `hyprctl eval` im selben Lua-Zustand laeuft wie diese Config.
-- Bei jedem Reload neu angelegt, damit keine Aktionen alter Binds bleiben.
keybind_actions = {}

-- Aenderungen aus den Einstellungen (Taste neu belegt, abgeschaltet,
-- Zusatztasten) und Binds,
-- die die Shell selbst mitbringt (Plugins, eigene Kuerzel), schreibt die
-- Shell nach keybindFile (modules/services/hypr/Keybinds.qml). sync_keybinds()
-- wendet die Datei an – beim Laden der Config und live per
--   hyprctl eval 'sync_keybinds()'
local keybindFile = home .. "/.local/state/dynamic-island/keybinds.lua"
-- Beschriebene Binds der Config: { ref, keys, action, opts, handle, current,
-- src, line } – ref = "Gruppe|Text@<modmask>:<taste>" der urspruenglichen
-- Belegung, src/line = wo der Bind in der Config steht
described_binds = {}
-- Was sync_keybinds() selbst gebunden hat (wird bei jedem Sync ersetzt)
shell_binds = {}
-- Woher die Einstellungen der Shell wissen, was ein Bind tut: je Zeile
-- "<ref>\t<datei>\t<zeile>" (die Shell liest dort den Aufruf nach)
local keybindInfoFile = home .. "/.local/state/dynamic-island/keybinds-origin.tsv"

local function bind_ref(description, handle)
    if handle.key == "" then
        return description .. "@" .. handle.modmask .. ":code:" .. handle.keycode
    end
    return description .. "@" .. handle.modmask .. ":" .. string.lower(handle.key)
end

-- Datei und Zeile des Aufrufers von bind_described (Ebene 3: bind_origin ->
-- bind_described -> Config)
local function bind_origin()
    local info = debug and debug.getinfo and debug.getinfo(3, "Sl")
    if info and type(info.source) == "string" and info.source:sub(1, 1) == "@" then
        return info.source:sub(2), info.currentline
    end
    return "", 0
end

function bind_described(keys, action, opts)
    local handle = hl.bind(keys, action, opts)
    if opts and opts.description then
        keybind_actions[opts.description] = action
        if handle then
            local src, line = bind_origin()
            described_binds[#described_binds + 1] = {
                ref = bind_ref(opts.description, handle),
                keys = keys, action = action, opts = opts,
                handle = handle, current = keys,
                src = src, line = line,
            }
        end
    end
    return handle
end

local function write_keybind_origins()
    local tmp = keybindInfoFile .. ".tmp"
    local f = io.open(tmp, "w")
    if not f then
        return
    end
    for _, b in ipairs(described_binds) do
        f:write(b.ref, "\t", b.src or "", "\t", tostring(b.line or 0), "\n")
    end
    f:close()
    os.rename(tmp, keybindInfoFile)
end

function sync_keybinds()
    local ok, data = pcall(dofile, keybindFile)
    if not ok or type(data) ~= "table" then
        data = {}
    end
    local overrides = data.overrides or {}

    -- Binds der Shell zuerst weg: liegen beim remove() zwei Binds auf
    -- derselben Taste (Config-Bind zurueckgelegt, Shell-Bind noch da),
    -- crasht Hyprland 0.56 beim naechsten hl.bind auf diese Taste (SEGV in
    -- CLuaKeybind::push, 02.11.2026: Farbschema weg von CTRL+SUPER+SHIFT+T,
    -- OCR drauf, zurueck, wieder drauf)
    for _, s in ipairs(shell_binds) do
        pcall(s.handle.remove, s.handle)
        -- Zusatztasten teilen die Aktion mit dem Config-Bind: die bleibt
        if not s.extra then
            keybind_actions[s.description] = nil
        end
    end
    shell_binds = {}

    -- Binds der Config: neu belegen bzw. an/aus
    for _, b in ipairs(described_binds) do
        local o = overrides[b.ref] or {}
        local keys = o.keys or b.keys
        if keys ~= b.current then
            b.handle:remove()
            local okBind, handle = pcall(hl.bind, keys, b.action, b.opts)
            if not okBind or not handle then
                -- Unbrauchbare Taste: bei der alten bleiben
                keys = b.keys
                handle = hl.bind(keys, b.action, b.opts)
            end
            b.handle, b.current = handle, keys
        end
        b.handle:set_enabled(not o.disabled)
    end

    -- Zusatztasten fuer Binds der Config: dieselbe Aktion und dieselben
    -- Optionen (auch die Beschreibung, so landen sie in derselben Zeile der
    -- Uebersicht) auf einer weiteren Kombination
    local byRef = {}
    for _, b in ipairs(described_binds) do
        byRef[b.ref] = b
    end
    for _, e in ipairs(data.extra or {}) do
        local b = byRef[e.of]
        if b and type(e.keys) == "string" then
            local okBind, handle = pcall(hl.bind, e.keys, b.action, b.opts)
            if okBind and handle then
                if e.disabled then
                    handle:set_enabled(false)
                end
                shell_binds[#shell_binds + 1] = { handle = handle, description = b.opts.description, extra = true }
            end
        end
    end
    for _, s in ipairs(data.binds or {}) do
        local action = hl.dsp.exec_cmd(s.exec)
        local opts = {
            description = s.description,
            release = s.release or nil,
            repeating = s.repeating or nil,
            locked = s.locked or nil,
        }
        local okBind, handle = pcall(hl.bind, s.keys, action, opts)
        if okBind and handle then
            if s.disabled then
                handle:set_enabled(false)
            end
            keybind_actions[s.description] = action
            shell_binds[#shell_binds + 1] = { handle = handle, description = s.description }
        end
    end
end

-- Taste aufnehmen: solange die Shell eine neue Kombination abfragt,
-- steht Hyprland in einer Submap ohne eigene Binds – sonst loeste SUPER+Q
-- das Terminal aus, statt bei der Shell anzukommen. Notbremse falls die
-- Shell haengt: CTRL+SUPER+ALT+Escape oder nach 20 s von selbst zurueck.
hl.define_submap("keybind-capture", function()
    hl.bind("CTRL + SUPER + ALT + Escape", hl.dsp.submap("reset"))
end)

local captureGeneration = 0

function keybind_capture(on)
    captureGeneration = captureGeneration + 1
    local generation = captureGeneration
    if on then
        hl.dispatch(hl.dsp.submap("keybind-capture"))
        hl.timer(function()
            if generation == captureGeneration and hl.get_current_submap() == "keybind-capture" then
                hl.dispatch(hl.dsp.submap("reset"))
            end
        end, { timeout = 20000, type = "oneshot" })
    elseif hl.get_current_submap() == "keybind-capture" then
        hl.dispatch(hl.dsp.submap("reset"))
    end
end

function run_keybind(id)
    local action = keybind_actions[id]
    if type(action) == "function" then
        return action()
    elseif action then
        return hl.dispatch(action)
    end
end

-- Bei `hyprctl reload` laeuft diese Datei erneut, `require` wuerde die Module aber
-- aus dem Cache nehmen und nichts mehr setzen. Darum vorher gezielt entladen.
package.loaded["rice"] = nil
package.loaded["scheme.current"] = nil

local ok, err = pcall(require, "rice")
if ok then
    -- Aenderungen aus den Einstellungen + Plugin-Binds (nach allen Binds)
    sync_keybinds()
    write_keybind_origins()
else
    local msg = "Hyprland: rice.lua fehlerhaft: " .. tostring(err)
    io.stderr:write(msg .. "\n")
    hl.exec_cmd("hyprctl notify -1 10000 'rgb(ff4444)' " .. string.format("%q", msg))
    -- Notnagel, damit man auch ohne rice.lua an ein Terminal und wieder heraus
    -- kommt. Nach dem Fix reicht `hyprctl reload`.
    hl.bind("SUPER + Q", hl.dsp.exec_cmd("kitty || foot || konsole || xterm"))
    hl.bind("CTRL + ALT + Delete", hl.dsp.exit())
end
