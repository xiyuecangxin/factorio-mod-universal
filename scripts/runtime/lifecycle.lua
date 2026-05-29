local constants = require("scripts.runtime.constants")
local launch_debug = require("scripts.runtime.launch_debug")
local utils = require("scripts.runtime.utils")

local lifecycle = {}

local get_storage
local configure_transport_silo_runtime_properties
local register_auto_silo
local register_auto_pad
local unregister_auto_silo
local unregister_auto_pad
local cleanup_orphaned_auto_player_guis
local cancel_auto_orders_for_unit
local destroy_auto_logistics_gui
local mark_needs_rematch

function lifecycle.configure(dependencies)
    get_storage = dependencies.get_storage
    configure_transport_silo_runtime_properties = dependencies.configure_transport_silo_runtime_properties
    register_auto_silo = dependencies.register_auto_silo
    register_auto_pad = dependencies.register_auto_pad
    unregister_auto_silo = dependencies.unregister_auto_silo
    unregister_auto_pad = dependencies.unregister_auto_pad
    cleanup_orphaned_auto_player_guis = dependencies.cleanup_orphaned_auto_player_guis
    cancel_auto_orders_for_unit = dependencies.cancel_auto_orders_for_unit
    destroy_auto_logistics_gui = dependencies.destroy_auto_logistics_gui
    mark_needs_rematch = dependencies.mark_needs_rematch
end

local function destroy_bound_auto_guis(unit_number)
    if unit_number == nil or destroy_auto_logistics_gui == nil then
        return
    end

    local storage = get_storage()

    for player_index, gui_state in pairs(storage.auto_player_guis or {}) do
        if gui_state ~= nil and gui_state.unit_number == unit_number then
            local player = game.get_player(player_index)

            if player ~= nil then
                destroy_auto_logistics_gui(player)
            else
                storage.auto_player_guis[player_index] = nil
            end
        end
    end
end

local function get_event_entity(event)
    if event == nil then
        return nil
    end

    return event.entity or event.created_entity or event.destination
end

local function copy_value(value)
    if type(value) ~= "table" then
        return value
    end

    local result = {}

    for key, child in pairs(value) do
        result[copy_value(key)] = copy_value(child)
    end

    return result
end

local function get_pad_inventory(entity)
    local ok, inventory = pcall(function()
        return entity.get_inventory(defines.inventory.cargo_landing_pad_main)
    end)

    if not ok or inventory == nil or not inventory.valid then
        return nil
    end

    return inventory
end

local function snapshot_inventory(entity)
    local inventory = get_pad_inventory(entity)
    local contents = {}

    if inventory == nil then
        return contents
    end

    for index = 1, #inventory do
        local stack = inventory[index]

        if stack ~= nil and stack.valid_for_read then
            contents[#contents + 1] = {
                name = stack.name,
                count = stack.count,
                quality = stack.quality ~= nil and stack.quality.name or "normal"
            }
        end
    end

    return contents
end

local function get_pad_logistic_sections(entity)
    local sections = nil
    local ok = pcall(function()
        local logistic_sections = entity.get_logistic_sections()
        sections = logistic_sections ~= nil and logistic_sections.valid and logistic_sections.sections or nil
    end)

    if ok and sections ~= nil then
        return sections
    end

    ok = pcall(function()
        local logistic_point = entity.get_logistic_point(defines.logistic_member_index.cargo_landing_pad_requester)
        sections = logistic_point ~= nil and logistic_point.valid and logistic_point.sections or nil
    end)

    if not ok then
        return nil
    end

    return sections
end

local function snapshot_logistic_sections(entity)
    local sections = get_pad_logistic_sections(entity)
    local snapshot = {}

    if sections == nil then
        return snapshot
    end

    for _, section in ipairs(sections) do
        if section ~= nil and section.valid ~= false and section.is_manual == true then
            local filters = {}

            for slot_index, filter in pairs(section.filters or {}) do
                if filter ~= nil then
                    filters[slot_index] = copy_value(filter)
                end
            end

            if next(filters) ~= nil then
                snapshot[#snapshot + 1] = {
                    active = section.active ~= false,
                    filters = filters
                }
            end
        end
    end

    return snapshot
end

local function get_or_add_manual_section(entity)
    local sections = get_pad_logistic_sections(entity)

    if sections ~= nil then
        for _, section in ipairs(sections) do
            if section ~= nil and section.valid ~= false and section.is_manual == true and next(section.filters or {}) == nil then
                return section
            end
        end
    end

    local section = nil
    pcall(function()
        local logistic_point = entity.get_logistic_point(defines.logistic_member_index.cargo_landing_pad_requester)

        if logistic_point ~= nil and logistic_point.valid then
            section = logistic_point.add_section()
        end
    end)

    return section
end

