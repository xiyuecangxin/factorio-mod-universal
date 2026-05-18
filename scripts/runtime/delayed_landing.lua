local constants = require("scripts.runtime.constants")
local launch_debug = require("scripts.runtime.launch_debug")
local travel_time = require("scripts.runtime.travel_time")

local delayed_landing = {}

local get_storage
local on_auto_delivery_scheduled
local on_auto_delivery_acknowledged
local on_auto_delivery_failed

function delayed_landing.configure(dependencies)
    get_storage = dependencies.get_storage
    on_auto_delivery_scheduled = dependencies.on_auto_delivery_scheduled
    on_auto_delivery_acknowledged = dependencies.on_auto_delivery_acknowledged
    on_auto_delivery_failed = dependencies.on_auto_delivery_failed
end

local function get_delayed_landings()
    local storage = get_storage()

    if storage.delayed_landings == nil then
        storage.delayed_landings = {}
    end

    return storage.delayed_landings
end

local function get_replay_cargo_pods()
    local storage = get_storage()

    if storage.replay_cargo_pods == nil then
        storage.replay_cargo_pods = {}
    end

    return storage.replay_cargo_pods
end

local function get_replay_metadata(cargo_pod)
    if cargo_pod == nil or not cargo_pod.valid or cargo_pod.unit_number == nil then
        return nil
    end

    return get_replay_cargo_pods()[cargo_pod.unit_number]
end

local function snapshot_inventory(inventory)
    if inventory == nil or not inventory.valid then
        return {}
    end

    local manifest = {}

    for index = 1, #inventory do
        local stack = inventory[index]

        if stack ~= nil and stack.valid_for_read then
            table.insert(manifest, {
                name = stack.name,
                count = stack.count,
                quality = stack.quality ~= nil and stack.quality.name or "normal"
            })
        end
    end

    return manifest
end

local function manifest_summary(manifest)
    if manifest == nil then
        return "nil"
    end

    local parts = {}

    for _, stack in ipairs(manifest) do
        table.insert(parts, stack.name .. ":" .. tostring(stack.count) .. "@" .. tostring(stack.quality))
    end

    return table.concat(parts, ",")
end

local function restore_manifest(inventory, manifest)
    if inventory == nil or not inventory.valid or manifest == nil then
        return
    end

    inventory.clear()

    for _, stack in ipairs(manifest) do
        inventory.insert({
            name = stack.name,
            count = stack.count,
            quality = stack.quality
        })
    end
end

local function next_landing_id()
    local storage = get_storage()

    if storage.next_delayed_landing_id == nil then
        storage.next_delayed_landing_id = 1
    end

    local id = storage.next_delayed_landing_id
    storage.next_delayed_landing_id = id + 1
    return id
end

function delayed_landing.on_cargo_pod_finished_ascending(event, pending_launch)
    local cargo_pod = event.cargo_pod

    if cargo_pod == nil or not cargo_pod.valid then
        return
    end

    local replay_cargo_pods = get_replay_cargo_pods()

    if cargo_pod.unit_number ~= nil and replay_cargo_pods[cargo_pod.unit_number] ~= nil then
        replay_cargo_pods[cargo_pod.unit_number].ascending_completed = true
        launch_debug.log("delayed landing replay pod ascending cargo_pod=" .. launch_debug.entity_summary(cargo_pod))
        return
    end

    if event.launched_by_rocket ~= true then
        return
    end

    local origin = cargo_pod.cargo_pod_origin
    local destination = cargo_pod.cargo_pod_destination

    if origin == nil
        or not origin.valid
        or origin.name ~= constants.AUTO_SILO_NAME
        or destination == nil then
        return
    end

    local cargo_inventory = cargo_pod.get_inventory(defines.inventory.cargo_unit)
    local manifest = snapshot_inventory(cargo_inventory)
    local landing_id = next_landing_id()
    local delay_ticks, distance = travel_time.calculate_delay_ticks(origin, destination)
    local delay_until_tick = (game.tick or 0) + delay_ticks

    local delayed_entry = {
        landing_id = landing_id,
        origin = origin,
        destination = destination,
        manifest = manifest,
        delay_until_tick = delay_until_tick,
        delay_ticks = delay_ticks,
        distance = distance,
        logistics = pending_launch ~= nil and pending_launch.logistics or nil
    }
    get_delayed_landings()[landing_id] = delayed_entry

    launch_debug.log("delayed landing launch success landing_id=" .. tostring(landing_id)
        .. " cargo_pod=" .. launch_debug.entity_summary(cargo_pod)
        .. " origin=" .. launch_debug.entity_summary(origin)
        .. " destination_type=" .. tostring(destination.type)
        .. " delay_until_tick=" .. tostring(delay_until_tick)
        .. " delay_ticks=" .. tostring(delay_ticks)
        .. " distance=" .. tostring(distance)
        .. " manifest=" .. manifest_summary(manifest))

    launch_debug.log("delayed landing waiting landing_id=" .. tostring(landing_id)
        .. " current_tick=" .. tostring(game.tick or 0)
        .. " delay_until_tick=" .. tostring(delay_until_tick)
        .. " delay_ticks=" .. tostring(delay_ticks))

    local ok, destroyed = pcall(function()
        cargo_pod.destroy()
        return true
    end)

    launch_debug.log("delayed landing hold pod ok=" .. tostring(ok)
        .. " destroyed=" .. tostring(destroyed)
        .. " landing_id=" .. tostring(landing_id))

    if ok and destroyed == true and delayed_entry.logistics ~= nil and on_auto_delivery_scheduled ~= nil then
        on_auto_delivery_scheduled(delayed_entry.logistics, landing_id)
    end

    if not ok or destroyed ~= true then
        get_delayed_landings()[landing_id] = nil

        if delayed_entry.logistics ~= nil and on_auto_delivery_failed ~= nil then
            on_auto_delivery_failed(delayed_entry.logistics, "hold-failed")
        end
    end
