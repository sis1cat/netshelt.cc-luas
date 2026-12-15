script.set_unique_id("netshelt:solus_ui")

local r_rect       = renderer.rectangle
local r_grad       = renderer.gradient
local r_circle_out = renderer.circle_outline
local r_text       = renderer.text
local r_measure    = renderer.measure_text

local math_floor, math_ceil, math_max, math_min, math_abs =
    math.floor, math.ceil, math.max, math.min, math.abs

-- ============================================================================
-- Helpers
-- ============================================================================

local function clamp(v, lo, hi)
    if lo > hi then lo, hi = hi, lo end
    return math_min(math_max(v, lo), hi)
end

local function round(v)
    return math_floor(v + 0.5)
end

local function lerp(a, b, speed)
    local dt = clamp(globals.frametime() * (speed or 0.08) * 175.0, 0.01, 1.0)
    local res = (b - a) * dt + a
    if math_abs(b - res) < 0.05 then return b end
    return res
end

local function hsv_to_rgb(h, s, v)
    local i = math_floor(h * 6)
    local f = h * 6 - i
    local p = v * (1 - s)
    local q = v * (1 - f * s)
    local t = v * (1 - (1 - f) * s)
    i = i % 6
    local r, g, b
    if i == 0 then r, g, b = v, t, p
    elseif i == 1 then r, g, b = q, v, p
    elseif i == 2 then r, g, b = p, v, t
    elseif i == 3 then r, g, b = p, q, v
    elseif i == 4 then r, g, b = t, p, v
    else r, g, b = v, p, q end
    return r * 255, g * 255, b * 255
end

local function perf_color(ms)
    local t = clamp(ms / 24.0, 0.0, 1.0)
    if t < 0.5 then
        local k = t * 2.0
        return round(124 + (228 - 124) * k), round(195 + (169 - 195) * k), round(13 + (16 - 13) * k)
    else
        local k = (t - 0.5) * 2.0
        return round(228 + (255 - 228) * k), round(169 * (1.0 - k)), round(16 * (1.0 - k))
    end
end

-- ============================================================================
-- Solus Drawing Primitives
-- ============================================================================

local function draw_rounded_rect(x, y, w, h, radius, r, g, b, a)
    a = clamp(a, 0, 255)
    if a <= 0 or w <= 0 or h <= 0 then return end
    local rad = math_floor(clamp(radius, 0, math_min(w, h) / 2))
    if rad <= 0 then
        r_rect(round(x), round(y), round(w), round(h), r, g, b, a)
        return
    end
    r_rect(round(x), round(y + rad), round(w), round(h - rad * 2), r, g, b, a)
    for i = 0, rad - 1 do
        local dy = rad - i - 0.5
        local dx = math_floor(rad - math.sqrt(math_max(0, rad * rad - dy * dy)) + 0.5)
        local span = round(w - dx * 2)
        if span > 0 then
            r_rect(round(x + dx), round(y + i), span, 1, r, g, b, a)
            r_rect(round(x + dx), round(y + h - 1 - i), span, 1, r, g, b, a)
        end
    end
end

local function draw_rounded_ring(x, y, w, h, radius, r, g, b, a)
    a = clamp(a, 0, 255)
    if a < 1 or w <= 0 or h <= 0 then return end
    local rad = math_floor(clamp(radius, 0, math_min(w, h) / 2))
    if rad <= 0 then
        r_rect(round(x), round(y), round(w), 1, r, g, b, a)
        r_rect(round(x), round(y + h - 1), round(w), 1, r, g, b, a)
        r_rect(round(x), round(y + 1), 1, round(h - 2), r, g, b, a)
        r_rect(round(x + w - 1), round(y + 1), 1, round(h - 2), r, g, b, a)
        return
    end
    local top_w = round(w - rad * 2)
    local side_h = round(h - rad * 2)
    if top_w > 0 then
        r_rect(round(x + rad), round(y), top_w, 1, r, g, b, a)
        r_rect(round(x + rad), round(y + h - 1), top_w, 1, r, g, b, a)
    end
    if side_h > 0 then
        r_rect(round(x), round(y + rad), 1, side_h, r, g, b, a)
        r_rect(round(x + w - 1), round(y + rad), 1, side_h, r, g, b, a)
    end
    r_circle_out(x + rad, y + rad, r, g, b, a, rad, 180, 0.25, 1)
    r_circle_out(x + w - rad, y + rad, r, g, b, a, rad, 270, 0.25, 1)
    r_circle_out(x + w - rad, y + h - rad, r, g, b, a, rad, 0, 0.25, 1)
    r_circle_out(x + rad, y + h - rad, r, g, b, a, rad, 90, 0.25, 1)
