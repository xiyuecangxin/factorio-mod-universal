# Universal Transport Rocket Silo - Handoff Summary

## 当前 mod 功能

这是一个 Factorio 2.0 + Space Age mod，新增一个基于原版火箭发射井的建筑：

**Transport Rocket Silo / 运输火箭发射架**

核心功能：

1. 可以在星球表面建造自定义火箭发射井。
2. 打开发射井 GUI 时，右侧会出现一个目的地下拉框。
3. 下拉框可选择：
     - 已解锁、可前往、有 surface 的星球；
     - 当前 force 拥有、未隐藏、未删除、且已经有 hub 的太空平台。
4. 目的地 ID 当前只支持新格式：
     - `planet:<planet_name>`
     - `platform:<platform_index>`
     - 不再兼容旧的纯星球名，比如 `nauvis` / `aquilo`。
5. 目的地为空时：
     - 发射井被 `disabled_by_script = true` 禁用；
     - 状态显示红色自定义文字：`已禁用（未选择目的地）`。
6. 目的地有效、火箭已就绪但货物未满时：
     - 状态显示黄色自定义文字：`等待货物装满`。
7. 只有在：
     - 目的地有效；
     - 火箭 cargo 满载；
     - Factorio 接受 `launch_rocket(destination)`；

     才会自动发射。
8. 发往星球时：
     - 使用 `defines.cargo_destination.surface`
     - 让官方 cargo pod / landing pad / fallback 逻辑处理降落。
9. 发往太空平台时：
     - 使用 `defines.cargo_destination.station`
     - `station = platform.hub`
     - 注意：没有使用 `defines.cargo_destination.space_platform`，因为 Factorio API 说明它只用于给等待 starter pack 的平台发送 starter pack，不适合普通货物。
10. 发射逻辑已经确认能正确发射到星球；太空平台支持已实现，但还需要用户实际测试确认。

---

## 当前重要行为细节

### 目的地选择

GUI 里只有一个 dropdown。

没有额外的：

- Current selected
- Status 行
- Close 按钮

当前目标直接由 dropdown 当前选项体现。

### No Selection 状态

如果选择 `No Selection`：

- 发射井稳定禁用；
- 不再在“已禁用”和“受脚本控制”之间跳动；
- 状态文字为：

```text
已禁用（未选择目的地）
```

这里用了：

```lua
entity.custom_status = {
    diode = defines.entity_status_diode.red,
    label = "已禁用（未选择目的地）"
}
```

切回 `No Selection` 时会强制重写 custom status，避免缓存导致状态文字不刷新。

### 火箭就绪但货物未满

如果目标有效，火箭已处于等待发射，但 cargo 没满：

```text
等待货物装满
```

这里用了黄色 diode：

```lua
entity.custom_status = {
    diode = defines.entity_status_diode.yellow,
    label = "等待货物装满"
}
```

### 满载判断

Space Age 下 cargo 状态比较复杂，当前判断会同时检查两个候选库存：

1. attached cargo pod 的：

```lua
defines.inventory.cargo_unit
```

2. silo 自身的：

```lua
defines.inventory.rocket_silo_rocket
```

然后选择：

- 已满的库存；
- 或重量更大的库存。

满载判断：

- 如果有 `max_weight`，则 `inventory.weight >= max_weight`
- attached cargo pod 的 `max_weight` 可能是 `nil`，所以 fallback 到：

```lua
1000000
```

也就是：

```lua
DEFAULT_ROCKET_CAPACITY_WEIGHT = 1000000
```

还会兼容：

```lua
inventory.is_full()
```

因为有些货物可能槽位先满。

### 发射节流

满载后每 30 ticks 尝试一次：

```lua
LAUNCH_ATTEMPT_COOLDOWN_TICKS = 30
```

调用：

```lua
entity.launch_rocket(destination)
```

如果 Factorio 返回 `false`，继续等待下一次尝试。

---

## 文件结构与职责

### `info.json`

mod 元信息。

当前是 Factorio 2.0 + Space Age mod。

### `data.lua`

data stage 入口。

加载 prototype 文件。

### `control.lua`

runtime 入口。

加载：

```lua
scripts/transport_silo_runtime.lua
```

### `prototypes/transport-rocket-silo.lua`

定义自定义发射井相关 prototype。

主要内容：

- 复制原版 `rocket-silo`
- 创建新 entity：

```lua
universal-transport-rocket-silo
```

- 创建对应 item
- 创建 recipe
- 把 recipe unlock 追加到原版 `rocket-silo` technology effects
- 已修复 Factorio 2.0 recipe 写法，只使用 `results`，不使用废弃的 `result`

