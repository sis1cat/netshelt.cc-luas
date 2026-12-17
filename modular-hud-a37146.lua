-- Modular HUD Suite (SMP Info, Keybinds, Combat Indicators, Velocity Graph, Target HUD)
-- Adaptive grid snapping + full per-config persistence for positions and settings (LuaJIT 2.1)

-- ============================================================================
-- UI Controls (all controls auto-persist in NetShelt configs)
-- ============================================================================

local ui_enabled   = ui.new_checkbox("LUA", "A", "Modular HUD")
local ui_accent    = ui.new_color_picker("LUA", "A", "HUD accent color", 164, 204, 104, 255)
local ui_elements  = ui.new_multiselect("LUA", "A", "HUD elements",
    "SMP Info", "Keybinds", "Combat Indicators", "Velocity Graph", "Target HUD")
local ui_lock      = ui.new_checkbox("LUA", "A", "Lock positions")
local ui_grid_cols = ui.new_slider("LUA", "A", "Grid density", 0, 160, 64, true, "", 8)

-- Per-element settings (LUA -> B, dynamically shown when element is selected)
local ui_smp_items    = ui.new_multiselect("LUA", "B", "SMP elements",
    "FPS", "Ping", "Coords", "Nether", "Dimension")
local ui_ind_style    = ui.new_combobox("LUA", "B", "Indicator style", "Cards", "Classic HvH")
local ui_ind_tracked  = ui.new_multiselect("LUA", "B", "Tracked indicators",
    "Fake lag", "Timer", "Fast break", "Entity boost", "Wind charge", "Auto totem")
local ui_ind_inactive = ui.new_checkbox("LUA", "B", "Show inactive indicators")
local ui_vel_width    = ui.new_slider("LUA", "B", "Graph width", 140, 320, 210, true, "px", 10)
local ui_tgt_range    = ui.new_slider("LUA", "B", "Target range", 4, 32, 16, true, "m", 1)

ui.set(ui_enabled, true)
ui.set(ui_elements, { "SMP Info", "Keybinds", "Combat Indicators", "Velocity Graph", "Target HUD" })
ui.set(ui_smp_items, { "FPS", "Ping", "Coords", "Nether" })
ui.set(ui_ind_tracked, { "Fake lag", "Timer", "Fast break", "Entity boost", "Wind charge", "Auto totem" })

-- ============================================================================
-- Helpers & Resolution-Independent Config-Bound Positions (0..10000)
-- ============================================================================

local POS_RES = 10000

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function round(v)
    return math.floor(v + 0.5)
end

local function lerp(a, b, t)
    return a + (b - a) * clamp(t, 0, 1)
end

local function has_item(list, val)
    if type(list) ~= "table" then return false end
    for i = 1, #list do
        if list[i] == val then return true end
    end
    return false
end

-- Default normalized positions (0..10000 of available screen span)
local DEFAULT_NORM_POS = {
    smp       = { x = 156,  y = 278  }, -- top-left
    keybinds  = { x = 156,  y = 2778 }, -- mid-left
    ind_cards = { x = 156,  y = 5000 }, -- lower-left
    ind_hvh   = { x = 156,  y = 6667 }, -- bottom-left
    velgraph  = { x = 5000, y = 8056 }, -- bottom-center
    targethud = { x = 5000, y = 6111 }, -- lower-center
}

local pos_refs = {}
local POS_ORDER = { "smp", "keybinds", "ind_cards", "ind_hvh", "velgraph", "targethud" }
for i = 1, #POS_ORDER do
    local k = POS_ORDER[i]
    local def = DEFAULT_NORM_POS[k]
    local rx = ui.new_slider("LUA", "B", "hud_pos_" .. k .. "_x", 0, POS_RES, def.x, false, "", 1)
    local ry = ui.new_slider("LUA", "B", "hud_pos_" .. k .. "_y", 0, POS_RES, def.y, false, "", 1)
    ui.set_visible(rx, false)
    ui.set_visible(ry, false)
    pos_refs[k] = { x = rx, y = ry }
end

local ui_reset_btn = ui.new_button("LUA", "A", "Reset HUD positions", function()
    for i = 1, #POS_ORDER do
        local k = POS_ORDER[i]
        local def = DEFAULT_NORM_POS[k]
        ui.set(pos_refs[k].x, def.x)
        ui.set(pos_refs[k].y, def.y)
    end
    client.log("HUD positions reset to defaults.")
end)