local function restore_logistic_sections(entity, sections_snapshot)
    if entity == nil or not entity.valid or sections_snapshot == nil then
        return
    end

    for _, section_snapshot in ipairs(sections_snapshot) do
        local section = get_or_add_manual_section(entity)

        if section ~= nil then
            pcall(function()
                section.active = section_snapshot.active ~= false
            end)

            for slot_index, filter in pairs(section_snapshot.filters or {}) do
                pcall(function()
                    section.set_slot(slot_index, filter)
                end)
            end
        end
    end
end

local function restore_inventory(entity, contents)
    local inventory = get_pad_inventory(entity)

    if inventory == nil or contents == nil then
        return
    end

    for _, stack in ipairs(contents) do
        if stack.name ~= nil and (stack.count or 0) > 0 then
            local inserted = inventory.insert({
                name = stack.name,
                count = stack.count,
                quality = stack.quality or "normal"
            }) or 0

            if inserted < stack.count and entity.surface ~= nil then
                pcall(function()
                    entity.surface.spill_item_stack({
                        position = entity.position,
                        stack = {
                            name = stack.name,
                            count = stack.count - inserted,
                            quality = stack.quality or "normal"
                        },
                        force = entity.force,
                        allow_belts = false
                    })
                end)
            end
        end
    end
end

local function find_existing_vanilla_pad(surface, force)
    for _, entity in pairs(surface.find_entities_filtered({ name = constants.VANILLA_PAD_NAME, force = force })) do
        if entity.valid and entity.unit_number ~= nil then
            return entity
        end
    end

    return nil
end

local function create_vanilla_pad(snapshot)
    local ok, entity = pcall(function()
        return snapshot.surface.create_entity({
            name = constants.VANILLA_PAD_NAME,
            position = snapshot.position,
            direction = snapshot.direction,
            force = snapshot.force,
            create_build_effect_smoke = false,
            raise_built = false
        })
    end)

    if ok and entity ~= nil and entity.valid then
        return entity
    end

    return nil
end

local function create_auto_pad(snapshot)
    local ok, entity = pcall(function()
        return snapshot.surface.create_entity({
            name = constants.AUTO_PAD_NAME,
            position = snapshot.position,
            direction = snapshot.direction,
            force = snapshot.force,
            create_build_effect_smoke = false,
            raise_built = false
        })
    end)

    if ok and utils.is_auto_cargo_landing_pad(entity) then
        return entity
    end

    return nil
end

local function snapshot_legacy_pad(entity)
    return {
        unit_number = entity.unit_number,
        surface = entity.surface,
        position = entity.position,
        direction = entity.direction,
        force = entity.force,
        inventory = snapshot_inventory(entity),
        logistic_sections = snapshot_logistic_sections(entity)
    }
end

function lifecycle.prepare_uninstall()
    local migrated = 0

    for _, surface in pairs(game.surfaces) do
        local legacy_pads = surface.find_entities_filtered({ name = constants.AUTO_PAD_NAME })

        for _, legacy_pad in pairs(legacy_pads) do
            if utils.is_legacy_auto_cargo_landing_pad(legacy_pad) then
                local snapshot = snapshot_legacy_pad(legacy_pad)
                local replacement = find_existing_vanilla_pad(snapshot.surface, snapshot.force)

                cancel_auto_orders_for_unit(snapshot.unit_number)
                destroy_bound_auto_guis(snapshot.unit_number)
                unregister_auto_pad({ unit_number = snapshot.unit_number })

                local destroy_ok = pcall(function()
                    legacy_pad.destroy({ raise_destroy = false })
                end)

                if destroy_ok and replacement == nil then
                    replacement = create_vanilla_pad(snapshot)
                end

                if replacement ~= nil and replacement.valid then
                    restore_logistic_sections(replacement, snapshot.logistic_sections)
                    restore_inventory(replacement, snapshot.inventory)
                    migrated = migrated + 1
                end
            end
        end
    end

    if migrated > 0 then
        launch_debug.log("prepared uninstall by migrating auto cargo landing pads to vanilla pads count=" .. tostring(migrated))
    end

    return migrated
end

function lifecycle.restore_tracked_vanilla_auto_pads()
    local storage = get_storage()
    local auto_logistics = storage.auto_logistics
    local restored = 0

    if auto_logistics == nil or auto_logistics.pads == nil then
        return 0
    end

    for unit_number, pad_state in pairs(auto_logistics.pads) do
        local entity = pad_state.entity

        if entity == nil or not entity.valid then
            entity = game.get_entity_by_unit_number(unit_number)
        end

        if entity ~= nil and entity.valid and entity.name == constants.VANILLA_PAD_NAME then
            local snapshot = snapshot_legacy_pad(entity)

            cancel_auto_orders_for_unit(unit_number)

            local destroy_ok = pcall(function()
                entity.destroy({ raise_destroy = false })
            end)

            local replacement = destroy_ok and create_auto_pad(snapshot) or nil

            if utils.is_auto_cargo_landing_pad(replacement) then
                restore_logistic_sections(replacement, snapshot.logistic_sections)
                restore_inventory(replacement, snapshot.inventory)
                auto_logistics.pads[unit_number] = nil
                register_auto_pad(replacement)
                restored = restored + 1
            end
        end
    end

    if restored > 0 then
        launch_debug.log("restored tracked vanilla cargo landing pads to autonomous pads count=" .. tostring(restored))
    end

    return restored
