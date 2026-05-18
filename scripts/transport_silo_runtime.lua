local transport_silo_runtime = {}

local storage = require("scripts.runtime.storage")
local gui = require("scripts.runtime.gui")
local lifecycle = require("scripts.runtime.lifecycle")
local launch_gate = require("scripts.runtime.launch_gate")
local delayed_landing = require("scripts.runtime.delayed_landing")
local auto_logistics_state = require("scripts.runtime.auto_logistics_state")
local auto_logistics = require("scripts.runtime.auto_logistics")
local transit_gui = require("scripts.runtime.transit_gui")

auto_logistics_state.configure({
    get_storage = storage.get_storage
})

launch_gate.configure({
    get_storage = storage.get_storage,
    prepare_auto_launch = auto_logistics.prepare_auto_launch,
    on_auto_launch_registered = auto_logistics.on_launch_registered,
    on_auto_launch_failed = auto_logistics.on_launch_failed,
    on_auto_launch_completed = auto_logistics.on_launch_completed,
    on_auto_cargo_pod_started_flight = auto_logistics.on_cargo_pod_started_flight,
    mark_auto_logistics_dirty = auto_logistics_state.mark_needs_rematch
})

delayed_landing.configure({
    get_storage = storage.get_storage,
    on_auto_delivery_scheduled = auto_logistics.on_delivery_scheduled,
    on_auto_delivery_acknowledged = auto_logistics.on_delivery_acknowledged,
    on_auto_delivery_failed = auto_logistics.on_delivery_failed
})

transit_gui.configure({
    get_storage = storage.get_storage
})

auto_logistics_state.configure({
    get_storage = storage.get_storage,
    on_shipments_changed = transit_gui.refresh_all
})

auto_logistics.configure({
    get_root = auto_logistics_state.get_root,
    register_auto_silo = auto_logistics_state.register_auto_silo,
    register_auto_pad = auto_logistics_state.register_auto_pad,
    get_next_shipment_id = auto_logistics_state.get_next_shipment_id,
    get_shipment = auto_logistics_state.get_shipment,
    finish_shipment = auto_logistics_state.finish_shipment,
    track_shipment = auto_logistics_state.track_shipment,
    get_tracked_shipment_ids = auto_logistics_state.get_tracked_shipment_ids,
    mark_needs_rematch = auto_logistics_state.mark_needs_rematch,
    refresh_bound_auto_logistics_guis = gui.refresh_bound_auto_logistics_guis,
    cancel_prelaunch_shipments_for_unit = auto_logistics_state.cancel_prelaunch_shipments_for_unit,
    refresh_transit_gui = transit_gui.refresh_all
})

lifecycle.configure({
    get_storage = storage.get_storage,
    configure_transport_silo_runtime_properties = launch_gate.configure_transport_silo_runtime_properties,
    register_auto_silo = auto_logistics_state.register_auto_silo,
    register_auto_pad = auto_logistics_state.register_auto_pad,
    unregister_auto_silo = auto_logistics_state.unregister_auto_silo,
    unregister_auto_pad = auto_logistics_state.unregister_auto_pad,
    cleanup_orphaned_auto_player_guis = gui.cleanup_orphaned_auto_player_guis,
    cancel_auto_shipments_for_unit = auto_logistics_state.cancel_shipments_for_unit,
    destroy_auto_logistics_gui = gui.destroy_auto_logistics_gui
})

gui.configure({
    get_storage = storage.get_storage,
    register_auto_silo = auto_logistics_state.register_auto_silo,
    register_auto_pad = auto_logistics_state.register_auto_pad,
    get_auto_silo_state = auto_logistics_state.get_silo_state,
    get_auto_pad_state = auto_logistics_state.get_pad_state,
    get_auto_silo_state_by_unit_number = auto_logistics_state.get_silo_state_by_unit_number,
    get_auto_pad_state_by_unit_number = auto_logistics_state.get_pad_state_by_unit_number,
    mark_auto_logistics_dirty = auto_logistics_state.mark_needs_rematch,
    cancel_prelaunch_auto_shipments_for_unit = auto_logistics_state.cancel_prelaunch_shipments_for_unit,
    build_auto_pad_panel = transit_gui.build_auto_pad_panel,
    handle_transit_gui_selection_changed = transit_gui.on_gui_selection_state_changed,
    handle_transit_gui_closed = transit_gui.on_gui_closed,
    handle_transit_gui_click = transit_gui.on_gui_click
})

