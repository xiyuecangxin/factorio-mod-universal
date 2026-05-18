local constants = require("scripts.runtime.constants")
local auto_logistics_copy = require("scripts.runtime.auto_logistics_copy")
local gui_auto = require("scripts.runtime.gui_auto")
local utils = require("scripts.runtime.utils")

local gui = {}

local get_storage
local register_auto_silo
local register_auto_pad
local get_auto_silo_state
local get_auto_pad_state
local get_auto_silo_state_by_unit_number
local get_auto_pad_state_by_unit_number
local mark_auto_logistics_dirty
local cancel_prelaunch_auto_shipments_for_unit
local build_auto_pad_panel
local handle_transit_gui_selection_changed
local handle_transit_gui_closed
local handle_transit_gui_click

function gui.configure(dependencies)
    get_storage = dependencies.get_storage
    register_auto_silo = dependencies.register_auto_silo
    register_auto_pad = dependencies.register_auto_pad
    get_auto_silo_state = dependencies.get_auto_silo_state
    get_auto_pad_state = dependencies.get_auto_pad_state
    get_auto_silo_state_by_unit_number = dependencies.get_auto_silo_state_by_unit_number
    get_auto_pad_state_by_unit_number = dependencies.get_auto_pad_state_by_unit_number
    mark_auto_logistics_dirty = dependencies.mark_auto_logistics_dirty
    cancel_prelaunch_auto_shipments_for_unit = dependencies.cancel_prelaunch_auto_shipments_for_unit
    build_auto_pad_panel = dependencies.build_auto_pad_panel
    handle_transit_gui_selection_changed = dependencies.handle_transit_gui_selection_changed
    handle_transit_gui_closed = dependencies.handle_transit_gui_closed
    handle_transit_gui_click = dependencies.handle_transit_gui_click

    gui_auto.configure({
        get_storage = get_storage,
        register_auto_silo = register_auto_silo,
        register_auto_pad = register_auto_pad,
        get_auto_silo_state = get_auto_silo_state,
        get_auto_silo_state_by_unit_number = get_auto_silo_state_by_unit_number,
        mark_auto_logistics_dirty = mark_auto_logistics_dirty,
        cancel_prelaunch_auto_shipments_for_unit = cancel_prelaunch_auto_shipments_for_unit,
        build_auto_pad_panel = build_auto_pad_panel
    })

    auto_logistics_copy.configure({
        register_auto_silo = register_auto_silo,
        get_auto_silo_state = get_auto_silo_state,
        mark_auto_logistics_dirty = mark_auto_logistics_dirty,
        cancel_prelaunch_auto_shipments_for_unit = cancel_prelaunch_auto_shipments_for_unit
    })
end

function gui.destroy_auto_logistics_gui(player)
    gui_auto.destroy(player)
end

function gui.open_auto_logistics_gui(player, entity)
    gui_auto.open(player, entity)
end

function gui.refresh_bound_auto_logistics_guis(unit_number)
    gui_auto.refresh_bound(unit_number)
end

function gui.cleanup_orphaned_auto_player_guis(active_unit_numbers)
    gui_auto.cleanup_orphaned(active_unit_numbers)
end

function gui.ensure_open_auto_logistics_guis()
    gui_auto.ensure_open_panels()
end

function gui.on_gui_opened(event)
    local player = game.get_player(event.player_index)

    if player == nil then
        return
    end

    if event.gui_type == defines.gui_type.entity
        and (utils.is_auto_transport_silo(event.entity) or utils.is_auto_cargo_landing_pad(event.entity)) then
        gui.open_auto_logistics_gui(player, event.entity)
        return
    end

    if event.gui_type == defines.gui_type.custom and event.element ~= nil and event.element.valid then
        return
    end
end

function gui.on_gui_closed(event)
    if handle_transit_gui_closed ~= nil then
        handle_transit_gui_closed(event)
    end

    local player = game.get_player(event.player_index)

    if player == nil then
        return
    end

    local opened = player.opened
    local opened_managed_auto_entity = opened ~= nil
        and (utils.is_auto_transport_silo(opened) or utils.is_auto_cargo_landing_pad(opened))
    local storage = get_storage()
    local pending_restore_unit = storage.pending_auto_gui_restore ~= nil and storage.pending_auto_gui_restore[player.index] or nil
    local should_restore_pending = pending_restore_unit ~= nil
        and opened_managed_auto_entity
        and opened.unit_number == pending_restore_unit

    if event.gui_type == defines.gui_type.entity then
        if utils.is_auto_transport_silo(event.entity) or utils.is_auto_cargo_landing_pad(event.entity) then
            if should_restore_pending or opened_managed_auto_entity then
                gui.open_auto_logistics_gui(player, opened)
                if storage.pending_auto_gui_restore ~= nil then
                    storage.pending_auto_gui_restore[player.index] = nil
                end
                return
            end

            gui.destroy_auto_logistics_gui(player)
            return
        end
    end

    if event.gui_type == defines.gui_type.custom and event.element ~= nil and event.element.valid then
        if event.element.name == constants.AUTO_GUI_ROOT_NAME or event.element.name == constants.AUTO_GUI_RELATIVE_ROOT_NAME then
            if should_restore_pending or opened_managed_auto_entity then
                gui.open_auto_logistics_gui(player, opened)
                if storage.pending_auto_gui_restore ~= nil then
                    storage.pending_auto_gui_restore[player.index] = nil
                end
                return
            end

            gui.destroy_auto_logistics_gui(player)
            return
        end
    end
end

function gui.on_gui_selection_state_changed(event)
    if handle_transit_gui_selection_changed ~= nil then
        handle_transit_gui_selection_changed(event)

        if event.element == nil or not event.element.valid then
            return
        end
    end
end

function gui.on_gui_elem_changed(event)
    gui_auto.on_elem_changed(event)
end

function gui.on_gui_click(event)
    if event.element == nil or not event.element.valid then
        return
    end

    if handle_transit_gui_click ~= nil then
        handle_transit_gui_click(event)

        if event.element == nil or not event.element.valid then
            return
        end
    end
end

function gui.on_entity_settings_pasted(event)
    auto_logistics_copy.on_entity_settings_pasted(event)
end

function gui.on_player_setup_blueprint(event)
    auto_logistics_copy.on_player_setup_blueprint(event)
end

return gui
