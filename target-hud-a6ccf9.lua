-- Target HUD for NetShelt Ultra (Sandbox-safe)
local enabled   = ui.new_checkbox("LUA", "A", "Target HUD")
local accent    = ui.new_color_picker("LUA", "A", "Target HUD color", 164, 204, 104, 255)
local max_range = ui.new_slider("LUA", "A", "Target range", 4, 32, 16, true, "m", 1)

ui.set(enabled, true)

local pos = database.read("ns_targethud_pos") or { x = 520, y = 420 }
local dragging, drag_ox, drag_oy = false, 0, 0
local smooth_hp = 20
local last_id = nil

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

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

client.set_event_callback("paint_ui", function()
    if not ui.get(enabled) then return end

    local sw, sh = renderer.screen_size()
    local w, h = 204, 54
    local menu_open = ui.is_menu_open()

    local target, dist = find_target(ui.get(max_range))
    local preview = (not target) and menu_open
    if not target and not preview then
        last_id = nil
        return
    end

    if menu_open then
        local mx, my = ui.mouse_position()
        local lmb = client.key_state(0)
        if lmb then
            if not dragging and not ui.is_menu_hovered()
                    and mx >= pos.x and mx <= pos.x + w and my >= pos.y and my <= pos.y + h then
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
            database.write("ns_targethud_pos", pos)
        end
    else
        dragging = false
    end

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

    if target ~= last_id then
        smooth_hp = hp
        last_id = target
    else
        local dt = clamp(globals.frametime() or 0.016, 0.001, 0.1)
        smooth_hp = smooth_hp + (hp - smooth_hp) * math.min(1, dt * 12)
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

    local r, g, b, a = ui.get(accent)
    local x, y = pos.x, pos.y

    renderer.rectangle(x, y, w, h, 12, 15, 22, 220)
    renderer.rectangle_outline(x, y, w, h, 180, 198, 224, 42, 1)
    renderer.rectangle(x, y, w, 2, r, g, b, a)

    -- 32x32 power-of-two skin head box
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
    local hp_frac = clamp(smooth_hp / max_hp, 0, 1)
    if hp_frac > 0 then
        local fill_w = math.floor(bar_w * hp_frac)
        renderer.gradient(tx, by, fill_w, 7, r, g, b, 240, math.min(255, r + 28), math.min(255, g + 28), math.min(255, b + 28), 240, true)
    end
    if abs_hp > 0 then
        local abs_frac = clamp(abs_hp / max_hp, 0, 1)
        renderer.rectangle(tx, by, math.floor(bar_w * abs_frac), 2, 245, 200, 66, 240)
    end
end)