end

local function draw_glow(x, y, w, h, rounding, r, g, b, glow_alpha, sc)
    if glow_alpha <= 1 then return end
    local passes = math_max(6, round(8 * (sc or 1.0)))
    for k = 1, passes do
        local factor = 1.0 - (k - 1) / passes
        local a = (glow_alpha * factor) / 3.0
        if a >= 0.5 then
            draw_rounded_ring(x - k, y - k, w + k * 2, h + k * 2, rounding + k, r, g, b, a)
        end
    end
end

local function draw_top_outline(x, y, w, h, rounding, r, g, b, a, thickness)
    a = clamp(a, 0, 255)
    if a <= 0 or thickness <= 0 then return end
    local rad = math_floor(clamp(rounding, 0, math_min(w, h) / 2))
    if rad <= 0 then
        r_rect(round(x), round(y - thickness), round(w), round(thickness), r, g, b, a)
        return
    end
    local half_h = math_min(math_ceil(h / 2), h - rad * 2)
    r_circle_out(x + rad, y + rad, r, g, b, a, rad + thickness, 180, 0.25, thickness)
    r_circle_out(x + w - rad, y + rad, r, g, b, a, rad + thickness, 270, 0.25, thickness)
    r_rect(round(x + rad), round(y - thickness), round(w - rad * 2), round(thickness), r, g, b, a)
    if half_h > 0 then
        r_grad(round(x + w), round(y + rad), round(thickness), round(half_h), r, g, b, a, r, g, b, 0, false)
        r_grad(round(x - thickness), round(y + rad), round(thickness), round(half_h), r, g, b, a, r, g, b, 0, false)
    end
end

local function draw_left_outline(x, y, w, h, rounding, r, g, b, a, thickness, solid_mode)
    a = clamp(a, 0, 255)
    if a <= 0 or thickness <= 0 then return end
    local rad = math_floor(clamp(rounding, 0, math_min(w, h) / 2))
    if rad <= 0 then
        if solid_mode then
            r_rect(round(x - thickness), round(y), round(thickness), round(h), r, g, b, a)
        else
            r_grad(round(x - thickness), round(y), round(thickness), round(h / 2), r, g, b, 0, r, g, b, a, false)
            r_grad(round(x - thickness), round(y + h / 2), round(thickness), round(h / 2), r, g, b, a, r, g, b, 0, false)
        end
        return
    end
    local half_w = math_min(math_ceil(h / 2), w - rad * 2)
    r_circle_out(x + rad, y + rad, r, g, b, a, rad + thickness, 180, 0.25, thickness)
    r_circle_out(x + rad, y + h - rad, r, g, b, a, rad + thickness, 90, 0.25, thickness)
    r_rect(round(x - thickness), round(y + rad), round(thickness), round(h - rad * 2), r, g, b, a)
    if half_w > 0 then
        r_grad(round(x + rad), round(y - thickness), round(half_w), round(thickness), r, g, b, a, r, g, b, 0, true)
        r_grad(round(x + rad), round(y + h), round(half_w), round(thickness), r, g, b, a, r, g, b, 0, true)
    end
end

-- ============================================================================
-- Draggable Window Helper (persisted via database)
-- ============================================================================