-- Dynamic UI visibility
local function sync_visibility()
    local master = ui.get(ui_enabled)
    local sel = ui.get(ui_elements) or {}
    ui.set_visible(ui_elements, master)
    ui.set_visible(ui_lock, master)
    ui.set_visible(ui_grid_cols, master)
    ui.set_visible(ui_reset_btn, master)

    local show_smp = master and has_item(sel, "SMP Info")
    local show_ind = master and has_item(sel, "Combat Indicators")
    local show_vel = master and has_item(sel, "Velocity Graph")
    local show_tgt = master and has_item(sel, "Target HUD")

    ui.set_visible(ui_smp_items, show_smp)
    ui.set_visible(ui_ind_style, show_ind)
    ui.set_visible(ui_ind_tracked, show_ind)
    ui.set_visible(ui_ind_inactive, show_ind)
    ui.set_visible(ui_vel_width, show_vel)
    ui.set_visible(ui_tgt_range, show_tgt)
end

ui.set_callback(ui_enabled, sync_visibility)
ui.set_callback(ui_elements, sync_visibility)
sync_visibility()

-- ============================================================================
-- Adaptive Grid & Single-Widget Drag Manager (edge-triggered, overlap-safe)
-- ============================================================================

local drag_id = nil
local drag_ox, drag_oy = 0, 0
local prev_lmb = false
local frame_lmb = false
local frame_just_pressed = false
local frame_mx, frame_my = 0, 0
local frame_can_drag = false
local frame_menu_hovered = false
local frame_claimed = false

local function get_grid_dims(sw, sh)
    local cols = math.floor(ui.get(ui_grid_cols) or 0)
    if cols <= 0 then return 0, 0 end
    local rows = math.max(1, round(cols * (sh / math.max(1, sw))))
    return cols, rows
end

local function draw_adaptive_grid(sw, sh, ar, ag, ab)
    local cols, rows = get_grid_dims(sw, sh)
    if cols <= 0 then return end

    local cell_x = sw / cols
    local cell_y = sh / rows
    local half_col = math.floor(cols * 0.5)
    local half_row = math.floor(rows * 0.5)
    local major_step = (cols >= 96) and 8 or 4

    for c = 1, cols - 1 do
        local gx = round(c * cell_x)
        if c == half_col then
            renderer.rectangle(gx, 0, 1, sh, ar, ag, ab, 75)
        elseif c % major_step == 0 then
            renderer.rectangle(gx, 0, 1, sh, 180, 198, 224, 26)
        else
            renderer.rectangle(gx, 0, 1, sh, 180, 198, 224, 10)
        end
    end

    for r = 1, rows - 1 do
        local gy = round(r * cell_y)
        if r == half_row then
            renderer.rectangle(0, gy, sw, 1, ar, ag, ab, 75)
        elseif r % major_step == 0 then
            renderer.rectangle(0, gy, sw, 1, 180, 198, 224, 26)
        else
            renderer.rectangle(0, gy, sw, 1, 180, 198, 224, 10)
        end
    end
end

local function begin_drag_frame(menu_open, locked)
    local lmb = client.key_state(0) == true
    frame_just_pressed = lmb and not prev_lmb
    frame_lmb = lmb
    frame_mx, frame_my = ui.mouse_position()
    frame_menu_hovered = ui.is_menu_hovered()
    frame_can_drag = menu_open and (not locked)
    frame_claimed = false

    if not frame_can_drag or not lmb then
        drag_id = nil
    end

    prev_lmb = lmb
end

local function resolve_widget_pos(id, w, h, sw, sh)
    local refs = pos_refs[id]
    local nx = clamp(ui.get(refs.x) or 0, 0, POS_RES)
    local ny = clamp(ui.get(refs.y) or 0, 0, POS_RES)

    local pad = 4
    local span_x = math.max(1, sw - w - pad * 2)
    local span_y = math.max(1, sh - h - pad * 2)

    local px = clamp(pad + round((nx / POS_RES) * span_x), pad, pad + span_x)
    local py = clamp(pad + round((ny / POS_RES) * span_y), pad, pad + span_y)

    local hovered = frame_can_drag and not frame_menu_hovered
        and frame_mx >= px and frame_mx <= px + w
        and frame_my >= py and frame_my <= py + h

    if frame_can_drag then
        if drag_id == id and frame_lmb then
            local raw_x = frame_mx - drag_ox
            local raw_y = frame_my - drag_oy
            local cols, rows = get_grid_dims(sw, sh)
            local snapped_x, snapped_y = raw_x, raw_y
            if cols > 0 then
                local cell_x = sw / cols
                local cell_y = sh / rows
                snapped_x = round(raw_x / cell_x) * cell_x
                snapped_y = round(raw_y / cell_y) * cell_y
            end

            px = clamp(round(snapped_x), pad, pad + span_x)
            py = clamp(round(snapped_y), pad, pad + span_y)

            local new_nx = clamp(round(((px - pad) / span_x) * POS_RES), 0, POS_RES)
            local new_ny = clamp(round(((py - pad) / span_y) * POS_RES), 0, POS_RES)
            ui.set(refs.x, new_nx)
            ui.set(refs.y, new_ny)
        elseif drag_id == nil and not frame_claimed and frame_just_pressed and hovered then
            drag_id = id
            drag_ox = frame_mx - px
            drag_oy = frame_my - py
            frame_claimed = true
        end
    end

    local is_dragging = (drag_id == id)
    return px, py, hovered, is_dragging