end

local function dispatch_delayed_landing(delayed_entry)
    if delayed_entry.origin == nil or not delayed_entry.origin.valid then
        launch_debug.log("delayed landing release failed invalid origin landing_id=" .. tostring(delayed_entry.landing_id))
        return false
    end

    if delayed_entry.destination == nil then
        launch_debug.log("delayed landing release failed missing destination landing_id=" .. tostring(delayed_entry.landing_id))
        return false
    end

    local ok, cargo_pod = pcall(function()
        return delayed_entry.origin.create_cargo_pod()
    end)

    launch_debug.log("delayed landing recreate pod ok=" .. tostring(ok)
        .. " landing_id=" .. tostring(delayed_entry.landing_id)
        .. " cargo_pod=" .. launch_debug.entity_summary(cargo_pod))

    if not ok or cargo_pod == nil or not cargo_pod.valid then
        return false
    end

    local inventory = cargo_pod.get_inventory(defines.inventory.cargo_unit)
    restore_manifest(inventory, delayed_entry.manifest)

    if cargo_pod.unit_number ~= nil then
        get_replay_cargo_pods()[cargo_pod.unit_number] = {
            landing_id = delayed_entry.landing_id,
            logistics = delayed_entry.logistics
        }
    end

    local destination_ok, destination_error = pcall(function()
        cargo_pod.cargo_pod_destination = delayed_entry.destination
    end)

    launch_debug.log("delayed landing wait complete landing_id=" .. tostring(delayed_entry.landing_id)
        .. " destination_set_ok=" .. tostring(destination_ok)
        .. " error=" .. tostring(destination_error))

    if not destination_ok then
        if cargo_pod.unit_number ~= nil then
            get_replay_cargo_pods()[cargo_pod.unit_number] = nil
        end
        cargo_pod.destroy()
        return false
    end

    local force_finish_ok, force_finish_error = pcall(function()
        cargo_pod.force_finish_ascending()
    end)

    launch_debug.log("delayed landing replay pod force_finish_ascending ok=" .. tostring(force_finish_ok)
        .. " landing_id=" .. tostring(delayed_entry.landing_id)
        .. " error=" .. tostring(force_finish_error)
        .. " cargo_pod=" .. launch_debug.entity_summary(cargo_pod))

    if not force_finish_ok then
        if cargo_pod.unit_number ~= nil then
            get_replay_cargo_pods()[cargo_pod.unit_number] = nil
        end
        cargo_pod.destroy()
        return false
    end

    return true
end

function delayed_landing.on_tick()
    local delayed_landings = get_delayed_landings()
    local current_tick = game.tick or 0

    for landing_id, delayed_entry in pairs(delayed_landings) do
        if delayed_entry.delay_until_tick ~= nil and current_tick >= delayed_entry.delay_until_tick then
            local dispatched = dispatch_delayed_landing(delayed_entry)

            launch_debug.log("delayed landing dispatch landing_id=" .. tostring(landing_id)
                .. " now=" .. tostring(current_tick)
                .. " dispatched=" .. tostring(dispatched))

            if dispatched ~= true and delayed_entry.logistics ~= nil and on_auto_delivery_failed ~= nil then
                on_auto_delivery_failed(delayed_entry.logistics, "dispatch-failed")
            end

            delayed_landings[landing_id] = nil
        end
    end
end

function delayed_landing.on_cargo_pod_finished_descending(event)
    local cargo_pod = event.cargo_pod

    if cargo_pod == nil or not cargo_pod.valid then
        return
    end

    local origin = cargo_pod.cargo_pod_origin

    if origin == nil
        or not origin.valid
        or origin.name ~= constants.AUTO_SILO_NAME then
        return
    end

    launch_debug.log("delayed landing cargo pod descended cargo_pod=" .. launch_debug.entity_summary(cargo_pod)
        .. " launched_by_rocket=" .. tostring(event.launched_by_rocket))
end

function delayed_landing.on_cargo_pod_delivered_cargo(event)
    local cargo_pod = event.cargo_pod
    local origin = cargo_pod ~= nil and cargo_pod.valid and cargo_pod.cargo_pod_origin or nil

    if origin == nil
        or not origin.valid
        or origin.name ~= constants.AUTO_SILO_NAME then
        return
    end

    local replay_metadata = get_replay_metadata(cargo_pod)

    if cargo_pod ~= nil and cargo_pod.valid and cargo_pod.unit_number ~= nil then
        get_replay_cargo_pods()[cargo_pod.unit_number] = nil
    end

    launch_debug.log("delayed landing cargo delivered cargo_pod=" .. launch_debug.entity_summary(cargo_pod)
        .. " spawned_container=" .. launch_debug.entity_summary(event.spawned_container))

    if replay_metadata ~= nil and replay_metadata.logistics ~= nil and on_auto_delivery_acknowledged ~= nil then
        on_auto_delivery_acknowledged(replay_metadata.logistics)
    end
end

return delayed_landing
