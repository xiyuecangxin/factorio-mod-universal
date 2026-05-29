local constants = require("scripts.runtime.constants")
local launch_cargo = require("scripts.runtime.launch_cargo")
local launch_debug = require("scripts.runtime.launch_debug")
local utils = require("scripts.runtime.utils")

local launch_gate = {}

local LAUNCH_ATTEMPT_COOLDOWN_TICKS = 30
local WAITING_FOR_FULL_CARGO_CUSTOM_STATUS = {
    diode = defines.entity_status_diode.yellow,
    label = { "gui.universal-status-waiting-for-cargo" }
}
local AUTO_LOGISTICS_WAITING_FOR_MATCH_CUSTOM_STATUS = {
    diode = defines.entity_status_diode.yellow,
    label = { "gui.universal-status-auto-waiting-for-match" }
}
local AUTO_LOGISTICS_CARGO_MISMATCH_CUSTOM_STATUS = {
    diode = defines.entity_status_diode.red,
    label = { "gui.universal-status-auto-cargo-mismatch" }
}
local get_storage
local prepare_auto_launch
local on_auto_launch_failed
local on_auto_launch_completed
local mark_auto_logistics_dirty

function launch_gate.configure(dependencies)
    get_storage = dependencies.get_storage
    prepare_auto_launch = dependencies.prepare_auto_launch
    on_auto_launch_failed = dependencies.on_auto_launch_failed
    on_auto_launch_completed = dependencies.on_auto_launch_completed
    mark_auto_logistics_dirty = dependencies.mark_auto_logistics_dirty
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
    if not utils.is_any_managed_silo(entity) then
        return
    end

    local auto_ok = utils.try_set_boolean_property(entity, "send_to_orbit_automatically", false)

    if auto_ok == false then
        launch_debug.log("property write failed send_to_orbit_automatically for " .. launch_debug.entity_summary(entity))
    end
end

function launch_gate.set_transport_silo_launch_blocked(entity, silo_state, blocked)
    if not utils.is_any_managed_silo(entity) or silo_state == nil then
        return
    end

    if silo_state.launch_blocked == blocked then
        return
    end

    silo_state.launch_blocked = blocked
end

function launch_gate.set_transport_silo_custom_status(entity, silo_state, status_key, custom_status, force)
    if not utils.is_any_managed_silo(entity) or silo_state == nil then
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

function launch_gate.set_waiting_for_full_cargo_status(entity, silo_state)
    launch_gate.set_transport_silo_custom_status(
        entity,
        silo_state,
        "waiting-for-full-cargo",
        WAITING_FOR_FULL_CARGO_CUSTOM_STATUS
    )
end

function launch_gate.set_auto_logistics_waiting_for_match_status(entity, silo_state)
    launch_gate.set_transport_silo_custom_status(
        entity,
        silo_state,
        "auto-logistics-waiting-for-match",
        AUTO_LOGISTICS_WAITING_FOR_MATCH_CUSTOM_STATUS
    )
end

function launch_gate.set_auto_logistics_cargo_mismatch_status(entity, silo_state)
    launch_gate.set_transport_silo_custom_status(
        entity,
        silo_state,
        "auto-logistics-cargo-mismatch",
        AUTO_LOGISTICS_CARGO_MISMATCH_CUSTOM_STATUS
    )
end

function launch_gate.clear_custom_status(entity, silo_state)
    launch_gate.set_transport_silo_custom_status(entity, silo_state, nil, nil)
end

function launch_gate.is_transport_silo_waiting_to_launch(entity)
    return utils.is_any_managed_silo(entity)
        and entity.status == defines.entity_status.waiting_to_launch_rocket
end

function launch_gate.is_transport_silo_ready_for_launch_attempt(entity, cargo_state)
    return utils.is_any_managed_silo(entity)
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

