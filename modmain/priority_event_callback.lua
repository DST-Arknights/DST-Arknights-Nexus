-- 同一 (source, event, group) 只安装一个仲裁回调。
-- fn(source, data) 返回 false 时顺延，其他返回值认领事件。
-- 同优先级按注册顺序执行，普通 ListenForEvent 观察者独立运行。
local LISTENERS_KEY = Symbol("priority_event_listeners")
local next_order = 0

local function IsRegistered(source, event, listener, fn)
    local listeners = source.event_listeners and source.event_listeners[event]
    local callbacks = listeners and listeners[listener]
    for _, callback in ipairs(callbacks or {}) do
        if callback == fn then
            return true
        end
    end
    return false
end

local function RemoveEmptyGroup(source, event, name, group)
    for binding in pairs(group.bindings) do
        if IsRegistered(source, event, binding.listener, binding.boundfn) then
            return
        end
        group.bindings[binding] = nil
    end

    source:RemoveEventCallback(event, group.dispatch)
    local events = source[LISTENERS_KEY]
    local groups = events and events[event]
    if groups ~= nil and groups[name] == group then
        groups[name] = nil
        if next(groups) == nil then
            events[event] = nil
        end
        if next(events) == nil then
            source[LISTENERS_KEY] = nil
        end
    end
end

local function Dispatch(source, event, name, group, data)
    local ordered = {}
    for binding in pairs(group.bindings) do
        if IsRegistered(source, event, binding.listener, binding.boundfn) then
            ordered[#ordered + 1] = binding
        else
            group.bindings[binding] = nil
        end
    end
    table.sort(ordered, function(a, b)
        if a.priority ~= b.priority then
            return a.priority > b.priority
        end
        return a.order < b.order
    end)

    for _, binding in ipairs(ordered) do
        if IsRegistered(source, event, binding.listener, binding.boundfn)
            and binding.fn(source, data) ~= false then
            break
        end
    end
    RemoveEmptyGroup(source, event, name, group)
end

local function GetGroup(source, event, name)
    local events = source[LISTENERS_KEY]
    if events == nil then
        events = {}
        source[LISTENERS_KEY] = events
    end
    local groups = events[event]
    if groups == nil then
        groups = {}
        events[event] = groups
    end
    local group = groups[name]
    if group == nil then
        -- binding 由原版 boundfn 持有。原版清理监听后，索引不能继续保活它。
        group = { bindings = setmetatable({}, { __mode = "k" }) }
        group.dispatch = function(inst, data)
            Dispatch(inst, event, name, group, data)
        end
        groups[name] = group
    end
    if not IsRegistered(source, event, source, group.dispatch) then
        source:ListenForEvent(event, group.dispatch)
    end
    return group
end

function EntityScript:PriorityListenForEvent(event, fn, source, options)
    source = source or self
    options = options or {}
    local name = options.group or "default"
    local group = GetGroup(source, event, name)
    for binding in pairs(group.bindings) do
        if binding.listener == self and binding.fn == fn then
            if IsRegistered(source, event, self, binding.boundfn) then
                return
            end
            group.bindings[binding] = nil
        end
    end

    next_order = next_order + 1
    local binding = {
        listener = self,
        fn = fn,
        priority = options.priority or 0,
        order = next_order,
    }
    -- 这个原版监听只负责绑定生命周期，仲裁统一由 group.dispatch 执行。
    binding.boundfn = function()
        return binding
    end
    group.bindings[binding] = true
    self:ListenForEvent(event, binding.boundfn, source)
end

function EntityScript:PriorityRemoveEventCallback(event, fn, source)
    source = source or self
    local events = source[LISTENERS_KEY]
    local groups = events and events[event]
    for name, group in pairs(groups or {}) do
        for binding in pairs(group.bindings) do
            if binding.listener == self and binding.fn == fn then
                self:RemoveEventCallback(event, binding.boundfn, source)
                group.bindings[binding] = nil
                RemoveEmptyGroup(source, event, name, group)
                return
            end
        end
    end
end