### `scripts/transport_silo_runtime.lua`

runtime 总 wiring 文件。

负责 require 各 runtime 模块并注册事件。

当前连接：

```lua
storage
validation
lifecycle
launch_gate
```

关键 wiring：

```lua
launch_gate.configure({
    get_storage = storage.get_storage,
    resolve_launch_destination = validation.resolve_launch_destination
})
```

GUI wiring：

```lua
gui.configure({
    get_storage = storage.get_storage,
    refresh_silo_validation = validation.refresh_silo_validation,
    build_destination_validation_result = validation.build_destination_validation_result,
    build_discovered_planet_options = validation.build_destination_options,
    register_transport_silo = lifecycle.register_transport_silo
})
```

事件注册包括：

- build/revive 注册发射井
- mined/died/destroy unregister
- `on_tick` 处理发射逻辑
- `on_gui_opened`
- `on_gui_closed`
- `on_gui_selection_state_changed`

已删除旧的 `on_rocket_launch_ordered` cargo routing 方案。

### `scripts/runtime/constants.lua`

常量文件。

包含：

- 自定义发射井 entity name
- GUI element names
- storage root name
- feedback cooldown ticks

核心常量之一：

```lua
TRANSPORT_SILO_NAME = "universal-transport-rocket-silo"
```

### `scripts/runtime/utils.lua`

通用工具。

当前主要有：

```lua
try_set_boolean_property(entity, property_name, value)
is_transport_silo(entity)
is_valid_player(player)
```

`try_set_boolean_property` 用 `pcall` 包住属性写入，避免某些实体不支持属性时报错。

### `scripts/runtime/storage.lua`

Factorio 2.0 runtime storage 管理。

使用 `storage`，不是旧版 `global`。

storage root 大概结构：

```lua
storage[constants.STATE_ROOT_NAME] = {
    transport_silos = {},
    player_guis = {}
}
```

其中 silo state 大致包含：

```lua
{
    silo_kind = "transport",
    entity = entity,
    entity_name = entity.name,
    selected_destination_id = "planet:aquilo" / "platform:123",
    last_validation_result = ...,
    last_feedback_tick = ...,
    launch_blocked = true/false,
    custom_status_key = ...
}
```

GUI session 大致：

```lua
{
    unit_number = entity.unit_number,
    option_ids = {
        [1] = nil,
        [2] = "planet:nauvis",
        [3] = "platform:12"
    }
}
```

### `scripts/runtime/lifecycle.lua`

负责运输发射井的注册、注销、扫描、清理。

关键行为：

- 建造时注册 silo
- 删除/死亡时注销 silo
- on init / configuration changed 时扫描已有 entity
- 保存 `silo_state.entity = entity`

保存实体引用很重要，因为之前 `game.get_entity_by_unit_number(unit_number)` 在实际场景中不够稳定。

注册时会调用 validation 刷新目标状态。

### `scripts/runtime/validation.lua`

当前最重要的目的地模型文件。

负责：

1. 解析目的地 ID
2. 校验目的地是否有效
3. 构造 GUI 下拉框选项
4. 构造实际 `CargoDestination`

当前目的地 ID 格式：

```lua
planet:<planet_name>
platform:<platform_index>
```

不再支持旧格式纯星球名。

#### 星球校验

星球必须满足：

- 存在于 `game.planets`
- 对当前 force 已解锁
- 有有效 surface

解锁判断包含：

- `force:is_space_location_unlocked(planet.name)`
- `force:is_space_location_unlocked(planet.prototype)`
- fallback 到 discovery tech：
    - `planet-discovery-vulcanus`
    - `planet-discovery-fulgora`
    - `planet-discovery-gleba`
    - `planet-discovery-aquilo`
- `nauvis` 默认可用

#### 太空平台校验

平台必须满足：

- 属于当前 force
- force 的 space platforms 已解锁
- platform valid
- not hidden
- not scheduled for deletion
- 有有效 hub

发往平台时返回：

```lua
{
    type = defines.cargo_destination.station,
    station = platform.hub
}
```

#### 星球 destination

发往星球时返回：

```lua
{
    type = defines.cargo_destination.surface,
    surface = planet.surface
}
```

#### GUI options

`build_destination_options(...)` 生成 dropdown：

第一个永远是：

```lua
(no destination)
```

后面排序：

1. 星球，sort key `1:<planet_name>`
2. 太空平台，sort key `2:<platform_name>`

平台显示为：

```text
Space platform: <name>
```

### `scripts/runtime/gui.lua`

负责发射井右侧 GUI。

当前行为：

