local utils = require("scripts.runtime.utils")

local auto_logistics_requests = {}

function auto_logistics_requests.get_logistic_inventory(entity)
    if not utils.is_auto_cargo_landing_pad(entity) then
        return nil
    end

    local ok, inventory = pcall(function()
        return entity.get_inventory(defines.inventory.cargo_landing_pad_main)
    end)

    if not ok or inventory == nil or not inventory.valid then
        return nil
    end

    return inventory
end

function auto_logistics_requests.count_inventory_item(inventory, item_name)
    if inventory == nil or not inventory.valid or item_name == nil then
        return 0
    end

    local ok, count = pcall(function()
        return inventory.get_item_count(item_name)
    end)

    if not ok or count == nil then
        return 0
    end

    return count
end

local function get_manual_logistic_section(logistic_point)
    if logistic_point == nil or logistic_point.valid ~= true then
        return nil
    end

    if logistic_point.sections ~= nil then
        for _, section in ipairs(logistic_point.sections) do
            if section ~= nil and section.valid ~= false and section.is_manual == true then
                return section
            end
        end
    end

    local section = logistic_point.add_section()

    if section ~= nil and section.valid ~= false and section.is_manual == true then
        return section
    end

    return nil
end

function auto_logistics_requests.get_inventory_safely(entity, inventory_index)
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

function auto_logistics_requests.inventory_contains_only_item(inventory, item_name)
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

function auto_logistics_requests.silo_cargo_is_compatible(entity, item_name)
    if not utils.is_auto_transport_silo(entity) or item_name == nil then
        return false
    end

    local rocket = entity.rocket
    local cargo_pod = rocket ~= nil and rocket.valid and rocket.attached_cargo_pod or nil
    local inventories = {
        auto_logistics_requests.get_inventory_safely(cargo_pod, defines.inventory.cargo_unit),
        auto_logistics_requests.get_inventory_safely(entity, defines.inventory.rocket_silo_rocket)
    }

    for _, inventory in ipairs(inventories) do
        if inventory ~= nil
            and not inventory.is_empty()
            and not auto_logistics_requests.inventory_contains_only_item(inventory, item_name) then
            return false
        end
    end

    return true
end

function auto_logistics_requests.get_pad_request_candidates(pad_entity)
    if not utils.is_auto_cargo_landing_pad(pad_entity) then
        return {}
    end

    local sections = nil
    local ok = pcall(function()
        local logistic_sections = pad_entity.get_logistic_sections()
        sections = logistic_sections ~= nil and logistic_sections.valid and logistic_sections.sections or nil
    end)

    if (not ok or sections == nil) and utils.is_auto_cargo_landing_pad(pad_entity) then
        local logistic_point = nil
        ok = pcall(function()
            logistic_point = pad_entity.get_logistic_point(defines.logistic_member_index.cargo_landing_pad_requester)
            sections = logistic_point ~= nil and logistic_point.valid and logistic_point.sections or nil
        end)
    end

    if not ok or sections == nil then
        return {}
    end

    local requests = {}
    local aggregated_requests = {}

    for _, section in ipairs(sections) do
        if section ~= nil and section.valid ~= false and section.is_manual == true and section.active ~= false then
            for slot_index, filter in pairs(section.filters or {}) do
                local value = filter ~= nil and filter.value or nil
                local item_name = value ~= nil and value.type == "item" and value.name or nil
                local target_count = utils.parse_non_negative_integer((filter ~= nil and filter.max) or (filter ~= nil and filter.min) or 0)

                if item_name ~= nil and target_count > 0 then
                    local existing = aggregated_requests[item_name]

                    if existing == nil then
                        existing = {
                            item_name = item_name,
                            target_count = 0,
                            section_index = section.index,
                            slot_index = slot_index
                        }
                        aggregated_requests[item_name] = existing
                        requests[#requests + 1] = existing
                    else
                        if section.index < existing.section_index
                            or (section.index == existing.section_index and slot_index < existing.slot_index) then
                            existing.section_index = section.index
                            existing.slot_index = slot_index
                        end
                    end

                    existing.target_count = existing.target_count + target_count
                end
            end
        end
    end

    table.sort(requests, function(left, right)
        if left.target_count == right.target_count then
            if left.section_index == right.section_index then
                return left.slot_index < right.slot_index
            end

            return left.section_index < right.section_index
        end

        return left.target_count > right.target_count
    end)

    return requests
end

function auto_logistics_requests.get_missing_pad_requests(pad_state)
    local entity = pad_state ~= nil and pad_state.entity or nil

    if not utils.is_auto_cargo_landing_pad(entity) then
        return {}
    end

    local inventory = auto_logistics_requests.get_logistic_inventory(entity)
    local requests = auto_logistics_requests.get_pad_request_candidates(entity)
    local missing_requests = {}

    for _, request in ipairs(requests) do
        local current_count = auto_logistics_requests.count_inventory_item(inventory, request.item_name)
        local missing = math.max(request.target_count - current_count, 0)

        if missing > 0 then
            local request_state = {
                item_name = request.item_name,
                target_count = request.target_count,
                current_count = current_count,
                missing = missing,
                section_index = request.section_index,
                slot_index = request.slot_index
            }

            missing_requests[#missing_requests + 1] = request_state
        end
    end

    if #missing_requests > 0 then
        table.sort(missing_requests, function(left, right)
            if left.missing == right.missing then
                if left.section_index == right.section_index then
                    return left.slot_index < right.slot_index
                end

                return left.section_index < right.section_index
            end

            return left.missing > right.missing
        end)

        pad_state.last_current_count = missing_requests[1].current_count or 0
    else
        pad_state.last_current_count = 0
    end

    return missing_requests
end

function auto_logistics_requests.sync_silo_request(entity, silo_state)
    if not utils.is_any_managed_silo(entity) or silo_state == nil then
        return
    end

    local requested_item_name = silo_state.allowed_item_name

    local logistic_point = nil
    local ok = pcall(function()
        logistic_point = entity.get_logistic_point(defines.logistic_member_index.rocket_silo_requester)
    end)

    if not ok or logistic_point == nil then
        return
    end

    pcall(function()
        logistic_point.enabled = true
        logistic_point.trash_not_requested = requested_item_name ~= nil
    end)

    local section = get_manual_logistic_section(logistic_point)

    if section == nil then
        return
    end

    pcall(function()
        section.clear_slot(1)
    end)

    if requested_item_name ~= nil then
        pcall(function()
            return section.set_slot(1, {
                value = { type = "item", name = requested_item_name, quality = "normal" },
                min = 1000000
            })
        end)
    end
end

return auto_logistics_requests
