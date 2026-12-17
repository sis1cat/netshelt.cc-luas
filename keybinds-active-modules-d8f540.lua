-- Keybinds & Active Modules for NetShelt Ultra (Sandbox-safe)
local enabled = ui.new_checkbox("LUA", "A", "Keybinds HUD")
local accent  = ui.new_color_picker("LUA", "A", "Keybinds color", 164, 204, 104, 255)

ui.set(enabled, true)

local pos = database.read("ns_keybinds_pos") or { x = 14, y = 260 }
local dragging, drag_ox, drag_oy = false, 0, 0

local CANDIDATES = {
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

local watched = {}
for i = 1, #CANDIDATES do
    local c = CANDIDATES[i]
    for j = 1, #c[3] do
        local ok, ref = pcall(ui.reference, c[1], c[2], c[3][j])
        if ok and ref then
            watched[#watched + 1] = { ref = ref, label = c[4], alpha = 0 }
            break
        end
    end
end

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

client.set_event_callback("paint_ui", function()
    if not ui.get(enabled) then return end

    local dt = clamp(globals.frametime() or 0.016, 0.001, 0.1)
    local active_rows = {}

    for i = 1, #watched do
        local item = watched[i]
        local on = ui.is_active(item.ref)
        local target_a = on and 1 or 0
        item.alpha = item.alpha + (target_a - item.alpha) * math.min(1, dt * 14)
        if item.alpha > 0.04 then
            active_rows[#active_rows + 1] = { label = item.label, alpha = item.alpha }
        end
    end

    local menu_open = ui.is_menu_open()
    if #active_rows == 0 and not menu_open then return end

    local rows = (#active_rows > 0) and active_rows or {
        { label = "Aim Assist", alpha = 0.7 },
        { label = "Trigger Bot", alpha = 0.7 },
    }

    local sw, sh = renderer.screen_size()
    local _, hdr_th = renderer.measure_text("-", "KEYBINDS")
    local _, row_th = renderer.measure_text("", "Ag")
    local _, tag_th = renderer.measure_text("-", "[ON]")

    local w = 156
    local header_h = math.max(22, math.floor(hdr_th + 12))
    local row_h = math.max(18, math.floor(row_th + 6))
    local pad_y = 4
    local body_h = #rows * row_h + pad_y * 2
    local total_h = header_h + 2 + body_h

    if menu_open then
        local mx, my = ui.mouse_position()
        local lmb = client.key_state(0)
        if lmb then
            if not dragging and not ui.is_menu_hovered() and mx >= pos.x and mx <= pos.x + w and my >= pos.y and my <= pos.y + total_h then
                dragging = true
                drag_ox = mx - pos.x
                drag_oy = my - pos.y
            end
            if dragging then
                pos.x = clamp(math.floor(mx - drag_ox), 4, sw - w - 4)
                pos.y = clamp(math.floor(my - drag_oy), 4, sh - total_h - 4)
            end
        elseif dragging then
            dragging = false
            database.write("ns_keybinds_pos", pos)
        end
    else
        dragging = false
    end

    local r, g, b, a = ui.get(accent)
    local x, y = pos.x, pos.y

    -- Header (centered vertically below the 2px accent bar)
    renderer.rectangle(x, y, w, header_h, 12, 15, 22, 225)
    renderer.rectangle(x, y, w, 2, r, g, b, a)
    renderer.rectangle_outline(x, y, w, header_h, 180, 198, 224, 38, 1)
    renderer.text(x + w * 0.5, y + 2 + math.floor((header_h - 2 - hdr_th) * 0.5), 230, 236, 245, 255, "c-", 0, "KEYBINDS")

    -- Body
    local by = y + header_h + 2
    renderer.rectangle(x, by, w, body_h, 12, 15, 22, 185)
    renderer.rectangle_outline(x, by, w, body_h, 180, 198, 224, 28, 1)

    for i = 1, #rows do
        local row = rows[i]
        local slot_y = by + pad_y + (i - 1) * row_h
        local ra = math.floor(245 * row.alpha)
        renderer.text(x + 8, slot_y + math.floor((row_h - row_th) * 0.5), 225, 233, 244, ra, "", w - 46, row.label)
        renderer.text(x + w - 8, slot_y + math.floor((row_h - tag_th) * 0.5), r, g, b, ra, "r-", 0, "[ON]")
    end
end)