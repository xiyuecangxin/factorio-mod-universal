local utils = require("scripts.runtime.utils")

local launch_cargo = {}

local DEFAULT_ROCKET_CAPACITY_WEIGHT = 1000000

local function inventory_is_effectively_full_by_weight(inventory)
    if inventory == nil or not inventory.valid or inventory.is_empty() then
        return false
    end

    local ok, contents = pcall(function()
        return inventory.get_contents()
    end)

    if not ok or type(contents) ~= "table" then
        return false
    end

    local has_any_stack = false

    for key, value in pairs(contents) do
        local stack_name
        local stack_quality
        local stack_count

        if type(key) == "number" and type(value) == "table" then
            stack_name = value.name
            stack_quality = value.quality
            stack_count = value.count
        else
            stack_name = key
            stack_count = value
        end

        if stack_name ~= nil and type(stack_count) == "number" and stack_count > 0 then
            has_any_stack = true

            local stack = {
                name = stack_name,
                count = 1
            }

            if stack_quality ~= nil then
                stack.quality = stack_quality
            end

            local can_insert_ok, can_insert = pcall(function()
                return inventory.can_insert(stack)
            end)

            if can_insert_ok and can_insert == true then
                return false
            end
        end
    end

    return has_any_stack
end

function launch_cargo.get_rocket_inventory(entity)
    if not utils.is_any_managed_silo(entity) then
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

function launch_cargo.get_rocket_trash_inventory(entity)
    if not utils.is_any_managed_silo(entity) then
        return nil
    end

    return launch_cargo.get_inventory_safely(entity, defines.inventory.rocket_silo_trash)
end

function launch_cargo.get_inventory_safely(entity, inventory_index)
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

function launch_cargo.get_attached_cargo_pod(entity)
    if not utils.is_any_managed_silo(entity) then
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

function launch_cargo.get_rocket_cargo_state(entity)
    local rocket, cargo_pod = launch_cargo.get_attached_cargo_pod(entity)
    local candidates = {
        {
            source = "attached-cargo-pod",
            inventory = launch_cargo.get_inventory_safely(cargo_pod, defines.inventory.cargo_unit)
        },
        {
            source = "rocket-silo-rocket",
            inventory = launch_cargo.get_rocket_inventory(entity)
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
                full = inventory.weight >= effective_max_weight
                    or is_full_by_slots
                    or inventory_is_effectively_full_by_weight(inventory)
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

function launch_cargo.inventory_contains_only_item(inventory, item_name)
    if inventory == nil or not inventory.valid or item_name == nil then
        return false
    end

    local ok, contents = pcall(function()
        return inventory.get_contents()
    end)

    if not ok or type(contents) ~= "table" then
        return false
    end

    local has_expected_item = false

    for key, value in pairs(contents) do
        local stack_name
        local stack_count

        if type(key) == "number" and type(value) == "table" then
            stack_name = value.name
            stack_count = value.count
        else
            stack_name = key
            stack_count = value
        end

        if type(stack_count) == "number" and stack_count > 0 then
            if stack_name ~= item_name then
                return false
            end

            has_expected_item = true
        end
    end

    return has_expected_item
end

local function get_inventory_stack_entries(inventory)
    if inventory == nil or not inventory.valid then
        return {}
    end

    local ok, contents = pcall(function()
        return inventory.get_contents()
    end)

    if not ok or type(contents) ~= "table" then
        return {}
    end

    local entries = {}

    for key, value in pairs(contents) do
        local stack_name
        local stack_count
        local stack_quality

        if type(key) == "number" and type(value) == "table" then
            stack_name = value.name
            stack_count = value.count
            stack_quality = value.quality
        else
            stack_name = key
            stack_count = value
        end

        if stack_name ~= nil and type(stack_count) == "number" and stack_count > 0 then
            entries[#entries + 1] = {
                name = stack_name,
                count = stack_count,
                quality = stack_quality
            }
        end
    end

    table.sort(entries, function(left, right)
        if left.name == right.name then
            return tostring(left.quality or "") < tostring(right.quality or "")
        end

        return left.name < right.name
    end)

    return entries
end

local function build_item_stack_identification(entry)
    local stack = {
        name = entry.name,
        count = entry.count
    }

    if entry.quality ~= nil then
        stack.quality = entry.quality
    end

    return stack
end

function launch_cargo.snapshot_inventory_manifest(inventory)
    if inventory == nil or not inventory.valid then
        return {}
    end

    local manifest = {}

    for _, entry in ipairs(get_inventory_stack_entries(inventory)) do
        manifest[#manifest + 1] = {
            name = entry.name,
            count = entry.count,
            quality = entry.quality
        }
    end

    return manifest
end

function launch_cargo.snapshot_cargo_state_manifest(cargo_state)
    if cargo_state == nil then
        return {}
    end

    return launch_cargo.snapshot_inventory_manifest(cargo_state.inventory)
end

function launch_cargo.silo_cargo_has_incompatible_items(entity, item_name)
    if not utils.is_auto_transport_silo(entity) or item_name == nil then
        return false
    end

    local _, cargo_pod = launch_cargo.get_attached_cargo_pod(entity)
    local inventories = {
        launch_cargo.get_inventory_safely(cargo_pod, defines.inventory.cargo_unit),
        launch_cargo.get_rocket_inventory(entity)
    }

    for _, inventory in ipairs(inventories) do
        if inventory ~= nil
            and not inventory.is_empty()
            and not launch_cargo.inventory_contains_only_item(inventory, item_name) then
            return true
        end
    end

    return false
end

function launch_cargo.move_incompatible_silo_cargo_to_trash(entity, item_name)
    if not utils.is_auto_transport_silo(entity) or item_name == nil then
        return false, false
    end

    local trash_inventory = launch_cargo.get_rocket_trash_inventory(entity)
    local _, cargo_pod = launch_cargo.get_attached_cargo_pod(entity)
    local inventories = {
        launch_cargo.get_inventory_safely(cargo_pod, defines.inventory.cargo_unit),
        launch_cargo.get_rocket_inventory(entity)
    }
    local moved_any = false
    local has_remaining_incompatible = false

    for _, inventory in ipairs(inventories) do
        for _, entry in ipairs(get_inventory_stack_entries(inventory)) do
            if entry.name ~= item_name then
                local moved_count = 0

                if trash_inventory ~= nil and trash_inventory.valid then
                    moved_count = trash_inventory.insert(build_item_stack_identification(entry))
                end

                if moved_count > 0 then
                    local removed_stack = {
                        name = entry.name,
                        count = moved_count
                    }

                    if entry.quality ~= nil then
                        removed_stack.quality = entry.quality
                    end

                    inventory.remove(removed_stack)
                    moved_any = true
                end

                if moved_count < entry.count then
                    has_remaining_incompatible = true
                end
            end
        end
    end

    if moved_any and trash_inventory ~= nil and trash_inventory.valid then
        pcall(function()
            trash_inventory.sort_and_merge()
        end)
    end

    return moved_any, has_remaining_incompatible
end

return launch_cargo
