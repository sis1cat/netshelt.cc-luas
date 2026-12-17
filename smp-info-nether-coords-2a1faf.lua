-- SMP Coordinates & Session Bar for NetShelt Ultra (Sandbox-safe)
local enabled  = ui.new_checkbox("LUA", "B", "SMP Info Bar")
local accent   = ui.new_color_picker("LUA", "B", "SMP Bar color", 164, 204, 104, 255)
local elements = ui.new_multiselect("LUA", "B", "SMP Elements", "FPS", "Ping", "Coords", "Nether", "Dimension")

ui.set(enabled, true)
ui.set(elements, { "FPS", "Ping", "Coords", "Nether" })

local pos = database.read("ns_smpbar_pos") or { x = 14, y = 14 }
local dragging, drag_ox, drag_oy = false, 0, 0

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function has_item(list, val)
    if not list then return false end
    for i = 1, #list do
        if list[i] == val then return true end
    end
    return false
end

local function short_dim(dim)
    if not dim then return "WORLD" end
    if string.find(dim, "nether", 1, true) then return "NETHER" end
    if string.find(dim, "end", 1, true) then return "END" end
    if string.find(dim, "overworld", 1, true) then return "OVERWORLD" end
    return string.upper(dim)
end

client.set_event_callback("paint_ui", function()
    if not ui.get(enabled) then return end

    local sel = ui.get(elements)
    local parts = { "NetShelt" }

    if has_item(sel, "FPS") then
        parts[#parts + 1] = string.format("%d FPS", math.floor(globals.fps() or 0))
    end

    if has_item(sel, "Ping") then
        local ms = math.floor(((client.latency() or 0) * 1000) + 0.5)
        parts[#parts + 1] = string.format("%dms", ms)
    end

    local lp = entity.get_local_player()
    local dim = world.get_dimension()
    local dim_name = short_dim(dim)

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
    local sw, sh = renderer.screen_size()

    if ui.is_menu_open() then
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
            database.write("ns_smpbar_pos", pos)
        end
    else
        dragging = false
    end

    local r, g, b, a = ui.get(accent)
    local x, y = pos.x, pos.y

    renderer.rectangle(x, y, w, h, 12, 15, 22, 220)
    renderer.rectangle_outline(x, y, w, h, 180, 198, 224, 38, 1)
    renderer.rectangle(x, y, w, 2, r, g, b, a)
    renderer.text(x + 9, y + 6, 230, 236, 245, 255, "", 0, text)
end)