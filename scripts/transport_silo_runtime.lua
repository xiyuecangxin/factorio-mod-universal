local transport_silo_runtime = {}

local storage = require("scripts.runtime.storage")
local gui = require("scripts.runtime.gui")
local lifecycle = require("scripts.runtime.lifecycle")
local launch_gate = require("scripts.runtime.launch_gate")
local auto_logistics_state = require("scripts.runtime.auto_logistics_state")
local auto_logistics = require("scripts.runtime.auto_logistics")

launch_gate.configure({
    get_storage = storage.get_storage,
    prepare_auto_launch = auto_logistics.prepare_auto_launch,
    on_auto_launch_failed = auto_logistics.on_launch_failed,
    on_auto_launch_completed = auto_logistics.on_launch_completed,
    mark_auto_logistics_dirty = auto_logistics_state.mark_needs_rematch
})

auto_logistics_state.configure({
    get_storage = storage.get_storage
})

auto_logistics.configure({
    get_root = auto_logistics_state.get_root,
    register_auto_silo = auto_logistics_state.register_auto_silo,
    register_auto_pad = auto_logistics_state.register_auto_pad,
    mark_needs_rematch = auto_logistics_state.mark_needs_rematch,
    refresh_bound_auto_logistics_guis = gui.refresh_bound_auto_logistics_guis,
    cancel_orders_for_unit = auto_logistics_state.cancel_orders_for_unit
})

lifecycle.configure({
    get_storage = storage.get_storage,
    configure_transport_silo_runtime_properties = launch_gate.configure_transport_silo_runtime_properties,
    register_auto_silo = auto_logistics_state.register_auto_silo,
    register_auto_pad = auto_logistics_state.register_auto_pad,
    unregister_auto_silo = auto_logistics_state.unregister_auto_silo,
    unregister_auto_pad = auto_logistics_state.unregister_auto_pad,
    cleanup_orphaned_auto_player_guis = gui.cleanup_orphaned_auto_player_guis,
    cancel_auto_orders_for_unit = auto_logistics_state.cancel_orders_for_unit,
    destroy_auto_logistics_gui = gui.destroy_auto_logistics_gui,
    mark_needs_rematch = auto_logistics_state.mark_needs_rematch
})

gui.configure({
    get_storage = storage.get_storage,
    register_auto_silo = auto_logistics_state.register_auto_silo,
    get_auto_silo_state = auto_logistics_state.get_silo_state,
    get_auto_silo_state_by_unit_number = auto_logistics_state.get_silo_state_by_unit_number,
    mark_auto_logistics_dirty = auto_logistics_state.mark_needs_rematch,
    cancel_pending_auto_order_for_unit = auto_logistics_state.cancel_orders_for_unit
})

script.on_init(function()
    storage.get_storage()
    gui.cleanup_removed_cargo_panels()
    lifecycle.restore_tracked_vanilla_auto_pads()
    lifecycle.register_existing_auto_logistics_entities()
    lifecycle.prune_invalid_auto_logistics_entities()
    auto_logistics.rebind_entities()
end)

script.on_configuration_changed(function()
    storage.get_storage()
    gui.cleanup_removed_cargo_panels()
    lifecycle.restore_tracked_vanilla_auto_pads()
    lifecycle.register_existing_auto_logistics_entities()
    lifecycle.prune_invalid_auto_logistics_entities()
    auto_logistics.rebind_entities()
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
    gui.ensure_open_auto_logistics_guis()
end)
script.on_event(defines.events.on_gui_opened, gui.on_gui_opened)
script.on_event(defines.events.on_gui_closed, gui.on_gui_closed)
script.on_event(defines.events.on_gui_elem_changed, gui.on_gui_elem_changed)
script.on_event(defines.events.on_entity_logistic_slot_changed, auto_logistics.on_entity_logistic_slot_changed)

commands.add_command(
    "universal-prepare-uninstall",
    "Convert Universal autonomous receiving pads to vanilla cargo landing pads before disabling the mod.",
    function()
        local migrated = lifecycle.prepare_uninstall()
        game.print("Universal: converted " .. tostring(migrated) .. " autonomous receiving pad(s) to vanilla cargo landing pads. Save before disabling the mod.")
    end
)

return transport_silo_runtime
