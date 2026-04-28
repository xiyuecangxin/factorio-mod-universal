local constants = require("scripts.runtime.constants")
local launch_debug = require("scripts.runtime.launch_debug")
local utils = require("scripts.runtime.utils")

local launch_gate = {}

local DEFAULT_ROCKET_CAPACITY_WEIGHT = 1000000
local LAUNCH_ATTEMPT_COOLDOWN_TICKS = 30
local NO_TARGET_CUSTOM_STATUS = {
    diode = defines.entity_status_diode.red,
    label = "已禁用（未选择目的地）"
}
local WAITING_FOR_FULL_CARGO_CUSTOM_STATUS = {
    diode = defines.entity_status_diode.yellow,
    label = "等待货物装满"
}

local get_storage
local resolve_launch_destination

function launch_gate.configure(dependencies)
    get_storage = dependencies.get_storage
    resolve_launch_destination = dependencies.resolve_launch_destination
end

function launch_gate.destination_summary(destination)
    if destination == nil then
        return "nil"
    end

    if destination.type == defines.cargo_destination.surface then
        return "surface=" .. tostring(destination.surface and destination.surface.name or destination.surface)
    end

    if destination.type == defines.cargo_destination.station then
        return "station=" .. launch_debug.entity_summary(destination.station)
    end

    return "type=" .. tostring(destination.type)
end

function launch_gate.configure_transport_silo_runtime_properties(entity)
    if not utils.is_transport_silo(entity) then
        return
    end

    local auto_ok = utils.try_set_boolean_property(entity, "send_to_orbit_automatically", false)

    if auto_ok == false then
        launch_debug.log("property write failed send_to_orbit_automatically for " .. launch_debug.entity_summary(entity))
    end
end

function launch_gate.set_transport_silo_launch_blocked(entity, silo_state, blocked)
    if not utils.is_transport_silo(entity) or silo_state == nil then
        return
    end

    if silo_state.launch_blocked == blocked then
        return
    end

    local disabled_ok = utils.try_set_boolean_property(entity, "disabled_by_script", blocked)

    if disabled_ok == false then
        launch_debug.log("property write failed disabled_by_script=" .. tostring(blocked) .. " for " .. launch_debug.entity_summary(entity))
        return
    end

    silo_state.launch_blocked = blocked
end

function launch_gate.set_transport_silo_custom_status(entity, silo_state, status_key, custom_status, force)
    if not utils.is_transport_silo(entity) or silo_state == nil then
        return
    end

    if not force and silo_state.custom_status_key == status_key then
        return
    end

    local ok, error_message = pcall(function()
        entity.custom_status = custom_status
    end)

    if not ok then
        launch_debug.log("custom_status write failed " .. tostring(status_key)
            .. " error=" .. tostring(error_message)
            .. " entity=" .. launch_debug.entity_summary(entity))
        return
    end

    silo_state.custom_status_key = status_key
end

function launch_gate.set_no_target_status(entity, silo_state)
    launch_gate.set_transport_silo_custom_status(entity, silo_state, "no-target", NO_TARGET_CUSTOM_STATUS, true)
end

function launch_gate.set_waiting_for_full_cargo_status(entity, silo_state)
    launch_gate.set_transport_silo_custom_status(
        entity,
        silo_state,
        "waiting-for-full-cargo",
        WAITING_FOR_FULL_CARGO_CUSTOM_STATUS
    )
end

function launch_gate.clear_custom_status(entity, silo_state)
    launch_gate.set_transport_silo_custom_status(entity, silo_state, nil, nil)
end

function launch_gate.build_launch_gate_feedback_message(validation_result)
    if validation_result == nil or validation_result.status == "no-target" then
        return { "message.universal-transport-rocket-silo-no-target" }
    end

    return { "message.universal-transport-rocket-silo-invalid-target" }
end