end

local function draw_drag_highlight(x, y, w, h, r, g, b, hovered, is_dragging)
    if is_dragging then
        renderer.rectangle_outline(x - 1, y - 1, w + 2, h + 2, r, g, b, 215, 1)
    elseif hovered and drag_id == nil then
        renderer.rectangle_outline(x - 1, y - 1, w + 2, h + 2, 230, 236, 245, 95, 1)
    end
end

-- ============================================================================
-- 1. Keybinds State
-- ============================================================================

local KB_CANDIDATES = {
    { "RAGE",     "Aimbot",      { "Enabled", "Rage" },                  "Rage" },
    { "LEGIT",    "Aim assist",  { "Enabled", "Aim assist" },            "Aim Assist" },
    { "LEGIT",    "Trigger bot", { "Enabled", "Trigger bot" },           "Trigger Bot" },
    { "LEGIT",    "Combat swap", { "Enabled", "Combat swap" },           "Combat Swap" },
    { "LEGIT",    "Auto totem",  { "Enabled", "Auto totem" },            "Auto Totem" },
    { "MOVEMENT", "Player",      { "Scaffold" },                         "Scaffold" },
    { "MOVEMENT", "Player",      { "Keep speed", "KeepSpeed" },          "Keep Speed" },
    { "MOVEMENT", "Player",      { "Auto clutch", "AutoClutch" },        "Auto Clutch" },
    { "MOVEMENT", "Exploits",    { "Fake lag", "FakeLag" },              "Fake Lag" },
    { "MOVEMENT", "Exploits",    { "Timer" },                            "Timer" },
    { "MOVEMENT", "Exploits",    { "Glide" },                            "Glide" },
    { "MOVEMENT", "Exploits",    { "Client-side movement" },             "Client Move" },
    { "VISUALS",  "Other ESP",   { "Block ESP", "Storage & Block ESP" }, "Block ESP" },
}