end

function lifecycle.register_auto_logistics_entity(entity)
    if utils.is_auto_transport_silo(entity) then
        launch_debug.log("register auto silo " .. launch_debug.entity_summary(entity))
        configure_transport_silo_runtime_properties(entity)
        local auto_silo_state = register_auto_silo(entity)

        if auto_silo_state ~= nil and entity.tags ~= nil and entity.tags[constants.AUTO_SILO_ALLOWED_ITEM_TAG] ~= nil then
            auto_silo_state.allowed_item_name = entity.tags[constants.AUTO_SILO_ALLOWED_ITEM_TAG]
        end

        local storage = get_storage()
        local silo_state = storage.transport_silos[entity.unit_number]

        if silo_state == nil then
            silo_state = {}
            storage.transport_silos[entity.unit_number] = silo_state
        end

        silo_state.silo_kind = "auto"
        silo_state.entity = entity
        silo_state.entity_name = entity.name
        return
    end

    if utils.is_auto_cargo_landing_pad(entity) then
        launch_debug.log("register auto pad " .. launch_debug.entity_summary(entity))
        register_auto_pad(entity)
    end
end

function lifecycle.unregister_auto_logistics_entity(entity)
    if utils.is_auto_transport_silo(entity) then
        launch_debug.log("unregister auto silo " .. launch_debug.entity_summary(entity))
        cancel_auto_orders_for_unit(entity.unit_number)
        destroy_bound_auto_guis(entity.unit_number)
        unregister_auto_silo(entity)
        get_storage().transport_silos[entity.unit_number] = nil
        return
    end

    if utils.is_auto_cargo_landing_pad(entity) then
        launch_debug.log("unregister auto pad " .. launch_debug.entity_summary(entity))
        cancel_auto_orders_for_unit(entity.unit_number)
        destroy_bound_auto_guis(entity.unit_number)
        unregister_auto_pad(entity)
    end
end

function lifecycle.prune_invalid_auto_logistics_entities()
    local storage = get_storage()
    local auto_logistics = storage.auto_logistics
    local active_unit_numbers = {}

    for _, surface in pairs(game.surfaces) do
        for _, entity in pairs(surface.find_entities_filtered({ name = constants.AUTO_SILO_NAME })) do
            if entity.valid and entity.unit_number ~= nil then
                active_unit_numbers[entity.unit_number] = true
            end
        end

        for _, entity in pairs(surface.find_entities_filtered({ name = constants.AUTO_PAD_NAME })) do
            if entity.valid and entity.unit_number ~= nil then
                active_unit_numbers[entity.unit_number] = true
            end
        end
    end

    for unit_number in pairs(auto_logistics.silos) do
        if active_unit_numbers[unit_number] ~= true then
            cancel_auto_orders_for_unit(unit_number)
            auto_logistics.silos[unit_number] = nil
        end
    end

    for unit_number in pairs(storage.transport_silos) do
        if active_unit_numbers[unit_number] ~= true then
            storage.transport_silos[unit_number] = nil
        end
    end

    for unit_number in pairs(auto_logistics.pads) do
        if active_unit_numbers[unit_number] ~= true then
            cancel_auto_orders_for_unit(unit_number)
            auto_logistics.pads[unit_number] = nil
        end
    end

    if cleanup_orphaned_auto_player_guis ~= nil then
        cleanup_orphaned_auto_player_guis(active_unit_numbers)
    end

    if mark_needs_rematch ~= nil then
        mark_needs_rematch()
    end
end

function lifecycle.register_existing_auto_logistics_entities()
    for _, surface in pairs(game.surfaces) do
        for _, entity in pairs(surface.find_entities_filtered({ name = constants.AUTO_SILO_NAME })) do
            lifecycle.register_auto_logistics_entity(entity)
        end

        for _, entity in pairs(surface.find_entities_filtered({ name = constants.AUTO_PAD_NAME })) do
            lifecycle.register_auto_logistics_entity(entity)
        end
    end
end

function lifecycle.on_entity_created(event)
    local entity = get_event_entity(event)

    lifecycle.register_auto_logistics_entity(entity)

    if utils.is_auto_transport_silo(entity) and event.tags ~= nil and event.tags[constants.AUTO_SILO_ALLOWED_ITEM_TAG] ~= nil then
        local auto_silo_state = register_auto_silo(entity)

        if auto_silo_state ~= nil then
            auto_silo_state.allowed_item_name = event.tags[constants.AUTO_SILO_ALLOWED_ITEM_TAG]
        end
    end
end

function lifecycle.on_entity_removed(event)
    lifecycle.unregister_auto_logistics_entity(get_event_entity(event))
end

return lifecycle