local saved_pos = database.read("solus_ui_positions")
if type(saved_pos) ~= "table" then saved_pos = {} end

local function make_draggable(id, default_rx, default_ry)
    local sw, sh = client.screen_size()
    local pos = saved_pos[id]
    local px = (type(pos) == "table" and tonumber(pos.x)) or math_floor(sw * default_rx)
    local py = (type(pos) == "table" and tonumber(pos.y)) or math_floor(sh * default_ry)

    local dragging = false
    local off_x, off_y = 0, 0
    local prev_down = false

    return {
        get = function()
            return px, py
        end,
        update = function(w, h)
            local cw, ch = client.screen_size()
            local mx, my = ui.mouse_position()
            local down = client.key_state(0) == true
            local open = ui.is_menu_open()

            if open then
                if down and not prev_down then
                    if mx >= px and mx <= px + w and my >= py and my <= py + h then
                        dragging = true
                        off_x = mx - px
                        off_y = my - py
                    end
                elseif not down then
                    if dragging then
                        dragging = false
                        saved_pos[id] = { x = px, y = py }
                        database.write("solus_ui_positions", saved_pos)
                    end
                end

                if dragging then
                    px = round(clamp(mx - off_x, 0, math_max(0, cw - w)))
                    py = round(clamp(my - off_y, 0, math_max(0, ch - h)))
                end
            else
                dragging = false
            end

            px = round(clamp(px, 0, math_max(0, cw - w)))
            py = round(clamp(py, 0, math_max(0, ch - h)))

            prev_down = down
            return px, py
        end
    }
end

-- ============================================================================
-- Menu Controls (LUA -> A & B)
-- ============================================================================

local ui_watermark   = ui.new_checkbox("LUA", "A", "Solus Watermark")
local ui_keybinds    = ui.new_checkbox("LUA", "A", "Solus Keybinds")
local ui_perf        = ui.new_checkbox("LUA", "A", "Solus Performance")
local ui_palette     = ui.new_combobox("LUA", "A", "Solus Palette", "Solid", "Rainbow")
local ui_color       = ui.new_color_picker("LUA", "A", "Solus Accent", 142, 165, 229, 175)
local ui_rb_freq     = ui.new_slider("LUA", "A", "Rainbow frequency", 1, 100, 12, true, "%", 1)
local ui_rb_ratio    = ui.new_slider("LUA", "A", "Rainbow brightness", 20, 100, 100, true, "%", 1)

local ui_scale       = ui.new_slider("LUA", "B", "Scale", 100, 200, 100, true, "%", 25)
local ui_wm_style    = ui.new_combobox("LUA", "B", "Watermark style", "NetShelt", "NetShelt Ultra", "netshelt.cc", "Solus")
local ui_text_style  = ui.new_combobox("LUA", "B", "Text style", "Shadow", "Outline", "None")
local ui_left_bar    = ui.new_checkbox("LUA", "B", "Left accent bar")
local ui_rounding    = ui.new_slider("LUA", "B", "Window rounding", 0, 8, 4, true, "px", 1)
local ui_thickness   = ui.new_slider("LUA", "B", "Outline thickness", 1, 4, 1, true, "px", 1)
local ui_glow        = ui.new_slider("LUA", "B", "Window glow", 0, 175, 130, true, "", 1)
local ui_extra_h     = ui.new_slider("LUA", "B", "Extra height", 0, 8, 2, true, "px", 1)

ui.set(ui_watermark, true)
ui.set(ui_keybinds, true)
ui.set(ui_perf, true)
ui.set(ui_left_bar, true)

local function sync_palette_visibility()
    local is_rb = ui.get(ui_palette) == "Rainbow"
    ui.set_visible(ui_rb_freq, is_rb)
    ui.set_visible(ui_rb_ratio, is_rb)
end
ui.set_callback(ui_palette, sync_palette_visibility)
sync_palette_visibility()