function launch_gate.emit_launch_gate_feedback(entity, silo_state, validation_result)
    if not utils.is_transport_silo(entity) or silo_state == nil then
        return
    end

    local current_tick = game.tick or 0

    if silo_state.last_feedback_tick ~= nil
        and current_tick - silo_state.last_feedback_tick < constants.FEEDBACK_COOLDOWN_TICKS then
        return
    end

    local message = launch_gate.build_launch_gate_feedback_message(validation_result)

    if entity.surface ~= nil and entity.surface.valid then
        local ok, error_message = pcall(function()
            entity.surface.create_entity({
                name = "flying-text",
                position = entity.position,
                text = message,
                color = { r = 1, g = 0.2, b = 0.2 }
            })
        end)

        if not ok then
            launch_debug.log("flying-text feedback failed " .. tostring(error_message))
        end
    end

    silo_state.last_feedback_tick = current_tick
end

function launch_gate.is_transport_silo_waiting_to_launch(entity)
    return utils.is_transport_silo(entity)
        and entity.status == defines.entity_status.waiting_to_launch_rocket
end

function launch_gate.get_rocket_inventory(entity)
    if not utils.is_transport_silo(entity) then
        return nil
    end

    local ok, inventory = pcall(function()
        return entity.get_inventory(defines.inventory.rocket_silo_rocket)
    end)

    if not ok or inventory == nil or not inventory.valid then
        return nil
    end

    return inventory
end

function launch_gate.get_inventory_safely(entity, inventory_index)
    if entity == nil or not entity.valid or inventory_index == nil then
        return nil
    end

    local ok, inventory = pcall(function()
        return entity.get_inventory(inventory_index)
    end)

    if not ok or inventory == nil or not inventory.valid then
        return nil
    end

    return inventory
end

function launch_gate.get_attached_cargo_pod(entity)
    if not utils.is_transport_silo(entity) then
        return nil, nil
    end

    local rocket = entity.rocket

    if rocket == nil or not rocket.valid then
        return nil, nil
    end

    local cargo_pod = rocket.attached_cargo_pod

    if cargo_pod == nil or not cargo_pod.valid then
        return rocket, nil
    end

    return rocket, cargo_pod
end

function launch_gate.get_rocket_cargo_state(entity)
    local rocket, cargo_pod = launch_gate.get_attached_cargo_pod(entity)
    local candidates = {
        {
            source = "attached-cargo-pod",
            inventory = launch_gate.get_inventory_safely(cargo_pod, defines.inventory.cargo_unit)
        },
        {
            source = "rocket-silo-rocket",
            inventory = launch_gate.get_rocket_inventory(entity)
        }
    }
    local best_candidate = nil

    for _, candidate in ipairs(candidates) do
        local inventory = candidate.inventory

        if inventory ~= nil then
            local is_full_by_slots = inventory.is_full()
            local max_weight = inventory.max_weight
            local effective_max_weight = max_weight

            if effective_max_weight == nil and candidate.source == "attached-cargo-pod" then
                effective_max_weight = DEFAULT_ROCKET_CAPACITY_WEIGHT
            end

            local full = is_full_by_slots

            if effective_max_weight ~= nil then
                full = inventory.weight >= effective_max_weight or is_full_by_slots
            end

            candidate.full = full
            candidate.effective_max_weight = effective_max_weight

            if best_candidate == nil or inventory.weight > best_candidate.inventory.weight then
                best_candidate = candidate
            end

            if full then
                best_candidate = candidate
                break
            end
        end
    end

    if best_candidate == nil then
        return {
            full = false,
            source = "none",
            rocket = rocket,
            cargo_pod = cargo_pod,
            inventory = nil
        }
    end

    return {
        full = best_candidate.full,
        effective_max_weight = best_candidate.effective_max_weight,
        source = best_candidate.source,
        rocket = rocket,
        cargo_pod = cargo_pod,
        inventory = best_candidate.inventory
    }
end

function launch_gate.is_transport_silo_ready_for_launch_attempt(entity, cargo_state)
    return utils.is_transport_silo(entity)
        and cargo_state ~= nil
        and cargo_state.full == true
end

function launch_gate.should_attempt_launch(silo_state)
    local current_tick = game.tick or 0

    if silo_state.last_launch_attempt_tick ~= nil
        and current_tick - silo_state.last_launch_attempt_tick < LAUNCH_ATTEMPT_COOLDOWN_TICKS then
        return false
    end

    silo_state.last_launch_attempt_tick = current_tick
    return true