script.on_init(function()
    storage.get_storage()
    lifecycle.register_existing_auto_logistics_entities()
    lifecycle.prune_invalid_auto_logistics_entities()
    auto_logistics.rebind_entities()
    transit_gui.ensure_all_player_buttons()
end)

script.on_configuration_changed(function()
    storage.get_storage()
    lifecycle.register_existing_auto_logistics_entities()
    lifecycle.prune_invalid_auto_logistics_entities()
    auto_logistics.rebind_entities()
    transit_gui.ensure_all_player_buttons()
end)

script.on_load(function()
    storage.refresh_storage_reference()
end)

script.on_event(defines.events.on_built_entity, lifecycle.on_entity_created)
script.on_event(defines.events.on_robot_built_entity, lifecycle.on_entity_created)
script.on_event(defines.events.script_raised_built, lifecycle.on_entity_created)
script.on_event(defines.events.script_raised_revive, lifecycle.on_entity_created)

script.on_event(defines.events.on_pre_player_mined_item, lifecycle.on_entity_removed)
script.on_event(defines.events.on_robot_pre_mined, lifecycle.on_entity_removed)
script.on_event(defines.events.on_entity_died, lifecycle.on_entity_removed)
script.on_event(defines.events.script_raised_destroy, lifecycle.on_entity_removed)
script.on_event(defines.events.on_tick, function(event)
    auto_logistics.on_tick(event)
    launch_gate.on_tick(event)
    delayed_landing.on_tick(event)
    transit_gui.on_tick(event)
    gui.ensure_open_auto_logistics_guis()
end)
script.on_event(defines.events.on_player_created, function(event)
    local player = game.get_player(event.player_index)

    if player ~= nil then
        transit_gui.ensure_player_button(player)
    end
end)
script.on_event(defines.events.on_player_joined_game, function(event)
    local player = game.get_player(event.player_index)

    if player ~= nil then
        transit_gui.ensure_player_button(player)
    end
end)
script.on_event(defines.events.on_gui_opened, gui.on_gui_opened)
script.on_event(defines.events.on_gui_closed, gui.on_gui_closed)
script.on_event(defines.events.on_gui_selection_state_changed, gui.on_gui_selection_state_changed)
script.on_event(defines.events.on_gui_elem_changed, gui.on_gui_elem_changed)
script.on_event(defines.events.on_gui_click, gui.on_gui_click)
script.on_event(defines.events.on_entity_settings_pasted, gui.on_entity_settings_pasted)
script.on_event(defines.events.on_player_setup_blueprint, gui.on_player_setup_blueprint)
script.on_event(defines.events.on_entity_logistic_slot_changed, auto_logistics.on_entity_logistic_slot_changed)
script.on_event(defines.events.on_rocket_launch_ordered, launch_gate.on_rocket_launch_ordered)
script.on_event(defines.events.on_rocket_launched, launch_gate.on_rocket_launched)
script.on_event(defines.events.on_cargo_pod_finished_ascending, function(event)
    local pending_launch = launch_gate.peek_pending_launch_by_silo(event.cargo_pod ~= nil and event.cargo_pod.valid and event.cargo_pod.cargo_pod_origin or nil)
    launch_gate.on_cargo_pod_finished_ascending(event)
    delayed_landing.on_cargo_pod_finished_ascending(event, pending_launch)
end)
script.on_event(defines.events.on_cargo_pod_finished_descending, delayed_landing.on_cargo_pod_finished_descending)
script.on_event(defines.events.on_cargo_pod_delivered_cargo, delayed_landing.on_cargo_pod_delivered_cargo)

return transport_silo_runtime
