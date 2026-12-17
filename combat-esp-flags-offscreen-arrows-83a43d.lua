-- Combat ESP Flags & Offscreen Arrows for NetShelt Ultra (Sandbox-safe)
local flags_on  = ui.new_checkbox("LUA", "A", "Combat ESP flags")
local arrows_on = ui.new_checkbox("LUA", "A", "Offscreen enemy arrows")
local arrow_col = ui.new_color_picker("LUA", "A", "Arrow color", 235, 106, 106, 220)
local arrow_rad = ui.new_slider("LUA", "A", "Arrow radius", 40, 220, 95, true, "px", 1)
local arrow_sz  = ui.new_slider("LUA", "A", "Arrow size", 6, 18, 10, true, "px", 1)

ui.set(flags_on, true)
ui.set(arrows_on, true)

local function has_substr(str, sub)
    return str and string.find(str, sub, 1, true) ~= nil
end

client.register_esp_flag("MACE", 240, 78, 86, function(ent)
    if not ui.get(flags_on) then return false end
    local item = entity.get_held_item(ent)
    if not has_substr(item, "mace") then return false end
    local on_ground = entity.get_prop(ent, "on_ground")
    return on_ground == false and "MACE!" or "MACE"
end)

client.register_esp_flag("CRYSTAL", 184, 128, 255, function(ent)
    if not ui.get(flags_on) then return false end
    return has_substr(entity.get_held_item(ent), "end_crystal")
end)

client.register_esp_flag("GAP", 245, 200, 66, function(ent)
    if not ui.get(flags_on) then return false end
    return has_substr(entity.get_held_item(ent), "golden_apple")
end)

client.register_esp_flag("LOW", 255, 130, 82, function(ent)
    if not ui.get(flags_on) then return false end
    local hp, _, abs_hp = entity.get_health(ent)
    if not hp then return false end
    return (hp + (abs_hp or 0)) <= 8
end)

client.register_esp_flag("SNEAK", 101, 194, 237, function(ent)
    if not ui.get(flags_on) then return false end
    return entity.get_prop(ent, "sneaking") == true
end)

client.set_event_callback("paint", function()
    if not ui.get(arrows_on) then return end

    local sw, sh = renderer.screen_size()
    local cx, cy = sw * 0.5, sh * 0.5
    local cam_x, _, cam_z = client.camera_position()
    local _, yaw = client.camera_angles()
    if not cam_x or not yaw then return end

    local rad = math.rad(yaw)
    local fx, fz = -math.sin(rad), math.cos(rad)
    local rx, rz = -fz, fx

    local radius = ui.get(arrow_rad)
    local size = ui.get(arrow_sz)
    local r, g, b, a = ui.get(arrow_col)

    local players = entity.get_players(true)
    for i = 1, #players do
        local p = players[i]
        if entity.is_alive(p) then
            local px, py, pz = entity.get_origin(p)
            if px then
                local sx, sy = renderer.world_to_screen(px, py + 1.0, pz)
                local on_screen = sx and sy and sx >= 0 and sx <= sw and sy >= 0 and sy <= sh
                if not on_screen then
                    local dx, dz = px - cam_x, pz - cam_z
                    local fwd = dx * fx + dz * fz
                    local rgt = dx * rx + dz * rz
                    local len = math.sqrt(fwd * fwd + rgt * rgt)
                    if len > 0.001 then
                        local ux, uy = rgt / len, -fwd / len
                        local px_perp, py_perp = -uy, ux

                        local tip_x = cx + ux * (radius + size)
                        local tip_y = cy + uy * (radius + size)
                        local base_x = cx + ux * radius
                        local base_y = cy + uy * radius
                        local half = size * 0.62

                        local x1 = base_x + px_perp * half
                        local y1 = base_y + py_perp * half
                        local x2 = base_x - px_perp * half
                        local y2 = base_y - py_perp * half

                        renderer.triangle(tip_x, tip_y, x1, y1, x2, y2, r, g, b, a)
                    end
                end
            end
        end
    end
end)