- GUI 挂在 rocket silo GUI 右侧 relative GUI
- 只显示一个 dropdown
- dropdown 项目来自 `validation.build_destination_options`
- 选择后写入：

```lua
silo_state.selected_destination_id = session.option_ids[event.element.selected_index]
```

也就是：

- `nil`
- `planet:<name>`
- `platform:<index>`

当前 `on_gui_closed` 基本是空函数，避免 dropdown 交互导致 GUI 被误销毁。

之前 GUI 已经经过多轮修复，用户确认：

```text
恭喜，gui修完了。
```

### `scripts/runtime/launch_gate.lua`

当前发射核心逻辑。

职责：

1. 设置发射井 runtime 属性
2. 管理禁用状态
3. 管理 custom status
4. 判断 cargo 是否满
5. 调用 `launch_rocket(destination)`

重要常量：

```lua
DEFAULT_ROCKET_CAPACITY_WEIGHT = 1000000
LAUNCH_ATTEMPT_COOLDOWN_TICKS = 30
```

自定义状态：

```text
已禁用（未选择目的地）
等待货物装满
```

主要流程：

```lua
configure_transport_silo_runtime_properties(entity)
cargo_state = get_rocket_cargo_state(entity)
destination, validation_result = resolve_launch_destination(entity, silo_state)
```

如果 destination 无效：

```lua
disabled_by_script = true
custom_status = 已禁用（未选择目的地）
return
```

如果 destination 有效：

```lua
disabled_by_script = false
```

如果火箭等待发射但 cargo 未满：

```lua
custom_status = 等待货物装满
return
```

如果 cargo 满：

```lua
clear_custom_status()
entity.launch_rocket(destination)
```

#### cargo 满载判断

会检查：

- attached cargo pod cargo inventory
- rocket silo rocket inventory

选择 full 或最重的 inventory。

这是之前解决“满了也不发射”的关键逻辑。

### `scripts/runtime/launch_debug.lua`

临时诊断日志模块。

日志前缀：

```text
[Universal Launch]
```

提供：

- `log`
- `entity_summary`
- `validation_summary`
- `inventory_summary`
- `cargo_state_summary`
- `should_log_idle`

目前仍然存在，用于发射调试。

后续如果功能稳定，可以考虑删除或加 debug 开关。

### `locale/en/locale.cfg`

英文 locale。

当前包含：

- item name
- entity name
- recipe name
- entity description
- message
- gui 文案

已改为 destination-neutral，不再只说 planet。

关键文案：

```ini
universal-transport-rocket-silo=A specialized rocket silo that launches cargo to a selected planet or space platform. Configure the destination before launching.
universal-transport-rocket-silo-no-target=Cannot launch: no destination selected. Open the silo and choose a destination.
universal-transport-rocket-silo-invalid-target=Cannot launch: selected destination is no longer valid or unavailable. Please select a new destination.
universal-transport-rocket-silo-platform-option=Space platform: __1__
```

注意：中文状态文字目前是直接写在 `launch_gate.lua` 里的 literal string，不在 locale 中。

---

## 已删除/废弃的内容

### `scripts/runtime/cargo_routing.lua`

已删除。

旧方案是：

- tick 中发射
- `on_rocket_launch_ordered`
- 后置修改 cargo pod destination

现在不再使用。

当前方案是直接：

```lua
entity.launch_rocket(destination)
```

---

## 当前验证状态

已多次运行并通过：

```bash
"/mnt/d/SteamLibrary/steamapps/common/Factorio/bin/x64/factorio.exe" --mod-directory "C:\Users\lz950\AppData\Roaming\Factorio\mods" --dump-data
```

用户已确认：

- GUI 修好
- 发射到星球能正确发射
- No Selection 状态抖动已修
- No Selection 状态文字切换问题已修
- 火箭已就绪但货物未满的状态提示已实现

待用户实测确认：

- 太空平台目的地是否出现在 dropdown
- 发往太空平台 hub 是否实际成功
- `等待货物装满` 状态是否符合预期

---

## 后续建议

下一次继续开发时，建议优先做：

1. 实测发往太空平台。
2. 如果太空平台不显示，检查：
     - `force.platforms`
     - `platform.hub`
     - `platform.hidden`
     - `platform.scheduled_for_deletion`
     - `force:is_space_platforms_unlocked()`
3. 如果平台显示但发射失败，查看 `[Universal Launch]` 日志里的：
     - `destination=station=...`
     - `launch_rocket result ok=... launched=...`
4. 功能稳定后，清理或开关化 `launch_debug.lua`。
5. 可以考虑把中文 custom status 放进 locale，而不是写死在 Lua 里。
