-- BPS Velocity Graph for NetShelt Ultra (Sandbox-safe)
local enabled = ui.new_checkbox("LUA", "B", "Velocity Graph")
local accent  = ui.new_color_picker("LUA", "B", "Graph color", 101, 194, 237, 255)
local width_s = ui.new_slider("LUA", "B", "Graph width", 140, 320, 210, true, "px", 10)

ui.set(enabled, true)

local pos = database.read("ns_velgraph_pos") or { x = 520, y = 580 }
local dragging, drag_ox, drag_oy = false, 0, 0

local MAX_SAMPLES = 80
local samples = {}
local last_x, last_z = nil, nil
local cur_bps, peak_bps = 0, 0
local peak_decay = 0
local on_ground = true

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

client.set_event_callback("tick", function()
    if not ui.get(enabled) then return end
    local lp = entity.get_local_player()
    if not lp then
        last_x, last_z = nil, nil
        return
    end

    local x, _, z = entity.get_origin(lp)
    on_ground = entity.get_prop(lp, "on_ground") ~= false

    if x and last_x then
        local dx, dz = x - last_x, z - last_z
        local bps = math.sqrt(dx * dx + dz * dz) * 20
        -- Ignore teleports / dimension swaps
        if bps > 60 then bps = cur_bps end
        cur_bps = bps
        if bps >= peak_bps then
            peak_bps = bps
            peak_decay = 60
        elseif peak_decay > 0 then
            peak_decay = peak_decay - 1
        else
            peak_bps = math.max(cur_bps, peak_bps * 0.96)
        end

        samples[#samples + 1] = bps
        if #samples > MAX_SAMPLES then
            table.remove(samples, 1)
        end
    end
    last_x, last_z = x, z
end)

client.set_event_callback("paint_ui", function()
    if not ui.get(enabled) then return end

    local sw, sh = renderer.screen_size()
    local w = ui.get(width_s)
    local h = 64
    local menu_open = ui.is_menu_open()

    if menu_open then
        local mx, my = ui.mouse_position()
        local lmb = client.key_state(0)
        if lmb then
            if not dragging and not ui.is_menu_hovered() and mx >= pos.x and mx <= pos.x + w and my >= pos.y and my <= pos.y + h then
                dragging = true
                drag_ox = mx - pos.x
                drag_oy = my - pos.y
            end
            if dragging then
                pos.x = clamp(math.floor(mx - drag_ox), 4, sw - w - 4)
                pos.y = clamp(math.floor(my - drag_oy), 4, sh - h - 4)
            end
        elseif dragging then
            dragging = false
            database.write("ns_velgraph_pos", pos)
        end
    else
        dragging = false
    end

    local r, g, b, a = ui.get(accent)
    local x, y = pos.x, pos.y

    -- Background
    renderer.rectangle(x, y, w, h, 12, 15, 22, 210)
    renderer.rectangle_outline(x, y, w, h, 180, 198, 224, 38, 1)
    renderer.rectangle(x, y, w, 2, r, g, b, a)

    -- Header stats
    renderer.text(x + 8, y + 7, 230, 236, 245, 255, "b", 0, string.format("%.2f BPS", cur_bps))
    renderer.text(x + w - 8, y + 8, on_ground and 164 or 245, on_ground and 204 or 190, on_ground and 104 or 90, 240, "r-", 0,
        string.format("PEAK %.1f | %s", peak_bps, on_ground and "GND" or "AIR"))

    -- Graph area
    local gx, gy = x + 6, y + 23
    local gw, gh = w - 12, h - 29
    renderer.rectangle(gx, gy, gw, gh, 9, 12, 18, 190)

    local scale_max = math.max(10, peak_bps * 1.15)
    local n = #samples
    if n >= 2 then
        local step = gw / (MAX_SAMPLES - 1)
        local start_x = gx + gw - (n - 1) * step
        for i = 1, n - 1 do
            local x1 = start_x + (i - 1) * step
            local x2 = start_x + i * step
            local y1 = gy + gh - clamp(samples[i] / scale_max, 0, 1) * (gh - 2) - 1
            local y2 = gy + gh - clamp(samples[i + 1] / scale_max, 0, 1) * (gh - 2) - 1
            renderer.line(x1, y1, x2, y2, r, g, b, a, 1.5)
        end
    end
end)