function launch_gate.process_transport_silo_launch_gate(entity, silo_state)
    if not utils.is_any_managed_silo(entity) or silo_state == nil then
        return
    end

    launch_gate.configure_transport_silo_runtime_properties(entity)
    local is_waiting_to_launch = launch_gate.is_transport_silo_waiting_to_launch(entity)
    local cargo_state = launch_cargo.get_rocket_cargo_state(entity)
    local is_ready_for_launch_attempt = launch_gate.is_transport_silo_ready_for_launch_attempt(entity, cargo_state)
    local destination, validation_result

    destination, validation_result = prepare_auto_launch(entity, silo_state)

    if utils.is_auto_transport_silo(entity)
        and silo_state.allowed_item_name ~= nil
        and launch_cargo.silo_cargo_has_incompatible_items(entity, silo_state.allowed_item_name) then
        local moved_any, has_remaining_incompatible = launch_cargo.move_incompatible_silo_cargo_to_trash(entity, silo_state.allowed_item_name)

        if moved_any and mark_auto_logistics_dirty ~= nil then
            mark_auto_logistics_dirty()
        end

        if has_remaining_incompatible then
            launch_gate.set_transport_silo_launch_blocked(entity, silo_state, false)
            launch_gate.set_auto_logistics_cargo_mismatch_status(entity, silo_state)
            return
        end

        cargo_state = launch_cargo.get_rocket_cargo_state(entity)
        is_ready_for_launch_attempt = launch_gate.is_transport_silo_ready_for_launch_attempt(entity, cargo_state)
    end

    if destination == nil then
        silo_state.pending_logistics = nil
        launch_gate.set_transport_silo_launch_blocked(entity, silo_state, false)

        launch_gate.set_auto_logistics_waiting_for_match_status(entity, silo_state)

        if is_waiting_to_launch then
            launch_debug.log("blocked launch " .. launch_debug.entity_summary(entity)
                .. " validation=" .. launch_debug.validation_summary(validation_result))
        end

        return
    end

    if utils.is_auto_transport_silo(entity)
        and validation_result ~= nil
        and validation_result.item_name ~= nil
        and validation_result.item_name ~= silo_state.allowed_item_name
        and launch_cargo.silo_cargo_has_incompatible_items(entity, validation_result.item_name) then
        local moved_any, has_remaining_incompatible = launch_cargo.move_incompatible_silo_cargo_to_trash(entity, validation_result.item_name)

        if moved_any and mark_auto_logistics_dirty ~= nil then
            mark_auto_logistics_dirty()
        end

        if has_remaining_incompatible then
            launch_gate.set_transport_silo_launch_blocked(entity, silo_state, false)
            launch_gate.set_auto_logistics_cargo_mismatch_status(entity, silo_state)
            return
        end

        cargo_state = launch_cargo.get_rocket_cargo_state(entity)
        is_ready_for_launch_attempt = launch_gate.is_transport_silo_ready_for_launch_attempt(entity, cargo_state)
    elseif utils.is_auto_transport_silo(entity)
        and silo_state.custom_status_key == "auto-logistics-cargo-mismatch"
        and mark_auto_logistics_dirty ~= nil then
        mark_auto_logistics_dirty()
    end

    if not is_ready_for_launch_attempt then
        launch_gate.set_transport_silo_launch_blocked(entity, silo_state, false)

        if is_waiting_to_launch and (cargo_state == nil or cargo_state.full ~= true) then
            launch_gate.set_waiting_for_full_cargo_status(entity, silo_state)
        else
            launch_gate.clear_custom_status(entity, silo_state)
        end

        return
    end

    launch_gate.clear_custom_status(entity, silo_state)
    launch_gate.set_transport_silo_launch_blocked(entity, silo_state, false)

    if not is_waiting_to_launch then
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
        if silo_state.pending_logistics ~= nil and on_auto_launch_completed ~= nil then
            on_auto_launch_completed(silo_state.pending_logistics)
        end
        return
    end

    launch_gate.set_transport_silo_launch_blocked(entity, silo_state, false)

    if silo_state.pending_logistics ~= nil and on_auto_launch_failed ~= nil then
        on_auto_launch_failed(silo_state.pending_logistics)
    end

    silo_state.pending_logistics = nil
end

function launch_gate.on_tick()
    local storage = get_storage()

    for unit_number, silo_state in pairs(storage.transport_silos) do
        local entity = silo_state.entity

        if not utils.is_any_managed_silo(entity) then
            entity = game.get_entity_by_unit_number(unit_number)
            silo_state.entity = entity
            launch_debug.log("entity ref fallback unit=" .. tostring(unit_number)
                .. " entity=" .. launch_debug.entity_summary(entity))
        end

        if utils.is_any_managed_silo(entity) then
            launch_gate.process_transport_silo_launch_gate(entity, silo_state)
        elseif launch_debug.should_log_idle(silo_state) then
            launch_debug.log("skip invalid tracked silo unit=" .. tostring(unit_number))
        end
    end
end

return launch_gate