local function get_accent_color()
    local r, g, b, a = ui.get(ui_color)
    if ui.get(ui_palette) == "Rainbow" then
        local freq = (ui.get(ui_rb_freq) or 12) / 100.0
        local ratio = (ui.get(ui_rb_ratio) or 100) / 100.0
        r, g, b = hsv_to_rgb((globals.realtime() * freq) % 1.0, 0.85, 1.0)
        r, g, b = r * ratio, g * ratio, b * ratio
    end
    return r, g, b, a
end

local function get_scale_pct()
    local raw = tonumber(ui.get(ui_scale)) or 100
    return clamp(round(raw / 25) * 25, 100, 200)
end

local function get_text_flags(scale_pct)
    local mode = ui.get(ui_text_style)
    local suffix = ""
    if mode == "Outline" then suffix = "o"
    elseif mode == "None" then suffix = "n" end
    return tostring(scale_pct) .. suffix
end

-- ============================================================================
-- Keybind Registry (built-in NetShelt Ultra modules)
-- ============================================================================

local tracked_binds = {
    { tab = "Rage",     group = "Aimbot",        name = "Enabled",                           label = "Aimbot" },
    { tab = "Legit",    group = "Aim assist",    name = "Enabled",                           label = "Aim assist" },
    { tab = "Legit",    group = "Trigger bot",   name = "Enabled",                           label = "Trigger bot" },
    { tab = "Legit",    group = "Combat swap",   name = "Enabled",                           label = "Combat swap" },
    { tab = "Legit",    group = "Auto totem",    name = "Enabled",                           label = "Auto totem" },
    { tab = "Movement", group = "Exploits",      name = "Client-side movement",              label = "Client movement" },
    { tab = "Movement", group = "Player",        name = "Keep speed",                        label = "Keep speed" },
    { tab = "Movement", group = "Player",        name = "Reset velocity",                    label = "Reset velocity" },
    { tab = "Visuals",  group = "Effects",       name = "Storage & block ESP",               label = "Block ESP" },
    { tab = "Misc",     group = "Miscellaneous", name = "Auto fish",                         label = "Auto fish" },
    { tab = "Misc",     group = "Miscellaneous", name = "Send location ping",                label = "Location ping" },
    { tab = "Misc",     group = "Other",         name = "Name protect",                      label = "Name protect" },
    { tab = "Misc",     group = "Other",         name = "Whitelist entity under crosshair",  label = "Whitelist" },
}

for i = 1, #tracked_binds do
    local entry = tracked_binds[i]
    local ref, bind_ref = ui.reference(entry.tab, entry.group, entry.name)
    entry.ref = ref
    entry.bind_ref = bind_ref
end

-- ============================================================================
-- Runtime State
-- ============================================================================

local wm_alpha = 0.0
local wm_width = nil

local kb_alpha = 0.0
local kb_width = 136.0
local kb_rows = {}
local kb_drag = make_draggable("keybinds", 0.78, 0.36)

local perf_alpha = 0.0
local ms_width = nil
local last_frame_ms = client.timestamp()
local smooth_ms = 4.0
local prev_fps = 60
local smooth_fps_delta = 1.0
local last_stat_refresh = 0
local cached_fps = 0
local cached_ping = 0
local cached_ms = 4.0
local cached_time = os.date("%H:%M:%S")
local io_bars = { 0.45, 0.25, 0.85, 0.18 }

-- ============================================================================
-- Render Loop (paint_ui)
-- ============================================================================