local kb_watched = {}
for i = 1, #KB_CANDIDATES do
    local c = KB_CANDIDATES[i]
    for j = 1, #c[3] do
        local ok, ref = pcall(ui.reference, c[1], c[2], c[3][j])
        if ok and ref then
            kb_watched[#kb_watched + 1] = { ref = ref, label = c[4], alpha = 0 }
            break
        end
    end
end

-- ============================================================================
-- 2. Combat & Movement Indicators State
-- ============================================================================

local IND_MODULES = {
    { key = "fakelag",     opt = "Fake lag",     label = "Fake lag",     tag = "FL" },
    { key = "timer",       opt = "Timer",        label = "Timer",        tag = "TM" },
    { key = "fastbreak",   opt = "Fast break",   label = "Fast break",   tag = "FB" },
    { key = "entityboost", opt = "Entity boost", label = "Entity boost", tag = "EB" },
    { key = "windcharge",  opt = "Wind charge",  label = "Wind charge",  tag = "WC" },
    { key = "autototem",   opt = "Auto totem",   label = "Auto totem",   tag = "TT" },
}

local ind_smooth = {}

local function build_ind_item(def, st, ar, ag, ab)
    local key = def.key
    local r, g, b = ar, ag, ab
    local badge = "RDY"
    local charge = clamp(st.charge or 0, 0, 1)

    if key == "fakelag" then
        local cur = math.floor(st.value or 0)
        local mx  = math.max(1, math.floor(st.max or 1))
        local cd  = math.floor(st.cooldown or 0)
        if cd > 0 then
            badge = string.format("CD %dt", cd)
            r, g, b = 235, 106, 106
        elseif cur > 0 then
            badge = string.format("%d/%dt (%d)", cur, mx, math.floor(st.extra or 0))
            r, g, b = 245, 200, 66
        else
            badge = "0/" .. mx .. "t"
        end
    elseif key == "timer" then
        local mult = st.value or 1.0
        if st.mode == "GrimAC" then
            if mult > 1.02 then
                badge = string.format("%.2fx", mult)
            elseif charge >= 0.95 then
                badge = "CHARGED"
            else
                badge = string.format("%d%%", math.floor(charge * 100 + 0.5))
                r, g, b = 245, 200, 66
            end
        else
            badge = string.format("%.2fx", mult)
        end
    elseif key == "fastbreak" then
        if st.mode == "GrimAC" then
            local pct = math.floor(charge * 100 + 0.5)
            badge = pct .. "%"
            if charge < 0.25 then
                r, g, b = 235, 106, 106
            elseif charge < 0.65 then
                r, g, b = 245, 200, 66
            end
        else
            badge = "VANILLA"
        end
    elseif key == "entityboost" then
        if st.active then
            local cnt = math.floor(st.extra or 1)
            badge = string.format("+%.3f (%d)", st.value or 0, cnt)
        else
            badge = "IDLE"
            r, g, b = 147, 161, 184
        end
    elseif key == "windcharge" then
        local cd = math.floor(st.cooldown or 0)
        if st.mode == "No item" then
            badge = "NO ITEM"
            r, g, b = 235, 106, 106
        elseif st.active then
            badge = "THROW"
            r, g, b = 245, 200, 66
        elseif cd > 0 then
            badge = string.format("%.1fs", cd * 0.05)
            r, g, b = 235, 106, 106
        else
            badge = "READY"
        end
    elseif key == "autototem" then
        local cnt = math.floor(st.value or 0)
        local offhand = (st.extra or 0) > 0.5
        if st.mode == "Swapping" then
            badge = "SWAP"
            r, g, b = 245, 200, 66
        elseif cnt == 0 then
            badge = "EMPTY"
            r, g, b = 235, 106, 106
        elseif offhand then
            badge = string.format("ON (%d)", cnt)
        else
            badge = string.format("RDY (%d)", cnt)
            r, g, b = 180, 198, 224
        end
    end

    return {
        key = key,
        label = def.label,
        tag = def.tag,
        badge = badge,
        charge = charge,
        r = r, g = g, b = b,
        enabled = st.enabled,
    }
end

local function build_ind_preview(ar, ag, ab)
    return {
        { key = "fakelag",    label = "Fake lag",    tag = "FL", badge = "2/3t (4)", charge = 0.66, r = 245, g = 200, b = 66 },
        { key = "timer",      label = "Timer",       tag = "TM", badge = "1.45x",    charge = 0.85, r = ar,  g = ag,  b = ab },
        { key = "windcharge", label = "Wind charge", tag = "WC", badge = "READY",    charge = 1.00, r = ar,  g = ag,  b = ab },
        { key = "autototem",  label = "Auto totem",  tag = "TT", badge = "ON (3)",   charge = 1.00, r = ar,  g = ag,  b = ab },
    }
end

-- ============================================================================
-- 3. Velocity Graph State
-- ============================================================================

local MAX_SAMPLES = 80
local vel_samples = {}
local vel_last_x, vel_last_z = nil, nil
local vel_cur_bps, vel_peak_bps = 0, 0
local vel_peak_decay = 0
local vel_on_ground = true

client.set_event_callback("tick", function()
    if not ui.get(ui_enabled) then return end
    if not has_item(ui.get(ui_elements), "Velocity Graph") then return end

    local lp = entity.get_local_player()
    if not lp then
        vel_last_x, vel_last_z = nil, nil
        return
    end

    local x, _, z = entity.get_origin(lp)
    vel_on_ground = entity.get_prop(lp, "on_ground") ~= false

    if x and vel_last_x then
        local dx, dz = x - vel_last_x, z - vel_last_z
        local bps = math.sqrt(dx * dx + dz * dz) * 20
        if bps > 60 then bps = vel_cur_bps end
        vel_cur_bps = bps
        if bps >= vel_peak_bps then
            vel_peak_bps = bps
            vel_peak_decay = 60
        elseif vel_peak_decay > 0 then
            vel_peak_decay = vel_peak_decay - 1
        else
            vel_peak_bps = math.max(vel_cur_bps, vel_peak_bps * 0.96)
        end

        vel_samples[#vel_samples + 1] = bps
        if #vel_samples > MAX_SAMPLES then
            table.remove(vel_samples, 1)
        end
    end
    vel_last_x, vel_last_z = x, z
end)

-- ============================================================================
-- 4. Target HUD State
-- ============================================================================

local tgt_smooth_hp = 20
local tgt_last_id = nil

local function find_target(range)
    local players = entity.get_players(true)
    local best, best_d = nil, range
    for i = 1, #players do
        local p = players[i]
        if entity.is_alive(p) then
            local d = entity.get_distance(p)
            if d and d <= best_d then
                best_d = d
                best = p
            end
        end
    end
    return best, best_d
end

-- ============================================================================
-- 5. SMP Info Helper
-- ============================================================================

local function short_dim(dim)
    if not dim then return "WORLD" end
    if string.find(dim, "nether", 1, true) then return "NETHER" end
    if string.find(dim, "end", 1, true) then return "END" end
    if string.find(dim, "overworld", 1, true) then return "OVERWORLD" end
    return string.upper(dim)
end

-- ============================================================================
-- Renderers for Each HUD Widget
-- ============================================================================

local function render_smp_info(sw, sh, ar, ag, ab, aa)
    local sel = ui.get(ui_smp_items)
    local parts = { "NetShelt" }

    if has_item(sel, "FPS") then
        parts[#parts + 1] = string.format("%d FPS", math.floor(globals.fps() or 0))
    end
    if has_item(sel, "Ping") then
        local ms = math.floor(((client.latency() or 0) * 1000) + 0.5)
        parts[#parts + 1] = string.format("%dms", ms)
    end

    local lp = entity.get_local_player()
    local dim_name = short_dim(world.get_dimension())

    if lp then
        local px, py, pz = entity.get_origin(lp)
        if px then
            local ix, iy, iz = math.floor(px), math.floor(py), math.floor(pz)
            if has_item(sel, "Coords") then
                parts[#parts + 1] = string.format("%d, %d, %d", ix, iy, iz)
            end
            if has_item(sel, "Nether") then
                if dim_name == "OVERWORLD" then
                    parts[#parts + 1] = string.format("N: %d, %d", math.floor(px / 8), math.floor(pz / 8))
                elseif dim_name == "NETHER" then
                    parts[#parts + 1] = string.format("OW: %d, %d", math.floor(px * 8), math.floor(pz * 8))
                end
            end
        end
    end

    if has_item(sel, "Dimension") then
        parts[#parts + 1] = dim_name
    end

    local text = table.concat(parts, "  |  ")
    local tw, th = renderer.measure_text("", text)
    local w = math.floor(tw + 18)
    local h = math.floor(th + 12)

    local x, y, hov, drg = resolve_widget_pos("smp", w, h, sw, sh)
    renderer.rectangle(x, y, w, h, 12, 15, 22, 220)
    renderer.rectangle_outline(x, y, w, h, 180, 198, 224, 38, 1)
    renderer.rectangle(x, y, w, 2, ar, ag, ab, aa)
    renderer.text(x + 9, y + 6, 230, 236, 245, 255, "", 0, text)
    draw_drag_highlight(x, y, w, h, ar, ag, ab, hov, drg)
end

local function render_keybinds(sw, sh, dt, menu_open, ar, ag, ab, aa)
    local active_rows = {}
    for i = 1, #kb_watched do
        local item = kb_watched[i]
        local on = ui.is_active(item.ref)
        local target_a = on and 1 or 0
        item.alpha = item.alpha + (target_a - item.alpha) * math.min(1, dt * 14)
        if item.alpha > 0.04 then
            active_rows[#active_rows + 1] = { label = item.label, alpha = item.alpha }
        end
    end

    if #active_rows == 0 and not menu_open then return end

    local rows = (#active_rows > 0) and active_rows or {
        { label = "Aim Assist", alpha = 0.7 },
        { label = "Trigger Bot", alpha = 0.7 },
    }

    local _, hdr_th = renderer.measure_text("-", "KEYBINDS")
    local _, row_th = renderer.measure_text("", "Ag")
    local _, tag_th = renderer.measure_text("-", "[ON]")

    local w = 156
    local header_h = math.max(22, math.floor(hdr_th + 12))
    local row_h = math.max(18, math.floor(row_th + 6))
    local pad_y = 4
    local body_h = #rows * row_h + pad_y * 2
    local total_h = header_h + 2 + body_h

    local x, y, hov, drg = resolve_widget_pos("keybinds", w, total_h, sw, sh)

    renderer.rectangle(x, y, w, header_h, 12, 15, 22, 225)
    renderer.rectangle(x, y, w, 2, ar, ag, ab, aa)
    renderer.rectangle_outline(x, y, w, header_h, 180, 198, 224, 38, 1)
    renderer.text(x + w * 0.5, y + 2 + math.floor((header_h - 2 - hdr_th) * 0.5), 230, 236, 245, 255, "c-", 0, "KEYBINDS")

    local by = y + header_h + 2
    renderer.rectangle(x, by, w, body_h, 12, 15, 22, 185)
    renderer.rectangle_outline(x, by, w, body_h, 180, 198, 224, 28, 1)

    for i = 1, #rows do
        local row = rows[i]
        local slot_y = by + pad_y + (i - 1) * row_h
        local ra = math.floor(245 * row.alpha)
        renderer.text(x + 8, slot_y + math.floor((row_h - row_th) * 0.5), 225, 233, 244, ra, "", w - 46, row.label)
        renderer.text(x + w - 8, slot_y + math.floor((row_h - tag_th) * 0.5), ar, ag, ab, ra, "r-", 0, "[ON]")
    end

    draw_drag_highlight(x, y, w, total_h, ar, ag, ab, hov, drg)
end

local function render_indicators(sw, sh, dt, menu_open, ar, ag, ab, aa)
    if type(client.get_module_state) ~= "function" then return end

    local selected = ui.get(ui_ind_tracked) or {}
    local include_off = ui.get(ui_ind_inactive)

    local items = {}
    for i = 1, #IND_MODULES do
        local def = IND_MODULES[i]
        if has_item(selected, def.opt) then
            local st = client.get_module_state(def.key)
            if st and (st.enabled or (include_off and st.can_activate)) then
                items[#items + 1] = build_ind_item(def, st, ar, ag, ab)
            end
        end
    end

    if #items == 0 then
        if menu_open then
            items = build_ind_preview(ar, ag, ab)
        else
            return
        end
    end

    for i = 1, #items do
        local it = items[i]
        local prev = ind_smooth[it.key]
        if prev == nil then prev = it.charge end
        prev = lerp(prev, it.charge, dt * 14)
        ind_smooth[it.key] = prev
        it.smooth_charge = prev
    end

    local style = ui.get(ui_ind_style)
    if style == "Cards" then
        local _, hdr_th = renderer.measure_text("b-", "INDICATORS")
        local _, cnt_th = renderer.measure_text("-", "0")
        local _, row_th = renderer.measure_text("-", "Ag")

        local w = 178
        local header_h = math.max(20, math.floor(hdr_th + 10))
        local bar_gap = 3
        local bar_h = 4
        local row_gap = 8
        local item_h = math.ceil(row_th) + bar_gap + bar_h
        local pad_y = 7
        local h = header_h + 1 + pad_y + (#items * item_h) + ((#items - 1) * row_gap) + pad_y

        local x, y, hov, drg = resolve_widget_pos("ind_cards", w, h, sw, sh)

        renderer.rectangle(x, y, w, h, 12, 15, 22, 220)
        renderer.rectangle_outline(x, y, w, h, 180, 198, 224, 42, 1)
        renderer.rectangle(x, y, w, 2, ar, ag, ab, aa)

        local hdr_y = y + 2 + math.floor((header_h - 2 - hdr_th) * 0.5)
        local cnt_y = y + 2 + math.floor((header_h - 2 - cnt_th) * 0.5)
        renderer.text(x + 8, hdr_y, 230, 236, 245, 255, "b-", 0, "INDICATORS")
        renderer.text(x + w - 8, cnt_y, 147, 161, 184, 220, "r-", 0, tostring(#items))
        renderer.rectangle(x + 6, y + header_h, w - 12, 1, 180, 198, 224, 26)

        local ry = y + header_h + 1 + pad_y
        local bar_w = w - 16
        for i = 1, #items do
            local it = items[i]
            renderer.text(x + 8, ry, 230, 236, 245, 245, "-", 96, it.label)
            renderer.text(x + w - 8, ry, it.r, it.g, it.b, 255, "r-", 0, it.badge)

            local by = ry + math.ceil(row_th) + bar_gap
            renderer.rectangle(x + 8, by, bar_w, bar_h, 24, 30, 42, 235)
            local fw = math.floor(bar_w * clamp(it.smooth_charge, 0, 1))
            if fw > 0 then
                renderer.gradient(x + 8, by, fw, bar_h,
                    it.r, it.g, it.b, 235,
                    math.min(255, it.r + 28), math.min(255, it.g + 28), math.min(255, it.b + 28), 235,
                    true)
            end
            ry = ry + item_h + row_gap
        end

        draw_drag_highlight(x, y, w, h, ar, ag, ab, hov, drg)
    else
        local _, tag_th = renderer.measure_text("+", "FL")
        local _, badge_th = renderer.measure_text("-", "RDY")
        local row_h = math.max(24, math.ceil(tag_th) + 8)
        local step = row_h + 4
        local w = 136
        local h = #items * step - 4

        local x, y, hov, drg = resolve_widget_pos("ind_hvh", w, h, sw, sh)

        for i = 1, #items do
            local it = items[i]
            local iy = y + (i - 1) * step

            renderer.gradient(x, iy, w, row_h, 12, 15, 22, 185, 12, 15, 22, 0, true)
            renderer.rectangle(x, iy, 2, row_h, it.r, it.g, it.b, 245)

            local tag_y = iy + math.floor((row_h - tag_th) * 0.5)
            renderer.text(x + 8, tag_y, it.r, it.g, it.b, 255, "+", 0, it.tag)
            local tag_w = renderer.measure_text("+", it.tag)

            local cx = x + 8 + tag_w + 11
            local cy = iy + math.floor(row_h * 0.5)
            renderer.circle_outline(cx, cy, 24, 30, 42, 200, 6.5, 0, 1.0, 2.0)
            if it.smooth_charge > 0.02 then
                renderer.circle_outline(cx, cy, it.r, it.g, it.b, 245, 6.5, -90, clamp(it.smooth_charge, 0, 1), 2.0)
            end

            local badge_y = iy + math.floor((row_h - badge_th) * 0.5)
            renderer.text(cx + 12, badge_y, 220, 228, 240, 235, "-", 0, it.badge)
        end

        draw_drag_highlight(x, y, w, h, ar, ag, ab, hov, drg)
    end
end

local function render_velocity_graph(sw, sh, ar, ag, ab, aa)
    local w = ui.get(ui_vel_width)
    local h = 64

    local x, y, hov, drg = resolve_widget_pos("velgraph", w, h, sw, sh)

    renderer.rectangle(x, y, w, h, 12, 15, 22, 210)
    renderer.rectangle_outline(x, y, w, h, 180, 198, 224, 38, 1)
    renderer.rectangle(x, y, w, 2, ar, ag, ab, aa)

    renderer.text(x + 8, y + 7, 230, 236, 245, 255, "b", 0, string.format("%.2f BPS", vel_cur_bps))
    renderer.text(x + w - 8, y + 8,
        vel_on_ground and 164 or 245, vel_on_ground and 204 or 190, vel_on_ground and 104 or 90, 240,
        "r-", 0, string.format("PEAK %.1f | %s", vel_peak_bps, vel_on_ground and "GND" or "AIR"))

    local gx, gy = x + 6, y + 23
    local gw, gh = w - 12, h - 29
    renderer.rectangle(gx, gy, gw, gh, 9, 12, 18, 190)

    local scale_max = math.max(10, vel_peak_bps * 1.15)
    local n = #vel_samples
    if n >= 2 then
        local step = gw / (MAX_SAMPLES - 1)
        local start_x = gx + gw - (n - 1) * step
        for i = 1, n - 1 do
            local x1 = start_x + (i - 1) * step
            local x2 = start_x + i * step
            local y1 = gy + gh - clamp(vel_samples[i] / scale_max, 0, 1) * (gh - 2) - 1
            local y2 = gy + gh - clamp(vel_samples[i + 1] / scale_max, 0, 1) * (gh - 2) - 1
            renderer.line(x1, y1, x2, y2, ar, ag, ab, aa, 1.5)
        end
    end

    draw_drag_highlight(x, y, w, h, ar, ag, ab, hov, drg)
end

local function render_target_hud(sw, sh, dt, menu_open, ar, ag, ab, aa)
    local w, h = 204, 54
    local target, dist = find_target(ui.get(ui_tgt_range))
    local preview = (not target) and menu_open
    if not target and not preview then
        tgt_last_id = nil
        return
    end

    local x, y, hov, drg = resolve_widget_pos("targethud", w, h, sw, sh)

    local lp = entity.get_local_player()
    local head_ent, name, hp, max_hp, abs_hp, armor
    if preview then
        head_ent = lp
        name, hp, max_hp, abs_hp, armor, dist = "TargetPreview", 14.5, 20, 4, 16, 4.2
    else
        head_ent = target
        name = entity.get_player_name(target) or "Player"
        hp, max_hp, abs_hp = entity.get_health(target)
        hp = hp or 0
        max_hp = (max_hp and max_hp > 0) and max_hp or 20
        abs_hp = abs_hp or 0
        armor = entity.get_armor(target) or 0
    end

    if target ~= tgt_last_id then
        tgt_smooth_hp = hp
        tgt_last_id = target
    else
        tgt_smooth_hp = tgt_smooth_hp + (hp - tgt_smooth_hp) * math.min(1, dt * 12)
    end

    local status_txt, sr, sg, sb = "EVEN", 180, 195, 215
    if lp and not preview then
        local lhp, _, labs = entity.get_health(lp)
        local my_total = (lhp or 0) + (labs or 0)
        local their_total = hp + abs_hp
        if my_total > their_total + 1 then
            status_txt, sr, sg, sb = "WIN", 164, 204, 104
        elseif my_total + 1 < their_total then
            status_txt, sr, sg, sb = "LOSE", 235, 106, 106
        end
    elseif preview then
        status_txt, sr, sg, sb = "WIN", 164, 204, 104
    end

    renderer.rectangle(x, y, w, h, 12, 15, 22, 220)
    renderer.rectangle_outline(x, y, w, h, 180, 198, 224, 42, 1)
    renderer.rectangle(x, y, w, 2, ar, ag, ab, aa)

    local head_sz = 32
    local bx, by_box = x + 10, y + 12
    renderer.rectangle(bx, by_box, head_sz, head_sz, 20, 25, 36, 220)
    if not (head_ent and renderer.player_head(head_ent, bx, by_box, head_sz, 255)) then
        local _, nth = renderer.measure_text("-", "?")
        renderer.text(bx + head_sz * 0.5, by_box + math.floor((head_sz - nth) * 0.5), 147, 161, 184, 180, "c-", 0, "?")
    end
    renderer.rectangle_outline(bx, by_box, head_sz, head_sz, 180, 198, 224, 35, 1)

    local tx = bx + head_sz + 9
    local bar_w = w - (tx - x) - 10

    renderer.text(tx, y + 9, 230, 236, 245, 255, "b", bar_w - 34, name)
    renderer.text(x + w - 10, y + 11, sr, sg, sb, 255, "r-", 0, status_txt)

    local hp_str = abs_hp > 0
        and string.format("%.1f+%.0f HP | %d ARM | %.1fm", hp, abs_hp, armor, dist or 0)
        or string.format("%.1f HP | %d ARM | %.1fm", hp, armor, dist or 0)
    renderer.text(tx, y + 25, 147, 161, 184, 235, "-", bar_w, hp_str)

    local by = y + 38
    renderer.rectangle(tx, by, bar_w, 7, 24, 30, 42, 235)
    local hp_frac = clamp(tgt_smooth_hp / max_hp, 0, 1)
    if hp_frac > 0 then
        local fill_w = math.floor(bar_w * hp_frac)
        renderer.gradient(tx, by, fill_w, 7, ar, ag, ab, 240,
            math.min(255, ar + 28), math.min(255, ag + 28), math.min(255, ab + 28), 240, true)
    end
    if abs_hp > 0 then
        local abs_frac = clamp(abs_hp / max_hp, 0, 1)
        renderer.rectangle(tx, by, math.floor(bar_w * abs_frac), 2, 245, 200, 66, 240)
    end

    draw_drag_highlight(x, y, w, h, ar, ag, ab, hov, drg)
end

-- ============================================================================
-- Main Paint Loop (paint_ui)
-- ============================================================================

client.set_event_callback("paint_ui", function()
    if not ui.get(ui_enabled) then return end
    local menu_open = ui.is_menu_open()
    if not menu_open and ((client.is_screen_open and client.is_screen_open()) or (client.is_in_game and not client.is_in_game())) then
        drag_id = nil
        prev_lmb = false
        return
    end

    local sel = ui.get(ui_elements) or {}
    if #sel == 0 then return end

    local sw, sh = renderer.screen_size()
    local dt = clamp(globals.frametime() or 0.016, 0.001, 0.1)
    local locked = ui.get(ui_lock)
    local ar, ag, ab, aa = ui.get(ui_accent)

    begin_drag_frame(menu_open, locked)

    -- Show adaptive alignment grid while actively dragging a HUD widget
    if drag_id ~= nil then
        draw_adaptive_grid(sw, sh, ar, ag, ab)
    end

    if has_item(sel, "SMP Info") then
        render_smp_info(sw, sh, ar, ag, ab, aa)
    end
    if has_item(sel, "Keybinds") then
        render_keybinds(sw, sh, dt, menu_open, ar, ag, ab, aa)
    end
    if has_item(sel, "Combat Indicators") then
        render_indicators(sw, sh, dt, menu_open, ar, ag, ab, aa)
    end
    if has_item(sel, "Velocity Graph") then
        render_velocity_graph(sw, sh, ar, ag, ab, aa)
    end
    if has_item(sel, "Target HUD") then
        render_target_hud(sw, sh, dt, menu_open, ar, ag, ab, aa)
    end
end)

client.set_event_callback("config_post_load", function()
    sync_visibility()
end)