end

function launch_gate.clear_pending_dispatch_state(silo_state)
    if silo_state == nil then
        return
    end

    silo_state.pending_dispatch = nil
end

function launch_gate.process_transport_silo_launch_gate(entity, silo_state)
    if not utils.is_transport_silo(entity) or silo_state == nil then
        return
    end

    launch_gate.configure_transport_silo_runtime_properties(entity)
    local is_waiting_to_launch = launch_gate.is_transport_silo_waiting_to_launch(entity)
    local cargo_state = launch_gate.get_rocket_cargo_state(entity)
    local is_ready_for_launch_attempt = launch_gate.is_transport_silo_ready_for_launch_attempt(entity, cargo_state)
    local destination, validation_result = resolve_launch_destination(entity, silo_state)

    if is_ready_for_launch_attempt or launch_debug.should_log_idle(silo_state) then
        launch_debug.log("gate " .. launch_debug.entity_summary(entity)
            .. " selected=" .. tostring(silo_state.selected_destination_id)
            .. " waiting=" .. tostring(is_waiting_to_launch)
            .. " rocket_silo_status=" .. tostring(entity.rocket_silo_status)
            .. " ready_attempt=" .. tostring(is_ready_for_launch_attempt)
            .. " cargo=" .. launch_debug.cargo_state_summary(cargo_state)
            .. " validation=" .. launch_debug.validation_summary(validation_result)
            .. " destination=" .. launch_gate.destination_summary(destination))
    end

    if destination == nil then
        launch_gate.clear_pending_dispatch_state(silo_state)
        launch_gate.set_transport_silo_launch_blocked(entity, silo_state, true)
        launch_gate.set_no_target_status(entity, silo_state)

        if is_waiting_to_launch then
            launch_debug.log("blocked launch " .. launch_debug.entity_summary(entity)
                .. " validation=" .. launch_debug.validation_summary(validation_result))
            launch_gate.emit_launch_gate_feedback(entity, silo_state, validation_result)
        end

        return
    end

    launch_gate.set_transport_silo_launch_blocked(entity, silo_state, false)

    if not is_ready_for_launch_attempt then
        launch_gate.clear_pending_dispatch_state(silo_state)

        if is_waiting_to_launch and (cargo_state == nil or cargo_state.full ~= true) then
            launch_gate.set_waiting_for_full_cargo_status(entity, silo_state)
        else
            launch_gate.clear_custom_status(entity, silo_state)
        end

        return
    end

    launch_gate.clear_custom_status(entity, silo_state)

    if silo_state.pending_dispatch == true then
        return
    end

    if not launch_gate.should_attempt_launch(silo_state) then
        return
    end

    launch_debug.log("calling launch_rocket " .. launch_debug.entity_summary(entity)
        .. " destination=" .. launch_gate.destination_summary(destination))

    local ok, launched = pcall(function()
        return entity.launch_rocket(destination)
    end)

    launch_debug.log("launch_rocket result ok=" .. tostring(ok) .. " launched=" .. tostring(launched)
        .. " entity=" .. launch_debug.entity_summary(entity))

    if ok and launched then
        silo_state.last_feedback_tick = nil
        return
    end
end

function launch_gate.on_tick()
    local storage = get_storage()

    for unit_number, silo_state in pairs(storage.transport_silos) do
        local entity = silo_state.entity

        if not utils.is_transport_silo(entity) then
            entity = game.get_entity_by_unit_number(unit_number)
            silo_state.entity = entity
            launch_debug.log("entity ref fallback unit=" .. tostring(unit_number)
                .. " entity=" .. launch_debug.entity_summary(entity))
        end

        if utils.is_transport_silo(entity) then
            launch_gate.process_transport_silo_launch_gate(entity, silo_state)
        elseif launch_debug.should_log_idle(silo_state) then
            launch_debug.log("skip invalid tracked silo unit=" .. tostring(unit_number)
                .. " selected=" .. tostring(silo_state.selected_destination_id))
        end
    end
end

return launch_gate
