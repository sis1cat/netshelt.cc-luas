local enabled_cb = ui.new_checkbox("RAGE", "Other", "Matrix mace accuracy boost")

local humanize_ref = ui.reference("RAGE", "Other", "Humanize")
local combat_swap_ref = ui.reference("LEGIT", "Combat swap", "Enabled")
local mace_swap_ref = ui.reference("LEGIT", "Combat swap", "Mace swap")

local overridden = false
local peak_y = nil

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function has_mace_available(lp)
    local held = entity.get_held_item(lp)
    if type(held) == "string" and string.find(string.lower(held), "mace", 1, true) then
        return true
    end
    if combat_swap_ref and mace_swap_ref
            and ui.get(combat_swap_ref) and ui.get(mace_swap_ref)
            and inventory.has_item("minecraft:mace", true) then
        return true
    end
    return false
end

local function has_target_in_cone(lp, px, py, pz)
    local players = entity.get_players(true)
    if not players then return false end

    for i = 1, #players do
        local e = players[i]
        if e and e ~= lp and entity.is_alive(e) then
            local tx, ty, tz = entity.get_origin(e)
            if tx and ty and tz then
                local height_above = py - ty
                if height_above >= 2.2 then
                    local dx = px - tx
                    local dz = pz - tz
                    local horiz = math.sqrt(dx * dx + dz * dz)
                    local max_horiz = clamp(2.5 + height_above * 0.35, 3.0, 6.0)
                    if horiz <= max_horiz then
                        return true
                    end
                end
            end
        end
    end
    return false
end

local function restore_humanize()
    if overridden and humanize_ref then
        ui.set(humanize_ref, true)
        overridden = false
    end
end

local function on_tick()
    if not humanize_ref then return end
    if not ui.get(enabled_cb) or not client.is_in_game() then
        restore_humanize()
        peak_y = nil
        return
    end

    local lp = entity.get_local_player()
    if not lp or not entity.is_alive(lp) then
        restore_humanize()
        peak_y = nil
        return
    end

    local on_ground = entity.get_prop(lp, "on_ground")
    local px, py, pz = entity.get_origin(lp)
    local vx, vy, vz = entity.get_velocity(lp)

    if not px or not py or not pz or not vy then
        restore_humanize()
        return
    end

    if on_ground then
        peak_y = py
        restore_humanize()
        return
    end

    if not peak_y or py > peak_y then
        peak_y = py
    end
    local fall_dist = math.max(0.0, peak_y - py)

    local mace_falling = has_mace_available(lp) and (fall_dist > 1.0 or vy < -0.2 or vy > 0.55)
    local should_disable = mace_falling and has_target_in_cone(lp, px, py, pz)

    if should_disable then
        if not overridden and ui.get(humanize_ref) then
            ui.set(humanize_ref, false)
            overridden = true
        end
    else
        restore_humanize()
    end
end

client.set_event_callback("tick", on_tick)
client.set_event_callback("shutdown", restore_humanize)
