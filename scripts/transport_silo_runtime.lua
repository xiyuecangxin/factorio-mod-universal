local transport_silo_runtime = {}

local storage = require("scripts.runtime.storage")
local validation = require("scripts.runtime.validation")
local gui = require("scripts.runtime.gui")
local lifecycle = require("scripts.runtime.lifecycle")
local launch_gate = require("scripts.runtime.launch_gate")

launch_gate.configure({
    get_storage = storage.get_storage,
    resolve_launch_destination = validation.resolve_launch_destination
})

lifecycle.configure({
    get_storage = storage.get_storage,
    refresh_silo_validation = validation.refresh_silo_validation,
    configure_transport_silo_runtime_properties = launch_gate.configure_transport_silo_runtime_properties,
    destroy_destination_selector = gui.destroy_destination_selector,
    cleanup_orphaned_player_guis = gui.cleanup_orphaned_player_guis
})

gui.configure({
    get_storage = storage.get_storage,
    refresh_silo_validation = validation.refresh_silo_validation,
    build_destination_validation_result = validation.build_destination_validation_result,
    build_discovered_planet_options = validation.build_destination_options,
    register_transport_silo = lifecycle.register_transport_silo
})

script.on_init(function()
    storage.get_storage()
    lifecycle.register_existing_transport_silos()
    lifecycle.prune_invalid_transport_silos()
end)

script.on_configuration_changed(function()
    storage.get_storage()
    lifecycle.register_existing_transport_silos()
    lifecycle.prune_invalid_transport_silos()
end)

script.on_load(function()
    storage.refresh_storage_reference()
end)

script.on_event(defines.events.on_built_entity, lifecycle.on_transport_silo_created)
script.on_event(defines.events.on_robot_built_entity, lifecycle.on_transport_silo_created)
script.on_event(defines.events.script_raised_built, lifecycle.on_transport_silo_created)
script.on_event(defines.events.script_raised_revive, lifecycle.on_transport_silo_created)

script.on_event(defines.events.on_pre_player_mined_item, lifecycle.on_transport_silo_removed)
script.on_event(defines.events.on_robot_pre_mined, lifecycle.on_transport_silo_removed)
script.on_event(defines.events.on_entity_died, lifecycle.on_transport_silo_removed)
script.on_event(defines.events.script_raised_destroy, lifecycle.on_transport_silo_removed)
script.on_event(defines.events.on_tick, launch_gate.on_tick)
script.on_event(defines.events.on_gui_opened, gui.on_gui_opened)
script.on_event(defines.events.on_gui_closed, gui.on_gui_closed)
script.on_event(defines.events.on_gui_selection_state_changed, gui.on_gui_selection_state_changed)

return transport_silo_runtime