client.set_event_callback("paint_ui", function()
    local sw, _ = client.screen_size()
    local scale_pct  = get_scale_pct()
    local sc         = scale_pct / 100.0
    local function S(v) return round(v * sc) end

    local r, g, b, bg_a = get_accent_color()
    local rounding   = S(ui.get(ui_rounding) or 4)
    local thickness  = math_max(1, S(ui.get(ui_thickness) or 1))
    local glow       = ui.get(ui_glow) or 130
    local extra_h    = S(ui.get(ui_extra_h) or 2)
    local left_bar   = ui.get(ui_left_bar)
    local text_flags = get_text_flags(scale_pct)
    local fade_step  = clamp(8.0 * globals.frametime(), 0.02, 0.35)

    -- Smooth frametime & throttled HUD stats (prevents text width / color flicker)
    local now_ms = client.timestamp()
    local dt_ms = clamp(now_ms - last_frame_ms, 0.5, 100.0)
    last_frame_ms = now_ms
    smooth_ms = smooth_ms * 0.92 + dt_ms * 0.08

    local cur_fps = globals.fps() or 0
    local fps_diff = math_abs(cur_fps - prev_fps)
    prev_fps = cur_fps
    smooth_fps_delta = smooth_fps_delta * 0.90 + fps_diff * 0.10

    if now_ms - last_stat_refresh >= 200 then
        last_stat_refresh = now_ms
        cached_fps = cur_fps
        cached_ping = round((client.latency() or 0) * 1000)
        cached_ms = smooth_ms
        cached_time = os.date("%H:%M:%S")
    end

    local edge_margin = S(12)
    local right_y = S(10) + (left_bar and 0 or thickness)

    -- ==================== 1. Watermark ====================
    if ui.get(ui_watermark) then
        wm_alpha = math_min(1.0, wm_alpha + fade_step)
    else
        wm_alpha = math_max(0.0, wm_alpha - fade_step)
    end

    if wm_alpha > 0.01 then
        local style = ui.get(ui_wm_style) or "NetShelt"
        local part1, part2 = "Net", "Shelt"
        if style == "NetShelt Ultra" then part1, part2 = "NetShelt ", "Ultra"
        elseif style == "netshelt.cc" then part1, part2 = "netshelt", ".cc"
        elseif style == "Solus" then part1, part2 = "sol", "us" end

        local me = entity.get_local_player()
        local nick = (me and entity.get_player_name(me)) or "Player"
        local ping_str = cached_ping > 0 and (" | " .. cached_ping .. "ms") or ""
        local fps_str = " | " .. cached_fps .. " fps"
        local time_str = " | " .. cached_time
        local tail = " | " .. nick .. ping_str .. fps_str .. time_str

        local w1, th = r_measure(text_flags, part1)
        local w2, _  = r_measure(text_flags, part2)
        local w3, _  = r_measure(text_flags, tail)

        local pad_x = S(8)
        local target_w = w1 + w2 + w3 + pad_x * 2
        if wm_width == nil then
            wm_width = target_w
        else
            wm_width = lerp(wm_width, target_w, 0.14)
        end

        local w = round(wm_width)
        local h = math_max(S(18), th + S(8)) + extra_h
        local x = sw - w - edge_margin
        local y = right_y

        if glow > 0 then
            draw_glow(x, y, w, h, rounding, r, g, b, glow * wm_alpha, sc)
        end
        draw_rounded_rect(x, y, w, h, rounding, 17, 17, 17, bg_a * wm_alpha)
        if left_bar then
            draw_left_outline(x, y, w, h, rounding, r, g, b, 255 * wm_alpha, thickness, true)
        else
            draw_top_outline(x, y, w, h, rounding, r, g, b, 255 * wm_alpha, thickness)
        end

        local ty = y + math_floor((h - th) / 2)
        local ta = 255 * wm_alpha
        local text_x = x + math_floor((w - (w1 + w2 + w3)) / 2)
        r_text(text_x, ty, 240, 240, 240, ta, text_flags, 0, part1)
        r_text(text_x + w1, ty, r, g, b, ta, text_flags, 0, part2)
        r_text(text_x + w1 + w2, ty, 225, 225, 225, ta, text_flags, 0, tail)

        right_y = right_y + round((h + S(8) + (left_bar and 0 or thickness)) * wm_alpha)
    end

    -- ==================== 2. Performance + IO Histogram ====================
    if ui.get(ui_perf) then
        perf_alpha = math_min(1.0, perf_alpha + fade_step)
    else
        perf_alpha = math_max(0.0, perf_alpha - fade_step)
    end

    if perf_alpha > 0.01 then
        local pr, pg, pb = perf_color(cached_ms)
        local ms_text = string.format("%.1fms / %d fps", cached_ms, cached_fps)
        local tw, th = r_measure(text_flags, ms_text)
        local pad_x = S(6)
        local h = math_max(S(17), th + S(7)) + extra_h
        local y = right_y

        local target_ms_w = tw + pad_x * 2
        if ms_width == nil then
            ms_width = target_ms_w
        else
            ms_width = lerp(ms_width, target_ms_w, 0.14)
        end

        local w_ms = round(ms_width)
        local x_ms = sw - w_ms - edge_margin
        local bar_h = math_max(1, S(1))
        local bar_inset = math_max(S(2), math_floor(rounding * 0.5))
        local bar_half = math_max(1, round((w_ms - bar_inset * 2) / 2))

        if glow > 0 then
            draw_glow(x_ms, y, w_ms, h, rounding, pr, pg, pb, glow * 0.55 * perf_alpha, sc)
        end
        draw_rounded_rect(x_ms, y, w_ms, h, rounding, 17, 17, 17, bg_a * perf_alpha)
        r_grad(round(x_ms + bar_inset), round(y + h - bar_h), bar_half, bar_h, 0, 0, 0, 20 * perf_alpha, pr, pg, pb, 255 * perf_alpha, true)
        r_grad(round(x_ms + bar_inset + bar_half), round(y + h - bar_h), bar_half, bar_h, pr, pg, pb, 255 * perf_alpha, 0, 0, 0, 20 * perf_alpha, true)
        r_text(x_ms + math_floor((w_ms - tw) / 2), y + math_floor((h - th) / 2), 235, 235, 235, 255 * perf_alpha, text_flags, 0, ms_text)

        -- Original Solus 4-bar fade-in IO histogram
        local io_label = "IO | "
        local io_lw, _ = r_measure(text_flags, io_label)
        local graph_w = S(36)
        local w_io = io_lw + graph_w + pad_x * 2
        local x_io = x_ms - w_io - S(6)

        if glow > 0 then
            draw_glow(x_io, y, w_io, h, rounding, r, g, b, glow * 0.55 * perf_alpha, sc)
        end
        draw_rounded_rect(x_io, y, w_io, h, rounding, 17, 17, 17, bg_a * perf_alpha)
        draw_left_outline(x_io, y, w_io, h, rounding, r, g, b, 255 * perf_alpha, math_max(1, S(1)), false)
        r_text(x_io + pad_x, y + math_floor((h - th) / 2), 235, 235, 235, 255 * perf_alpha, text_flags, 0, io_label)

        local raw_vals = {
            clamp(smooth_ms, 0.5, 16.0),
            1.2 + clamp(smooth_fps_delta * 0.25, 0.0, 2.0),
            math_max(3.0, smooth_ms * 1.45),
            clamp(smooth_fps_delta * 0.45, 0.35, 6.0),
        }
        local max_val = 0.001
        for i = 1, 4 do
            if raw_vals[i] > max_val then max_val = raw_vals[i] end
        end

        local gx = x_io + pad_x + io_lw
        local gy = y + S(3)
        local gh = math_max(S(8), h - S(6))
        local bar_w = graph_w / 4.0

        for i = 1, 4 do
            local target_ratio = clamp(raw_vals[i] / max_val, 0.14, 1.0)
            io_bars[i] = lerp(io_bars[i], target_ratio, 0.10)

            local bx1 = round(gx + (i - 1) * bar_w)
            local bx2 = round(gx + i * bar_w)
            local bw = math_max(1, bx2 - bx1)
            local bh = math_max(S(2), round(gh * io_bars[i]))
            local by = round(gy + gh - bh)

            -- Transparent top -> bright accent bottom (like original Solus)
            r_grad(bx1, by, bw, bh, r, g, b, 0, r, g, b, 245 * perf_alpha, false)
        end

        right_y = right_y + round((h + S(8)) * perf_alpha)
    end

    -- ==================== 3. Keybinds (Draggable) ====================
    local menu_open = ui.is_menu_open()
    local any_active = false
    local max_label_w = S(58)

    for i = 1, #tracked_binds do
        local entry = tracked_binds[i]
        local is_on = entry.ref ~= nil and ui.is_active(entry.ref)
        local row = kb_rows[entry.label]

        if is_on then
            any_active = true
            if not row then
                row = { alpha = 0.0, label = entry.label, mode = "active" }
                kb_rows[entry.label] = row
            end
            row.alpha = math_min(1.0, row.alpha + fade_step)
        elseif row then
            row.alpha = math_max(0.0, row.alpha - fade_step)
            if row.alpha <= 0.01 then
                kb_rows[entry.label] = nil
                row = nil
            end
        end

        if row then
            local lw = r_measure(text_flags, row.label)
            if lw > max_label_w then max_label_w = lw end
        end
    end

    local show_placeholder = menu_open and not any_active
    local master_kb = ui.get(ui_keybinds) and (any_active or show_placeholder)
    if master_kb then
        kb_alpha = math_min(1.0, kb_alpha + fade_step)
    else
        kb_alpha = math_max(0.0, kb_alpha - fade_step)
    end

    if kb_alpha > 0.01 then
        local title = "keybinds"
        local tw, th = r_measure(text_flags, title)
        local mode_w = r_measure(text_flags, "[active]")
        if show_placeholder then
            local ph_w = r_measure(text_flags, "Menu open")
            if ph_w > max_label_w then max_label_w = ph_w end
        end

        local target_w = math_max(S(136), tw + S(24), max_label_w + mode_w + S(26))
        kb_width = lerp(kb_width, target_w, 0.12)
        local w = round(kb_width)

        local header_h = math_max(S(18), th + S(8)) + extra_h
        local row_step = math_max(S(15), th + S(6))
        local row_pad_x = S(6)

        local row_count = 0
        for _ in pairs(kb_rows) do row_count = row_count + 1 end
        if show_placeholder then row_count = 1 end

        local total_h = header_h + row_count * row_step + S(6)
        local x, y = kb_drag.update(w, total_h)

        if glow > 0 then
            draw_glow(x, y, w, header_h, rounding, r, g, b, glow * kb_alpha, sc)
        end
        draw_rounded_rect(x, y, w, header_h, rounding, 17, 17, 17, bg_a * kb_alpha)
        draw_top_outline(x, y, w, header_h, rounding, r, g, b, 255 * kb_alpha, thickness)
        r_text(x + math_floor((w - tw) / 2), y + math_floor((header_h - th) / 2), 245, 245, 245, 255 * kb_alpha, text_flags, 0, title)

        local ry = y + header_h + S(5)
        if show_placeholder then
            local mode_str = "[~]"
            local mw = r_measure(text_flags, mode_str)
            r_text(x + row_pad_x, ry, 210, 210, 210, 215 * kb_alpha, text_flags, 0, "Menu open")
            r_text(x + w - mw - row_pad_x, ry, 180, 180, 180, 215 * kb_alpha, text_flags, 0, mode_str)
        else
            for i = 1, #tracked_binds do
                local row = kb_rows[tracked_binds[i].label]
                if row then
                    local ra = 255 * kb_alpha * row.alpha
                    local mode_str = "[" .. row.mode .. "]"
                    local mw = r_measure(text_flags, mode_str)
                    r_text(x + row_pad_x, ry, 235, 235, 235, ra, text_flags, 0, row.label)
                    r_text(x + w - mw - row_pad_x, ry, 195, 195, 195, ra, text_flags, 0, mode_str)
                    ry = ry + round(row_step * row.alpha)
                end
            end
        end
    end
end)